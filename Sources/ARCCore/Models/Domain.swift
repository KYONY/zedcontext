import AppKit

/// Traffic-light severity by *remaining* percentage.
/// Thresholds mirror statusline-command.sh: >50 green, 20–50 yellow, <20 red.
/// [FACT: quota-sources]
enum Severity {
    case ok, warn, critical, dim

    static func forRemaining(_ pct: Double) -> Severity {
        if pct > 50 { return .ok }
        if pct > 20 { return .warn }
        return .critical
    }

    var color: NSColor {
        switch self {
        case .ok:       return NSColor.systemGreen
        case .warn:     return NSColor.systemYellow
        case .critical: return NSColor.systemRed
        case .dim:      return NSColor.secondaryLabelColor
        }
    }
}

/// One quota segment (e.g. "GQ", "Tv") with remaining % and freshness.
struct QuotaSegment {
    let label: String          // short label shown in menu/bar
    let remainingPct: Double    // 0…100
    let detail: String?         // optional extra (e.g. "0/1", reset time)
    var stale: Bool = false     // source file too old → render dimmed
    // GitHub Models ("G") only — independently-colored Low/High tiers + restrictive.
    var ghLow: Int? = nil
    var ghHigh: Int? = nil
    var ghSaturated: Bool? = nil
    var severity: Severity { stale ? .dim : .forRemaining(remainingPct) }
}

/// A Claude native rate-limit window (5h / 7d).
struct RateLimitWindow {
    let label: String           // "5h" or "7d" (or reset-time label)
    let remainingPct: Double
    let resetText: String?      // e.g. "4h12m"
    var severity: Severity { .forRemaining(remainingPct) }
}

/// Spend rollup.
struct Spend {
    var session: Double = 0
    var day: Double = 0
    var week: Double = 0
    var month: Double = 0
    var opus: Double = 0
    var sonnet: Double = 0
    var haiku: Double = 0
    var geminiFlash: Double = 0
    var geminiPro: Double = 0
}

/// One project row in the menu list.
struct ProjectRow {
    let name: String
    let costUsd: Double
    let isActive: Bool
}

/// Where an agent session comes from.
enum AgentSource {
    case cli         // Claude Code CLI — full live data via statusline tee
    case zed         // Zed Agent Panel (claude-acp) — recomputed from transcript
    case transcript  // any other Claude Code session without a statusline tee

    var label: String {
        switch self {
        case .cli: return "CLI"
        case .zed: return "Zed"
        case .transcript: return "transcript"
        }
    }
}

/// One selectable agent session (CLI state file or a transcript-derived session).
struct SessionCandidate {
    let sessionId: String
    let source: AgentSource
    let state: StatuslineState   // real (CLI) or synthesized (Zed/transcript)
    let mtime: Date
    var title: String?           // e.g. Zed thread title
    var isActive: Bool = false
    /// True when this session's live values are estimated (transcript recompute),
    /// not taken verbatim from the statusline stdin.
    var estimated: Bool { source != .cli }
}

/// Full snapshot rendered each refresh tick.
struct Snapshot {
    var active: StatuslineState?        // nil → no recently-active session
    var activeSource: AgentSource = .cli
    var activeIsStale: Bool = false     // newest state file older than freshness threshold
    var activeCount: Int = 0            // number of recently-active sessions
    var quotas: [QuotaSegment] = []
    var rateLimits: [RateLimitWindow] = []
    var spend = Spend()
    var projects: [ProjectRow] = []
    var candidates: [SessionCandidate] = []   // selectable sessions for the dropdown
}
