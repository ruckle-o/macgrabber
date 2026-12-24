import AppKit

// MARK: - Tools & presets

enum Tool: Int, CaseIterable {
    case select, pen, line, highlighter, highlightLine, rectangle, roundedRect, ellipse, arrow, text, pixelate, spotlight, bullet, symbol, crop

    var title: String {
        switch self {
        case .select: return "Select / Move (V)"
        case .pen: return "Freehand Pen (P)"
        case .line: return "Straight Line (L)"
        case .highlighter: return "Freehand Highlighter (H)"
        case .highlightLine: return "Straight Highlighter (U)"
        case .rectangle: return "Rectangle (R)"
        case .roundedRect: return "Rounded Rectangle (Q)"
        case .ellipse: return "Circle / Ellipse (O)"
        case .arrow: return "Arrow (A)"
        case .text: return "Text (T)"
        case .pixelate: return "Pixelate (X)"
        case .crop: return "Crop (C)"
        case .spotlight: return "Spotlight: highlight an area (F)"
        case .bullet: return "Numbered Bullet (N)"
        case .symbol: return "Symbol (S)"
        }
    }

    /// Shown under the tool icons in the panel.
    var name: String {
        switch self {
        case .select: return "Select / Move"
        case .pen: return "Freehand Draw"
        case .line: return "Line Tool"
        case .highlighter: return "Freehand Highlighter"
        case .highlightLine: return "Straight Highlighter"
        case .rectangle: return "Rectangle"
        case .roundedRect: return "Rounded Rectangle"
        case .ellipse: return "Circle / Ellipse"
        case .arrow: return "Arrow"
        case .text: return "Text Tool"
        case .pixelate: return "Pixelate"
        case .crop: return "Crop"
        case .spotlight: return "Spotlight"
        case .bullet: return "Numbered Bullet"
        case .symbol: return "Symbols"
        }
    }

    var shortcut: Character {
        switch self {
        case .select: return "v"
        case .pen: return "p"
        case .line: return "l"
        case .highlighter: return "h"
        case .highlightLine: return "u"
        case .rectangle: return "r"
        case .roundedRect: return "q"
        case .ellipse: return "o"
        case .arrow: return "a"
        case .text: return "t"
        case .pixelate: return "x"
        case .crop: return "c"
        case .spotlight: return "f"
        case .bullet: return "n"
        case .symbol: return "s"
        }
    }

    var symbolNames: [String] {
        switch self {
        case .select: return ["cursorarrow"]
        case .pen: return ["scribble.variable", "scribble"]
        case .line: return ["line.diagonal"]
        case .highlighter: return ["highlighter"]
        case .highlightLine: return ["underline"]
        case .rectangle: return ["rectangle"]
        case .roundedRect: return ["app"]
        case .ellipse: return ["circle"]
        case .arrow: return ["arrow.up.right"]
        case .text: return ["textformat"]
        case .pixelate: return ["checkerboard.rectangle", "square.grid.3x3"]
        case .crop: return ["crop"]
        case .spotlight: return ["flashlight.on.fill"]
        case .bullet: return ["1.circle.fill"]
        case .symbol: return ["face.smiling"]
        }
    }

    var shortLabel: String {
        switch self {
        case .select: return "Sel"
        case .pen: return "Pen"
        case .line: return "Line"
        case .highlighter: return "Hi"
        case .highlightLine: return "HiL"
        case .rectangle: return "Rect"
        case .roundedRect: return "RRect"
        case .ellipse: return "Oval"
        case .arrow: return "Arrow"
        case .text: return "Text"
        case .pixelate: return "Pix"
        case .crop: return "Crop"
        case .spotlight: return "Spot"
        case .bullet: return "1"
        case .symbol: return "Sym"
        }
    }

    var image: NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: 19, weight: .regular)
        for name in symbolNames {
            if let img = NSImage(systemSymbolName: name, accessibilityDescription: title)?.withSymbolConfiguration(config) {
                return img
            }
        }
        return nil
    }
}

enum WidthFamily { case pen, highlighter, arrow, outline }

enum Presets {
    static let colorNames = ["Red", "Orange", "Yellow", "Green", "Teal", "Blue", "Purple", "Pink", "Black", "White"]
    static let colors: [NSColor] = [
        NSColor(srgbRed: 0.93, green: 0.11, blue: 0.14, alpha: 1),
        NSColor(srgbRed: 1.00, green: 0.55, blue: 0.00, alpha: 1),
        NSColor(srgbRed: 1.00, green: 0.86, blue: 0.00, alpha: 1),
        NSColor(srgbRed: 0.18, green: 0.75, blue: 0.25, alpha: 1),
        NSColor(srgbRed: 0.00, green: 0.74, blue: 0.83, alpha: 1),
        NSColor(srgbRed: 0.10, green: 0.42, blue: 0.96, alpha: 1),
        NSColor(srgbRed: 0.56, green: 0.27, blue: 0.86, alpha: 1),
        NSColor(srgbRed: 1.00, green: 0.30, blue: 0.66, alpha: 1),
        NSColor(srgbRed: 0.00, green: 0.00, blue: 0.00, alpha: 1),
        NSColor(srgbRed: 1.00, green: 1.00, blue: 1.00, alpha: 1),
    ]

