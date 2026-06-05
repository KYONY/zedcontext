#!/usr/bin/env swift
import AppKit

// Generates README illustration PNGs into docs/images/ with CoreGraphics — no
// external tooling. The gauge uses the same geometry as BarRenderer.contextGauge,
// so the menu-bar glyph is depicted accurately; the dropdown is a stylized mock.
// Run: swift scripts/make-docs-images.swift
//
// Coordinates: non-flipped (origin bottom-left), like scripts/make-icon.swift.
// Layout is authored top-down via `fy(top,height)` → bottom-left y conversion.

func c(_ r: Int, _ g: Int, _ b: Int, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(r)/255, green: CGFloat(g)/255, blue: CGFloat(b)/255, alpha: a)
}
let bg     = c(26, 27, 38)
let panel  = c(36, 40, 59)
let barBG  = c(22, 22, 30)
let fg     = c(192, 202, 245)
let gray   = c(86, 95, 137)
let green  = c(115, 218, 202)
let yellow = c(224, 175, 104)
let red    = c(247, 118, 142)
let blue   = c(125, 174, 255)
let orange = c(255, 158, 100)

func gaugeColor(_ pct: Double) -> NSColor {
    if pct >= 80 { return red }
    if pct >= 60 { return orange }
    if pct >= 40 { return yellow }
    return green
}

// Gauge as its own image (composited later) — mirrors BarRenderer.contextGauge.
func gaugeImage(side: CGFloat, percent: Double, color: NSColor, track: NSColor) -> NSImage {
    let p = max(0, min(100, percent)) / 100.0
    return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
        let cx = rect.midX, cy = rect.midY - side*0.06
        let radius = side * 0.34, lw = side * 0.13
        let startDeg: CGFloat = 215, sweepDeg: CGFloat = 250
        let center = CGPoint(x: cx, y: cy)
        func arc(_ frac: CGFloat, _ col: NSColor) {
            guard frac > 0 else { return }
            let path = NSBezierPath(); path.lineWidth = lw; path.lineCapStyle = .round
            path.appendArc(withCenter: center, radius: radius,
                           startAngle: startDeg, endAngle: startDeg - sweepDeg*frac, clockwise: true)
            col.setStroke(); path.stroke()
        }
        arc(1.0, track); arc(CGFloat(p), color)
        let ang = (startDeg - sweepDeg*CGFloat(p)) * .pi/180
        let needle = NSBezierPath(); needle.lineWidth = side*0.08; needle.lineCapStyle = .round
        needle.move(to: center)
        needle.line(to: CGPoint(x: cx + cos(ang)*(radius-lw*0.6), y: cy + sin(ang)*(radius-lw*0.6)))
        color.setStroke(); needle.stroke()
        color.setFill()
        let d = side*0.09
        NSBezierPath(ovalIn: CGRect(x: cx-d/2, y: cy-d/2, width: d, height: d)).fill()
        return true
    }
}

// Canvas height for the current image (set per render), used by fy().
var canvasH: CGFloat = 0
/// Convert a top-anchored y (and element height) to a bottom-left origin y.
func fy(_ top: CGFloat, _ h: CGFloat) -> CGFloat { canvasH - top - h }

func newImage(_ w: CGFloat, _ h: CGFloat, scale: CGFloat = 2, _ draw: () -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w*scale), pixelsHigh: Int(h*scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: w, height: h)   // points; the context auto-scales to the 2× pixel grid
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    canvasH = h
    draw()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func roundRect(_ r: CGRect, _ radius: CGFloat, _ fill: NSColor) {
    let p = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius); fill.setFill(); p.fill()
}
func font(_ size: CGFloat, _ w: NSFont.Weight = .regular, mono: Bool = false) -> NSFont {
    mono ? NSFont.monospacedSystemFont(ofSize: size, weight: w) : NSFont.systemFont(ofSize: size, weight: w)
}
func textW(_ s: String, _ f: NSFont) -> CGFloat {
    (s as NSString).size(withAttributes: [.font: f]).width
}
/// Draw text with its TOP at `top` (top-anchored layout).
func text(_ s: String, x: CGFloat, top: CGFloat, _ f: NSFont, _ color: NSColor) {
    let lh = f.ascender - f.descender
    (s as NSString).draw(at: CGPoint(x: x, y: fy(top, lh)),
                         withAttributes: [.font: f, .foregroundColor: color])
}
func write(_ rep: NSBitmapImageRep, _ path: String) {
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    print("wrote \(path)")
}

let out = "docs/images"
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

// ── 1. Gauge scale: 0 / 25 / 50 / 75 / 100 % ────────────────────────────────
do {
    let n = 5; let cell: CGFloat = 92, pad: CGFloat = 18
    let w = CGFloat(n)*cell + pad*2, h: CGFloat = 118
    let rep = newImage(w, h) {
        roundRect(CGRect(x: 0, y: 0, width: w, height: h), 18, bg)
        for i in 0..<n {
            let pct = Double(i)*25
            let cellX = pad + CGFloat(i)*cell
            let gSide = cell*0.66
            gaugeImage(side: gSide, percent: pct, color: gaugeColor(pct), track: gray.withAlphaComponent(0.4))
                .draw(in: CGRect(x: cellX + (cell-gSide)/2, y: fy(20, gSide), width: gSide, height: gSide))
            let f = font(13, .medium, mono: true)
            text("\(Int(pct))%", x: cellX + (cell - textW("\(Int(pct))%", f))/2, top: 90, f, fg)
        }
    }
    write(rep, "\(out)/gauge-scale.png")
}

