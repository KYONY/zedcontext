#!/usr/bin/env swift
import AppKit

// Generates AppIcon.iconset (all macOS sizes) by drawing a gauge/meter icon with
// CoreGraphics — no external SVG tooling. Theme matches the app (Tokyo Night +
// green/yellow/red traffic-light gauge). Run: swift scripts/make-icon.swift <outdir>

func color(_ r: Int, _ g: Int, _ b: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(r)/255, green: CGFloat(g)/255, blue: CGFloat(b)/255, alpha: 1)
}
let bgTop = color(41, 46, 66)      // #292e42
let bgBot = color(26, 27, 38)      // #1a1b26
let green = color(115, 218, 202)
let yellow = color(224, 175, 104)
let red = color(247, 118, 142)
let light = color(192, 202, 245)   // #c0caf5

func drawIcon(size S: CGFloat) -> NSBitmapImageRep {
    let px = Int(S)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // --- Rounded-rect background (full-bleed squircle with small padding) ---
    let pad = S * 0.06
    let rect = CGRect(x: pad, y: pad, width: S - 2*pad, height: S - 2*pad)
    let radius = rect.width * 0.2237
    let bgPath = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.saveGState()
    ctx.addPath(bgPath); ctx.clip()
    let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                          colors: [bgTop.cgColor, bgBot.cgColor] as CFArray,
                          locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: S), end: CGPoint(x: 0, y: 0), options: [])
    ctx.restoreGState()

    // --- Gauge ---
    let cx = S * 0.5, cy = S * 0.42
    let gr = S * 0.30
    let lw = S * 0.085
    ctx.setLineCap(.round)
    ctx.setLineWidth(lw)
    func arc(_ from: CGFloat, _ to: CGFloat, _ c: NSColor) {
        ctx.setStrokeColor(c.cgColor)
        ctx.addArc(center: CGPoint(x: cx, y: cy), radius: gr,
                   startAngle: from * .pi/180, endAngle: to * .pi/180, clockwise: true)
        ctx.strokePath()
    }
    // Upper semicircle, left→right: green, yellow, red.
    arc(180, 120, green)
    arc(120, 60, yellow)
    arc(60, 0, red)

    // --- Needle (points into the green zone, ~145°) ---
    let ang = CGFloat(145) * .pi/180
    let tip = CGPoint(x: cx + cos(ang) * gr * 0.86, y: cy + sin(ang) * gr * 0.86)
    ctx.setStrokeColor(light.cgColor)
    ctx.setLineWidth(S * 0.035)
    ctx.move(to: CGPoint(x: cx, y: cy)); ctx.addLine(to: tip); ctx.strokePath()
    // Hub
    ctx.setFillColor(light.cgColor)
    ctx.fillEllipse(in: CGRect(x: cx - S*0.045, y: cy - S*0.045, width: S*0.09, height: S*0.09))

    // --- "$" mark below the gauge (resource cost) ---
    let dollar = "$" as NSString
    let fs = S * 0.22
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: fs, weight: .bold),
        .foregroundColor: light,
    ]
    let sz = dollar.size(withAttributes: attrs)
    dollar.draw(at: CGPoint(x: cx - sz.width/2, y: S*0.16), withAttributes: attrs)

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

// (logical size, scale, filename)
let specs: [(Int, Int, String)] = [
    (16,1,"icon_16x16"), (16,2,"icon_16x16@2x"),
    (32,1,"icon_32x32"), (32,2,"icon_32x32@2x"),
    (128,1,"icon_128x128"), (128,2,"icon_128x128@2x"),
    (256,1,"icon_256x256"), (256,2,"icon_256x256@2x"),
    (512,1,"icon_512x512"), (512,2,"icon_512x512@2x"),
]
for (logical, scale, name) in specs {
    let rep = drawIcon(size: CGFloat(logical * scale))
    let data = rep.representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: "\(outDir)/\(name).png"))
}
print("wrote \(specs.count) PNGs to \(outDir)")
