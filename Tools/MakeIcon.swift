// Generates MacGrabber's app icon set. Usage: MakeIcon <output.iconset>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func render(_ px: Int) -> Data? {
    let s = CGFloat(px)
    guard let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)

    // Squircle-ish background with a blue → violet gradient.
    let inset = s * 0.098
    let body = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let bg = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = s * 0.02
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.01)
    shadow.set()
    NSColor(srgbRed: 0.16, green: 0.42, blue: 0.98, alpha: 1).setFill()
    bg.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [NSColor(srgbRed: 0.10, green: 0.55, blue: 1.00, alpha: 1),
                        NSColor(srgbRed: 0.45, green: 0.25, blue: 0.95, alpha: 1)])?.draw(in: bg, angle: -60)

    // Viewfinder corner brackets.
    let frame = body.insetBy(dx: body.width * 0.17, dy: body.width * 0.17)
    let arm = frame.width * 0.26
    let lw = s * 0.045
    NSColor.white.setStroke()
    for (cx, cy, dx, dy) in [(frame.minX, frame.minY, 1.0, 1.0), (frame.maxX, frame.minY, -1.0, 1.0),
                             (frame.minX, frame.maxY, 1.0, -1.0), (frame.maxX, frame.maxY, -1.0, -1.0)] {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: cx, y: cy + CGFloat(dy) * arm))
        p.line(to: NSPoint(x: cx, y: cy))
        p.line(to: NSPoint(x: cx + CGFloat(dx) * arm, y: cy))
        p.lineWidth = lw
        p.lineCapStyle = .round
        p.lineJoinStyle = .round
        p.stroke()
    }

    // A red annotation arrow pointing into the frame.
    let start = NSPoint(x: frame.minX + frame.width * 0.22, y: frame.minY + frame.height * 0.22)
    let tip = NSPoint(x: frame.maxX - frame.width * 0.22, y: frame.maxY - frame.height * 0.22)
    let dx = tip.x - start.x, dy = tip.y - start.y, len = hypot(dx, dy)
    let ux = dx / len, uy = dy / len, nx = -uy, ny = ux
    let w = s * 0.055, headL = s * 0.17, headW = s * 0.17
    let neck = NSPoint(x: tip.x - ux * headL, y: tip.y - uy * headL)
    func off(_ p: NSPoint, _ o: CGFloat) -> NSPoint { NSPoint(x: p.x + nx * o, y: p.y + ny * o) }
    let arrow = NSBezierPath()
    arrow.move(to: off(start, w * 0.35))
    arrow.line(to: off(neck, w / 2))
    arrow.line(to: off(neck, headW / 2))
    arrow.line(to: tip)
    arrow.line(to: off(neck, -headW / 2))
    arrow.line(to: off(neck, -w / 2))
    arrow.line(to: off(start, -w * 0.35))
    arrow.close()
    arrow.lineJoinStyle = .round
    NSColor.white.setStroke()
    arrow.lineWidth = s * 0.03
    arrow.stroke()
    NSColor(srgbRed: 1.0, green: 0.23, blue: 0.27, alpha: 1).setFill()
    arrow.fill()

    NSGraphicsContext.current = nil
    guard let img = ctx.makeImage() else { return nil }
    return NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])
}

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        if let d = render(base * scale) { try d.write(to: out.appendingPathComponent(name)) }
    }
}
print("Icon set written to \(out.path)")