    /// Widths in points; multiplied by the image's pixels-per-point unit.
    static func width(_ family: WidthFamily, level: Int, unit: CGFloat) -> CGFloat {
        let table: [CGFloat]
        switch family {
        case .pen: table = [1.5, 3, 5, 8, 12]
        case .highlighter: table = [8, 14, 20, 28, 38]
        case .arrow: table = [2.5, 4, 6, 9, 13]
        case .outline: table = [1, 2, 3, 4.5, 6.5]
        }
        return table[max(0, min(4, level))] * unit
    }

    static var defaultFontFamily: String = {
        let families = NSFontManager.shared.availableFontFamilies
        for candidate in ["Arial", "Helvetica Neue", "Futura", "Helvetica"] where families.contains(candidate) {
            return candidate
        }
        return NSFont.systemFont(ofSize: 12).familyName ?? "Helvetica"
    }()

    static func font(family: String, bold: Bool, size: CGFloat) -> NSFont {
        let fm = NSFontManager.shared
        if let f = fm.font(withFamily: family, traits: bold ? .boldFontMask : .unboldFontMask,
                           weight: bold ? 9 : 5, size: size) {
            return f
        }
        if let f = NSFont(name: family, size: size) {
            return bold ? fm.convert(f, toHaveTrait: .boldFontMask) : f
        }
        return bold ? .boldSystemFont(ofSize: size) : .systemFont(ofSize: size)
    }
}

struct Style {
    var color: NSColor = Presets.colors[0]
    var widthLevel = 2
    var outlineEnabled = false
    var outlineColor: NSColor = Presets.colors[9]
    var outlineLevel = 1
    var fontFamily = Presets.defaultFontFamily
    var fontSizePt: CGFloat = 32
    var bold = true
    var pixelBlock: CGFloat = 10
    var arrowHead = 2            // 0…4, XS to XL
    var shadowEnabled = false
    var shadowLevel = 1          // 0…4, distance and softness
    var shadowOpacity: CGFloat = 0.5
    var shadowAngle: CGFloat = 45   // direction the shadow falls, degrees clockwise from right
    var spotlightDim: CGFloat = 0.6 // opacity of the grey layer around spotlights
    var spotlightBlur: CGFloat = 0  // blur of everything outside spotlights, 0…1
    var spotlightRounding: CGFloat = 0
    var spotlightLine = true
    var spotlightColor: NSColor = Presets.colors[9]
    var shapeRounding: CGFloat = 0.25   // corners of rounded rectangles
    var shapeFilled = false
    var shapeLine = LineType.solid
    var symbolName = "checkmark.circle.fill"
    var symbolSize: Int? = 2        // nil after resizing by hand
    var bulletNumber = 1
    var bulletColor: NSColor = Presets.colors[9]
    var bulletSize: Int? = 2        // nil after resizing by hand
}

enum StyleField {
    case color, width, outlineEnabled, outlineColor, outlineLevel, font, pixel, arrowHead, shadow
    case spotlightDim, spotlightBlur, spotlightRounding, spotlightLine, spotlightColor, bulletNumber, bulletColor, bulletSize
    case shapeRounding, shapeFilled, shapeLine, symbolName, symbolSize
}

extension Presets {
    /// Arrow head size relative to the shaft, XS to XL.
    static let arrowHeadScale: [CGFloat] = [0.5, 0.7, 1.0, 1.45, 2.0]
    /// Drop-shadow distance and blur (points) for the 5 levels.
    static let shadowOffset: [CGFloat] = [1, 2, 3.5, 5.5, 8]
    static let shadowBlur: [CGFloat] = [1.5, 3, 5.5, 9, 14]
}

// MARK: - Renderer (shared state while drawing)

final class Renderer {
    let base: CGImage
    private var cache: [String: (CGImage, CGRect)] = [:]
    private var blurCache: (key: String, image: CGImage)?
    private static let ciContext = CIContext(options: [.workingColorSpace: NSNull()])

    init(base: CGImage) { self.base = base }

