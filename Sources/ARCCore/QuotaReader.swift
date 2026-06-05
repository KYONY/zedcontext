import Foundation

/// Reads the global third-party API quota sources — the same files
/// statusline-command.sh reads — and applies the same %-remaining formulas,
/// staleness windows, and color thresholds. [FACT: quota-sources]
/// Each source is mtime-cached so unchanged files are not re-parsed (SC6).
final class QuotaReader {
    private let groq = MTimeCache<[String: Any]>(url: Paths.groqRatelimit, transform: QuotaReader.jsonObject)
    private let cerebras = MTimeCache<[String: Any]>(url: Paths.cerebrasRatelimit, transform: QuotaReader.jsonObject)
    private let mistralMonthly = MTimeCache<[String: Any]>(url: Paths.mistralMonthly, transform: QuotaReader.jsonObject)
    private let quotaCaps = MTimeCache<[String: Any]>(url: Paths.quotaCaps, transform: QuotaReader.jsonObject)
    private let tavily = MTimeCache<[String: Any]>(url: Paths.tavilyUsage, transform: QuotaReader.jsonObject)
    private let github = MTimeCache<[String: Any]>(url: Paths.githubTier, transform: QuotaReader.jsonObject)
    private let tavilyLogCount = MTimeCache<[String]>(url: Paths.tavilyLog, transform: QuotaReader.lines)

    /// Build all available quota segments. Missing files are silently omitted
    /// (mirrors the conditional rendering in statusline-command.sh).
    func segments() -> [QuotaSegment] {
        var out: [QuotaSegment] = []
        if let s = groqSegment() { out.append(s) }
        if let s = cerebrasSegment() { out.append(s) }
        if let s = mistralSegment() { out.append(s) }
        if let s = githubSegment() { out.append(s) }
        if let s = tavilySegment() { out.append(s) }
        return out
    }

    private func now() -> TimeInterval { Date().timeIntervalSince1970 }

    // MARK: Groq — min(remaining-requests%, remaining-tokens%); stale >6h, dim >5m
    private func groqSegment() -> QuotaSegment? {
        guard let d = groq.value() else { return nil }
        let age = now() - (JSONNum.double(d["_timestamp"]) ?? 0)
        guard age < 21600 else { return nil }
        let rr = JSONNum.double(d["x-ratelimit-remaining-requests"]) ?? 0
        let rl = JSONNum.double(d["x-ratelimit-limit-requests"]) ?? 1
        let tr = JSONNum.double(d["x-ratelimit-remaining-tokens"]) ?? 0
        let tl = JSONNum.double(d["x-ratelimit-limit-tokens"]) ?? 1
        let rpct = floor(rr * 100 / max(rl, 1))
        let tpct = floor(tr * 100 / max(tl, 1))
        return QuotaSegment(label: "GQ", remainingPct: min(rpct, tpct), detail: nil, stale: age > 300)
    }

    // MARK: Cerebras — 100 - used%(tokens-day); show <24h, dim >1h
    private func cerebrasSegment() -> QuotaSegment? {
        guard let d = cerebras.value() else { return nil }
        let age = now() - (JSONNum.double(d["_timestamp"]) ?? 0)
        guard age < 86400 else { return nil }
        let rt = JSONNum.double(d["x-ratelimit-remaining-tokens-day"]) ?? 0
        let lt = JSONNum.double(d["x-ratelimit-limit-tokens-day"]) ?? 1
        let usedPct = lt > 0 ? floor((lt - rt) * 100 / lt) : 0
        return QuotaSegment(label: "CB", remainingPct: 100 - usedPct, detail: nil, stale: age > 3600)
    }

    // MARK: Mistral — heaviest model's monthly tokens vs tpmonth cap (resolve alias_for)
    private func mistralSegment() -> QuotaSegment? {
        guard let monthly = mistralMonthly.value(),
              let caps = quotaCaps.value(),
              let models = monthly["models"] as? [[String: Any]] else { return nil }
        let candidates = models.filter { ($0["model"] as? String) != "api" }
        guard let top = candidates.max(by: {
            (JSONNum.double($0["total_tokens"]) ?? 0) < (JSONNum.double($1["total_tokens"]) ?? 0)
        }), let topModel = top["model"] as? String else { return nil }
        let used = JSONNum.double(top["total_tokens"]) ?? 0

        let mistralCaps = (caps["mistral"] as? [String: Any]) ?? [:]
        let capModels = (mistralCaps["models"] as? [String: Any]) ?? [:]
        let resolved = ((capModels[topModel] as? [String: Any])?["alias_for"] as? String) ?? topModel
        let cap = JSONNum.double((capModels[resolved] as? [String: Any])?["tpmonth"])
            ?? JSONNum.double((capModels[topModel] as? [String: Any])?["tpmonth"])
            ?? JSONNum.double((mistralCaps["default"] as? [String: Any])?["tpmonth"])
            ?? 0
        guard cap > 0 else { return nil }
        let pct = floor(used * 100 / cap)   // integer division, matching the CLI
        return QuotaSegment(label: "MI", remainingPct: 100 - pct, detail: nil)
    }

    // MARK: GitHub Models — L/H remaining + restrictive saturation; today (UTC) only
    private func githubSegment() -> QuotaSegment? {
        guard let d = github.value() else { return nil }
        guard (d["date"] as? String) == Self.todayUTC() else { return nil }
        let low = d["low"] as? [String: Any]
        let high = d["high"] as? [String: Any]
        let restr = d["restrictive"] as? [String: Any]
        let lRemain = 100 - (JSONNum.double(low?["pct"]) ?? 0)
        let hRemain = 100 - (JSONNum.double(high?["pct"]) ?? 0)
        let saturated = (restr?["saturated_now"] as? Bool) ?? false
        // Worst of L/H drives the segment severity; detail carries the breakdown.
        let detail = "L:\(Int(lRemain))% H:\(Int(hRemain))% R:\(saturated ? "1/1" : "0/1")"
        return QuotaSegment(label: "G", remainingPct: min(lRemain, hRemain), detail: detail,
                            ghLow: Int(lRemain), ghHigh: Int(hRemain), ghSaturated: saturated)
    }

    // MARK: Tavily — (limit - (plan_usage + delta)) / limit
    private func tavilySegment() -> QuotaSegment? {
        guard let d = tavily.value() else { return nil }
        let planUsage = JSONNum.double(d["plan_usage"]) ?? 0
        let limit = JSONNum.double(d["plan_limit"]) ?? 1000
        var used = planUsage
        if let fetchedAt = d["fetched_at"] as? String, let lines = tavilyLogCount.value() {
            let delta = lines.filter { line in
                guard let ts = Self.tsField(line) else { return false }
                return ts > fetchedAt
            }.count
            used += Double(delta)
        }
        guard used > 0, limit > 0 else { return nil }
        let remain = max(0, limit - used)
        return QuotaSegment(label: "Tv", remainingPct: floor(remain * 100 / limit), detail: nil)
    }

    // MARK: parse helpers
    private static func jsonObject(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
    private static func lines(_ data: Data) -> [String]? {
        guard let s = String(data: data, encoding: .utf8) else { return nil }
        return s.split(separator: "\n").map(String.init)
    }
    private static func tsField(_ line: String) -> String? {
        guard let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return obj["ts"] as? String
    }
    private static func todayUTC() -> String {
        let f = DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}
