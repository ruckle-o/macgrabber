import AppKit

// MARK: - Spotlight

/// A highlighted area: it stays clear, with an optional line around it, while the rest of the image is
/// covered by a grey layer, blurred, or both. All spotlights in an image share these (see `drawItems`).
final class SpotlightAnnotation: Annotation {
    var rect: CGRect
    /// Opacity of the grey layer, 0…1. Kept equal for all spotlights in an image.
    var dim: CGFloat
    /// Blur of everything outside, 0…1. Shared in the same way.
    var blur: CGFloat = 0
    /// Corner rounding, 0 (sharp) … 1 (as round as the shape allows). Relative, so it survives reshaping.
    var rounding: CGFloat = 0
    /// Whether the line around the area is drawn, in `color`.
    var showsLine = true

    static let layerColor = NSColor(srgbRed: 0.15, green: 0.15, blue: 0.16, alpha: 1)

    init(rect: CGRect, dim: CGFloat, widthLevel: Int, unit: CGFloat) {
        self.rect = rect
        self.dim = dim
        super.init(color: .white, widthLevel: widthLevel, unit: unit)
    }

    override var tool: Tool { .spotlight }
    override var usesColor: Bool { false }
    override var supportsShadow: Bool { false }
    override var isDegenerate: Bool { rect.width < 3 || rect.height < 3 }
    override var bounds: CGRect { rect }

    override func clone() -> Annotation {
        let a = SpotlightAnnotation(rect: rect, dim: dim, widthLevel: widthLevel, unit: unit)
        a.copyCommon(from: self)
        a.blur = blur
        a.rounding = rounding
        a.showsLine = showsLine
        return a
    }

    /// Points of blur at 100%.
    static let maxBlur: CGFloat = 16
    /// Blur in pixels. Rises slowly at first, as small differences show most in a light blur.
    var blurSigma: CGFloat { pow(max(0, min(1, blur)), 1.5) * SpotlightAnnotation.maxBlur * unit }

    var path: CGPath {
        let r = max(0, min(1, rounding)) * min(rect.width, rect.height) / 2
        guard r > 0.01 else { return CGPath(rect: rect, transform: nil) }
        return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
    }

    override var selectionFrame: CGRect { showsLine ? super.selectionFrame : rect }

    /// The line only; the grey layer is drawn once for all spotlights.
    override func draw(_ ctx: CGContext, renderer: Renderer) {
        guard showsLine else { return }
        strokePath(ctx, path, color: color, width: lineWidth, cap: .butt, join: .miter)
    }

    /// Only the border counts as a hit, so items inside the clear area stay easy to click.
    override func hitTest(_ p: CGPoint, tolerance: CGFloat) -> Bool {
        path.copy(strokingWithWidth: lineWidth + 2 * tolerance, lineCap: .butt, lineJoin: .miter, miterLimit: 10).contains(p)
    }

    override func translate(dx: CGFloat, dy: CGFloat) { rect = rect.offsetBy(dx: dx, dy: dy) }

    override func scale(sx: CGFloat, sy: CGFloat) {
        super.scale(sx: sx, sy: sy)
        rect = scaled(rect, sx, sy)
    }

    override func dragHandle(_ index: Int, to p: CGPoint, original: Annotation, constrain: Bool) {
        guard let o = original as? SpotlightAnnotation else { return }
        rect = resizeRect(o.rect, handle: index, to: p)
    }

    /// Fills `area` with the blurred image, if any, and the grey layer, leaving every spotlight clear (overlaps included).
    static func drawLayer(_ ctx: CGContext, spots: [SpotlightAnnotation], over area: CGRect,
                          blurred: CGImage? = nil, blend: CGBlendMode = .normal) {
        guard let dim = spots.last?.dim else { return }
        ctx.saveGState()
        for s in spots {
            // Clipping to "everything but this shape" once per spotlight removes them all.
            ctx.addRect(area.union(s.rect).insetBy(dx: -1, dy: -1))
            ctx.addPath(s.path)
            ctx.clip(using: .evenOdd)
        }
        if let img = blurred {
            ctx.interpolationQuality = .high
            drawImage(ctx, img, in: area)
        }
        ctx.setBlendMode(blend)
        ctx.setFillColor(layerColor.withAlphaComponent(dim).cgColor)
        ctx.fill(area)
        ctx.restoreGState()
    }
}

