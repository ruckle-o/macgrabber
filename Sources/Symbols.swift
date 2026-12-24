import AppKit

// MARK: - Symbol library

/// The SF Symbols offered by the Symbols tool. They are drawn by macOS, not bundled with the app,
/// so the ones an older macOS doesn't have are left out there.
enum SymbolLibrary {
    struct Group {
        let title: String
        let names: [String]
    }

    static let groups: [Group] = [
        Group(title: "Edit", names: [
            "bandage.fill", "circle.lefthalf.filled", "dial.high.fill", "eraser.fill", "inset.filled.circle.dashed",
            "paintbrush.fill", "pencil", "scissors"]),
        Group(title: "Human", names: [
            "eye.fill", "face.smiling.inverse", "figure.2.ascending", "figure.arms.open", "figure.stand",
            "figure.stand.dress", "folder.and.person.fill", "hand.point.left.fill", "hand.point.right.fill",
            "hand.point.up.fill", "hand.thumbsup.fill", "person.fill"]),
        Group(title: "Devices", names: [
            "battery.25percent", "battery.50percent", "battery.75percent", "battery.100percent",
            "battery.100percent.bolt", "microphone.fill", "phone.fill", "video.circle.fill",
            "desktopcomputer", "computermouse.fill", "ipad.gen1", "iphone.gen3", "keyboard", "keyboard.fill",
            "laptopcomputer", "pc", "printer.fill", "server.rack", "cylinder.split.1x2.fill"]),
        Group(title: "Connectivity", names: [
            "printer.fill", "cellularbars", "cellularbars.circle.fill", "dot.radiowaves.up.forward", "icloud.fill",
            "icloud", "network", "wave.3.forward.circle.fill", "wifi.square.fill"]),
        Group(title: "Media", names: [
            "backward.end.fill", "backward.fill", "forward.end.fill", "forward.fill", "pause.fill", "play.fill",
            "record.circle.fill", "stop.circle.fill"]),
        Group(title: "Shapes", names: [
            "app.fill", "button.angledtop.vertical.left.fill", "button.angledtop.vertical.right.fill", "capsule",
            "capsule.fill", "hexagon", "hexagon.fill", "octagon", "octagon.fill", "shield", "triangle", "triangle.fill",
            "heart.fill", "star.fill", "viewfinder", "checkmark.circle", "checkmark", "checkmark.circle.dotted", "checkmark.circle.fill", "nosign",
            "arrow.backward.circle.fill", "arrow.clockwise.circle.fill", "arrow.down", "arrow.down.circle.fill",
            "arrow.forward", "arrow.right.circle.fill"]),
    ].map { g in Group(title: g.title, names: g.names.filter { image($0, pointSize: 12) != nil }) }

    /// Names the same symbols had before macOS 14 or 15.
    private static let olderNames = [
        "battery.25percent": "battery.25", "battery.50percent": "battery.50", "battery.75percent": "battery.75",
        "battery.100percent": "battery.100", "battery.100percent.bolt": "battery.100.bolt",
        "microphone.fill": "mic.fill", "inset.filled.circle.dashed": "circle.dashed.inset.filled",
    ]