    /// The image with `items` on it, Gaussian-blurred by `sigma` pixels.
    func blurred(with items: [Annotation], sigma: CGFloat) -> CGImage? {
        let key = "\(sigma)|" + items.map { $0.fingerprint }.joined(separator: "|")
        if let hit = blurCache, hit.key == key { return hit.image }
        // A strong blur has no fine detail left, so it is made at a reduced size, which is much faster.
        let k = min(1, 4 / sigma)
        let w = max(1, Int((CGFloat(base.width) * k).rounded())), h = max(1, Int((CGFloat(base.height) * k).rounded()))
        guard let ctx = makeBitmapContext(width: w, height: h) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: CGFloat(w) / CGFloat(base.width), y: -CGFloat(h) / CGFloat(base.height))
        ctx.interpolationQuality = .high
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        drawImage(ctx, base, in: CGRect(x: 0, y: 0, width: base.width, height: base.height))
        for a in items { a.render(ctx, renderer: self) }
        NSGraphicsContext.restoreGraphicsState()
        guard let sharp = ctx.makeImage() else { return nil }
        // Extending the edges first keeps the blur from fading out along the border.
        let ci = CIImage(cgImage: sharp).clampedToExtent().applyingGaussianBlur(sigma: Double(sigma * k))
        guard let out = Renderer.ciContext.createCGImage(ci, from: CGRect(x: 0, y: 0, width: w, height: h),
                                                         format: .RGBA8, colorSpace: sRGBSpace) else { return nil }
        blurCache = (key, out)
        return out
    }

    func pixelated(rect: CGRect, block: CGFloat) -> (CGImage, CGRect)? {
        let r = rect.integral.intersection(CGRect(x: 0, y: 0, width: base.width, height: base.height))
        guard !r.isNull, r.width >= 1, r.height >= 1 else { return nil }
        let b = max(1, block.rounded())
        let key = "\(r.minX),\(r.minY),\(r.width),\(r.height),\(b)"
        if let hit = cache[key] { return hit }
        guard let crop = base.cropping(to: r) else { return nil }
        let sw = max(1, Int((r.width / b).rounded(.up)))
        let sh = max(1, Int((r.height / b).rounded(.up)))
        guard let small = makeBitmapContext(width: sw, height: sh) else { return nil }
        small.interpolationQuality = .medium
        small.draw(crop, in: CGRect(x: 0, y: 0, width: sw, height: sh))
        guard let smallImg = small.makeImage(),
              let big = makeBitmapContext(width: Int(r.width), height: Int(r.height)) else { return nil }
        big.interpolationQuality = .none
        let dh = CGFloat(sh) * b
        big.draw(smallImg, in: CGRect(x: 0, y: r.height - dh, width: CGFloat(sw) * b, height: dh))
        guard let out = big.makeImage() else { return nil }
        if cache.count > 40 { cache.removeAll() }
        cache[key] = (out, r)
        return (out, r)
    }
}

// MARK: - Annotation base

class Annotation {
    var color: NSColor
    var widthLevel: Int
    var unit: CGFloat
    var outlineEnabled = false
    var outlineColor: NSColor = .white
    var outlineLevel = 1

    init(color: NSColor, widthLevel: Int, unit: CGFloat) {
        self.color = color
        self.widthLevel = widthLevel
        self.unit = unit
    }

    /// The tool that makes this kind of item.
    var tool: Tool { .select }
    var widthFamily: WidthFamily { .pen }
    var lineWidth: CGFloat { Presets.width(widthFamily, level: widthLevel, unit: unit) }
    var outlineWidth: CGFloat { Presets.width(.outline, level: outlineLevel, unit: unit) }
    /// The line plus its outline on both sides.
    var outlinedWidth: CGFloat { lineWidth + (supportsOutline && outlineEnabled ? outlineWidth * 2 : 0) }
    var supportsOutline: Bool { false }
    var usesColor: Bool { true }
    var usesWidth: Bool { true }
    var isDegenerate: Bool { false }

    func clone() -> Annotation { fatalError("clone() must be overridden") }

    func copyCommon(from o: Annotation) {
        color = o.color; widthLevel = o.widthLevel; unit = o.unit
        outlineEnabled = o.outlineEnabled; outlineColor = o.outlineColor; outlineLevel = o.outlineLevel
        shadowEnabled = o.shadowEnabled; shadowLevel = o.shadowLevel; shadowOpacity = o.shadowOpacity
        shadowAngle = o.shadowAngle
    }

    // MARK: Drop shadow

    var shadowEnabled = false
    var shadowLevel = 1
    var shadowOpacity: CGFloat = 0.5
    /// Direction the shadow falls, in degrees clockwise from "right": 0 right, 90 down, 180 left, 270 up.
    var shadowAngle: CGFloat = 45
    var supportsShadow: Bool { true }

    /// Extra room the shadow needs around the item (for selection outlines and hit areas).
    var shadowExtent: CGFloat {
        guard shadowEnabled, supportsShadow else { return 0 }
        let i = max(0, min(4, shadowLevel))
        return (Presets.shadowOffset[i] + Presets.shadowBlur[i]) * unit
    }

    /// Draws `body` with one combined drop shadow, falling in the direction of `shadowAngle`.
    /// The offset is converted through the CTM because Core Graphics applies shadow
    /// offsets in device space, which differs between the zoomed editor and export.
    func drawWithShadow(_ ctx: CGContext, _ body: () -> Void) {
        guard shadowEnabled, supportsShadow else { body(); return }
        let i = max(0, min(4, shadowLevel))
        let d = Presets.shadowOffset[i] * unit * sqrt(2)   // keeps the 45° default as before
        let rad = shadowAngle * .pi / 180
        let dx = d * cos(rad), dy = d * sin(rad)            // image space is y-down, so this is clockwise
        let t = ctx.ctm
        let offset = CGSize(width: dx * t.a + dy * t.c, height: dx * t.b + dy * t.d)
        let scale = sqrt(abs(t.a * t.d - t.b * t.c))
        ctx.saveGState()
        ctx.setShadow(offset: offset, blur: Presets.shadowBlur[i] * unit * scale,
                      color: NSColor.black.withAlphaComponent(shadowOpacity).cgColor)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        body()
        ctx.endTransparencyLayer()
        ctx.restoreGState()
    }

