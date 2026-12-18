// Generates MacGrabber's app icon set from the artwork in Resources/Branding.
// Usage: MakeIcon <source.png> <output.iconset>
// The artwork is placed on a white macOS-style rounded square (the shape macOS expects;
// non-square icons are otherwise put on a grey plate by recent macOS versions).
import AppKit

let args = CommandLine.arguments
guard args.count > 2, let art = NSImage(contentsOfFile: args[1]) else {
    FileHandle.standardError.write("usage: MakeIcon <source.png> <output.iconset>\n".data(using: .utf8)!)
    exit(1)
}
let out = URL(fileURLWithPath: args[2])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func render(_ px: Int) -> Data? {
    let s = CGFloat(px)
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    rep.size = NSSize(width: s, height: s)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high

    // Apple's icon grid: an 824/1024 rounded square, centred, with a soft drop shadow.
    let inset = s * 100 / 1024
    let body = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let tile = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.30)
    shadow.shadowBlurRadius = s * 0.02
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.01)
    shadow.set()
    NSColor.white.setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: .white, ending: NSColor(white: 0.93, alpha: 1))?.draw(in: tile, angle: -90)

    // The artwork, as large as fits inside the tile with a small margin.
    let pad = body.width * 0.04
    let area = body.insetBy(dx: pad, dy: pad)
    let a = art.size
    let k = min(area.width / a.width, area.height / a.height)
    let r = CGRect(x: area.midX - a.width * k / 2, y: area.midY - a.height * k / 2, width: a.width * k, height: a.height * k)
    NSGraphicsContext.saveGraphicsState()
    tile.addClip()
    art.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for (pt, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let name = scale == 1 ? "icon_\(pt)x\(pt).png" : "icon_\(pt)x\(pt)@2x.png"
    guard let data = render(pt * scale) else { exit(1) }
    try data.write(to: out.appendingPathComponent(name))
}
