import Foundation

/// Builds the cost-sorted project list shown in the menu (#4).
/// Lifetime cost per project is aggregated from cost-history.csv; the active
/// project (from the live state) is marked and included even if not yet in CSV.
final class ProjectListBuilder {
    private let csv = MTimeCache<[[String]]>(url: Paths.costHistory, transform: ProjectListBuilder.parseCSV)

    func projects(active: StatuslineState?) -> [ProjectRow] {
        var totals: [String: Double] = [:]
        if let rows = csv.value(), let header = rows.first {
            let (pIdx, cIdx) = Self.indices(header)
            for row in rows.dropFirst() where row.count > max(pIdx, cIdx) {
                let name = row[pIdx]
                guard !name.isEmpty else { continue }
                totals[name, default: 0] += Double(row[cIdx]) ?? 0
            }
        }
        let activeName = active?.projectName
        if let a = activeName, a != "unknown", totals[a] == nil { totals[a] = 0 }

        return totals
            .map { ProjectRow(name: $0.key, costUsd: $0.value, isActive: $0.key == activeName) }
            .sorted { $0.costUsd > $1.costUsd }
    }

    private static func indices(_ header: [String]) -> (project: Int, cost: Int) {
        var p = 4, c = 2
        for (i, n) in header.enumerated() {
            if n == "project" { p = i }
            if n == "cost_usd" { c = i }
        }
        return (p, c)
    }
    private static func parseCSV(_ data: Data) -> [[String]]? {
        guard let s = String(data: data, encoding: .utf8) else { return nil }
        return s.split(separator: "\n").map { $0.split(separator: ",", omittingEmptySubsequences: false).map(String.init) }
    }
}
