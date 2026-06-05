import AppKit

/// Renders a Snapshot into the SAME string the terminal status line shows —
/// identical segment order, separators, number formats and Tokyo Night colors
/// (mirrors the BUILD OUTPUT section of statusline-command.sh).
///
/// `segments` selects which parts are drawn. The dropdown's full mirror uses
/// `.all`; the menu bar uses whatever subset the user enabled.
enum StatusLineRenderer {

    /// Selectable status-line segments. Order here is the render order.
    struct Segments: OptionSet {
        let rawValue: Int
        static let quotas     = Segments(rawValue: 1 << 0)   // GQ/CB/MI/GitHub/Tavily
        static let rateLimits = Segments(rawValue: 1 << 1)   // Claude 5h/7d
        static let context    = Segments(rawValue: 1 << 2)   // context-window %
        static let modelCost  = Segments(rawValue: 1 << 3)   // model + session $
        static let spend      = Segments(rawValue: 1 << 4)   // d/w/m + Gemini month

        /// The full terminal mirror (dropdown).
        static let all: Segments = [.quotas, .rateLimits, .context, .modelCost, .spend]
        /// What the user may surface in the menu bar (everything except accrued spend).
        static let barSelectable: Segments = [.context, .modelCost, .rateLimits, .quotas]
    }

    static func attributed(_ snap: Snapshot, font: NSFont, segments: Segments = .all) -> NSAttributedString {
        let out = NSMutableAttributedString()
        func add(_ s: String, _ color: NSColor) {
            out.append(NSAttributedString(string: s, attributes: [.foregroundColor: color, .font: font]))
        }
        func sep() { add(" │ ", Palette.gray) }
        var has = false

        // Index quota segments by label.
        func q(_ label: String) -> QuotaSegment? { snap.quotas.first { $0.label == label } }
        let groq = q("GQ"), cb = q("CB"), mi = q("MI"), gh = q("G"), tv = q("Tv")

        // --- 1. External API quotas: GQ CB MI (space-separated) ---
        if segments.contains(.quotas) {
            func quota(_ s: QuotaSegment) {
                let color = s.stale ? Palette.dim : Palette.forRemaining(Int(s.remainingPct))
                add("\(s.label):\(Int(s.remainingPct))%", color)
            }
            for s in [groq, cb, mi].compactMap({ $0 }) {
                if has { add(" ", Palette.gray) }
                quota(s); has = true
            }

            // --- GitHub: │ G(L:..% H:..% R:n/1) │  (uncolored parens, colored tiers) ---
            if let g = gh {
                if has { sep() } else { add("│ ", Palette.gray) }
                add("G(", .labelColor)
                let l = g.ghLow ?? Int(g.remainingPct)
                let h = g.ghHigh ?? Int(g.remainingPct)
                add("L:\(l)%", Palette.forRemaining(l))
                add(" ", .labelColor)
                add("H:\(h)%", Palette.forRemaining(h))
                add(" ", .labelColor)
                if g.ghSaturated == true { add("R:1/1", Palette.dim) } else { add("R:0/1", Palette.green) }
                add(")", .labelColor)
                add(" │", Palette.gray)   // trailing SEP (CLI appends SEP after github)
                has = true
            }

            // --- Tavily (single space, no separator — matches CLI) ---
            if let t = tv {
                add(has ? " " : "", Palette.gray)
                quota(t); has = true
            }
        }

        // --- 2. Claude rate limits: 7d then 5h ("RL:") ---
        if segments.contains(.rateLimits), !snap.rateLimits.isEmpty {
            if has { sep() }
            for (i, w) in snap.rateLimits.enumerated() {
                if i > 0 { add(" ", Palette.gray) }
                let prefix = (w.label == "5h") ? "RL:" : ""
                add("\(prefix)\(Int(w.remainingPct))%", Palette.forRemaining(Int(w.remainingPct)))
                if let r = w.resetText { add("(\(r))", Palette.dim) }
            }
            has = true
        }

        // --- 3. Context window % (gradient + ⚡ markers) ---
        if segments.contains(.context), let a = snap.active {
            if has { sep() }
            let p = a.contextUsedPercent
            let pStr = p == p.rounded() ? "\(Int(p))" : String(format: "%.1f", p)
            let (marker, color) = contextStyle(Int(p))
            add("\(marker)\(pStr)%", color)
            has = true
        }

        // --- 4. Model + session cost ---
        if segments.contains(.modelCost), let a = snap.active {
            if has { sep() }
            add(cliModelShort(a.model?.id ?? ""), Palette.blue)
            add(" $" + String(format: "%.2f", a.sessionCostUsd), .labelColor)
            has = true
        }

        // --- 5. Accumulated d/w/m + Gemini month (dropdown only) ---
        let sp = snap.spend
        if segments.contains(.spend), sp.day > 0 || sp.week > 0 || sp.month > 0 {
            if has { sep() }
            var acc = String(format: "d:$%.0f w:$%.0f m:$%.0f", sp.day, sp.week, sp.month)
            var gem = ""
            if sp.geminiFlash > 0.01 { gem += String(format: "F:$%.2f", sp.geminiFlash) }
            if sp.geminiPro > 0.01 { gem += (gem.isEmpty ? "" : " ") + String(format: "P:$%.2f", sp.geminiPro) }
            if !gem.isEmpty { acc += " Gm(\(gem))" }
            add(acc, Palette.dim)
        }

        return out
    }

    /// Plain (uncolored) string — for the menu header and logging.
    static func plain(_ snap: Snapshot) -> String {
        let s = attributed(snap, font: .monospacedSystemFont(ofSize: 12, weight: .regular))
        return s.length == 0 ? "…" : s.string
    }

    // Context gradient — same thresholds/markers as statusline-command.sh.
    private static func contextStyle(_ used: Int) -> (String, NSColor) {
        if used >= 80 { return ("⚡⚡", Palette.red) }
        if used >= 75 { return ("⚡", Palette.orange) }
        if used >= 50 { return ("", Palette.green) }
        if used >= 25 { return ("", Palette.blue) }
        if used >= 10 { return ("", Palette.green) }
        return ("", Palette.gray)
    }

    // Model short exactly as the CLI computes it: letter + first dotted "N.N" version
    // (the id uses hyphens, so opus-4-8 → "O", matching the terminal).
    private static func cliModelShort(_ id: String) -> String {
        let ver: String = {
            if let r = id.range(of: #"[0-9]+\.[0-9]+"#, options: .regularExpression) { return String(id[r]) }
            return ""
        }()
        if id.contains("opus") { return "O\(ver)" }
        if id.contains("sonnet") { return "S\(ver)" }
        if id.contains("haiku") { return "H\(ver)" }
        return id
    }
}
