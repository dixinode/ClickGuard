// Draws the app icon into an .iconset. Usage: swift scripts/make_icon.swift <out.iconset>
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)
    let rect = NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8)
    let bg = NSBezierPath(roundedRect: rect, xRadius: s * 0.18, yRadius: s * 0.18)
    NSGradient(starting: NSColor(calibratedRed: 0.20, green: 0.48, blue: 0.95, alpha: 1),
               ending: NSColor(calibratedRed: 0.10, green: 0.25, blue: 0.62, alpha: 1))!.draw(in: bg, angle: -90)

    // Tolerance ring.
    let c = NSPoint(x: s * 0.44, y: s * 0.56)
    let r = s * 0.17
    let ring = NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    ring.lineWidth = s * 0.025
    let dash: [CGFloat] = [s * 0.05, s * 0.03]
    ring.setLineDash(dash, count: 2, phase: 0)
    NSColor(white: 1, alpha: 0.85).setStroke()
    ring.stroke()

    // Pointer.
    let p = NSBezierPath()
    let ox = c.x, oy = c.y
    let k = s * 0.0042
    let pts: [(CGFloat, CGFloat)] = [(0, 0), (0, -62), (15, -48), (27, -74), (38, -69), (26, -43), (46, -43)]
    p.move(to: NSPoint(x: ox + pts[0].0 * k, y: oy + pts[0].1 * k))
    for pt in pts.dropFirst() { p.line(to: NSPoint(x: ox + pt.0 * k, y: oy + pt.1 * k)) }
    p.close()
    p.lineJoinStyle = .round
    p.lineWidth = s * 0.018
    NSColor.white.setFill()
    p.fill()
    NSColor(white: 0.1, alpha: 1).setStroke()
    p.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                   ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! render(px).write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
