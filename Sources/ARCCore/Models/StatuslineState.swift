import Foundation

/// Mirror of the live statusLine JSON Claude Code passes on stdin
/// (persisted by statusline-tee.sh). Every field is Optional so an unknown /
/// truncated / future-version payload decodes without throwing (graceful-degrade).
/// Field set traces to [FACT: statusline-stdin] in sources.md.
struct StatuslineState: Codable {
    struct ContextWindow: Codable {
        var contextWindowSize: Int?
        var usedPercentage: Double?
        enum CodingKeys: String, CodingKey {
            case contextWindowSize = "context_window_size"
            case usedPercentage = "used_percentage"
        }
    }
    struct Cost: Codable {
        var totalCostUsd: Double?
        var totalDurationMs: Int?
        enum CodingKeys: String, CodingKey {
            case totalCostUsd = "total_cost_usd"
            case totalDurationMs = "total_duration_ms"
        }
    }
    struct Model: Codable {
        var id: String?
    }
    struct Workspace: Codable {
        var projectDir: String?
        enum CodingKeys: String, CodingKey { case projectDir = "project_dir" }
    }
    struct RateWindow: Codable {
        var usedPercentage: Double?
        var resetsAt: Double?   // unix epoch seconds
        enum CodingKeys: String, CodingKey {
            case usedPercentage = "used_percentage"
            case resetsAt = "resets_at"
        }
    }
    struct RateLimits: Codable {
        var fiveHour: RateWindow?
        var sevenDay: RateWindow?
        enum CodingKeys: String, CodingKey {
            case fiveHour = "five_hour"
            case sevenDay = "seven_day"
        }
    }

    var sessionId: String? = nil
    var transcriptPath: String? = nil
    var model: Model? = nil
    var workspace: Workspace? = nil
    var contextWindow: ContextWindow? = nil
    var cost: Cost? = nil
    var rateLimits: RateLimits? = nil

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case transcriptPath = "transcript_path"
        case model, workspace, cost
        case contextWindow = "context_window"
        case rateLimits = "rate_limits"
    }

    // MARK: Safe derived accessors

    /// Project name = basename of project_dir; falls back to "unknown".
    var projectName: String {
        guard let dir = workspace?.projectDir, !dir.isEmpty else { return "unknown" }
        return (dir as NSString).lastPathComponent
    }

    /// Context used %, defaulted to 0.
    var contextUsedPercent: Double { contextWindow?.usedPercentage ?? 0 }

    /// Official session cost (USD), defaulted to 0.
    var sessionCostUsd: Double { cost?.totalCostUsd ?? 0 }

    /// Short model label like "O4.8" / "S4.6" / "H4.5" from the model id.
    var modelShort: String {
        let id = model?.id ?? ""
        func ver() -> String {
            // Model ids spell the version with a hyphen ("claude-opus-4-8"); normalize
            // the first "N-N" / "N.N" to "N.N" (e.g. 4-8 → 4.8).
            if let r = id.range(of: #"[0-9]+[.-][0-9]+"#, options: .regularExpression) {
                return String(id[r]).replacingOccurrences(of: "-", with: ".")
            }
            return ""
        }
        if id.contains("opus")   { return "O\(ver())" }
        if id.contains("sonnet") { return "S\(ver())" }
        if id.contains("haiku")  { return "H\(ver())" }
        return id.isEmpty ? "?" : id
    }

    /// Decode from raw Data, returning nil (and logging) on failure — never throws.
    static func decode(from data: Data) -> StatuslineState? {
        do {
            return try JSONDecoder().decode(StatuslineState.self, from: data)
        } catch {
            Log.warn("StatuslineState decode failed: \(error.localizedDescription)")
            return nil
        }
    }
}