    /// Everything that decides how the item looks, to tell whether a cached drawing of it is still right.
    var fingerprint: String {
        var parts: [String] = []
        var m: Mirror? = Mirror(reflecting: self)
        while let level = m {
            for c in level.children where c.label != "cache" { parts.append("\(c.value)") }
            m = level.superclassMirror
        }
        return parts.joined(separator: ",")
    }

    var bounds: CGRect { .zero }
    var selectionFrame: CGRect { bounds.insetBy(dx: -outlinedWidth / 2, dy: -outlinedWidth / 2) }
    var showsSelectionFrame: Bool { true }

    func draw(_ ctx: CGContext, renderer: Renderer) {}

    /// Draws the item including its drop shadow. Use this rather than draw(_:renderer:).
    func render(_ ctx: CGContext, renderer: Renderer) {
        drawWithShadow(ctx) { draw(ctx, renderer: renderer) }
    }

    func hitTest(_ p: CGPoint, tolerance: CGFloat) -> Bool {
        selectionFrame.insetBy(dx: -tolerance, dy: -tolerance).contains(p)
    }

    func translate(dx: CGFloat, dy: CGFloat) {}
    func scale(sx: CGFloat, sy: CGFloat) { unit *= (sx + sy) / 2 }

    var handles: [CGPoint] { rectHandles(bounds) }
    func dragHandle(_ index: Int, to p: CGPoint, original: Annotation, constrain: Bool) {}
}

func scaled(_ p: CGPoint, _ sx: CGFloat, _ sy: CGFloat) -> CGPoint { CGPoint(x: p.x * sx, y: p.y * sy) }
func scaled(_ r: CGRect, _ sx: CGFloat, _ sy: CGFloat) -> CGRect {
    CGRect(x: r.minX * sx, y: r.minY * sy, width: r.width * sx, height: r.height * sy)
}

// MARK: - Freehand stroke (pen & highlighter)

final class StrokeAnnotation: Annotation {
    var points: [CGPoint]
    let highlighter: Bool

    init(points: [CGPoint], highlighter: Bool, color: NSColor, widthLevel: Int, unit: CGFloat) {
        self.points = points
        self.highlighter = highlighter
        super.init(color: color, widthLevel: widthLevel, unit: unit)
    }

    override var tool: Tool { highlighter ? .highlighter : .pen }
    override var widthFamily: WidthFamily { highlighter ? .highlighter : .pen }
    override var supportsOutline: Bool { !highlighter }

    override func clone() -> Annotation {
        let a = StrokeAnnotation(points: points, highlighter: highlighter, color: color, widthLevel: widthLevel, unit: unit)
        a.copyCommon(from: self)
        return a
    }

    var path: CGPath {
        let p = CGMutablePath()
        guard let first = points.first else { return p }
        p.move(to: first)
        if points.count == 1 {
            p.addLine(to: first)
        } else if points.count == 2 {
            p.addLine(to: points[1])
        } else {
            for i in 1..<(points.count - 1) {
                let a = points[i], b = points[i + 1]
                p.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a)
            }
            p.addLine(to: points[points.count - 1])
        }
        return p
    }

    override var bounds: CGRect { boundingRect(points) }

    override func draw(_ ctx: CGContext, renderer: Renderer) {
        if supportsOutline, outlineEnabled { strokePath(ctx, path, color: outlineColor, width: outlinedWidth) }
        strokePath(ctx, path, color: highlighter ? color.withAlphaComponent(0.42) : color,
                   width: lineWidth, cap: highlighter ? .square : .round)
    }

    override func hitTest(_ p: CGPoint, tolerance: CGFloat) -> Bool {
        path.copy(strokingWithWidth: outlinedWidth + 2 * tolerance, lineCap: .round, lineJoin: .round, miterLimit: 10)
            .contains(p)
    }

    override func translate(dx: CGFloat, dy: CGFloat) {
        points = points.map { CGPoint(x: $0.x + dx, y: $0.y + dy) }
    }

    override func scale(sx: CGFloat, sy: CGFloat) {
        super.scale(sx: sx, sy: sy)
        points = points.map { scaled($0, sx, sy) }
    }

    override func dragHandle(_ index: Int, to p: CGPoint, original: Annotation, constrain: Bool) {
        guard let o = original as? StrokeAnnotation else { return }
        let ob = o.bounds
        let nb = resizeRect(ob, handle: index, to: p)
        let sx = ob.width > 0.5 ? nb.width / ob.width : 1
        let sy = ob.height > 0.5 ? nb.height / ob.height : 1
        points = o.points.map { CGPoint(x: nb.minX + ($0.x - ob.minX) * sx, y: nb.minY + ($0.y - ob.minY) * sy) }
    }
}

