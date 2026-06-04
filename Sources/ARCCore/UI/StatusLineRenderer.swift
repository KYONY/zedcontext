import AppKit

/// Renders a Snapshot into the SAME string the terminal status line shows —
/// identical segment order, separators, number formats and Tokyo Night colors
/// (mirrors the BUILD OUTPUT section of statusline-command.sh).
enum StatusLineRenderer {

    /// `includeSpend` controls the trailing `d:$ w:$ m:$ Gm(..)` segment — shown in
    /// the dropdown menu, omitted from the always-visible bar.
    static func attributed(_ snap: Snapshot, font: NSFont, includeSpend: Bool = true) -> NSAttributedString {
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

        // --- 2. Claude rate limits: 7d then 5h ("RL:") ---
        if !snap.rateLimits.isEmpty {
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
        if let a = snap.active {
            if has { sep() }
            let p = a.contextUsedPercent
            let pStr = p == p.rounded() ? "\(Int(p))" : String(format: "%.1f", p)
            let (marker, color) = contextStyle(Int(p))
            add("\(marker)\(pStr)%", color)
            has = true

            // --- 4. Model + session cost ---
            sep()
            add(cliModelShort(a.model?.id ?? ""), Palette.blue)
            add(" $" + String(format: "%.2f", a.sessionCostUsd), .labelColor)
        }

        // --- 5. Accumulated d/w/m + Gemini month (dropdown only) ---
        let sp = snap.spend
        if includeSpend, sp.day > 0 || sp.week > 0 || sp.month > 0 {
            if has { sep() }
            var acc = String(format: "d:$%.0f w:$%.0f m:$%.0f", sp.day, sp.week, sp.month)
            var gem = ""
            if sp.geminiFlash > 0.01 { gem += String(format: "F:$%.2f", sp.geminiFlash) }
            if sp.geminiPro > 0.01 { gem += (gem.isEmpty ? "" : " ") + String(format: "P:$%.2f", sp.geminiPro) }
            if !gem.isEmpty { acc += " Gm(\(gem))" }
            add(acc, Palette.dim)
        }

        if out.length == 0 { add("…", Palette.gray) }
        return out
    }

    /// Plain (uncolored) string — for the menu header and logging.
    static func plain(_ snap: Snapshot) -> String {
        attributed(snap, font: .monospacedSystemFont(ofSize: 12, weight: .regular)).string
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
