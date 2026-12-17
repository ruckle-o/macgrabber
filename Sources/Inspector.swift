import AppKit

protocol InspectorDelegate: AnyObject {
    func inspector(_ inspector: InspectorView, didSelect tool: Tool)
    func inspector(_ inspector: InspectorView, didChange field: StyleField)
    func inspectorApplyCrop(_ inspector: InspectorView)
    func inspectorCancelCrop(_ inspector: InspectorView)
    func inspectorDeleteSelection(_ inspector: InspectorView)
    func inspectorBringToFront(_ inspector: InspectorView)
    func inspector(_ inspector: InspectorView, perform action: InspectorAction)
}

/// Whole-image commands shown as buttons at the top of the panel.
enum InspectorAction: Int, CaseIterable {
    case undo, redo, crop, resize, fit, ocr, copy, print, save

    var title: String {
        switch self {
        case .undo: return "Undo"
        case .redo: return "Redo"
        case .crop: return "Crop"
        case .resize: return "Resize"
        case .fit: return "Fit"
        case .ocr: return "Extract Text"
        case .copy: return "Copy"
        case .print: return "Print"
        case .save: return "Save As…"
        }
    }

    var symbol: String {
        switch self {
        case .undo: return "arrow.uturn.backward"
        case .redo: return "arrow.uturn.forward"
        case .crop: return "crop"
        case .resize: return "arrow.up.left.and.arrow.down.right"
        case .fit: return "arrow.up.left.and.down.right.magnifyingglass"
        case .ocr: return "text.viewfinder"
        case .copy: return "doc.on.doc"
        case .print: return "printer"
        case .save: return "square.and.arrow.down"
        }
    }

    var tip: String {
        switch self {
        case .undo: return "Undo (⌘Z)"
        case .redo: return "Redo (⇧⌘Z)"
        case .crop: return "Crop the image (C, or ⌘K)"
        case .resize: return "Resize the whole image (⌥⌘I)"
        case .fit: return "Zoom to fit the window (⌘0)"
        case .ocr: return "Recognise text in the image (⇧⌘T)"
        case .copy: return "Copy the edited image to the clipboard (⌘C)"
        case .print: return "Print (⌘P)"
        case .save: return "Save as PNG, JPEG, GIF, PDF, TIFF or HEIC (⌘S)"
        }
    }
}

/// A grid of preset colour swatches.
final class SwatchGrid: NSView {
    var colors: [NSColor] = Presets.colors
    var selectedIndex: Int? { didSet { needsDisplay = true } }
    var onPick: ((NSColor) -> Void)?
    private let swatch: CGSize
    private let columns: Int
    private let gap: CGFloat = 6

