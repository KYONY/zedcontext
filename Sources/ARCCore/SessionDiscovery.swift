import Foundation

/// Discovers all candidate agent sessions and resolves the active one.
/// Two sources:
///  - CLI state files (~/.claude/.statusline-state/*.json) — full live data.
///  - Transcripts (~/.claude/projects/*/*.jsonl) without a state file — Zed
///    (claude-acp) and other ACP agents, recomputed via TranscriptReader.
/// Active = pinned session, else freshest mtime (debounced to avoid flicker).
final class SessionDiscovery {
    var freshnessThreshold: TimeInterval = 60
    var debounceTicks = 2
    var pinnedSessionId: String?
    /// Only consider transcripts touched within this window (bounds work).
    var transcriptWindow: TimeInterval = 6 * 3600
    var maxTranscripts = 12

    private let transcripts = TranscriptReader()
    private let zed = ZedThreadsReader()
    private var pendingCandidate: String?
    private var pendingCount = 0
    private var currentSessionId: String?

    struct Result {
        let active: StatuslineState?
        let activeSource: AgentSource
        let isStale: Bool
        let activeCount: Int
        let candidates: [SessionCandidate]
    }

    func resolve() -> Result {
        let now = Date().timeIntervalSince1970
        var byId: [String: SessionCandidate] = [:]

        // --- CLI sessions (state files) — authoritative live data ---
        for url in stateFiles() {
            guard let mtime = url.mtime,
                  let data = try? Data(contentsOf: url),
                  let st = StatuslineState.decode(from: data),
                  let sid = st.sessionId else { continue }
            byId[sid] = SessionCandidate(sessionId: sid, source: .cli, state: st, mtime: mtime)
        }

        // --- Transcript sessions (Zed/ACP) without a state file ---
        let zedSessions = zed.zedSessions()
        let recent = recentTranscripts(now: now)
        for url in recent {
            let sid = url.deletingPathExtension().lastPathComponent
            if byId[sid] != nil { continue }   // CLI state already covers it
            guard let st = transcripts.state(forTranscript: url), let mtime = url.mtime else { continue }
            let source: AgentSource = zedSessions[sid] != nil ? .zed : .transcript
            byId[sid] = SessionCandidate(sessionId: sid, source: source, state: st,
                                         mtime: mtime, title: zedSessions[sid])
        }

        var candidates = Array(byId.values).sorted { $0.mtime > $1.mtime }
        let activeCount = candidates.filter { now - $0.mtime.timeIntervalSince1970 < freshnessThreshold }.count

        // Pick active: pin > debounced-newest.
        let chosen: SessionCandidate?
        if let pin = pinnedSessionId, let c = candidates.first(where: { $0.sessionId == pin }) {
            chosen = c
        } else {
            chosen = debounced(newest: candidates.first)
        }

        // Mark active in the candidate list.
        if let ch = chosen {
            candidates = candidates.map {
                var c = $0; c.isActive = (c.sessionId == ch.sessionId); return c
            }
        }

        guard let ch = chosen else {
            return Result(active: nil, activeSource: .cli, isStale: true, activeCount: 0, candidates: candidates)
        }
        let age = now - ch.mtime.timeIntervalSince1970
        return Result(active: ch.state, activeSource: ch.source,
                      isStale: age >= freshnessThreshold, activeCount: activeCount, candidates: candidates)
    }

    // MARK: internals

    private func stateFiles() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(
            at: Paths.statuslineState, includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]))?.filter { $0.pathExtension == "json" } ?? []
    }

    /// Top-level *.jsonl under each project dir (not subagents), recently touched.
    private func recentTranscripts(now: TimeInterval) -> [URL] {
        let fm = FileManager.default
        guard let projects = try? fm.contentsOfDirectory(
            at: Paths.projects, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return [] }
        var files: [(URL, Date)] = []
        for proj in projects {
            guard let items = try? fm.contentsOfDirectory(
                at: proj, includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]) else { continue }
            for f in items where f.pathExtension == "jsonl" {
                guard let m = f.mtime, now - m.timeIntervalSince1970 < transcriptWindow else { continue }
                files.append((f, m))
            }
        }
        return files.sorted { $0.1 > $1.1 }.prefix(maxTranscripts).map { $0.0 }
    }

    private func debounced(newest: SessionCandidate?) -> SessionCandidate? {
        guard let newest = newest else { return nil }
        if newest.sessionId == currentSessionId { pendingCandidate = nil; pendingCount = 0; return newest }
        if newest.sessionId == pendingCandidate { pendingCount += 1 }
        else { pendingCandidate = newest.sessionId; pendingCount = 1 }
        if pendingCount >= debounceTicks || currentSessionId == nil {
            currentSessionId = newest.sessionId; pendingCandidate = nil; pendingCount = 0
            return newest
        }
        return newest   // (current session may have aged out; newest is the safe fallback)
    }
}