// MARK: - Straight line (pen & highlighter)

final class LineAnnotation: Annotation {
    var start: CGPoint
    var end: CGPoint
    let highlighter: Bool

    init(start: CGPoint, end: CGPoint, highlighter: Bool, color: NSColor, widthLevel: Int, unit: CGFloat) {
        self.start = start; self.end = end; self.highlighter = highlighter
        super.init(color: color, widthLevel: widthLevel, unit: unit)
    }

    override var tool: Tool { highlighter ? .highlightLine : .line }
    override var widthFamily: WidthFamily { highlighter ? .highlighter : .pen }
    override var supportsOutline: Bool { !highlighter }
    override var isDegenerate: Bool { hypot(end.x - start.x, end.y - start.y) < 3 }
    override var showsSelectionFrame: Bool { false }

    override func clone() -> Annotation {
        let a = LineAnnotation(start: start, end: end, highlighter: highlighter, color: color, widthLevel: widthLevel, unit: unit)
        a.copyCommon(from: self)
        return a
    }

    var path: CGPath {
        let p = CGMutablePath()
        p.move(to: start)
        p.addLine(to: end)
        return p
    }

    override var bounds: CGRect { rectFrom(start, end) }

    override func draw(_ ctx: CGContext, renderer: Renderer) {
        if supportsOutline, outlineEnabled { strokePath(ctx, path, color: outlineColor, width: outlinedWidth) }
        strokePath(ctx, path, color: highlighter ? color.withAlphaComponent(0.42) : color,
                   width: lineWidth, cap: highlighter ? .butt : .round)
    }

    override func hitTest(_ p: CGPoint, tolerance: CGFloat) -> Bool {
        path.copy(strokingWithWidth: outlinedWidth + 2 * tolerance, lineCap: .round, lineJoin: .round, miterLimit: 10)
            .contains(p)
    }

    override func translate(dx: CGFloat, dy: CGFloat) {
        start = CGPoint(x: start.x + dx, y: start.y + dy)
        end = CGPoint(x: end.x + dx, y: end.y + dy)
    }

    override func scale(sx: CGFloat, sy: CGFloat) {
        super.scale(sx: sx, sy: sy)
        start = scaled(start, sx, sy); end = scaled(end, sx, sy)
    }

    override var handles: [CGPoint] { [start, end] }

    override func dragHandle(_ index: Int, to p: CGPoint, original: Annotation, constrain: Bool) {
        guard let o = original as? LineAnnotation else { return }
        if index == 0 {
            start = constrain ? snap45(from: o.end, to: p) : p
        } else {
            end = constrain ? snap45(from: o.start, to: p) : p
        }
    }
}

// MARK: - Arrow

final class ArrowAnnotation: Annotation {
    var start: CGPoint
    var end: CGPoint
    /// Head size relative to the shaft, 0…4 (XS to XL).
    var headSize = 2

    init(start: CGPoint, end: CGPoint, color: NSColor, widthLevel: Int, unit: CGFloat) {
        self.start = start; self.end = end
        super.init(color: color, widthLevel: widthLevel, unit: unit)
    }

    override var tool: Tool { .arrow }
    override var widthFamily: WidthFamily { .arrow }
    override var supportsOutline: Bool { true }
    override var isDegenerate: Bool { hypot(end.x - start.x, end.y - start.y) < 4 }
    override var showsSelectionFrame: Bool { false }

    override func clone() -> Annotation {
        let a = ArrowAnnotation(start: start, end: end, color: color, widthLevel: widthLevel, unit: unit)
        a.copyCommon(from: self)
        a.headSize = headSize
        return a
    }

    var path: CGPath {
        let path = CGMutablePath()
        let dx = end.x - start.x, dy = end.y - start.y
        let len = hypot(dx, dy)
        guard len > 0.5 else { return path }
        let w = lineWidth
        let k = Presets.arrowHeadScale[max(0, min(4, headSize))]
        var headLen = max(w * 4.2, 12 * unit) * k
        var headW = max(w * 3.4, 10 * unit) * k
        if headLen > len * 0.7 {
            let s = (len * 0.7) / headLen
            headLen *= s; headW *= s
        }
        let ux = dx / len, uy = dy / len
        let nx = -uy, ny = ux
        let neck = CGPoint(x: end.x - ux * headLen, y: end.y - uy * headLen)
        // The shaft tapers from full width at the head down to a fine point at the tail.
        let tail = max(0.4 * unit, w * 0.08), shaft = w * 0.55
        func pt(_ base: CGPoint, _ off: CGFloat) -> CGPoint { CGPoint(x: base.x + nx * off, y: base.y + ny * off) }
        path.move(to: pt(start, tail))
        path.addLine(to: pt(neck, shaft))
        path.addLine(to: pt(neck, headW / 2))
        path.addLine(to: end)
        path.addLine(to: pt(neck, -headW / 2))
        path.addLine(to: pt(neck, -shaft))
        path.addLine(to: pt(start, -tail))
        path.closeSubpath()
        return path
    }