/// Draws all items in order. The blur and grey layer go in at the topmost spotlight: they affect the
/// image and earlier items, while items added later stay bright and sharp on top.
/// Text recognition passes `spotlights: false` so they can't hide any text.
func drawItems(_ annotations: [Annotation], in ctx: CGContext, imageRect: CGRect, renderer: Renderer, spotlights: Bool = true) {
    let spots = spotlights ? annotations.compactMap { $0 as? SpotlightAnnotation }.filter { $0.rect.intersects(imageRect) } : []
    let layerIndex = annotations.lastIndex { a in spots.contains { $0 === a } }
    for (i, a) in annotations.enumerated() {
        if a is SpotlightAnnotation {
            if i == layerIndex {
                let sigma = spots.last?.blurSigma ?? 0
                let blurred = sigma > 0
                    ? renderer.blurred(with: annotations[..<i].filter { !($0 is SpotlightAnnotation) }, sigma: sigma) : nil
                SpotlightAnnotation.drawLayer(ctx, spots: spots, over: imageRect, blurred: blurred)
                for s in spots { s.render(ctx, renderer: renderer) }
            }
            continue
        }
        if a is PixelateAnnotation, let l = layerIndex, i > l {
            // A pixelated patch is a copy of the bright image, so grey it like its surroundings.
            // Done as one layer, painting only where the patch is, to leave no bright seam at its edges.
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            a.render(ctx, renderer: renderer)
            SpotlightAnnotation.drawLayer(ctx, spots: spots, over: imageRect, blend: .sourceAtop)
            ctx.endTransparencyLayer()
        } else {
            a.render(ctx, renderer: renderer)
        }
    }
}

// MARK: - Numbered bullet

/// A filled circle with a number from 1 to 99.
final class BulletAnnotation: Annotation {
    static let range = 1...99
    /// Circle diameters in points for the 5 sizes.
    static let diameters: [CGFloat] = [40, 56, 76, 104, 144]

    var center: CGPoint
    var diameter: CGFloat
    var number: Int
    var numberColor: NSColor
    /// True while the number is being typed in place; the text view shows it instead.
    var hidesNumber = false

    init(center: CGPoint, diameter: CGFloat, number: Int, numberColor: NSColor, color: NSColor, unit: CGFloat) {
        self.center = center
        self.diameter = diameter
        self.number = number
        self.numberColor = numberColor
        super.init(color: color, widthLevel: 0, unit: unit)
    }

    override var tool: Tool { .bullet }
    override var usesWidth: Bool { false }
    override var supportsOutline: Bool { true }

    override func clone() -> Annotation {
        let a = BulletAnnotation(center: center, diameter: diameter, number: number, numberColor: numberColor, color: color, unit: unit)
        a.copyCommon(from: self)
        return a
    }

    override var bounds: CGRect {
        CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
    }
    override var selectionFrame: CGRect {
        let d = outlineEnabled ? outlineWidth : 0
        return bounds.insetBy(dx: -d, dy: -d)
    }

    /// The preset this size matches, or nil after resizing by hand.
    var sizeLevel: Int? { BulletAnnotation.diameters.firstIndex { abs($0 * unit - diameter) < 0.5 } }

    override func draw(_ ctx: CGContext, renderer: Renderer) {
        ctx.saveGState()
        if outlineEnabled {
            ctx.setFillColor(outlineColor.cgColor)
            ctx.fillEllipse(in: bounds.insetBy(dx: -outlineWidth, dy: -outlineWidth))
        }
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: bounds)
        ctx.restoreGState()

        guard !hidesNumber else { return }
        let font = numberFont(digits: number > 9 ? 2 : 1)
        let s = NSAttributedString(string: "\(number)", attributes: [.font: font, .foregroundColor: numberColor])
        s.draw(at: CGPoint(x: center.x - s.size().width / 2, y: numberTop(font)))
    }

    func numberFont(digits: Int) -> NSFont {
        Presets.font(family: Presets.defaultFontFamily, bold: true, size: diameter * (digits > 1 ? 0.52 : 0.62))
    }

    /// Top of the number's line, centring the digits themselves (cap height) rather than the line box.
    func numberTop(_ font: NSFont) -> CGFloat { center.y + font.capHeight / 2 - font.ascender }

    override func hitTest(_ p: CGPoint, tolerance: CGFloat) -> Bool {
        hypot(p.x - center.x, p.y - center.y) <= selectionFrame.width / 2 + tolerance
    }

    override func translate(dx: CGFloat, dy: CGFloat) { center = CGPoint(x: center.x + dx, y: center.y + dy) }

    override func scale(sx: CGFloat, sy: CGFloat) {
        super.scale(sx: sx, sy: sy)
        center = scaled(center, sx, sy)
        diameter *= (sx + sy) / 2
    }

    // Corner handles only (TL, TR, BR, BL), so it always stays a circle.
    override var handles: [CGPoint] {
        let b = bounds
        return [CGPoint(x: b.minX, y: b.minY), CGPoint(x: b.maxX, y: b.minY),
                CGPoint(x: b.maxX, y: b.maxY), CGPoint(x: b.minX, y: b.maxY)]
    }

    /// Resizes around the centre.
    override func dragHandle(_ index: Int, to p: CGPoint, original: Annotation, constrain: Bool) {
        diameter = max(12 * unit, 2 * max(abs(p.x - center.x), abs(p.y - center.y)))
    }
}
