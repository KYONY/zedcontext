import AppKit

/// The menu-bar title mirrors the terminal status line, minus the accumulated
/// spend segment (d/w/m + Gemini) — that lives in the dropdown only.
enum BarRenderer {
    static func title(for snap: Snapshot) -> NSAttributedString {
        StatusLineRenderer.attributed(snap, font: .monospacedSystemFont(ofSize: 12, weight: .regular),
                                      includeSpend: false)
    }

    /// Small "Z" badge shown in the bar when the active session is the Zed agent.
    /// Prefers the SF Symbol `z.square.fill`; falls back to a drawn "Z".
    static func zedIcon() -> NSImage {
        if let img = NSImage(systemSymbolName: "z.square.fill", accessibilityDescription: "Zed agent") {
            img.isTemplate = true
            return img
        }
        let size = NSSize(width: 14, height: 14)
        let img = NSImage(size: size, flipped: false) { rect in
            let z = "Z" as NSString
            z.draw(in: rect, withAttributes: [
                .font: NSFont.boldSystemFont(ofSize: 12),
                .foregroundColor: NSColor.labelColor,
            ])
            return true
        }
        img.isTemplate = true
        return img
    }
}