    override var bounds: CGRect { rectFrom(start, end) }
    override var selectionFrame: CGRect {
        path.boundingBox.insetBy(dx: outlineEnabled ? -outlineWidth : 0, dy: outlineEnabled ? -outlineWidth : 0)
    }

    override func draw(_ ctx: CGContext, renderer: Renderer) {
        let p = path
        if outlineEnabled {
            strokePath(ctx, p, color: outlineColor, width: outlineWidth * 2, cap: .round, join: .round)
        }
        ctx.saveGState()
        ctx.addPath(p)
        ctx.setFillColor(color.cgColor)
        ctx.fillPath()
        ctx.restoreGState()
    }

    override func hitTest(_ p: CGPoint, tolerance: CGFloat) -> Bool {
        let extra = outlineEnabled ? outlineWidth * 2 : 0
        return path.contains(p) ||
            path.copy(strokingWithWidth: 2 * tolerance + extra, lineCap: .round, lineJoin: .round, miterLimit: 10).contains(p)
    }

    override func translate(dx: CGFloat, dy: CGFloat) {
        start = CGPoint(x: start.x + dx, y: start.y + dy)
        end = CGPoint(x: end.x + dx, y: end.y + dy)
    }

    override func scale(sx: CGFloat, sy: CGFloat) {
        super.scale(sx: sx, sy: sy)
        start = scaled(start, sx, sy); end = scaled(end, sx, sy)
    }

    override var handles: [CGPoint] { [start, end] }

    override func dragHandle(_ index: Int, to p: CGPoint, original: Annotation, constrain: Bool) {
        guard let o = original as? ArrowAnnotation else { return }
        if index == 0 {
            start = constrain ? snap45(from: o.end, to: p) : p
        } else {
            end = constrain ? snap45(from: o.start, to: p) : p
        }
    }
}

// MARK: - Shapes

enum ShapeKind: CaseIterable {
    case rectangle, rounded, ellipse

    /// The tool that draws this shape.
    var tool: Tool {
        switch self {
        case .rectangle: return .rectangle
        case .rounded: return .roundedRect
        case .ellipse: return .ellipse
        }
    }
}

/// How the line around a shape is drawn.
enum LineType: Int, CaseIterable {
    case solid, dotted, dashed, dashDot

    var title: String {
        switch self {
        case .solid: return "Continuous"
        case .dotted: return "Dotted"
        case .dashed: return "Dashed"
        case .dashDot: return "Dash-dot"
        }
    }

    /// Length of a dash (without its round ends) and distance between dashes, in line widths. A dotted line's dashes are dots.
    var pattern: (dash: CGFloat, period: CGFloat) {
        switch self {
        case .solid: return (0, 0)
        case .dotted: return (0, 2)
        case .dashed: return (2, 5)
        case .dashDot: return (2.5, 7.5)
        }
    }
}

final class ShapeAnnotation: Annotation {
    var rect: CGRect
    let kind: ShapeKind
    /// Corner rounding of `.rounded`, 0 (sharp) … 1 (as round as the shape allows), as for spotlights.
    var rounding: CGFloat = 0.25
    /// Fills the inside with the same colour as the line.
    var filled = false
    /// Only shows while the shape isn't filled.
    var lineType = LineType.solid

    override var tool: Tool { kind.tool }
    override var supportsOutline: Bool { true }

    init(rect: CGRect, kind: ShapeKind, color: NSColor, widthLevel: Int, unit: CGFloat) {
        self.rect = rect; self.kind = kind
        super.init(color: color, widthLevel: widthLevel, unit: unit)
    }

    override var isDegenerate: Bool { rect.width < 3 || rect.height < 3 }

    override func clone() -> Annotation {
        let a = ShapeAnnotation(rect: rect, kind: kind, color: color, widthLevel: widthLevel, unit: unit)
        a.copyCommon(from: self)
        a.rounding = rounding
        a.filled = filled
        a.lineType = lineType
        return a
    }

    var path: CGPath {
        switch kind {
        case .rectangle:
            return CGPath(rect: rect, transform: nil)
        case .rounded:
            let r = max(0, min(1, rounding)) * min(rect.width, rect.height) / 2
            guard r > 0.01 else { return CGPath(rect: rect, transform: nil) }
            return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
        case .ellipse:
            return CGPath(ellipseIn: rect, transform: nil)
        }
    }

    override var bounds: CGRect { rect }

    private var isSharp: Bool { kind == .rectangle || (kind == .rounded && rounding <= 0) }

