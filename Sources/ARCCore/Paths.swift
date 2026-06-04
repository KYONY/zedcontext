import Foundation

/// Central registry of every `~/.claude` path the app reads. Read-only.
/// All facts about these paths trace to sources.md (verified 2026-06-04).
enum Paths {
    /// Prefer $HOME (standard for CLI tools / LaunchAgents and testable) and fall
    /// back to the system home when unset.
    static let home: URL = {
        if let h = ProcessInfo.processInfo.environment["HOME"], !h.isEmpty {
            return URL(fileURLWithPath: h, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }()
    static let claude = home.appendingPathComponent(".claude", isDirectory: true)

    /// Per-session live statusLine state, written by statusline-tee.sh (atomic).
    static let statuslineState = claude.appendingPathComponent(".statusline-state", isDirectory: true)

    /// Claude Code per-project transcripts.
    static let projects = claude.appendingPathComponent("projects", isDirectory: true)

    // Global quota / spend source files (same files statusline-command.sh reads).
    static let groqRatelimit   = claude.appendingPathComponent(".groq-ratelimit.json")
    static let cerebrasRatelimit = claude.appendingPathComponent(".cerebras-ratelimit.json")
    static let mistralMonthly  = claude.appendingPathComponent(".mistral-monthly.json")
    static let quotaCaps       = claude.appendingPathComponent(".quota-caps.json")
    static let tavilyUsage     = claude.appendingPathComponent(".tavily-usage.json")
    static let githubTier      = claude.appendingPathComponent(".github_models-today-tier.json")
    static let geminiLog       = claude.appendingPathComponent("logs/gemini.jsonl")
    static let tavilyLog       = claude.appendingPathComponent("logs/tavily.jsonl")
    static let costHistory     = claude.appendingPathComponent("cost-history.csv")
    static let sessionCostCurrent = claude.appendingPathComponent(".session-cost-current")

    /// Zed's workspace DB — maps a Claude Code session to the Zed Agent Panel
    /// (sidebar_threads.session_id where agent_id = 'claude-acp'). Read-only.
    static let zedDB = home.appendingPathComponent("Library/Application Support/Zed/db/0-stable/db.sqlite")
}