// ── 2. Menu bar: collapsed (icon only) vs expanded (text + gauge) ───────────
func menubar(expanded: Bool, _ path: String) {
    let w: CGFloat = expanded ? 360 : 150, h: CGFloat = 30, gSide: CGFloat = 22
    let rep = newImage(w, h) {
        roundRect(CGRect(x: 0, y: 0, width: w, height: h), 7, barBG)
        if expanded {
            var x: CGFloat = 14
            let f = font(13, .regular, mono: true)
            func seg(_ s: String, _ col: NSColor) { text(s, x: x, top: 7, f, col); x += textW(s, f) }
            seg("42%", green); seg("  │  ", gray); seg("O4.8", blue); seg(" $1.20", fg)
            gaugeImage(side: gSide, percent: 42, color: fg, track: fg.withAlphaComponent(0.3))
                .draw(in: CGRect(x: x + 8, y: (h-gSide)/2, width: gSide, height: gSide))
        } else {
            gaugeImage(side: gSide, percent: 42, color: fg, track: fg.withAlphaComponent(0.3))
                .draw(in: CGRect(x: (w-gSide)/2, y: (h-gSide)/2, width: gSide, height: gSide))
        }
    }
    write(rep, path)
}
menubar(expanded: false, "\(out)/menubar-collapsed.png")
menubar(expanded: true,  "\(out)/menubar-expanded.png")

// ── 3. Dropdown mock ────────────────────────────────────────────────────────
do {
    let w: CGFloat = 440, rowH: CGFloat = 27, sepH: CGFloat = 13
    enum K { case sw, check, header, section, dot, plain, sep }
    struct Row { let k: K; let a: String; let b: String; let col: NSColor }
    func r(_ k: K, _ a: String = "", _ b: String = "", _ col: NSColor = fg) -> Row { Row(k: k, a: a, b: b, col: col) }
    let rows: [Row] = [
        r(.sw, "Show in menu bar"),
        r(.check, "    Context %"),
        r(.check, "    Model + cost"),
        r(.check, "    Claude rate limit (5h/7d)"),
        r(.check, "    API quotas (Groq · Cerebras · Mistral · Gemini · Tavily · GitHub)"),
        r(.sep),
        r(.plain, "MI:100% │ 85%(1d20h) RL:96% │ 42% │ O4.8 $1.20"),
        r(.sep),
        r(.header, "my-project"),
        r(.plain, "O4.8  ·  42% ctx  ·  $1.20"),
        r(.sep),
        r(.section, "ZED THREADS (CLICK TO PIN)"),
        r(.plain, "●  refactor auth flow            42%  $1.20"),
        r(.plain, "    docs pass                    18%  $0.34"),
        r(.sep),
        r(.section, "API QUOTAS (REMAINING)"),
        r(.dot, "Groq: 100%",   "", green),
        r(.dot, "Cerebras: 47%", "", yellow),
        r(.dot, "Tavily: 12%",   "", red),
        r(.sep),
        r(.plain, "Refresh now", "⌘R"),
        r(.plain, "Open ~/.claude"),
        r(.plain, "Quit", "⌘Q"),
    ]
    let topPad: CGFloat = 12
    let h = topPad*2 + rows.reduce(0) { $0 + ($1.k == .sep ? sepH : rowH) }
    let rep = newImage(w, h) {
        roundRect(CGRect(x: 0, y: 0, width: w, height: h), 14, panel)
        var y = topPad
        for row in rows {
            switch row.k {
            case .sep:
                let p = NSBezierPath(); p.lineWidth = 1
                let ly = fy(y + 6, 0)
                p.move(to: CGPoint(x: 14, y: ly)); p.line(to: CGPoint(x: w-14, y: ly))
                gray.withAlphaComponent(0.4).setStroke(); p.stroke()
                y += sepH
            case .sw:
                let f = font(13.5, .medium)
                text(row.a, x: 16, top: y + 5, f, fg)
                let sx = 16 + textW(row.a, f) + 10, sw: CGFloat = 30, sh: CGFloat = 17
                let sy = fy(y + (rowH-sh)/2, sh)
                roundRect(CGRect(x: sx, y: sy, width: sw, height: sh), sh/2, green)
                NSColor.white.setFill()
                NSBezierPath(ovalIn: CGRect(x: sx+sw-sh+1.5, y: sy+1.5, width: sh-3, height: sh-3)).fill()
                y += rowH
            case .check:
                text(row.a, x: 16, top: y + 6, font(12.5), fg.withAlphaComponent(0.92))
                let cf = font(12.5, .bold)
                text("✓", x: w - 22 - textW("✓", cf), top: y + 6, cf, green)
                y += rowH
            case .header:
                text(row.a, x: 16, top: y + 5, font(13.5, .bold), fg)
                y += rowH
            case .section:
                text(row.a, x: 16, top: y + 8, font(10, .semibold), gray)
                y += rowH
            case .dot:
                text("●", x: 16, top: y + 6, font(12), row.col)
                text(row.a, x: 34, top: y + 6, font(12.5, .regular, mono: true), fg)
                y += rowH
            case .plain:
                let mono = row.a.contains("%") || row.a.contains("$") || row.a.contains("│")
                text(row.a, x: 16, top: y + 6, font(12.5, .regular, mono: mono), row.col)
                if !row.b.isEmpty {
                    let bf = font(12)
                    text(row.b, x: w - 16 - textW(row.b, bf), top: y + 6, bf, gray)
                }
                y += rowH
            }
        }
    }
    write(rep, "\(out)/dropdown.png")
}

print("done")