    /// The centre lines of all dashes and dots. The pattern is stretched slightly to come out even:
    /// around the whole shape, or for sharp corners along each side, with a dash or dot in every corner.
    private var dashes: CGPath {
        let w = lineWidth, dash = lineType.pattern.dash * w, wanted = lineType.pattern.period * w
        let out = CGMutablePath()
        func dot(_ p: CGPoint) { out.move(to: p); out.addLine(to: CGPoint(x: p.x + 0.01, y: p.y)) }

        guard isSharp else {
            let r = kind == .rounded ? rounding * min(rect.width, rect.height) / 2 : 0
            let a = rect.width / 2, b = rect.height / 2
            let length = kind == .rounded
                ? 2 * (rect.width + rect.height) - 8 * r + 2 * .pi * r
                : .pi * (3 * (a + b) - sqrt((3 * a + b) * (a + 3 * b)))   // Ramanujan's ellipse perimeter
            // A multiple of 4 looks symmetrical, but with only a few dashes it would change the spacing too much.
            let step: CGFloat = length / wanted > 16 ? 4 : 2
            let period = length / (max(1, (length / wanted / step).rounded()) * step)
            let d = max(0.01, min(dash, period / 2))
            let gap = period - d
            let lengths = lineType == .dashDot ? [d, gap / 2, 0.01, gap / 2 - 0.01] : [d, gap]
            return path.copy(dashingWithPhase: d / 2, lengths: lengths)
        }

        let c = [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                 CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)]
        for i in 0..<4 {
            let from = c[i], to = c[(i + 1) % 4], before = c[(i + 3) % 4]
            func point(_ d: CGFloat, towards q: CGPoint) -> CGPoint {
                let l = max(0.01, hypot(q.x - from.x, q.y - from.y))
                let t = min(d, l / 2) / l
                return CGPoint(x: from.x + (q.x - from.x) * t, y: from.y + (q.y - from.y) * t)
            }
            if dash > 0 {
                out.move(to: point(dash / 2, towards: before))
                out.addLine(to: from)
                out.addLine(to: point(dash / 2, towards: to))
            } else {
                dot(from)
            }
            let length = hypot(to.x - from.x, to.y - from.y)
            let n = max(1, Int((length / wanted).rounded()))
            func along(_ d: CGFloat) -> CGPoint {
                CGPoint(x: from.x + (to.x - from.x) * d / max(0.01, length), y: from.y + (to.y - from.y) * d / max(0.01, length))
            }
            let period = length / CGFloat(n)
            for k in 0..<n {
                let at = CGFloat(k) * period
                if k > 0 {
                    if dash > 0 {
                        out.move(to: along(at - dash / 2))
                        out.addLine(to: along(at + dash / 2))
                    } else {
                        dot(along(at))
                    }
                }
                if lineType == .dashDot { dot(along(at + period / 2)) }
            }
        }
        return out
    }

    override func draw(_ ctx: CGContext, renderer: Renderer) {
        let join: CGLineJoin = isSharp ? .miter : .round
        if lineType != .solid, !filled {
            let d = dashes
            // The outline goes all the way around each dash.
            if outlineEnabled { strokePath(ctx, d, color: outlineColor, width: outlinedWidth, join: join) }
            strokePath(ctx, d, color: color, width: lineWidth, join: join)
            return
        }
        if outlineEnabled { strokePath(ctx, path, color: outlineColor, width: outlinedWidth, join: join) }
        if filled {
            ctx.setFillColor(color.cgColor)
            ctx.addPath(path)
            ctx.fillPath()
        }
        // The line is drawn when filled too, so switching the fill on never changes the shape's size.
        strokePath(ctx, path, color: color, width: lineWidth, join: join)
    }

    override func hitTest(_ p: CGPoint, tolerance: CGFloat) -> Bool {
        if rect.contains(p) { return true }
        return path.copy(strokingWithWidth: outlinedWidth + 2 * tolerance, lineCap: .round, lineJoin: .round, miterLimit: 10)
            .contains(p)
    }

    override func translate(dx: CGFloat, dy: CGFloat) { rect = rect.offsetBy(dx: dx, dy: dy) }

    override func scale(sx: CGFloat, sy: CGFloat) {
        super.scale(sx: sx, sy: sy)
        rect = scaled(rect, sx, sy)
    }

    override func dragHandle(_ index: Int, to p: CGPoint, original: Annotation, constrain: Bool) {
        guard let o = original as? ShapeAnnotation else { return }
        rect = resizeRect(o.rect, handle: index, to: p)
    }
}

// MARK: - Pixelate

final class PixelateAnnotation: Annotation {
    var rect: CGRect
    var blockSize: CGFloat

    init(rect: CGRect, blockSize: CGFloat, unit: CGFloat) {
        self.rect = rect; self.blockSize = blockSize
        super.init(color: .clear, widthLevel: 0, unit: unit)
    }

    override var tool: Tool { .pixelate }
    override var usesColor: Bool { false }
    override var usesWidth: Bool { false }
    override var supportsShadow: Bool { false }
    override var isDegenerate: Bool { rect.width < 3 || rect.height < 3 }

    override func clone() -> Annotation {
        let a = PixelateAnnotation(rect: rect, blockSize: blockSize, unit: unit)
        a.copyCommon(from: self)
        return a
    }

    override var bounds: CGRect { rect }
    override var selectionFrame: CGRect { rect }

