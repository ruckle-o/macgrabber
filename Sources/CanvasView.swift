import AppKit

protocol CanvasViewDelegate: AnyObject {
    func canvasSelectionDidChange(_ canvas: CanvasView)
    func canvasDidChange(_ canvas: CanvasView)
    func canvasImageSizeDidChange(_ canvas: CanvasView)
    func canvas(_ canvas: CanvasView, requestsTool tool: Tool)
}

struct Snapshot {
    let image: CGImage
    let annotations: [Annotation]
    let nextBullet: Int
}

/// The editing surface. Its coordinate space is the image's pixel space (y-down);
/// the enclosing scroll view handles zooming through magnification.
final class CanvasView: NSView, NSTextViewDelegate, NSMenuItemValidation {
    private(set) var baseImage: CGImage
    /// Stamped in the chosen corners of the (current, possibly cropped) image.
    var watermark: Watermark.Config? { didSet { needsDisplay = true } }
    private(set) var renderer: Renderer
    private(set) var annotations: [Annotation] = []
    let unit: CGFloat
    var style = Style()
    weak var delegate: CanvasViewDelegate?
    private(set) var isDirty = false

    private(set) var tool: Tool = .pen
    var selected: Annotation? {
        didSet {
            if oldValue !== selected { delegate?.canvasSelectionDidChange(self) }
            needsDisplay = true
        }
    }
    private(set) var cropRect: CGRect?
    /// The number the next bullet gets; counts up as bullets are placed.
    private(set) var nextBullet = 1

    private enum DragState {
        case none
        case creating(Annotation, CGPoint)
        case moving(Annotation)
        case handle(Annotation, Int, Annotation)
        case cropNew(CGPoint)
        case cropMove(CGRect, CGPoint)
        case cropHandle(Int, CGRect)
    }
    private var drag: DragState = .none
    private var lastPoint: CGPoint = .zero
    private var pendingUndo: Snapshot?
    private var didModify = false

    private var undoStack: [Snapshot] = []
    private var redoStack: [Snapshot] = []
    private var lastStyleField: StyleField?
    private weak var lastStyleTarget: Annotation?
    private var lastStyleTime = Date.distantPast

    private var textEditor: NSTextView?
    private(set) var editingText: TextAnnotation?
    private var textUndoSnapshot: Snapshot?
    private var textOriginal: String = ""
    private var textWasNew = false

    private var bulletEditor: NSTextView?
    private(set) var editingBullet: BulletAnnotation?
    private var bulletUndoSnapshot: Snapshot?
    private var bulletOriginal = 1

