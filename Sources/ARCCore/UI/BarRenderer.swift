import AppKit

/// Renders the narrow menu-bar title: context% + $cost + worst-limit,
/// tinted by the worst severity across rate limits + quotas (traffic light).
enum BarRenderer {
    static func title(for snap: Snapshot) -> NSAttributedString {
        // Worst severity among rate limits and quotas drives the tint.
        let severities = snap.rateLimits.map(\.severity) + snap.quotas.map(\.severity)
        let worst = worstSeverity(severities)
        let color = worst.color

        let text: String
        if let active = snap.active {
            let ctx = Int(active.contextUsedPercent.rounded())
            let cost = String(format: "$%.2f", active.sessionCostUsd)
            var s = "\(ctx)% \(cost)"
            if let worstLimit = snap.rateLimits.min(by: { $0.remainingPct < $1.remainingPct }) {
                s += " \(Int(worstLimit.remainingPct))%"
            }
            if snap.activeIsStale { s += " ⏸" }
            text = s
        } else {
            // No active session: show month spend as a fallback signal.
            text = String(format: "Σ$%.0f", snap.spend.month)
        }

        return NSAttributedString(string: text, attributes: [
            .foregroundColor: color,
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
        ])
    }

    private static func worstSeverity(_ list: [Severity]) -> Severity {
        if list.contains(where: { $0 == .critical }) { return .critical }
        if list.contains(where: { $0 == .warn }) { return .warn }
        if list.contains(where: { $0 == .ok }) { return .ok }
        return .dim
    }
}