    /// A one-colour template image, or nil if this macOS doesn't have the symbol.
    static func image(_ name: String, pointSize: CGFloat) -> NSImage? {
        let img = NSImage(systemSymbolName: name, accessibilityDescription: name)
            ?? olderNames[name].flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: name) }
        return img?.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
            .applying(.preferringMonochrome()))
    }

    // MARK: Measuring and rendering

    /// Point size the symbols are measured at.
    private static let reference: CGFloat = 256
    private static var inkCache: [String: CGRect] = [:]

    /// Where the symbol's visible part is within its image, per point of symbol size (y-up).
    static func ink(_ name: String) -> CGRect {
        if let hit = inkCache[name] { return hit }
        var result = CGRect(x: 0, y: 0, width: 1, height: 1)
        let pad = 40
        if let img = image(name, pointSize: reference),
           let ctx = makeBitmapContext(width: Int(img.size.width) + 2 * pad, height: Int(img.size.height) + 2 * pad) {
            draw(img, in: CGRect(x: CGFloat(pad), y: CGFloat(pad), width: img.size.width, height: img.size.height), ctx)
            if let data = ctx.data {
                let bytes = data.assumingMemoryBound(to: UInt8.self)
                var minX = Int.max, minRow = Int.max, maxX = -1, maxRow = -1
                for row in 0..<ctx.height {
                    for x in 0..<ctx.width where bytes[row * ctx.bytesPerRow + x * 4 + 3] > 16 {
                        minX = min(minX, x); maxX = max(maxX, x)
                        minRow = min(minRow, row); maxRow = max(maxRow, row)
                    }
                }
                if maxX >= 0 {
                    // Rows in memory run top-down.
                    result = CGRect(x: CGFloat(minX - pad) / reference, y: CGFloat(ctx.height - 1 - maxRow - pad) / reference,
                                    width: CGFloat(maxX - minX + 1) / reference, height: CGFloat(maxRow - minRow + 1) / reference)
                }
            }
        }
        inkCache[name] = result
        return result
    }

    private static func draw(_ img: NSImage, in r: CGRect, _ ctx: CGContext) {
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Spare pixels around a rendered symbol, for soft edges and rounding.
    static let margin: CGFloat = 2

    /// The symbol's visible part in one colour, with `margin` around it. Sizes in pixels.
    /// Drawn from an image of exactly this size, which is sharper than scaling one.
    static func render(_ name: String, size: CGFloat, color: NSColor) -> CGImage? {
        guard let img = image(name, pointSize: size) else { return nil }
        let ink = self.ink(name)
        let w = Int((ink.width * size + 2 * margin).rounded(.up)), h = Int((ink.height * size + 2 * margin).rounded(.up))
        let place = CGRect(x: (margin - ink.minX * size).rounded(), y: (margin - ink.minY * size).rounded(),
                           width: img.size.width, height: img.size.height)
        guard let ctx = makeBitmapContext(width: w, height: h) else { return nil }
        draw(img, in: place, ctx)
        ctx.setBlendMode(.sourceIn)
        ctx.setFillColor(color.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }
}

// MARK: - Symbol item

/// An SF Symbol in one colour. Has no outline: Apple doesn't allow some of the symbols to be modified.
final class SymbolAnnotation: Annotation {
    /// Symbol sizes in points for the 5 presets.
    static let sizes: [CGFloat] = [32, 48, 72, 108, 160]

    var center: CGPoint
    var name: String
    var size: CGFloat
    private var cache: (key: String, image: CGImage)?

    init(center: CGPoint, name: String, size: CGFloat, color: NSColor, unit: CGFloat) {
        self.center = center
        self.name = name
        self.size = size
        super.init(color: color, widthLevel: 0, unit: unit)
    }

    override var tool: Tool { .symbol }
    override var usesWidth: Bool { false }

    override func clone() -> Annotation {
        let a = SymbolAnnotation(center: center, name: name, size: size, color: color, unit: unit)
        a.copyCommon(from: self)
        a.cache = cache
        return a
    }

    override var bounds: CGRect {
        let i = SymbolLibrary.ink(name)
        return CGRect(x: center.x - i.width * size / 2, y: center.y - i.height * size / 2,
                      width: i.width * size, height: i.height * size)
    }
    override var selectionFrame: CGRect { bounds }

    /// The preset this size matches, or nil after resizing by hand.
    var sizeLevel: Int? { SymbolAnnotation.sizes.firstIndex { abs($0 * unit - size) < 0.5 } }

    override func draw(_ ctx: CGContext, renderer: Renderer) {
        // Rendered at the resolution it is shown at, so it is as sharp zoomed in as it is exported.
        let t = ctx.ctm
        let scale = min(sqrt(abs(t.a * t.d - t.b * t.c)), 4096 / max(1, max(bounds.width, bounds.height)))
        guard scale > 0 else { return }
        let key = "\(name)|\(size * scale)|\(color)"
        if cache?.key != key {
            cache = SymbolLibrary.render(name, size: size * scale, color: color).map { (key, $0) }
        }
        guard let img = cache?.image else { return }
        // Start on a whole pixel, so the edges aren't blurred.
        let f = bounds, m = SymbolLibrary.margin / scale
        let corner = CGPoint(x: f.minX - m, y: f.maxY + m).applying(t)
        let origin = CGPoint(x: corner.x.rounded(), y: corner.y.rounded()).applying(t.inverted())
        let w = CGFloat(img.width) / scale, h = CGFloat(img.height) / scale
        ctx.saveGState()
        ctx.interpolationQuality = .high
        drawImage(ctx, img, in: CGRect(x: origin.x, y: origin.y - h, width: w, height: h))
        ctx.restoreGState()
    }

    override func translate(dx: CGFloat, dy: CGFloat) { center = CGPoint(x: center.x + dx, y: center.y + dy) }

    override func scale(sx: CGFloat, sy: CGFloat) {
        super.scale(sx: sx, sy: sy)
        center = scaled(center, sx, sy)
        size *= (sx + sy) / 2
    }

    // Corner handles only (TL, TR, BR, BL), so it always keeps its proportions.
    override var handles: [CGPoint] {
        let b = bounds
        return [CGPoint(x: b.minX, y: b.minY), CGPoint(x: b.maxX, y: b.minY),
                CGPoint(x: b.maxX, y: b.maxY), CGPoint(x: b.minX, y: b.maxY)]
    }

    /// Resizes around the centre.
    override func dragHandle(_ index: Int, to p: CGPoint, original: Annotation, constrain: Bool) {
        let i = SymbolLibrary.ink(name)
        size = max(12 * unit, 2 * max(abs(p.x - center.x) / i.width, abs(p.y - center.y) / i.height))
    }
}