    init(swatch: CGSize, columns: Int) {
        self.swatch = swatch
        self.columns = columns
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        for i in 0..<colors.count {
            addToolTip(rect(for: i), owner: Presets.colorNames[i] as NSString, userData: nil)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    private var rows: Int { Int((Double(colors.count) / Double(columns)).rounded(.up)) }

    override var intrinsicContentSize: NSSize {
        NSSize(width: CGFloat(columns) * swatch.width + CGFloat(columns - 1) * gap + 4,
               height: CGFloat(rows) * swatch.height + CGFloat(rows - 1) * gap + 4)
    }

    private func rect(for i: Int) -> CGRect {
        let col = i % columns, row = i / columns
        return CGRect(x: 2 + CGFloat(col) * (swatch.width + gap), y: 2 + CGFloat(row) * (swatch.height + gap),
                      width: swatch.width, height: swatch.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        for (i, c) in colors.enumerated() {
            let r = rect(for: i)
            let path = NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4)
            c.setFill()
            path.fill()
            NSColor.separatorColor.setStroke()
            path.lineWidth = 1
            path.stroke()
            if i == selectedIndex {
                let ring = NSBezierPath(roundedRect: r.insetBy(dx: -2, dy: -2), xRadius: 5, yRadius: 5)
                ring.lineWidth = 2
                NSColor.controlAccentColor.setStroke()
                ring.stroke()
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        for i in 0..<colors.count where rect(for: i).insetBy(dx: -3, dy: -3).contains(p) {
            selectedIndex = i
            onPick?(colors[i])
            return
        }
    }

    func select(color: NSColor) {
        selectedIndex = colors.firstIndex { $0.isClose(to: color) }
    }
}

/// The left-hand tool and style panel of the editor.
final class InspectorView: NSView, NSComboBoxDelegate {
    weak var delegate: InspectorDelegate?
    var style = Style()
    private(set) var tool: Tool = .pen

    private var toolRows: [NSSegmentedControl] = []
    private let widthControl = NSSegmentedControl()
    private let colorGrid = SwatchGrid(swatch: CGSize(width: 34, height: 22), columns: 5)
    private let colorWell = NSColorWell()
    private let outlineCheck = NSButton(checkboxWithTitle: "Outline", target: nil, action: nil)
    private let outlineGrid = SwatchGrid(swatch: CGSize(width: 34, height: 16), columns: 5)
    private let outlineWell = NSColorWell()
    private let outlineWidthControl = NSSegmentedControl()
    private let fontPopup = NSPopUpButton()
    private let sizeCombo = NSComboBox()
    private let boldCheck = NSButton(checkboxWithTitle: "Bold", target: nil, action: nil)
    private let pixelSlider = NSSlider(value: 10, minValue: 3, maxValue: 60, target: nil, action: nil)
    private let pixelLabel = NSTextField(labelWithString: "")

    private var widthSection = NSView()
    private var colorSection = NSView()
    private var outlineSection = NSView()
    private var textSection = NSView()
    private var pixelSection = NSView()
    private var cropSection = NSView()
    private var selectionSection = NSView()
    private var arrowSection = NSView()
    private var shadowSection = NSView()
    private let arrowHeadControl = NSSegmentedControl(labels: ["Small", "Medium", "Large"], trackingMode: .selectOne,
                                                      target: nil, action: nil)
    private let shadowCheck = NSButton(checkboxWithTitle: "Drop shadow", target: nil, action: nil)
    private let shadowSizeControl = NSSegmentedControl()
    private let shadowOpacitySlider = NSSlider(value: 50, minValue: 10, maxValue: 100, target: nil, action: nil)
    private let shadowOpacityLabel = NSTextField(labelWithString: "")
    private let shadowAngleDial = NSSlider(value: 135, minValue: 0, maxValue: 360, target: nil, action: nil)
    private let shadowAngleField = NSTextField()
    private let shadowDirections = NSSegmentedControl()
    /// Quick directions, clockwise from right (image y-down).
    private static let directionAngles: [CGFloat] = [0, 45, 90, 135, 180, 225, 270, 315]
    private static let directionGlyphs = ["→", "↘", "↓", "↙", "←", "↖", "↑", "↗"]
    private var actionButtons: [InspectorAction: NSButton] = [:]
    static let panelWidth: CGFloat = 268
    private let contentWidth: CGFloat = 240
    private var hintLabel = NSTextField(wrappingLabelWithString: "")

    init() {
        super.init(frame: .zero)
        build()
        syncControls()
        updateVisibility(selection: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Building

    private func header(_ text: String) -> NSTextField {
        let l = NSTextField(labelWithString: text.uppercased())
        l.font = .systemFont(ofSize: 10.5, weight: .semibold)
        l.textColor = .secondaryLabelColor
        return l
    }

    private func section(_ title: String, _ views: [NSView], spacing: CGFloat = 7) -> NSStackView {
        let s = NSStackView(views: [header(title)] + views)
        s.orientation = .vertical
        s.alignment = .leading
        s.spacing = spacing
        return s
    }

    private func lineImage(_ thickness: CGFloat) -> NSImage {
        let img = NSImage(size: NSSize(width: 26, height: 14), flipped: false) { r in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 2, y: (r.height - thickness) / 2, width: r.width - 4, height: thickness),
                         xRadius: thickness / 2, yRadius: thickness / 2).fill()
            return true
        }
        img.isTemplate = true
        return img
    }

    private func configureWidthControl(_ c: NSSegmentedControl, thicknesses: [CGFloat], action: Selector) {
        c.segmentCount = 5
        c.trackingMode = .selectOne
        for i in 0..<5 {
            c.setImage(lineImage(thicknesses[i]), forSegment: i)
            c.setWidth(46, forSegment: i)
            c.setToolTip(["Thinnest", "Thin", "Medium", "Thick", "Thickest"][i], forSegment: i)
        }
        c.target = self
        c.action = action
    }

    private func build() {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 18
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false

        // Actions: whole-image commands, two per row, Save As full width.
        var actionRows: [NSView] = []
        let pairs: [[InspectorAction]] = [[.undo, .redo], [.crop, .resize], [.fit, .ocr], [.copy, .print], [.save]]
        for pair in pairs {
            let buttons = pair.map { makeActionButton($0, width: pair.count == 1 ? contentWidth : (contentWidth - 8) / 2) }
            let row = NSStackView(views: buttons)
            row.spacing = 8
            actionRows.append(row)
        }
        stack.addArrangedSubview(section("Actions", actionRows, spacing: 6))

        // Tools: three rows of four.
        var rows: [NSView] = []
        let tools = Tool.allCases
        for r in 0..<3 {
            let seg = NSSegmentedControl()
            seg.segmentCount = 4
            seg.trackingMode = .selectOne
            seg.segmentStyle = .texturedSquare
            seg.controlSize = .large
            for c in 0..<4 {
                let t = tools[r * 4 + c]
                if let img = t.image {
                    seg.setImage(img, forSegment: c)
                } else {
                    seg.setLabel(t.shortLabel, forSegment: c)
                }
                seg.setToolTip(t.title, forSegment: c)
                seg.setWidth(58, forSegment: c)
            }
            seg.tag = r
            seg.target = self
            seg.action = #selector(toolRowChanged(_:))
            toolRows.append(seg)
            rows.append(seg)
        }
        stack.addArrangedSubview(section("Tools", rows, spacing: 6))

        configureWidthControl(widthControl, thicknesses: [1, 2, 3.5, 5.5, 8], action: #selector(widthChanged(_:)))
        widthSection = section("Thickness", [widthControl])
        stack.addArrangedSubview(widthSection)

        arrowHeadControl.target = self
        arrowHeadControl.action = #selector(arrowHeadChanged(_:))
        for i in 0..<3 { arrowHeadControl.setWidth(74, forSegment: i) }
        arrowSection = section("Arrow head", [arrowHeadControl])
        stack.addArrangedSubview(arrowSection)

        colorGrid.onPick = { [weak self] c in
            guard let self = self else { return }
            self.style.color = c
            self.colorWell.color = c
            self.delegate?.inspector(self, didChange: .color)
        }
        colorWell.color = style.color
        colorWell.target = self
        colorWell.action = #selector(colorWellChanged(_:))
        let customLabel = NSTextField(labelWithString: "Custom colour:")
        customLabel.font = .systemFont(ofSize: 12)
        let customRow = NSStackView(views: [customLabel, colorWell])
        customRow.spacing = 8
        colorWell.widthAnchor.constraint(equalToConstant: 44).isActive = true
        colorWell.heightAnchor.constraint(equalToConstant: 24).isActive = true
        colorSection = section("Colour", [colorGrid, customRow])
        stack.addArrangedSubview(colorSection)

        outlineCheck.target = self
        outlineCheck.action = #selector(outlineToggled(_:))
        outlineGrid.onPick = { [weak self] c in
            guard let self = self else { return }
            self.style.outlineColor = c
            self.outlineWell.color = c
            if !self.style.outlineEnabled {
                self.style.outlineEnabled = true
                self.outlineCheck.state = .on
                self.delegate?.inspector(self, didChange: .outlineEnabled)
            }
            self.delegate?.inspector(self, didChange: .outlineColor)
        }
        outlineWell.target = self
        outlineWell.action = #selector(outlineWellChanged(_:))
        outlineWell.widthAnchor.constraint(equalToConstant: 44).isActive = true
        outlineWell.heightAnchor.constraint(equalToConstant: 22).isActive = true
        let outlineCustomLabel = NSTextField(labelWithString: "Custom outline:")
        outlineCustomLabel.font = .systemFont(ofSize: 12)
        let outlineCustomRow = NSStackView(views: [outlineCustomLabel, outlineWell])
        outlineCustomRow.spacing = 8
        configureWidthControl(outlineWidthControl, thicknesses: [1, 2, 3, 4.5, 6.5], action: #selector(outlineWidthChanged(_:)))
        outlineSection = section("Outline", [outlineCheck, outlineGrid, outlineCustomRow, outlineWidthControl])
        stack.addArrangedSubview(outlineSection)

        shadowCheck.target = self
        shadowCheck.action = #selector(shadowChanged(_:))
        configureWidthControl(shadowSizeControl, thicknesses: [1, 2, 3.5, 5.5, 8], action: #selector(shadowChanged(_:)))
        for i in 0..<5 {
            shadowSizeControl.setToolTip(["Tight", "Small", "Medium", "Large", "Very soft and far"][i], forSegment: i)
        }
        shadowOpacitySlider.target = self
        shadowOpacitySlider.action = #selector(shadowChanged(_:))
        shadowOpacitySlider.isContinuous = true
        shadowOpacitySlider.widthAnchor.constraint(equalToConstant: 150).isActive = true
        shadowOpacityLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        let sizeLbl = NSTextField(labelWithString: "Size / softness:")
        sizeLbl.font = .systemFont(ofSize: 12)
        let opacityRow = NSStackView(views: [NSTextField(labelWithString: "Opacity:"), shadowOpacitySlider, shadowOpacityLabel])
        opacityRow.spacing = 6
        // Angle: a dial pointing where the shadow falls, an exact degree field, and 8 quick directions.
        shadowAngleDial.sliderType = .circular
        shadowAngleDial.isContinuous = true
        shadowAngleDial.target = self
        shadowAngleDial.action = #selector(shadowAngleDialChanged(_:))
        shadowAngleDial.toolTip = "Drag to set the direction the shadow falls"
        shadowAngleField.formatter = {
            let f = NumberFormatter()
            f.minimum = 0; f.maximum = 359; f.maximumFractionDigits = 0
            return f
        }()
        shadowAngleField.alignment = .right
        shadowAngleField.target = self
        shadowAngleField.action = #selector(shadowAngleFieldChanged(_:))
        shadowAngleField.widthAnchor.constraint(equalToConstant: 46).isActive = true
        shadowAngleField.toolTip = "Degrees, clockwise: 0 = right, 90 = down, 180 = left, 270 = up"
        let angleRow = NSStackView(views: [NSTextField(labelWithString: "Angle:"), shadowAngleDial, shadowAngleField,
                                           NSTextField(labelWithString: "°")])
        angleRow.spacing = 6
        shadowDirections.segmentCount = 8
        shadowDirections.trackingMode = .selectOne
        for (i, g) in InspectorView.directionGlyphs.enumerated() {
            shadowDirections.setLabel(g, forSegment: i)
            shadowDirections.setWidth(25, forSegment: i)
            shadowDirections.setToolTip("\(Int(InspectorView.directionAngles[i]))°", forSegment: i)
        }
        shadowDirections.target = self
        shadowDirections.action = #selector(shadowDirectionPicked(_:))
        shadowSection = section("Drop shadow", [shadowCheck, sizeLbl, shadowSizeControl, opacityRow, angleRow, shadowDirections])
        stack.addArrangedSubview(shadowSection)

        fontPopup.addItems(withTitles: NSFontManager.shared.availableFontFamilies.sorted())
        fontPopup.target = self
        fontPopup.action = #selector(fontChanged(_:))
        fontPopup.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
        sizeCombo.addItems(withObjectValues: ["10", "12", "14", "16", "18", "20", "24", "28", "32", "36", "42", "48", "60", "72", "96", "128"])
        sizeCombo.numberOfVisibleItems = 12
        sizeCombo.target = self
        sizeCombo.action = #selector(sizeChanged(_:))
        sizeCombo.delegate = self
        sizeCombo.widthAnchor.constraint(equalToConstant: 70).isActive = true
        boldCheck.target = self
        boldCheck.action = #selector(fontChanged(_:))
        let sizeLabel = NSTextField(labelWithString: "Size:")
        let sizeRow = NSStackView(views: [sizeLabel, sizeCombo, boldCheck])
        sizeRow.spacing = 8
        let tip = NSTextField(wrappingLabelWithString: "Click the image to type. Double-click text to edit it again.")
        tip.font = .systemFont(ofSize: 11)
        tip.textColor = .secondaryLabelColor
        tip.preferredMaxLayoutWidth = contentWidth
        textSection = section("Text", [fontPopup, sizeRow, tip])
        stack.addArrangedSubview(textSection)

        pixelSlider.target = self
        pixelSlider.action = #selector(pixelChanged(_:))
        pixelSlider.isContinuous = true
        pixelSlider.widthAnchor.constraint(equalToConstant: contentWidth).isActive = true
        pixelLabel.font = .systemFont(ofSize: 12)
        let pixelTip = NSTextField(wrappingLabelWithString: "Drag over the area to hide. Larger blocks = stronger pixelation.")
        pixelTip.font = .systemFont(ofSize: 11)
        pixelTip.textColor = .secondaryLabelColor
        pixelTip.preferredMaxLayoutWidth = contentWidth
        pixelSection = section("Pixelation level", [pixelSlider, pixelLabel, pixelTip])
        stack.addArrangedSubview(pixelSection)

        let cropTip = NSTextField(wrappingLabelWithString: "Drag on the image to choose the area to keep, then press Return or click Apply.")
        cropTip.font = .systemFont(ofSize: 11)
        cropTip.textColor = .secondaryLabelColor
        cropTip.preferredMaxLayoutWidth = contentWidth
        let apply = NSButton(title: "Apply Crop", target: self, action: #selector(applyCrop(_:)))
        apply.keyEquivalent = ""
        apply.bezelColor = .controlAccentColor
        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelCrop(_:)))
        let cropButtons = NSStackView(views: [apply, cancel])
        cropButtons.spacing = 8
        cropSection = section("Crop", [cropTip, cropButtons])
        stack.addArrangedSubview(cropSection)

        let del = NSButton(title: "Delete", target: self, action: #selector(deleteSelection(_:)))
        let front = NSButton(title: "Bring to Front", target: self, action: #selector(bringToFront(_:)))
        let selButtons = NSStackView(views: [del, front])
        selButtons.spacing = 8
        let selTip = NSTextField(wrappingLabelWithString: "Drag to move, drag the handles to resize. Changing colour or thickness applies to the selected item. ⌘-click selects with any tool.")
        selTip.font = .systemFont(ofSize: 11)
        selTip.textColor = .secondaryLabelColor
        selTip.preferredMaxLayoutWidth = contentWidth
        selectionSection = section("Selected item", [selButtons, selTip])
        stack.addArrangedSubview(selectionSection)

        hintLabel.font = .systemFont(ofSize: 11)
        hintLabel.textColor = .tertiaryLabelColor
        hintLabel.preferredMaxLayoutWidth = contentWidth
        hintLabel.stringValue = "Shift constrains lines to 45° and shapes to squares/circles. Single-letter shortcuts pick tools (hover a tool to see its key)."
        stack.addArrangedSubview(hintLabel)

        // Scrollable container so the panel works in small windows.
        let doc = FlippedView()
        doc.translatesAutoresizingMaskIntoConstraints = false
        doc.addSubview(stack)
        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        scroll.documentView = doc
        addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            doc.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            doc.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            doc.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            stack.leadingAnchor.constraint(equalTo: doc.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: doc.trailingAnchor),
            stack.topAnchor.constraint(equalTo: doc.topAnchor),
            doc.bottomAnchor.constraint(equalTo: stack.bottomAnchor),
            widthAnchor.constraint(equalToConstant: InspectorView.panelWidth),
        ])
    }

    // MARK: Syncing

    func setTool(_ t: Tool) {
        tool = t
        for (r, seg) in toolRows.enumerated() {
            let idx = t.rawValue - r * 4
            seg.selectedSegment = (0..<4).contains(idx) ? idx : -1
        }
    }

    func reflect(_ a: Annotation) {
        if a.usesColor { style.color = a.color }
        if a.usesWidth { style.widthLevel = a.widthLevel }
        if a.supportsOutline {
            style.outlineEnabled = a.outlineEnabled
            style.outlineColor = a.outlineColor
            style.outlineLevel = a.outlineLevel
        }
        if let t = a as? TextAnnotation {
            style.fontFamily = t.fontFamily
            style.bold = t.bold
            style.fontSizePt = (t.fontSize / t.unit).rounded()
        }
        if let p = a as? PixelateAnnotation { style.pixelBlock = (p.blockSize / p.unit).rounded() }
        if let ar = a as? ArrowAnnotation { style.arrowHead = ar.headSize }
        if a.supportsShadow {
            style.shadowEnabled = a.shadowEnabled
            style.shadowLevel = a.shadowLevel
            style.shadowOpacity = a.shadowOpacity
            style.shadowAngle = a.shadowAngle
        }
        syncControls()
    }

    func syncControls() {
        widthControl.selectedSegment = style.widthLevel
        colorGrid.select(color: style.color)
        colorWell.color = style.color
        outlineCheck.state = style.outlineEnabled ? .on : .off
        outlineGrid.select(color: style.outlineColor)
        outlineWell.color = style.outlineColor
        outlineWidthControl.selectedSegment = style.outlineLevel
        if fontPopup.itemTitles.contains(style.fontFamily) { fontPopup.selectItem(withTitle: style.fontFamily) }
        sizeCombo.stringValue = "\(Int(style.fontSizePt))"
        boldCheck.state = style.bold ? .on : .off
        pixelSlider.doubleValue = Double(style.pixelBlock)
        pixelLabel.stringValue = "Block size: \(Int(style.pixelBlock)) pt"
        arrowHeadControl.selectedSegment = style.arrowHead
        shadowCheck.state = style.shadowEnabled ? .on : .off
        shadowSizeControl.selectedSegment = style.shadowLevel
        shadowOpacitySlider.doubleValue = Double(style.shadowOpacity * 100)
        shadowOpacityLabel.stringValue = "\(Int((style.shadowOpacity * 100).rounded()))%"
        syncAngleControls()
    }

    /// The circular slider's 0 is at 12 o'clock going clockwise, while angles here start at 3 o'clock.
    private func syncAngleControls() {
        let a = style.shadowAngle
        shadowAngleDial.doubleValue = Double((a + 90).truncatingRemainder(dividingBy: 360))
        shadowAngleField.integerValue = Int(a.rounded())
        shadowDirections.selectedSegment = InspectorView.directionAngles.firstIndex(of: a.rounded()) ?? -1
    }

    private func setShadowAngle(_ degrees: CGFloat) {
        var a = degrees.truncatingRemainder(dividingBy: 360)
        if a < 0 { a += 360 }
        style.shadowAngle = a.rounded()
        if !style.shadowEnabled { style.shadowEnabled = true; shadowCheck.state = .on }
        syncAngleControls()
        delegate?.inspector(self, didChange: .shadow)
    }

    @objc private func shadowAngleDialChanged(_ sender: NSSlider) {
        // Snap to 5° steps so common angles are easy to hit with the dial.
        setShadowAngle(((CGFloat(sender.doubleValue) - 90) / 5).rounded() * 5)
    }

    @objc private func shadowAngleFieldChanged(_ sender: NSTextField) { setShadowAngle(CGFloat(sender.integerValue)) }

    @objc private func shadowDirectionPicked(_ sender: NSSegmentedControl) {
        guard sender.selectedSegment >= 0 else { return }
        setShadowAngle(InspectorView.directionAngles[sender.selectedSegment])
    }

    func setUndoState(canUndo: Bool, canRedo: Bool) {
        actionButtons[.undo]?.isEnabled = canUndo
        actionButtons[.redo]?.isEnabled = canRedo
    }

    private func makeActionButton(_ a: InspectorAction, width: CGFloat) -> NSButton {
        let b = NSButton(title: a.title, target: self, action: #selector(actionPressed(_:)))
        if let img = NSImage(systemSymbolName: a.symbol, accessibilityDescription: a.title) {
            b.image = img
            b.imagePosition = .imageLeading
        }
        b.bezelStyle = .rounded
        b.controlSize = .large
        b.tag = a.rawValue
        b.toolTip = a.tip
        if a == .save {
            b.keyEquivalent = ""
            b.bezelColor = .controlAccentColor
            b.contentTintColor = .white
        }
        b.translatesAutoresizingMaskIntoConstraints = false
        b.widthAnchor.constraint(equalToConstant: width).isActive = true
        actionButtons[a] = b
        return b
    }

    @objc private func actionPressed(_ sender: NSButton) {
        if let a = InspectorAction(rawValue: sender.tag) { delegate?.inspector(self, perform: a) }
    }

    @objc private func arrowHeadChanged(_ sender: NSSegmentedControl) {
        style.arrowHead = max(0, sender.selectedSegment)
        delegate?.inspector(self, didChange: .arrowHead)
    }

    @objc private func shadowChanged(_ sender: Any?) {
        if let c = sender as? NSSegmentedControl, c === shadowSizeControl {
            style.shadowLevel = max(0, c.selectedSegment)
            if !style.shadowEnabled { style.shadowEnabled = true; shadowCheck.state = .on }
        } else if let sl = sender as? NSSlider, sl === shadowOpacitySlider {
            style.shadowOpacity = CGFloat(sl.doubleValue.rounded() / 100)
            if !style.shadowEnabled { style.shadowEnabled = true; shadowCheck.state = .on }
        } else {
            style.shadowEnabled = shadowCheck.state == .on
        }
        shadowOpacityLabel.stringValue = "\(Int((style.shadowOpacity * 100).rounded()))%"
        delegate?.inspector(self, didChange: .shadow)
    }

    func updateVisibility(selection: Annotation?) {
        var showWidth = false, showColor = false, showOutline = false, showText = false, showPixel = false
        var showArrow = false, showShadow = false
        if let a = selection, tool != .crop {
            showWidth = a.usesWidth
            showColor = a.usesColor
            showOutline = a.supportsOutline
            showText = a is TextAnnotation
            showPixel = a is PixelateAnnotation
            showArrow = a is ArrowAnnotation
            showShadow = a.supportsShadow
        } else {
            switch tool {
            case .pen, .line, .highlighter, .highlightLine, .rectangle, .roundedRect, .ellipse:
                showWidth = true; showColor = true; showShadow = true
            case .arrow:
                showWidth = true; showColor = true; showOutline = true; showArrow = true; showShadow = true
            case .text:
                showColor = true; showOutline = true; showText = true; showShadow = true
            case .pixelate:
                showPixel = true
            case .select, .crop:
                break
            }
        }
        widthSection.isHidden = !showWidth
        colorSection.isHidden = !showColor
        outlineSection.isHidden = !showOutline
        textSection.isHidden = !showText
        pixelSection.isHidden = !showPixel
        arrowSection.isHidden = !showArrow
        shadowSection.isHidden = !showShadow
        cropSection.isHidden = tool != .crop
        selectionSection.isHidden = selection == nil || tool == .crop
    }

    // MARK: Actions

    @objc private func toolRowChanged(_ sender: NSSegmentedControl) {
        let idx = sender.tag * 4 + sender.selectedSegment
        guard let t = Tool(rawValue: idx) else { return }
        setTool(t)
        delegate?.inspector(self, didSelect: t)
    }

    @objc private func widthChanged(_ sender: NSSegmentedControl) {
        style.widthLevel = max(0, sender.selectedSegment)
        delegate?.inspector(self, didChange: .width)
    }

    @objc private func colorWellChanged(_ sender: NSColorWell) {
        style.color = sender.color
        colorGrid.select(color: sender.color)
        delegate?.inspector(self, didChange: .color)
    }

    @objc private func outlineToggled(_ sender: NSButton) {
        style.outlineEnabled = sender.state == .on
        delegate?.inspector(self, didChange: .outlineEnabled)
    }

    @objc private func outlineWellChanged(_ sender: NSColorWell) {
        style.outlineColor = sender.color
        outlineGrid.select(color: sender.color)
        delegate?.inspector(self, didChange: .outlineColor)
    }

    @objc private func outlineWidthChanged(_ sender: NSSegmentedControl) {
        style.outlineLevel = max(0, sender.selectedSegment)
        if !style.outlineEnabled {
            style.outlineEnabled = true
            outlineCheck.state = .on
            delegate?.inspector(self, didChange: .outlineEnabled)
        }
        delegate?.inspector(self, didChange: .outlineLevel)
    }

    @objc private func fontChanged(_ sender: Any?) {
        style.fontFamily = fontPopup.titleOfSelectedItem ?? style.fontFamily
        style.bold = boldCheck.state == .on
        delegate?.inspector(self, didChange: .font)
    }

    @objc private func sizeChanged(_ sender: Any?) {
        applySize(sizeCombo.stringValue)
    }

    func comboBoxSelectionDidChange(_ notification: Notification) {
        if let v = sizeCombo.objectValueOfSelectedItem as? String { applySize(v) }
    }

    private func applySize(_ text: String) {
        guard let v = Double(text.trimmingCharacters(in: .whitespaces)), v >= 4, v <= 1000 else {
            sizeCombo.stringValue = "\(Int(style.fontSizePt))"
            return
        }
        style.fontSizePt = CGFloat(v)
        delegate?.inspector(self, didChange: .font)
    }

    @objc private func pixelChanged(_ sender: NSSlider) {
        style.pixelBlock = CGFloat(sender.doubleValue.rounded())
        pixelLabel.stringValue = "Block size: \(Int(style.pixelBlock)) pt"
        delegate?.inspector(self, didChange: .pixel)
    }

    @objc private func applyCrop(_ sender: Any?) { delegate?.inspectorApplyCrop(self) }
    @objc private func cancelCrop(_ sender: Any?) { delegate?.inspectorCancelCrop(self) }
    @objc private func deleteSelection(_ sender: Any?) { delegate?.inspectorDeleteSelection(self) }
    @objc private func bringToFront(_ sender: Any?) { delegate?.inspectorBringToFront(self) }
}
