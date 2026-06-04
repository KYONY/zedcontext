import Foundation

/// Computes day/week/month spend + per-model split from cost-history.csv
/// [FACT: cost-accumulation], plus current-month Gemini Flash/Pro cost from
/// logs/gemini.jsonl [FACT: pricing-table]. Boundary logic mirrors
/// statusline-command.sh (local day, last-Monday week, month-01).
final class SpendReader {
    private let csv = MTimeCache<[[String]]>(url: Paths.costHistory, transform: SpendReader.parseCSV)
    private let geminiLog = MTimeCache<(flash: Double, pro: Double)>(url: Paths.geminiLog, transform: SpendReader.parseGemini)

    /// `currentSession` is the active session (id excluded from CSV sums to avoid
    /// double counting, then its live cost is added) — mirrors .sh lines 307-313.
    func spend(currentSession: StatuslineState?) -> Spend {
        var s = Spend()
        let today = Self.localDay(Date())
        let weekStart = Self.weekStartString()
        let monthStart = Self.monthStartString()
        let curId = currentSession?.sessionId
        let curCost = currentSession?.sessionCostUsd ?? 0

        if let rows = csv.value(), let header = rows.first {
            let idx = Self.columnIndex(header)
            for row in rows.dropFirst() {
                guard row.count > idx.cost else { continue }
                let sid = idx.session < row.count ? row[idx.session] : ""
                if !curId.isNilOrEmpty && sid == curId { continue }   // skip current session
                let date = row[idx.date]
                let cost = Double(row[idx.cost]) ?? 0
                if date == today { s.day += cost }
                if date >= weekStart { s.week += cost }
                if date >= monthStart {
                    s.month += cost
                    s.opus += idx.opus.map { Double(row[safe: $0] ?? "") ?? 0 } ?? 0
                    s.sonnet += idx.sonnet.map { Double(row[safe: $0] ?? "") ?? 0 } ?? 0
                    s.haiku += idx.haiku.map { Double(row[safe: $0] ?? "") ?? 0 } ?? 0
                }
            }
        }
        // Add the live active-session cost on top of the CSV (which excluded it).
        s.day += curCost; s.week += curCost; s.month += curCost
        s.session = curCost

        if let g = geminiLog.value() { s.geminiFlash = g.flash; s.geminiPro = g.pro }
        return s
    }

    // MARK: CSV

    private struct ColIndex {
        var date = 0, session = 1, cost = 2
        var opus: Int?, sonnet: Int?, haiku: Int?
    }
    private static func columnIndex(_ header: [String]) -> ColIndex {
        var c = ColIndex()
        for (i, name) in header.enumerated() {
            switch name {
            case "date": c.date = i
            case "session_id": c.session = i
            case "cost_usd": c.cost = i
            case "opus_cost": c.opus = i
            case "sonnet_cost": c.sonnet = i
            case "haiku_cost": c.haiku = i
            default: break
            }
        }
        return c
    }
    private static func parseCSV(_ data: Data) -> [[String]]? {
        guard let s = String(data: data, encoding: .utf8) else { return nil }
        return s.split(separator: "\n").map { $0.split(separator: ",", omittingEmptySubsequences: false).map(String.init) }
    }

    // MARK: Gemini monthly cost from JSONL log (current month, cross-session)
    private static func parseGemini(_ data: Data) -> (flash: Double, pro: Double)? {
        guard let s = String(data: data, encoding: .utf8) else { return nil }
        let monthPrefix = monthUTCPrefix()
        var flash = 0.0, pro = 0.0
        for line in s.split(separator: "\n") {
            guard let d = line.data(using: .utf8),
                  let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                  let ts = o["ts"] as? String, ts.hasPrefix(monthPrefix) else { continue }
            if (o["tool"] as? String) == "embedding" { continue }
            let model = (o["model"] as? String ?? "").lowercased()
            let inp = JSONNum.double(o["input_tokens"]) ?? 0
            let out = (JSONNum.double(o["output_tokens"]) ?? 0) + (JSONNum.double(o["thinking_tokens"]) ?? 0)
            if model.contains("flash") { flash += Pricing.geminiFlash(input: inp, output: out) }
            else if model.contains("pro") { pro += Pricing.geminiPro(input: inp, output: out) }
        }
        return (flash, pro)
    }

    // MARK: date helpers
    private static func localDay(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f.string(from: d)
    }
    private static func weekStartString() -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2   // Monday
        let comps = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())
        let monday = cal.date(from: comps) ?? Date()
        return localDay(monday)
    }
    private static func monthStartString() -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-01"; return f.string(from: Date())
    }
    private static func monthUTCPrefix() -> String {
        let f = DateFormatter(); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM"
        return f.string(from: Date())
    }
}

private extension Optional where Wrapped == String {
    var isNilOrEmpty: Bool { self?.isEmpty ?? true }
}
private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
