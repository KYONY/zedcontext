import AppKit

/// The menu-bar title mirrors the terminal status line, minus the accumulated
/// spend segment (d/w/m + Gemini) — that lives in the dropdown only.
enum BarRenderer {
    static func title(for snap: Snapshot) -> NSAttributedString {
        StatusLineRenderer.attributed(snap, font: .monospacedSystemFont(ofSize: 12, weight: .regular),
                                      includeSpend: false)
    }
}
