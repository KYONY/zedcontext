import Foundation

/// Discovers the active Zed Agent Panel thread (claude-acp) and the list of
/// recent Zed threads to choose from.
///
/// The ONLY monitored source is Zed: threads recorded in Zed's workspace DB
/// (`sidebar_threads.agent_id = 'claude-acp'`), with context %/cost recomputed
/// from each thread's Claude Code transcript via TranscriptReader.
///
/// CLI statusline state files are still read, but ONLY to surface the
/// account-wide Claude 5h/7d rate limits in the dropdown (Zed transcripts don't
/// carry them) — those CLI sessions are never shown as selectable threads.
///
/// Active = pinned thread, else freshest mtime (debounced to avoid flicker).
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
        /// Freshest CLI statusline state that carries Claude rate limits — used only
        /// to show account-wide 5h/7d limits in the dropdown (Zed threads lack them).
        let rateLimitState: StatuslineState?
    }

    func resolve() -> Result {
        let now = Date().timeIntervalSince1970
        var byId: [String: SessionCandidate] = [:]

        // --- Zed Agent Panel threads (claude-acp) — the ONLY monitored source ---
        let zedSessions = zed.zedSessions()
        if !zedSessions.isEmpty {
            for url in recentTranscripts(now: now) {
                let sid = url.deletingPathExtension().lastPathComponent
                guard let title = zedSessions[sid] else { continue }   // Zed-only
                guard let st = transcripts.state(forTranscript: url), let mtime = url.mtime else { continue }
                byId[sid] = SessionCandidate(sessionId: sid, source: .zed, state: st,
                                             mtime: mtime, title: title)
            }
        }

        // --- CLI state files: read ONLY for account-wide rate limits (not listed) ---
        let rateLimitState = freshestRateLimitState()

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
            return Result(active: nil, activeSource: .zed, isStale: true, activeCount: 0,
                          candidates: candidates, rateLimitState: rateLimitState)
        }
        let age = now - ch.mtime.timeIntervalSince1970
        return Result(active: ch.state, activeSource: ch.source,
                      isStale: age >= freshnessThreshold, activeCount: activeCount,
                      candidates: candidates, rateLimitState: rateLimitState)
    }

    /// Newest CLI statusline state file that actually carries rate-limit data.
    private func freshestRateLimitState() -> StatuslineState? {
        var best: (Date, StatuslineState)?
        for url in stateFiles() {
            guard let mtime = url.mtime,
                  let data = try? Data(contentsOf: url),
                  let st = StatuslineState.decode(from: data),
                  st.rateLimits != nil else { continue }
            if best == nil || mtime > best!.0 { best = (mtime, st) }
        }
        return best?.1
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
