import AppKit

/// The menu-bar title mirrors the terminal status line, minus the accumulated
/// spend segment (d/w/m + Gemini) — that lives in the dropdown only.
enum BarRenderer {
    /// Bar text = only the segments the user enabled (never the accrued d/w/m spend).
    static func title(for snap: Snapshot, segments: StatusLineRenderer.Segments) -> NSAttributedString {
        StatusLineRenderer.attributed(snap, font: .monospacedSystemFont(ofSize: 12, weight: .regular),
                                      segments: segments.subtracting(.spend))
    }

    /// The always-visible menu-bar glyph: a speedometer-style gauge whose arc
    /// fills with the active Zed thread's context-window usage. Rendered as a
    /// template image (alpha-only) so macOS tints it for the light/dark menu bar;
    /// the unfilled track is drawn faint, the used portion solid.
    static func contextGauge(percent: Double) -> NSImage {
        let p = max(0, min(100, percent)) / 100.0
        let size = NSSize(width: 19, height: 15)
        let img = NSImage(size: size, flipped: false) { rect in
            let cx = rect.midX
            let cy = rect.midY - 1.5
            let radius: CGFloat = 6
            let lw: CGFloat = 2.2
            // Speedometer arc: opens at the bottom, sweeps clockwise over the top.
            let startDeg: CGFloat = 215      // lower-left
            let sweepDeg: CGFloat = 250
            let center = CGPoint(x: cx, y: cy)

            func arc(_ fraction: CGFloat, alpha: CGFloat) {
                guard fraction > 0 else { return }
                let path = NSBezierPath()
                path.lineWidth = lw
                path.lineCapStyle = .round
                path.appendArc(withCenter: center, radius: radius,
                               startAngle: startDeg,
                               endAngle: startDeg - sweepDeg * fraction,
                               clockwise: true)
                NSColor(white: 1, alpha: alpha).setStroke()
                path.stroke()
            }

            arc(1.0, alpha: 0.30)                 // faint full track
            arc(CGFloat(p), alpha: 1.0)           // solid used portion

            // Needle pointing at the current fill, plus a hub dot.
            let ang = (startDeg - sweepDeg * CGFloat(p)) * .pi / 180
            let needle = NSBezierPath()
            needle.lineWidth = 1.4
            needle.lineCapStyle = .round
            needle.move(to: center)
            needle.line(to: CGPoint(x: cx + cos(ang) * (radius - 1.2),
                                    y: cy + sin(ang) * (radius - 1.2)))
            NSColor(white: 1, alpha: 1).setStroke()
            needle.stroke()
            NSColor(white: 1, alpha: 1).setFill()
            NSBezierPath(ovalIn: CGRect(x: cx - 1.5, y: cy - 1.5, width: 3, height: 3)).fill()
            return true
        }
        img.isTemplate = true
        return img
    }
}
