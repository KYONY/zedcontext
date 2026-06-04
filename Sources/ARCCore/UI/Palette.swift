import AppKit

/// Tokyo Night Storm palette — the exact RGB values used by statusline-command.sh,
/// so the menu-bar string matches the terminal status line color-for-color.
enum Palette {
    static let gray   = rgb(86, 95, 137)
    static let dim    = rgb(65, 72, 104)
    static let green  = rgb(115, 218, 202)
    static let yellow = rgb(224, 175, 104)
    static let red    = rgb(247, 118, 142)
    static let blue   = rgb(125, 174, 255)
    static let orange = rgb(255, 158, 100)

    private static func rgb(_ r: Int, _ g: Int, _ b: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
    }

    /// Color by *remaining* percent: >50 green, >20 yellow, else red (CLI thresholds).
    static func forRemaining(_ pct: Int) -> NSColor {
        if pct > 50 { return green }
        if pct > 20 { return yellow }
        return red
    }
}
