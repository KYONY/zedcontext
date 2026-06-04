import Foundation

/// Picks the "active" session by recency of its statusline-state file (#2).
/// No window-focus / Accessibility — just freshest mtime, with a freshness
/// threshold, debounced switching, and an optional user pin.
final class ActiveSessionResolver {
    /// A state file older than this (seconds) → the session is considered stale.
    var freshnessThreshold: TimeInterval = 60
    /// A different session must be newest for this many consecutive ticks before
    /// we switch, to avoid flicker when ≥2 agents render concurrently.
    var debounceTicks = 2
    /// When set, always resolve this session id (ignores recency).
    var pinnedSessionId: String?

    private var pendingCandidate: String?
    private var pendingCount = 0
    private var currentSessionId: String?

    struct Result {
        let state: StatuslineState?
        let isStale: Bool
        let activeCount: Int
    }

    func resolve() -> Result {
        let files = stateFiles()
        let recent = files.filter { now() - ($0.mtime?.timeIntervalSince1970 ?? 0) < freshnessThreshold }

        // Determine target session id (pin > debounced-newest).
        let newest = files.max { ($0.mtime ?? .distantPast) < ($1.mtime ?? .distantPast) }
        let targetURL: URL?
        if let pin = pinnedSessionId {
            targetURL = files.first { $0.deletingPathExtension().lastPathComponent == pin } ?? newest
        } else {
            targetURL = debounced(newest: newest)
        }

        guard let url = targetURL, let data = try? Data(contentsOf: url),
              let state = StatuslineState.decode(from: data) else {
            return Result(state: nil, isStale: true, activeCount: recent.count)
        }
        let age = now() - (url.mtime?.timeIntervalSince1970 ?? 0)
        return Result(state: state, isStale: age >= freshnessThreshold, activeCount: recent.count)
    }

    // MARK: internals

    private func now() -> TimeInterval { Date().timeIntervalSince1970 }

    private func stateFiles() -> [URL] {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: Paths.statuslineState,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]) else { return [] }
        return items.filter { $0.pathExtension == "json" }
    }

    /// Returns the URL to use this tick, only switching after `debounceTicks`
    /// consecutive ticks agreeing on a new newest session.
    private func debounced(newest: URL?) -> URL? {
        guard let newest = newest else { return nil }
        let newestId = newest.deletingPathExtension().lastPathComponent
        if newestId == currentSessionId {
            pendingCandidate = nil
            pendingCount = 0
            return newest
        }
        if newestId == pendingCandidate {
            pendingCount += 1
        } else {
            pendingCandidate = newestId
            pendingCount = 1
        }
        if pendingCount >= debounceTicks || currentSessionId == nil {
            currentSessionId = newestId
            pendingCandidate = nil
            pendingCount = 0
            return newest
        }
        // Keep showing current until debounce satisfied.
        if let cur = currentSessionId {
            let curURL = Paths.statuslineState.appendingPathComponent("\(cur).json")
            if FileManager.default.fileExists(atPath: curURL.path) { return curURL }
        }
        return newest
    }
}