    override func draw(_ ctx: CGContext, renderer: Renderer) {
        guard let (img, r) = renderer.pixelated(rect: rect, block: blockSize) else { return }
        ctx.saveGState()
        ctx.interpolationQuality = .none
        drawImage(ctx, img, in: r)
        ctx.restoreGState()
    }

    override func translate(dx: CGFloat, dy: CGFloat) { rect = rect.offsetBy(dx: dx, dy: dy) }

    override func scale(sx: CGFloat, sy: CGFloat) {
        super.scale(sx: sx, sy: sy)
        rect = scaled(rect, sx, sy)
        blockSize *= (sx + sy) / 2
    }

    override func dragHandle(_ index: Int, to p: CGPoint, original: Annotation, constrain: Bool) {
        guard let o = original as? PixelateAnnotation else { return }
        rect = resizeRect(o.rect, handle: index, to: p)
    }
}

// MARK: - Text

final class TextAnnotation: Annotation {
    var origin: CGPoint
    var text: String
    var fontFamily: String
    var bold: Bool
    var fontSize: CGFloat

    init(origin: CGPoint, text: String, fontFamily: String, bold: Bool, fontSize: CGFloat, color: NSColor, unit: CGFloat) {
        self.origin = origin; self.text = text; self.fontFamily = fontFamily; self.bold = bold; self.fontSize = fontSize
        super.init(color: color, widthLevel: 2, unit: unit)
    }

    override var tool: Tool { .text }
    override var supportsOutline: Bool { true }
    override var usesWidth: Bool { false }

    override func clone() -> Annotation {
        let a = TextAnnotation(origin: origin, text: text, fontFamily: fontFamily, bold: bold, fontSize: fontSize, color: color, unit: unit)
        a.copyCommon(from: self)
        return a
    }

    var font: NSFont { Presets.font(family: fontFamily, bold: bold, size: fontSize) }

    func attributed(outlinePass: Bool) -> NSAttributedString {
        var attrs: [NSAttributedString.Key: Any] = [.font: font]
        if outlinePass {
            attrs[.strokeColor] = outlineColor
            attrs[.strokeWidth] = (outlineWidth * 2) / max(1, fontSize) * 100
            attrs[.foregroundColor] = NSColor.clear
        } else {
            attrs[.foregroundColor] = color
        }
        return NSAttributedString(string: text, attributes: attrs)
    }

    var textSize: CGSize {
        let f = font
        let lineH = ceil(f.ascender - f.descender + f.leading)
        if text.isEmpty { return CGSize(width: fontSize * 0.4, height: lineH) }
        let r = attributed(outlinePass: false).boundingRect(
            with: CGSize(width: 1_000_000, height: 1_000_000), options: [.usesLineFragmentOrigin, .usesFontLeading])
        return CGSize(width: ceil(r.width), height: max(lineH, ceil(r.height)))
    }

    override var bounds: CGRect { CGRect(origin: origin, size: textSize) }
    override var selectionFrame: CGRect {
        let pad = (outlineEnabled ? outlineWidth : 0) + 2 * unit
        return bounds.insetBy(dx: -pad, dy: -pad)
    }

    override func draw(_ ctx: CGContext, renderer: Renderer) {
        guard !text.isEmpty else { return }
        let rect = CGRect(origin: origin, size: CGSize(width: textSize.width + 4, height: textSize.height + 4))
        if outlineEnabled {
            attributed(outlinePass: true).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading])
        }
        attributed(outlinePass: false).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading])
    }

    override func translate(dx: CGFloat, dy: CGFloat) { origin = CGPoint(x: origin.x + dx, y: origin.y + dy) }

    override func scale(sx: CGFloat, sy: CGFloat) {
        super.scale(sx: sx, sy: sy)
        origin = scaled(origin, sx, sy)
        fontSize *= (sx + sy) / 2
    }

    // Corner handles only: TL, TR, BR, BL.
    override var handles: [CGPoint] {
        let b = bounds
        return [CGPoint(x: b.minX, y: b.minY), CGPoint(x: b.maxX, y: b.minY),
                CGPoint(x: b.maxX, y: b.maxY), CGPoint(x: b.minX, y: b.maxY)]
    }

    override func dragHandle(_ index: Int, to p: CGPoint, original: Annotation, constrain: Bool) {
        guard let o = original as? TextAnnotation else { return }
        let ob = o.bounds
        let map = [0, 2, 4, 6]
        let nb = resizeRect(ob, handle: map[max(0, min(3, index))], to: p)
        let ratio = max(0.05, (nb.width / max(1, ob.width) + nb.height / max(1, ob.height)) / 2)
        fontSize = max(4, o.fontSize * ratio)
        let s = textSize
        switch index {
        case 0: origin = CGPoint(x: ob.maxX - s.width, y: ob.maxY - s.height)
        case 1: origin = CGPoint(x: ob.minX, y: ob.maxY - s.height)
        case 2: origin = ob.origin
        default: origin = CGPoint(x: ob.maxX - s.width, y: ob.minY)
        }
    }
}
