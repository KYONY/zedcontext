import Foundation

/// Drives the read pipeline on a timer and produces a `Snapshot`.
/// All readers are mtime-cached, so an idle app does not re-parse unchanged
/// MB-scale logs (SC6). Never throws — corrupt inputs degrade to defaults (SC5).
final class RefreshCoordinator {
    private let resolver = SessionDiscovery()
    private let quotaReader = QuotaReader()
    private let spendReader = SpendReader()
    private let projectBuilder = ProjectListBuilder()

    private var timer: Timer?
    private let interval: TimeInterval
    private let onSnapshot: (Snapshot) -> Void

    init(interval: TimeInterval = 4, onSnapshot: @escaping (Snapshot) -> Void = { _ in }) {
        self.interval = interval
        self.onSnapshot = onSnapshot
    }

    var pinnedSessionId: String? {
        get { resolver.pinnedSessionId }
        set { resolver.pinnedSessionId = newValue }
    }

    func start() {
        tick()   // immediate first render
        let t = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.tick()
        }
        t.tolerance = interval * 0.3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func refreshNow() { tick() }

    func stop() { timer?.invalidate(); timer = nil }

    /// Run the read pipeline once and return the snapshot (no callback).
    /// Used by the `--dump` diagnostic to verify readers against live data.
    func snapshotOnce() -> Snapshot {
        var snap = Snapshot()
        let active = resolver.resolve()
        snap.active = active.active
        snap.activeSource = active.activeSource
        snap.activeIsStale = active.isStale
        snap.activeCount = active.activeCount
        snap.candidates = active.candidates
        snap.quotas = quotaReader.segments()
        // Rate limits are account-wide: if the active session lacks them (Zed/ACP),
        // fall back to the freshest session that has them so they still show.
        let rlState = active.active?.rateLimits != nil
            ? active.active
            : active.candidates.first(where: { $0.state.rateLimits != nil })?.state
        snap.rateLimits = Self.rateLimits(from: rlState)
        snap.spend = spendReader.spend(currentSession: active.active)
        snap.projects = projectBuilder.projects(active: active.active)
        return snap
    }

    private func tick() { onSnapshot(snapshotOnce()) }

    /// Build 5h / 7d windows from the live state, mirroring statusline-command.sh
    /// reset-time formatting. [FACT: statusline-stdin]
    static func rateLimits(from state: StatuslineState?) -> [RateLimitWindow] {
        guard let rl = state?.rateLimits else { return [] }
        let now = Date().timeIntervalSince1970
        var out: [RateLimitWindow] = []
        if let w = rl.sevenDay, let used = w.usedPercentage {
            out.append(RateLimitWindow(label: "7d", remainingPct: 100 - used,
                                       resetText: formatReset(w.resetsAt, now: now, longForm: true)))
        }
        if let w = rl.fiveHour, let used = w.usedPercentage {
            out.append(RateLimitWindow(label: "5h", remainingPct: 100 - used,
                                       resetText: formatReset(w.resetsAt, now: now, longForm: false)))
        }
        return out
    }

    private static func formatReset(_ resetsAt: Double?, now: TimeInterval, longForm: Bool) -> String? {
        guard let r = resetsAt else { return nil }
        let diff = Int(r - now)
        guard diff > 0 else { return nil }
        if longForm {
            let d = diff / 86400, h = (diff % 86400) / 3600, m = (diff % 3600) / 60
            if d > 0 { return "\(d)d\(h)h" }
            if h > 0 { return "\(h)h\(m)m" }
            return "\(m)m"
        } else {
            let h = diff / 3600, m = (diff % 3600) / 60
            return h > 0 ? "\(h)h\(m)m" : "\(m)m"
        }
    }
}