    init(image: CGImage, unit: CGFloat) {
        baseImage = image
        renderer = Renderer(base: image)
        self.unit = unit
        super.init(frame: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        style.fontSizePt = 32
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    var magnification: CGFloat { enclosingScrollView?.magnification ?? 1 }
    private var handleRadius: CGFloat { 6 / magnification }
    private var tolerance: CGFloat { 5 / magnification }
    var imageSize: CGSize { CGSize(width: baseImage.width, height: baseImage.height) }
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    // MARK: Tool & style

    func setTool(_ t: Tool) {
        commitTextEditing()
        tool = t
        if t != .crop { cropRect = nil }
        if t == .crop { selected = nil }
        // Let the panel show the new tool's own options rather than those of an unrelated item.
        if t != .select, let s = selected, s.tool != t { selected = nil }
        // Coming back to the spotlight tool: show the latest one's handles, ready to change.
        if t == .spotlight, selected == nil {
            selected = annotations.last { ($0 as? SpotlightAnnotation)?.rect.intersects(bounds) == true }
        }
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    override func resetCursorRects() {
        let cursor: NSCursor
        switch tool {
        case .select: cursor = .arrow
        case .text: cursor = .iBeam
        default: cursor = .crosshair
        }
        addCursorRect(visibleRect, cursor: cursor)
    }

    func applyStyle(_ field: StyleField) {
        if field == .spotlightDim || field == .spotlightBlur { applySpotlightLayer(field); return }
        if field == .bulletNumber, !(selected is BulletAnnotation) {
            nextBullet = style.bulletNumber
            return
        }
        // With the Symbols tool, a pick is for the next symbol; it doesn't replace the one just placed.
        if field == .symbolName, tool == .symbol {
            selected = nil
            return
        }
        let wasEditingBullet = editingBullet != nil
        if wasEditingBullet { finishBulletEditing(notify: false) }
        defer { if wasEditingBullet { delegate?.canvasSelectionDidChange(self) } }
        guard let a = selected else { return }
        let coalesce = field == lastStyleField && a === lastStyleTarget && Date().timeIntervalSince(lastStyleTime) < 1.2
        if !coalesce { registerUndo(snapshot()) }
        lastStyleField = field; lastStyleTarget = a; lastStyleTime = Date()
        let s = style
        switch field {
        case .color: if a.usesColor { a.color = s.color }
        case .width: if a.usesWidth { a.widthLevel = s.widthLevel }
        case .outlineEnabled: if a.supportsOutline { a.outlineEnabled = s.outlineEnabled }
        case .outlineColor: if a.supportsOutline { a.outlineColor = s.outlineColor }
        case .outlineLevel: if a.supportsOutline { a.outlineLevel = s.outlineLevel }
        case .font:
            if let t = a as? TextAnnotation {
                t.fontFamily = s.fontFamily; t.bold = s.bold; t.fontSize = s.fontSizePt * t.unit
            }
        case .pixel:
            if let p = a as? PixelateAnnotation { p.blockSize = s.pixelBlock * p.unit }
        case .arrowHead:
            if let ar = a as? ArrowAnnotation { ar.headSize = s.arrowHead }
        case .shadow:
            if a.supportsShadow {
                a.shadowEnabled = s.shadowEnabled
                a.shadowLevel = s.shadowLevel
                a.shadowOpacity = s.shadowOpacity
                a.shadowAngle = s.shadowAngle
            }
        case .bulletNumber:
            if let b = a as? BulletAnnotation {
                b.number = s.bulletNumber
                continueCounting(from: b)
            }
        case .bulletColor:
            if let b = a as? BulletAnnotation { b.numberColor = s.bulletColor }
        case .bulletSize:
            if let b = a as? BulletAnnotation, let i = s.bulletSize { b.diameter = BulletAnnotation.diameters[i] * b.unit }
        case .spotlightRounding:
            if let sp = a as? SpotlightAnnotation { sp.rounding = s.spotlightRounding }
        case .spotlightLine:
            if let sp = a as? SpotlightAnnotation { sp.showsLine = s.spotlightLine }
        case .spotlightColor:
            if let sp = a as? SpotlightAnnotation { sp.color = s.spotlightColor }
        case .symbolName:
            if let sy = a as? SymbolAnnotation { sy.name = s.symbolName }
        case .symbolSize:
            if let sy = a as? SymbolAnnotation, let i = s.symbolSize { sy.size = SymbolAnnotation.sizes[i] * sy.unit }
        case .shapeRounding:
            if let sh = a as? ShapeAnnotation, sh.kind == .rounded { sh.rounding = s.shapeRounding }
        case .shapeFilled:
            if let sh = a as? ShapeAnnotation { sh.filled = s.shapeFilled }
        case .shapeLine:
            if let sh = a as? ShapeAnnotation { sh.lineType = s.shapeLine }
        case .spotlightDim, .spotlightBlur:
            break   // handled above
        }
        if let t = editingText, t === a { syncTextEditorAppearance() }
        markChanged()
    }

    /// Renumbering the latest bullet moves the count along; correcting an older one doesn't.
    private func continueCounting(from b: BulletAnnotation) {
        guard annotations.last(where: { $0 is BulletAnnotation }) === b else { return }
        nextBullet = min(BulletAnnotation.range.upperBound, b.number + 1)
    }

    /// The grey layer and blur are shared, so they apply to every spotlight, selected or not.
    private func applySpotlightLayer(_ field: StyleField) {
        let spots = annotations.compactMap { $0 as? SpotlightAnnotation }
        guard let first = spots.first else { return }
        let coalesce = lastStyleField == field && lastStyleTarget === first && Date().timeIntervalSince(lastStyleTime) < 1.2
        if !coalesce { registerUndo(snapshot()) }
        lastStyleField = field; lastStyleTarget = first; lastStyleTime = Date()
        for s in spots {
            if field == .spotlightDim { s.dim = style.spotlightDim } else { s.blur = style.spotlightBlur }
        }
        markChanged()
    }

    // MARK: Undo

    private func snapshot() -> Snapshot {
        Snapshot(image: baseImage, annotations: annotations.map { $0.clone() }, nextBullet: nextBullet)
    }

    private func registerUndo(_ s: Snapshot) {
        undoStack.append(s)
        if undoStack.count > 150 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    private func restore(_ s: Snapshot) {
        let sizeChanged = s.image.width != baseImage.width || s.image.height != baseImage.height
        baseImage = s.image
        renderer = Renderer(base: s.image)
        annotations = s.annotations.map { $0.clone() }
        nextBullet = s.nextBullet
        selected = nil
        if sizeChanged {
            setFrameSize(imageSize)
            delegate?.canvasImageSizeDidChange(self)
        }
        markChanged()
    }

    @objc func undo(_ sender: Any?) {
        commitTextEditing()
        guard let s = undoStack.popLast() else { NSSound.beep(); return }
        redoStack.append(snapshot())
        restore(s)
    }

    @objc func redo(_ sender: Any?) {
        commitTextEditing()
        guard let s = redoStack.popLast() else { NSSound.beep(); return }
        undoStack.append(snapshot())
        restore(s)
    }

    @objc func delete(_ sender: Any?) { deleteSelection() }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(undo(_:)): return canUndo
        case #selector(redo(_:)): return canRedo
        case #selector(delete(_:)): return selected != nil
        default: return true
        }
    }

    private func markChanged() {
        isDirty = true
        needsDisplay = true
        delegate?.canvasDidChange(self)
    }

    func markSaved() { isDirty = false }

    // MARK: Whole-image operations

    func deleteSelection() {
        finishBulletEditing(notify: false)
        guard let s = selected else { return }
        if s === editingText { cancelTextEditor() }
        registerUndo(snapshot())
        annotations.removeAll { $0 === s }
        // Deleting the latest bullet frees its number.
        if let b = s as? BulletAnnotation, b.number + 1 == nextBullet { nextBullet = b.number }
        selected = nil
        markChanged()
    }

    func bringSelectionToFront() {
        guard let s = selected, let i = annotations.firstIndex(where: { $0 === s }) else { return }
        registerUndo(snapshot())
        annotations.remove(at: i)
        annotations.append(s)
        markChanged()
    }

    func applyCrop() {
        guard let r0 = cropRect else { return }
        let r = r0.integral.intersection(CGRect(origin: .zero, size: imageSize))
        guard !r.isNull, r.width >= 2, r.height >= 2, let cropped = baseImage.cropping(to: r) else { NSSound.beep(); return }
        registerUndo(snapshot())
        for a in annotations { a.translate(dx: -r.minX, dy: -r.minY) }
        baseImage = cropped
        renderer = Renderer(base: cropped)
        cropRect = nil
        selected = nil
        setFrameSize(imageSize)
        delegate?.canvasImageSizeDidChange(self)
        markChanged()
    }

    func cancelCrop() {
        cropRect = nil
        needsDisplay = true
    }

    func resizeImage(to size: CGSize) {
        commitTextEditing()
        guard size.width >= 1, size.height >= 1, let img = scaledImage(baseImage, to: size) else { return }
        let sx = CGFloat(img.width) / CGFloat(baseImage.width)
        let sy = CGFloat(img.height) / CGFloat(baseImage.height)
        registerUndo(snapshot())
        for a in annotations { a.scale(sx: sx, sy: sy) }
        baseImage = img
        renderer = Renderer(base: img)
        selected = nil
        setFrameSize(imageSize)
        delegate?.canvasImageSizeDidChange(self)
        markChanged()
    }

    /// Flattens the image and all annotations into a bitmap.
    func renderFinal(background: NSColor? = nil, watermarked: Bool = true, spotlights: Bool = true) -> CGImage? {
        commitTextEditing()
        let w = baseImage.width, h = baseImage.height
        guard let ctx = makeBitmapContext(width: w, height: h) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)
        let full = CGRect(x: 0, y: 0, width: w, height: h)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        if let bg = background {
            ctx.setFillColor(bg.cgColor)
            ctx.fill(full)
        }
        ctx.interpolationQuality = .high
        drawImage(ctx, baseImage, in: full)
        drawItems(annotations, in: ctx, imageRect: full, renderer: renderer, spotlights: spotlights)
        if watermarked, let wm = watermark { Watermark.draw(wm, in: ctx, imageSize: CGSize(width: w, height: h)) }
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.interpolationQuality = magnification >= 2 ? .none : .high
        drawImage(ctx, baseImage, in: bounds)
        ctx.restoreGState()

        drawItems(annotations, in: ctx, imageRect: bounds, renderer: renderer)
        if let wm = watermark { Watermark.draw(wm, in: ctx, imageSize: bounds.size) }

        if let s = selected, tool != .crop { drawSelection(ctx, s) }

        if tool == .crop, let r = cropRect { drawCropOverlay(ctx, r) }
    }

    private func drawSelection(_ ctx: CGContext, _ a: Annotation) {
        let m = magnification
        ctx.saveGState()
        if a.showsSelectionFrame || a === editingText {
            ctx.setStrokeColor(Theme.green.cgColor)
            ctx.setLineWidth(1.2 / m)
            ctx.setLineDash(phase: 0, lengths: [5 / m, 3 / m])
            ctx.stroke(a.selectionFrame)
        }
        ctx.restoreGState()
        if a !== editingText, a !== editingBullet { drawHandles(ctx, a.handles) }
    }

    private func drawHandles(_ ctx: CGContext, _ points: [CGPoint]) {
        let m = magnification
        let s = 8 / m
        ctx.saveGState()
        ctx.setLineWidth(1.5 / m)
        for p in points {
            let r = CGRect(x: p.x - s / 2, y: p.y - s / 2, width: s, height: s)
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fill(r)
            ctx.setStrokeColor(Theme.green.cgColor)
            ctx.stroke(r)
        }
        ctx.restoreGState()
    }

    private func drawCropOverlay(_ ctx: CGContext, _ r: CGRect) {
        let m = magnification
        ctx.saveGState()
        let path = CGMutablePath()
        path.addRect(bounds)
        path.addRect(r)
        ctx.addPath(path)
        ctx.setFillColor(NSColor.black.withAlphaComponent(0.55).cgColor)
        ctx.fillPath(using: .evenOdd)
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(1.5 / m)
        ctx.setLineDash(phase: 0, lengths: [6 / m, 4 / m])
        ctx.stroke(r)
        ctx.restoreGState()
        drawHandles(ctx, rectHandles(r))

        let label = "\(Int(r.width.rounded())) × \(Int(r.height.rounded()))" as NSString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12 / m, weight: .semibold),
            .foregroundColor: NSColor.white,
            .backgroundColor: NSColor.black.withAlphaComponent(0.7),
        ]
        let y = r.minY - 20 / m >= 0 ? r.minY - 20 / m : r.minY + 6 / m
        label.draw(at: CGPoint(x: r.minX + 4 / m, y: y), withAttributes: attrs)
    }

    // MARK: Hit testing

    private func point(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }

    private func hitAnnotation(_ p: CGPoint) -> Annotation? {
        // The clear area of a spotlight is a last resort, so items inside it can be picked.
        annotations.reversed().first { $0.hitTest(p, tolerance: tolerance) }
            ?? annotations.reversed().first { ($0 as? SpotlightAnnotation)?.path.contains(p) == true }
    }

    private func handleIndex(at p: CGPoint, for a: Annotation) -> Int? {
        for (i, h) in a.handles.enumerated() where abs(p.x - h.x) <= handleRadius && abs(p.y - h.y) <= handleRadius {
            return i
        }
        return nil
    }

    // MARK: Mouse

    private func beginModify() {
        pendingUndo = snapshot()
        didModify = false
    }

    private func endModify() {
        if didModify, let s = pendingUndo {
            registerUndo(s)
            markChanged()
        }
        pendingUndo = nil
        didModify = false
    }

    private func makeAnnotation(at p: CGPoint) -> Annotation? {
        let s = style
        let a: Annotation?
        switch tool {
        case .pen: a = StrokeAnnotation(points: [p], highlighter: false, color: s.color, widthLevel: s.widthLevel, unit: unit)
        case .highlighter: a = StrokeAnnotation(points: [p], highlighter: true, color: s.color, widthLevel: s.widthLevel, unit: unit)
        case .line: a = LineAnnotation(start: p, end: p, highlighter: false, color: s.color, widthLevel: s.widthLevel, unit: unit)
        case .highlightLine: a = LineAnnotation(start: p, end: p, highlighter: true, color: s.color, widthLevel: s.widthLevel, unit: unit)
        case .rectangle: a = ShapeAnnotation(rect: CGRect(origin: p, size: .zero), kind: .rectangle, color: s.color, widthLevel: s.widthLevel, unit: unit)
        case .roundedRect: a = ShapeAnnotation(rect: CGRect(origin: p, size: .zero), kind: .rounded, color: s.color, widthLevel: s.widthLevel, unit: unit)
        case .ellipse: a = ShapeAnnotation(rect: CGRect(origin: p, size: .zero), kind: .ellipse, color: s.color, widthLevel: s.widthLevel, unit: unit)
        case .arrow: a = ArrowAnnotation(start: p, end: p, color: s.color, widthLevel: s.widthLevel, unit: unit)
        case .pixelate: a = PixelateAnnotation(rect: CGRect(origin: p, size: .zero), blockSize: s.pixelBlock * unit, unit: unit)
        case .spotlight:
            // Join the existing grey layer and blur rather than changing them.
            let other = annotations.lazy.compactMap { $0 as? SpotlightAnnotation }.first
            let spot = SpotlightAnnotation(rect: CGRect(origin: p, size: .zero), dim: other?.dim ?? s.spotlightDim,
                                           widthLevel: s.widthLevel, unit: unit)
            spot.blur = other?.blur ?? s.spotlightBlur
            spot.rounding = s.spotlightRounding
            spot.showsLine = s.spotlightLine
            spot.color = s.spotlightColor
            a = spot
        case .bullet:
            a = BulletAnnotation(center: p, diameter: BulletAnnotation.diameters[s.bulletSize ?? 2] * unit, number: nextBullet,
                                 numberColor: s.bulletColor, color: s.color, unit: unit)
        case .symbol:
            a = SymbolAnnotation(center: p, name: s.symbolName, size: SymbolAnnotation.sizes[s.symbolSize ?? 2] * unit,
                                 color: s.color, unit: unit)
        default: a = nil
        }
        if let a = a, a.supportsOutline {
            a.outlineEnabled = s.outlineEnabled
            a.outlineColor = s.outlineColor
            a.outlineLevel = s.outlineLevel
        }
        if let a = a {
            applyNewItemExtras(a)
        }
        return a
    }

    /// Settings every new item picks up from the panel: drop shadow, arrow head size, corners and fill.
    private func applyNewItemExtras(_ a: Annotation) {
        if a.supportsShadow {
            a.shadowEnabled = style.shadowEnabled
            a.shadowLevel = style.shadowLevel
            a.shadowOpacity = style.shadowOpacity
            a.shadowAngle = style.shadowAngle
        }
        if let ar = a as? ArrowAnnotation { ar.headSize = style.arrowHead }
        if let sh = a as? ShapeAnnotation {
            sh.rounding = style.shapeRounding
            sh.filled = style.shapeFilled
            sh.lineType = style.shapeLine
        }
    }

    /// Selects an item and starts moving it. A spotlight grabbed by a corner or side is reshaped right away.
    private func pickUp(_ a: Annotation, at p: CGPoint) {
        selected = a
        beginModify()
        if a is SpotlightAnnotation, let hi = handleIndex(at: p, for: a) {
            drag = .handle(a, hi, a.clone())
        } else {
            drag = .moving(a)
        }
    }

    override func mouseDown(with e: NSEvent) {
        if editingText != nil || editingBullet != nil {
            commitTextEditing()
            return
        }
        window?.makeFirstResponder(self)
        let p = point(e)
        lastPoint = p

        // Double-click a bullet to type its number.
        if e.clickCount == 2, tool != .crop, let b = hitAnnotation(p) as? BulletAnnotation {
            selected = b
            beginBulletEditing(b)
            return
        }

        // Double-click a text box to edit it.
        if e.clickCount == 2, tool != .crop, let t = hitAnnotation(p) as? TextAnnotation {
            selected = t
            beginTextEditing(t, isNew: false)
            return
        }

        if tool == .crop {
            if e.clickCount == 2, let r = cropRect, r.contains(p) { applyCrop(); return }
            if let r = cropRect {
                for (i, h) in rectHandles(r).enumerated() where abs(p.x - h.x) <= handleRadius && abs(p.y - h.y) <= handleRadius {
                    drag = .cropHandle(i, r); return
                }
                if r.contains(p) { drag = .cropMove(r, p); return }
            }
            drag = .cropNew(p)
            cropRect = CGRect(origin: p, size: .zero)
            needsDisplay = true
            return
        }

        // Resize via handles of the current selection (any tool).
        if let s = selected, let hi = handleIndex(at: p, for: s) {
            beginModify()
            drag = .handle(s, hi, s.clone())
            return
        }

        // Select / move: select tool, ⌘-click with any tool, or grabbing the selected shape.
        let grabSelected: Bool = {
            guard let s = selected else { return false }
            if tool == .spotlight, let sp = s as? SpotlightAnnotation, sp.path.contains(p) { return true }
            guard s.hitTest(p, tolerance: tolerance) else { return false }
            return ![.pen, .highlighter].contains(tool)
        }()
        if tool == .select || e.modifierFlags.contains(.command) || grabSelected {
            if grabSelected, let s = selected {
                beginModify(); drag = .moving(s); return
            }
            if let a = hitAnnotation(p) {
                pickUp(a, at: p)
            } else {
                selected = nil
                drag = .none
            }
            return
        }

        if tool == .text {
            if let t = hitAnnotation(p) as? TextAnnotation {
                selected = t
                beginModify()
                drag = .moving(t)
                return
            }
            let snap = snapshot()
            let t = TextAnnotation(origin: p, text: "", fontFamily: style.fontFamily, bold: style.bold,
                                   fontSize: style.fontSizePt * unit, color: style.color, unit: unit)
            t.outlineEnabled = style.outlineEnabled
            t.outlineColor = style.outlineColor
            t.outlineLevel = style.outlineLevel
            applyNewItemExtras(t)
            // Place the text so the click sits in the middle of the first line.
            t.origin = CGPoint(x: p.x, y: p.y - t.textSize.height / 2)
            annotations.append(t)
            selected = t
            textUndoSnapshot = snap
            beginTextEditing(t, isNew: true)
            return
        }

        // Clicking an existing spotlight picks it up, so it can be moved, reshaped or restyled.
        if tool == .spotlight,
           let s = annotations.last(where: { $0 is SpotlightAnnotation && $0.hitTest(p, tolerance: tolerance) })
            ?? annotations.last(where: { ($0 as? SpotlightAnnotation)?.path.contains(p) == true }) {
            pickUp(s, at: p)
            return
        }

        // Clicking an existing bullet picks it up instead of stacking another on top.
        if tool == .bullet, let b = annotations.last(where: { $0 is BulletAnnotation && $0.hitTest(p, tolerance: tolerance) }) {
            selected = b
            beginModify()
            drag = .moving(b)
            return
        }

        guard let a = makeAnnotation(at: p) else { return }
        beginModify()
        if a is BulletAnnotation {
            didModify = true   // a plain click is enough to place a bullet
            nextBullet = min(BulletAnnotation.range.upperBound, nextBullet + 1)
        }
        if a is SymbolAnnotation { didModify = true }   // likewise
        annotations.append(a)
        drag = .creating(a, p)
        needsDisplay = true
    }

    override func mouseDragged(with e: NSEvent) {
        autoscroll(with: e)
        let p = point(e)
        let shift = e.modifierFlags.contains(.shift)
        switch drag {
        case .none:
            return
        case let .creating(a, start):
            switch a {
            case let s as StrokeAnnotation:
                if let last = s.points.last, hypot(p.x - last.x, p.y - last.y) >= 1 / magnification {
                    s.points.append(p)
                }
            case let l as LineAnnotation:
                l.end = shift ? snap45(from: start, to: p) : p
            case let ar as ArrowAnnotation:
                ar.end = shift ? snap45(from: start, to: p) : p
            case let sh as ShapeAnnotation:
                sh.rect = rectFrom(start, p, square: shift)
            case let px as PixelateAnnotation:
                px.rect = rectFrom(start, p, square: shift)
            case let sp as SpotlightAnnotation:
                sp.rect = rectFrom(start, p, square: shift)
            case let b as BulletAnnotation:
                b.center = p
            case let sy as SymbolAnnotation:
                sy.center = p
            default: break
            }
            didModify = true
        case let .moving(a):
            a.translate(dx: p.x - lastPoint.x, dy: p.y - lastPoint.y)
            didModify = true
        case let .handle(a, i, orig):
            a.dragHandle(i, to: p, original: orig, constrain: shift)
            didModify = true
        case let .cropNew(start):
            cropRect = clampToImage(rectFrom(start, p, square: shift))
        case let .cropMove(orig, start):
            var r = orig.offsetBy(dx: p.x - start.x, dy: p.y - start.y)
            r.origin.x = max(0, min(r.origin.x, imageSize.width - r.width))
            r.origin.y = max(0, min(r.origin.y, imageSize.height - r.height))
            cropRect = r
        case let .cropHandle(i, orig):
            cropRect = clampToImage(resizeRect(orig, handle: i, to: p))
        }
        lastPoint = p
        needsDisplay = true
    }

    override func mouseUp(with e: NSEvent) {
        switch drag {
        case let .creating(a, _):
            if a.isDegenerate {
                annotations.removeAll { $0 === a }
                didModify = false
            } else {
                selected = a
                delegate?.canvasSelectionDidChange(self)
            }
            endModify()
        case .moving, .handle:
            endModify()
            delegate?.canvasSelectionDidChange(self)
        case .cropNew:
            if let r = cropRect, r.width < 3 || r.height < 3 { cropRect = nil }
            delegate?.canvasDidChange(self)
        default:
            break
        }
        drag = .none
        needsDisplay = true
    }

    private func clampToImage(_ r: CGRect) -> CGRect {
        let c = r.intersection(CGRect(origin: .zero, size: imageSize))
        return c.isNull ? .zero : c
    }

    // MARK: Keyboard

    override func keyDown(with e: NSEvent) {
        let mods = e.modifierFlags.intersection([.command, .control, .option])
        switch e.keyCode {
        case 51, 117: // delete, forward delete
            deleteSelection(); return
        case 53: // escape
            if tool == .crop, cropRect != nil { cancelCrop() } else { selected = nil }
            return
        case 36, 76: // return, enter
            if tool == .crop, cropRect != nil { applyCrop(); return }
            if let t = selected as? TextAnnotation { beginTextEditing(t, isNew: false); return }
            if let b = selected as? BulletAnnotation { beginBulletEditing(b); return }
            return
        case 123, 124, 125, 126:
            if let s = selected {
                let step: CGFloat = e.modifierFlags.contains(.shift) ? 10 : 1
                registerUndo(snapshot())
                switch e.keyCode {
                case 123: s.translate(dx: -step, dy: 0)
                case 124: s.translate(dx: step, dy: 0)
                case 125: s.translate(dx: 0, dy: step)
                default: s.translate(dx: 0, dy: -step)
                }
                markChanged()
                return
            }
        default:
            break
        }
        if mods.isEmpty, let ch = e.charactersIgnoringModifiers?.lowercased().first,
           let t = Tool.allCases.first(where: { $0.shortcut == ch }) {
            delegate?.canvas(self, requestsTool: t)
            return
        }
        super.keyDown(with: e)
    }

    // MARK: Bullet number editing (inline)

    func beginBulletEditing(_ b: BulletAnnotation) {
        commitTextEditing()
        bulletUndoSnapshot = snapshot()
        bulletOriginal = b.number
        b.hidesNumber = true
        editingBullet = b
        let tv = NSTextView(frame: .zero)
        tv.isRichText = false
        tv.importsGraphics = false
        tv.allowsUndo = false
        tv.drawsBackground = false
        tv.textContainerInset = .zero
        tv.textContainer?.lineFragmentPadding = 0
        tv.isVerticallyResizable = false
        tv.alignment = .center
        tv.string = "\(b.number)"
        tv.delegate = self
        bulletEditor = tv
        layoutBulletEditor()
        addSubview(tv)
        window?.makeFirstResponder(tv)
        tv.selectAll(nil)
        needsDisplay = true
    }

    /// Keeps the typed digits exactly where the bullet draws its number.
    private func layoutBulletEditor() {
        guard let tv = bulletEditor, let b = editingBullet else { return }
        let f = b.numberFont(digits: tv.string.count)
        tv.font = f
        tv.textColor = b.numberColor
        tv.insertionPointColor = b.numberColor
        tv.frame = CGRect(x: b.bounds.minX, y: b.numberTop(f), width: b.diameter, height: ceil(f.ascender - f.descender + f.leading))
    }

    /// Only 1–99 can be typed or pasted.
    func textView(_ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString s: String?) -> Bool {
        guard textView === bulletEditor, let s = s else { return true }
        let result = (textView.string as NSString).replacingCharacters(in: range, with: s)
        return result.isEmpty || (result.count <= 2 && result.first != "0" && result.allSatisfy { ("0"..."9").contains($0) })
    }

    func textDidEndEditing(_ notification: Notification) {
        guard let tv = notification.object as? NSTextView, tv === bulletEditor else { return }
        finishBulletEditing(refocus: false)   // the focus moved elsewhere, such as to the panel
    }

    /// Ends in-place editing. An empty number, or `cancel`, brings the old one back.
    private func finishBulletEditing(cancel: Bool = false, notify: Bool = true, refocus: Bool = true) {
        guard let tv = bulletEditor, let b = editingBullet else { return }
        let typed = Int(tv.string)
        tv.delegate = nil
        bulletEditor = nil
        editingBullet = nil
        b.hidesNumber = false
        b.number = cancel ? bulletOriginal : (typed ?? bulletOriginal)
        if b.number != bulletOriginal {
            if let s = bulletUndoSnapshot { registerUndo(s) }
            continueCounting(from: b)
            markChanged()
        }
        bulletUndoSnapshot = nil
        if refocus { window?.makeFirstResponder(self) }
        tv.removeFromSuperview()
        if notify { delegate?.canvasSelectionDidChange(self) }
        needsDisplay = true
    }

    // MARK: Text editing (inline)

    func beginTextEditing(_ t: TextAnnotation, isNew: Bool) {
        if textEditor != nil { commitTextEditing() }
        if !isNew { textUndoSnapshot = snapshot() }
        textOriginal = t.text
        textWasNew = isNew
        editingText = t
        let tv = NSTextView(frame: CGRect(origin: t.origin, size: CGSize(width: max(40, t.textSize.width + 20), height: t.textSize.height)))
        tv.isRichText = false
        tv.importsGraphics = false
        tv.allowsUndo = true
        tv.drawsBackground = false
        tv.textContainerInset = .zero
        tv.textContainer?.lineFragmentPadding = 0
        tv.isHorizontallyResizable = true
        tv.isVerticallyResizable = true
        tv.textContainer?.widthTracksTextView = false
        tv.textContainer?.containerSize = CGSize(width: 1_000_000, height: 1_000_000)
        tv.maxSize = CGSize(width: 1_000_000, height: 1_000_000)
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.string = t.text
        tv.delegate = self
        textEditor = tv
        syncTextEditorAppearance()
        addSubview(tv)
        window?.makeFirstResponder(tv)
        tv.selectAll(nil)
        needsDisplay = true
    }

    /// The text view only supplies the caret and selection; the annotation itself
    /// renders the glyphs (with outline) underneath, so what you see is what you export.
    private func syncTextEditorAppearance() {
        guard let tv = textEditor, let t = editingText else { return }
        let f = t.font
        tv.font = f
        tv.textColor = .clear
        tv.typingAttributes = [.font: f, .foregroundColor: NSColor.clear]
        tv.insertionPointColor = t.color.isClose(to: .white) ? .systemBlue : t.color
        tv.minSize = CGSize(width: max(20, t.fontSize * 0.5), height: t.textSize.height)
        tv.frame.origin = t.origin
        tv.sizeToFit()
        tv.frame.size.width = max(tv.frame.width, t.textSize.width + t.fontSize * 0.5)
        needsDisplay = true
    }

    func textDidChange(_ notification: Notification) {
        if let tv = bulletEditor, let b = editingBullet {
            if let n = Int(tv.string) { b.number = n }
            layoutBulletEditor()
            delegate?.canvasSelectionDidChange(self)   // the panel's number follows along
            return
        }
        guard let tv = textEditor, let t = editingText else { return }
        t.text = tv.string
        syncTextEditorAppearance()
    }

    func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if textView === bulletEditor {
            switch commandSelector {
            case #selector(cancelOperation(_:)): finishBulletEditing(cancel: true); return true
            case #selector(insertNewline(_:)), #selector(insertTab(_:)): finishBulletEditing(); return true
            default: return false
            }
        }
        if commandSelector == #selector(cancelOperation(_:)) {
            commitTextEditing()
            return true
        }
        if commandSelector == #selector(insertNewline(_:)),
           NSApp.currentEvent?.modifierFlags.contains(.command) == true {
            commitTextEditing()
            return true
        }
        return false
    }

    func commitTextEditing() {
        finishBulletEditing()
        guard let tv = textEditor, let t = editingText else { return }
        t.text = tv.string
        tv.delegate = nil
        textEditor = nil
        editingText = nil
        tv.removeFromSuperview()
        if t.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            annotations.removeAll { $0 === t }
            if selected === t { selected = nil }
            if !textWasNew, let s = textUndoSnapshot { registerUndo(s); markChanged() }
        } else if t.text != textOriginal || textWasNew {
            if let s = textUndoSnapshot { registerUndo(s) }
            markChanged()
        }
        textUndoSnapshot = nil
        window?.makeFirstResponder(self)
        delegate?.canvasSelectionDidChange(self)
        needsDisplay = true
    }

    private func cancelTextEditor() {
        guard let tv = textEditor else { return }
        tv.delegate = nil
        tv.removeFromSuperview()
        textEditor = nil
        editingText = nil
        textUndoSnapshot = nil
    }

    var isEditingText: Bool { textEditor != nil || bulletEditor != nil }
}
