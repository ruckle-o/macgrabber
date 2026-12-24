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
    case undo, redo, resize, fit, ocr, copy, print, save

    var title: String {
        switch self {
        case .undo: return "Undo"
        case .redo: return "Redo"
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
            let path = NSBezierPath(roundedRect: r, xRadius: Theme.swatchRadius, yRadius: Theme.swatchRadius)
            c.setFill()
            path.fill()
            Theme.line.setStroke()
            path.lineWidth = 1
            path.stroke()
            if i == selectedIndex {
                let ring = NSBezierPath(roundedRect: r.insetBy(dx: -2, dy: -2), xRadius: Theme.swatchRadius + 2,
                                        yRadius: Theme.swatchRadius + 2)
                ring.lineWidth = 2
                Theme.green.setStroke()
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

    private var toolGrid: ThemedSegments!
    private let toolName = NSTextField(labelWithString: "")
    private var widthControl: ThemedSegments!
    private let colorGrid = SwatchGrid(swatch: CGSize(width: 34, height: 22), columns: 5)
    private let colorWell = NSColorWell()
    private let outlineCheck = ThemedCheckbox(title: "Outline")
    private let outlineGrid = SwatchGrid(swatch: CGSize(width: 34, height: 16), columns: 5)
    private let outlineWell = NSColorWell()
    private var outlineWidthControl: ThemedSegments!
    private let fontPopup = NSPopUpButton()
    private let sizeCombo = NSComboBox()
    private let boldCheck = ThemedCheckbox(title: "Bold")
    private let pixelSlider = NSSlider(value: 10, minValue: 3, maxValue: 60, target: nil, action: nil)
    private let pixelLabel = NSTextField(labelWithString: "")

    private var widthSection = NSView()
    private var colorSection = NSView()
    private var outlineSection = NSView()
    private var textSection = NSView()
    private var pixelSection = NSView()
    private var cropSection = NSView()
    private var spotlightSection = NSView()
    private let dimSlider = NSSlider(value: 60, minValue: 0, maxValue: 100, target: nil, action: nil)
    private let dimLabel = NSTextField(labelWithString: "")
    private var blurSection = NSView()
    private let blurSlider = NSSlider(value: 0, minValue: 0, maxValue: 100, target: nil, action: nil)
    private let blurLabel = NSTextField(labelWithString: "")
    private var cornerSection = NSView()
    private var shapeCornerSection = NSView()
    private let shapeCornerSlider = NSSlider(value: 25, minValue: 0, maxValue: 100, target: nil, action: nil)
    private let shapeCornerLabel = NSTextField(labelWithString: "")
    private var lineTypeSection = NSView()
    private var lineTypeControl: ThemedSegments!
    private var fillSection = NSView()
    private let fillSwitch = ThemedSwitch(title: "Fill shape")
    private var lineSection = NSView()
    private var lineColorRow = NSView()
    private let lineCheck = ThemedCheckbox(title: "Show line")
    private let lineColorGrid = SwatchGrid(swatch: CGSize(width: 34, height: 22), columns: 5)
    private let lineColorWell = NSColorWell()
    private let cornerSlider = NSSlider(value: 0, minValue: 0, maxValue: 100, target: nil, action: nil)
    private let cornerLabel = NSTextField(labelWithString: "")
    private var bulletSection = NSView()
    private let bulletLabel = NSTextField(labelWithString: "Number:")
    private let bulletField = NSTextField()
    private let bulletStepper = NSStepper()
    private let bulletSizeControl = ThemedSegments(items: ["XS", "S", "M", "L", "XL"].map { .label($0) },
                                                   cell: NSSize(width: 45, height: 24))
    private let bulletColorGrid = SwatchGrid(swatch: CGSize(width: 34, height: 16), columns: 5)
    private let bulletColorWell = NSColorWell()
    private var symbolSection = NSView()
    private let symbolGroupControl = ThemedSegments(items: SymbolLibrary.groups.map { .label($0.title) }, columns: 3,
                                                    cell: NSSize(width: 77, height: 24))
    /// One grid per group; only the chosen group's is visible.
    private var symbolGrids: [ThemedSegments] = []
    private let symbolSizeControl = ThemedSegments(items: ["XS", "S", "M", "L", "XL"].map { .label($0) },
                                                   cell: NSSize(width: 45, height: 24))
    private var selectionSection = NSView()
    private var arrowSection = NSView()
    private var shadowSection: PanelSection!
    private let arrowHeadControl = ThemedSegments(items: ["XS", "S", "M", "L", "XL"].map { .label($0) },
                                                  cell: NSSize(width: 45, height: 24))
    private let shadowCheck = ThemedCheckbox(title: "Drop shadow")
    private var shadowSizeControl: ThemedSegments!
    private let shadowOpacitySlider = NSSlider(value: 50, minValue: 10, maxValue: 100, target: nil, action: nil)
    private let shadowOpacityLabel = NSTextField(labelWithString: "")
    private let shadowAngleDial = NSSlider(value: 135, minValue: 0, maxValue: 360, target: nil, action: nil)
    private let shadowAngleField = NSTextField()
    private let shadowDirections = ThemedSegments(items: InspectorView.directionGlyphs.map { .label($0) },
                                                  cell: NSSize(width: 27, height: 24),
                                                  tips: InspectorView.directionAngles.map { "\(Int($0))°" })
    /// Quick directions, clockwise from right (image y-down).
    private static let directionAngles: [CGFloat] = [0, 45, 90, 135, 180, 225, 270, 315]
    private static let directionGlyphs = ["→", "↘", "↓", "↙", "←", "↖", "↑", "↗"]
    private var actionButtons: [InspectorAction: ThemedButton] = [:]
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

    override func draw(_ dirtyRect: NSRect) {
        Theme.panel.setFill()
        dirtyRect.fill()
    }

    // MARK: Building

    /// A panel section; sections given a `fold` id can be folded and remember it.
    private func section(_ title: String, _ views: [NSView], spacing: CGFloat = 7, fold: String? = nil) -> PanelSection {
        PanelSection(title: title, views: views, spacing: spacing, width: contentWidth, foldID: fold)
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

    private func lineTypeImage(_ type: LineType) -> NSImage {
        let img = NSImage(size: NSSize(width: 42, height: 14), flipped: false) { r in
            let w: CGFloat = 3
            let p = NSBezierPath()
            p.lineWidth = w
            p.lineCapStyle = .round
            // Each pattern ends where it began, so all four are centred.
            let spans: [(CGFloat, CGFloat)]
            switch type {
            case .solid: spans = [(3, 39)]
            case .dotted: spans = stride(from: 3, through: 39, by: 6).map { (x: CGFloat) in (x, x + 0.01) }
            case .dashed: spans = [(3, 9), (18, 24), (33, 39)]
            case .dashDot: spans = [(3, 10), (16.5, 16.51), (23, 30), (36.5, 36.51)]
            }
            for (a, b) in spans {
                p.move(to: NSPoint(x: a, y: r.midY))
                p.line(to: NSPoint(x: b, y: r.midY))
            }
            NSColor.black.setStroke()
            p.stroke()
            return true
        }
        img.isTemplate = true
        return img
    }

    private func makeWidthControl(thicknesses: [CGFloat],
                                  tips: [String] = ["Thinnest", "Thin", "Medium", "Thick", "Thickest"],
                                  onSelect: @escaping (Int) -> Void) -> ThemedSegments {
        let c = ThemedSegments(items: thicknesses.map { .image(lineImage($0)) }, cell: NSSize(width: 45, height: 24), tips: tips)
        c.onSelect = onSelect
        return c
    }

    /// A slider with its value beside it.
    private func sliderRow(_ slider: NSSlider, _ label: NSTextField, _ action: Selector) -> NSView {
        slider.target = self
        slider.action = action
        slider.isContinuous = true
        slider.trackFillColor = Theme.green
        slider.widthAnchor.constraint(equalToConstant: 180).isActive = true
        label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        let row = NSStackView(views: [slider, label])
        row.spacing = 6
        return row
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
        let pairs: [[InspectorAction]] = [[.undo, .redo], [.fit, .ocr], [.copy, .print], [.save]]
        for pair in pairs {
            let buttons = pair.map { makeActionButton($0, width: pair.count == 1 ? contentWidth : (contentWidth - 8) / 2) }
            let row = NSStackView(views: buttons)
            row.spacing = 8
            actionRows.append(row)
        }
        stack.addArrangedSubview(section("Actions", actionRows, spacing: 7, fold: "actions"))

        // Tools: one bar, four per row. Resize comes last; it opens a dialog rather than being a drawing tool.
        let tools = Tool.allCases
        let resizeIcon = NSImage(systemSymbolName: InspectorAction.resize.symbol, accessibilityDescription: "Resize")?
            .withSymbolConfiguration(.init(pointSize: 17, weight: .regular))
        toolGrid = ThemedSegments(items: tools.map { t in t.image.map { .image($0) } ?? .label(t.shortLabel) }
                                      + [resizeIcon.map { .image($0) } ?? .label("Resize")],
                                  columns: 4, cell: NSSize(width: 54, height: 34), gap: 4, pad: 5,
                                  radius: 10, selectedRadius: Theme.buttonRadius, tips: tools.map { $0.title } + [InspectorAction.resize.tip])
        toolGrid.onSelect = { [weak self] i in self?.toolPicked(i) }
        toolName.font = .systemFont(ofSize: 13, weight: .semibold)
        toolName.textColor = Theme.green
        toolName.alignment = .center
        toolName.stringValue = tool.name
        stack.addArrangedSubview(section("Tools", [toolGrid, toolName], fold: "tools"))
        toolName.widthAnchor.constraint(equalTo: toolGrid.widthAnchor).isActive = true

        lineCheck.target = self
        lineCheck.action = #selector(lineToggled(_:))
        lineColorGrid.onPick = { [weak self] c in self?.setLineColor(c) }
        lineColorWell.target = self
        lineColorWell.action = #selector(lineWellChanged(_:))
        lineColorWell.widthAnchor.constraint(equalToConstant: 44).isActive = true
        lineColorWell.heightAnchor.constraint(equalToConstant: 24).isActive = true
        let lineColorLabel = NSTextField(labelWithString: "Custom colour:")
        lineColorLabel.font = .systemFont(ofSize: 12)
        let lineRow = NSStackView(views: [lineColorLabel, lineColorWell])
        lineRow.spacing = 8
        lineColorRow = lineRow
        lineSection = section("Line", [lineCheck, lineColorGrid, lineColorRow])
        stack.addArrangedSubview(lineSection)

        shapeCornerSection = section("Corners", [sliderRow(shapeCornerSlider, shapeCornerLabel, #selector(shapeCornerChanged(_:)))])
        stack.addArrangedSubview(shapeCornerSection)

        widthControl = makeWidthControl(thicknesses: [1, 2, 3.5, 5.5, 8]) { [weak self] i in self?.widthPicked(i) }
        widthSection = section("Thickness", [widthControl])
        stack.addArrangedSubview(widthSection)

        lineTypeControl = ThemedSegments(items: LineType.allCases.map { .image(lineTypeImage($0)) },
                                         cell: NSSize(width: 57, height: 24), tips: LineType.allCases.map { $0.title })
        lineTypeControl.onSelect = { [weak self] i in
            guard let self = self else { return }
            self.style.shapeLine = LineType(rawValue: i) ?? .solid
            self.delegate?.inspector(self, didChange: .shapeLine)
        }
        lineTypeSection = section("Line type", [lineTypeControl])
        stack.addArrangedSubview(lineTypeSection)

        fillSwitch.target = self
        fillSwitch.action = #selector(fillToggled(_:))
        fillSwitch.toolTip = "Fill the shape with its own colour"
        fillSection = section("Fill", [fillSwitch])
        stack.addArrangedSubview(fillSection)

        arrowHeadControl.onSelect = { [weak self] i in self?.arrowHeadPicked(i) }
        arrowSection = section("Arrow head", [arrowHeadControl])
        stack.addArrangedSubview(arrowSection)

        cornerSection = section("Corners", [sliderRow(cornerSlider, cornerLabel, #selector(cornerChanged(_:)))])
        stack.addArrangedSubview(cornerSection)

        let dimTip = NSTextField(wrappingLabelWithString: "Drag around the area to highlight. Everything outside it gets the grey layer, the blur or both; items you add afterwards stay on top. Click a spotlight to move, reshape or restyle it.")
        dimTip.font = .systemFont(ofSize: 11)
        dimTip.textColor = .secondaryLabelColor
        dimTip.preferredMaxLayoutWidth = contentWidth
        spotlightSection = section("Grey layer opacity", [sliderRow(dimSlider, dimLabel, #selector(dimChanged(_:)))])
        stack.addArrangedSubview(spotlightSection)
        blurSection = section("Background blur", [sliderRow(blurSlider, blurLabel, #selector(blurChanged(_:))), dimTip])
        stack.addArrangedSubview(blurSection)

        bulletField.alignment = .right
        bulletField.delegate = self
        bulletField.toolTip = "1 to 99"
        bulletField.widthAnchor.constraint(equalToConstant: 44).isActive = true
        bulletStepper.minValue = Double(BulletAnnotation.range.lowerBound)
        bulletStepper.maxValue = Double(BulletAnnotation.range.upperBound)
        bulletStepper.valueWraps = false
        bulletStepper.target = self
        bulletStepper.action = #selector(bulletStepped(_:))
        let numberRow = NSStackView(views: [bulletLabel, bulletField, bulletStepper])
        numberRow.spacing = 6
        bulletSizeControl.onSelect = { [weak self] i in
            guard let self = self else { return }
            self.style.bulletSize = i
            self.delegate?.inspector(self, didChange: .bulletSize)
        }
        bulletColorGrid.onPick = { [weak self] c in self?.setBulletColor(c) }
        bulletColorWell.target = self
        bulletColorWell.action = #selector(bulletWellChanged(_:))
        bulletColorWell.widthAnchor.constraint(equalToConstant: 44).isActive = true
        bulletColorWell.heightAnchor.constraint(equalToConstant: 22).isActive = true
        let bulletColorLabel = NSTextField(labelWithString: "Number colour:")
        bulletColorLabel.font = .systemFont(ofSize: 12)
        let bulletColorRow = NSStackView(views: [bulletColorLabel, bulletColorWell])
        bulletColorRow.spacing = 8
        let bulletTip = NSTextField(wrappingLabelWithString: "Double-click a bullet to type its number.")
        bulletTip.font = .systemFont(ofSize: 11)
        bulletTip.textColor = .secondaryLabelColor
        bulletTip.preferredMaxLayoutWidth = contentWidth
        bulletSection = section("Numbered bullet", [numberRow, bulletTip, bulletSizeControl, bulletColorRow, bulletColorGrid])
        stack.addArrangedSubview(bulletSection)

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

        symbolGroupControl.onSelect = { [weak self] i in self?.showSymbolGroup(i) }
        symbolGrids = SymbolLibrary.groups.map { group in
            let grid = ThemedSegments(items: group.names.map { n in
                SymbolLibrary.image(n, pointSize: 16).map { .image($0) } ?? .label("?")
            }, columns: 6, cell: NSSize(width: 37, height: 32), tips: group.names)
            grid.onSelect = { [weak self] i in self?.symbolPicked(group.names[i]) }
            return grid
        }
        symbolSizeControl.onSelect = { [weak self] i in
            guard let self = self else { return }
            self.style.symbolSize = i
            self.delegate?.inspector(self, didChange: .symbolSize)
        }
        let symbolTip = NSTextField(wrappingLabelWithString: "Pick a symbol, then click the image to place it. To swap a placed symbol, click it with the Select tool and pick another.")
        symbolTip.font = .systemFont(ofSize: 11)
        symbolTip.textColor = .secondaryLabelColor
        symbolTip.preferredMaxLayoutWidth = contentWidth
        symbolSection = section("Symbols", [symbolGroupControl] + symbolGrids + [symbolSizeControl, symbolTip])
        stack.addArrangedSubview(symbolSection)
        // Open on the group with the current symbol.
        showSymbolGroup(SymbolLibrary.groups.firstIndex { $0.names.contains(style.symbolName) } ?? 0)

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
        outlineWidthControl = makeWidthControl(thicknesses: [1, 2, 3, 4.5, 6.5]) { [weak self] i in self?.outlineWidthPicked(i) }
        outlineSection = section("Outline", [outlineCheck, outlineGrid, outlineCustomRow, outlineWidthControl])
        stack.addArrangedSubview(outlineSection)

        shadowCheck.target = self
        shadowCheck.action = #selector(shadowChanged(_:))
        shadowSizeControl = makeWidthControl(thicknesses: [1, 2, 3.5, 5.5, 8],
                                             tips: ["Tight", "Small", "Medium", "Large", "Very soft and far"]) { [weak self] i in
            self?.shadowSizePicked(i)
        }
        shadowOpacitySlider.target = self
        shadowOpacitySlider.action = #selector(shadowChanged(_:))
        shadowOpacitySlider.isContinuous = true
        shadowOpacitySlider.trackFillColor = Theme.green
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
        shadowDirections.onSelect = { [weak self] i in self?.setShadowAngle(InspectorView.directionAngles[i]) }
        shadowSection = section("Drop shadow", [shadowCheck, sizeLbl, shadowSizeControl, opacityRow, angleRow, shadowDirections],
                                fold: "shadow")
        stack.addArrangedSubview(shadowSection)

        pixelSlider.target = self
        pixelSlider.action = #selector(pixelChanged(_:))
        pixelSlider.isContinuous = true
        pixelSlider.trackFillColor = Theme.green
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
        let apply = ThemedButton(title: "Apply Crop", symbol: "checkmark", target: self, action: #selector(applyCrop(_:)))
        let cancel = ThemedButton(title: "Cancel", target: self, action: #selector(cancelCrop(_:)))
        let cropButtons = NSStackView(views: [apply, cancel])
        cropButtons.spacing = 8
        cropSection = section("Crop", [cropTip, cropButtons])
        stack.addArrangedSubview(cropSection)

        let del = ThemedButton(title: "Delete", symbol: "trash", target: self, action: #selector(deleteSelection(_:)))
        let front = ThemedButton(title: "Bring to Front", symbol: "square.3.layers.3d.top.filled", target: self,
                                 action: #selector(bringToFront(_:)))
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
        toolGrid.selectedSegment = t.rawValue
        toolName.stringValue = t.name
    }

    /// Marks Resize while its dialog is open, then goes back to the current tool.
    func setResizing(_ on: Bool) {
        toolGrid.selectedSegment = on ? Tool.allCases.count : tool.rawValue
        toolName.stringValue = on ? "Resize" : tool.name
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
        if let s = a as? SpotlightAnnotation { style.spotlightDim = s.dim; style.spotlightBlur = s.blur; style.spotlightRounding = s.rounding
            style.spotlightLine = s.showsLine; style.spotlightColor = s.color }
        if let sh = a as? ShapeAnnotation {
            style.shapeFilled = sh.filled
            style.shapeLine = sh.lineType
            if sh.kind == .rounded { style.shapeRounding = sh.rounding }
        }
        if let sy = a as? SymbolAnnotation {
            style.symbolName = sy.name
            style.symbolSize = sy.sizeLevel
            // Show the group it is in, unless the open one has it too.
            let groups = SymbolLibrary.groups, open = symbolGroupControl.selectedSegment
            if !groups[open].names.contains(sy.name), let i = groups.firstIndex(where: { $0.names.contains(sy.name) }) {
                showSymbolGroup(i)
            }
        }
        if let b = a as? BulletAnnotation {
            style.bulletNumber = b.number
            style.bulletColor = b.numberColor
            style.bulletSize = b.sizeLevel
        }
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
        showLayer(dim: style.spotlightDim, blur: style.spotlightBlur)
        cornerSlider.doubleValue = Double(style.spotlightRounding * 100)
        shapeCornerSlider.doubleValue = Double(style.shapeRounding * 100)
        fillSwitch.state = style.shapeFilled ? .on : .off
        lineTypeControl.selectedSegment = style.shapeLine.rawValue
        syncCornerLabels()
        lineCheck.state = style.spotlightLine ? .on : .off
        lineColorGrid.select(color: style.spotlightColor)
        lineColorWell.color = style.spotlightColor
        syncBulletNumber()
        bulletSizeControl.selectedSegment = style.bulletSize ?? -1
        symbolSizeControl.selectedSegment = style.symbolSize ?? -1
        syncSymbolGrids()
        bulletColorGrid.select(color: style.bulletColor)
        bulletColorWell.color = style.bulletColor
        shadowCheck.state = style.shadowEnabled ? .on : .off
        shadowSizeControl.selectedSegment = style.shadowLevel
        shadowOpacitySlider.doubleValue = Double(style.shadowOpacity * 100)
        shadowOpacityLabel.stringValue = "\(Int((style.shadowOpacity * 100).rounded()))%"
        syncAngleControls()
    }

    private func showSymbolGroup(_ i: Int) {
        symbolGroupControl.selectedSegment = i
        for (k, grid) in symbolGrids.enumerated() { grid.isHidden = k != i }
        syncSymbolGrids()
    }

    private func syncSymbolGrids() {
        for (group, grid) in zip(SymbolLibrary.groups, symbolGrids) {
            grid.selectedSegment = group.names.firstIndex(of: style.symbolName) ?? -1
        }
    }

    private func symbolPicked(_ name: String) {
        style.symbolName = name
        syncSymbolGrids()
        delegate?.inspector(self, didChange: .symbolName)
    }

    private func syncBulletNumber() {
        bulletStepper.integerValue = style.bulletNumber
        if bulletField.currentEditor() == nil { bulletField.stringValue = "\(style.bulletNumber)" }
    }

    /// With no bullet selected, the number field sets what the next bullet gets.
    func showNextBullet(_ n: Int) {
        style.bulletNumber = n
        syncBulletNumber()
    }

    /// Keeps the sliders on the image's actual grey layer and blur, also after undo.
    func showLayer(dim: CGFloat, blur: CGFloat) {
        style.spotlightDim = dim
        style.spotlightBlur = blur
        for (slider, label, value) in [(dimSlider, dimLabel, dim), (blurSlider, blurLabel, blur)] {
            let n = Int((value * 100).rounded())
            slider.integerValue = n
            label.stringValue = n == 0 ? "Off" : "\(n)%"
        }
    }

    private func setBulletNumber(_ n: Int) {
        style.bulletNumber = n
        syncBulletNumber()
        delegate?.inspector(self, didChange: .bulletNumber)
    }

    private func setBulletColor(_ c: NSColor) {
        style.bulletColor = c
        bulletColorWell.color = c
        bulletColorGrid.select(color: c)
        delegate?.inspector(self, didChange: .bulletColor)
    }

    @objc private func bulletStepped(_ sender: NSStepper) {
        // Finish typing first, so the field shows the new value.
        if bulletField.currentEditor() != nil { window?.makeFirstResponder(nil) }
        setBulletNumber(sender.integerValue)
    }

    @objc private func bulletWellChanged(_ sender: NSColorWell) { setBulletColor(sender.color) }

    /// Applies the number while it is typed; anything outside 1–99 is ignored.
    func controlTextDidChange(_ n: Notification) {
        guard let f = n.object as? NSTextField, f === bulletField,
              let v = Int(f.stringValue.trimmingCharacters(in: .whitespaces)), BulletAnnotation.range.contains(v) else { return }
        setBulletNumber(v)
    }

    func controlTextDidEndEditing(_ n: Notification) {
        guard let f = n.object as? NSTextField, f === bulletField else { return }
        f.stringValue = "\(style.bulletNumber)"
    }

    private func syncCornerLabels() {
        for (label, rounding) in [(cornerLabel, style.spotlightRounding), (shapeCornerLabel, style.shapeRounding)] {
            let n = Int((rounding * 100).rounded())
            label.stringValue = n == 0 ? "Sharp" : "\(n)%"
        }
    }

    @objc private func shapeCornerChanged(_ sender: NSSlider) {
        style.shapeRounding = CGFloat(sender.doubleValue.rounded() / 100)
        syncCornerLabels()
        delegate?.inspector(self, didChange: .shapeRounding)
    }

    @objc private func fillToggled(_ sender: NSButton) {
        style.shapeFilled = sender.state == .on
        lineTypeSection.isHidden = style.shapeFilled   // a filled shape has no visible line
        delegate?.inspector(self, didChange: .shapeFilled)
    }

    @objc private func cornerChanged(_ sender: NSSlider) {
        style.spotlightRounding = CGFloat(sender.doubleValue.rounded() / 100)
        syncCornerLabels()
        delegate?.inspector(self, didChange: .spotlightRounding)
    }

    @objc private func lineToggled(_ sender: NSButton) {
        style.spotlightLine = sender.state == .on
        syncLineOptions()
        delegate?.inspector(self, didChange: .spotlightLine)
    }

    /// Colour and thickness only matter while the line is shown.
    private func syncLineOptions() {
        lineColorGrid.isHidden = !style.spotlightLine
        lineColorRow.isHidden = !style.spotlightLine
        widthSection.isHidden = !style.spotlightLine
    }

    private func setLineColor(_ c: NSColor) {
        style.spotlightColor = c
        lineColorWell.color = c
        lineColorGrid.select(color: c)
        delegate?.inspector(self, didChange: .spotlightColor)
    }

    @objc private func lineWellChanged(_ sender: NSColorWell) { setLineColor(sender.color) }

    @objc private func dimChanged(_ sender: NSSlider) {
        showLayer(dim: CGFloat(sender.doubleValue.rounded() / 100), blur: style.spotlightBlur)
        delegate?.inspector(self, didChange: .spotlightDim)
    }

    @objc private func blurChanged(_ sender: NSSlider) {
        showLayer(dim: style.spotlightDim, blur: CGFloat(sender.doubleValue.rounded() / 100))
        delegate?.inspector(self, didChange: .spotlightBlur)
    }

    /// The circular slider's 0 is at 12 o'clock going clockwise, while angles here start at 3 o'clock.
    private func syncAngleControls() {
        let a = style.shadowAngle
        shadowAngleDial.doubleValue = Double((a + 90).truncatingRemainder(dividingBy: 360))
        shadowAngleField.integerValue = Int(a.rounded())
        shadowDirections.selectedSegment = InspectorView.directionAngles.firstIndex(of: a.rounded()) ?? -1
        updateShadowSummary()
    }

    /// Shown next to the Drop shadow header, so the setting is visible when the section is folded.
    private func updateShadowSummary() {
        shadowSection?.header.summary.stringValue = style.shadowEnabled ? "On · \(Int(style.shadowAngle.rounded()))°" : "Off"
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



    func setUndoState(canUndo: Bool, canRedo: Bool) {
        actionButtons[.undo]?.isEnabled = canUndo
        actionButtons[.redo]?.isEnabled = canRedo
    }

    private func makeActionButton(_ a: InspectorAction, width: CGFloat) -> ThemedButton {
        let b = ThemedButton(title: a.title, symbol: a.symbol, target: self, action: #selector(actionPressed(_:)))
        b.tag = a.rawValue
        b.toolTip = a.tip
        b.widthAnchor.constraint(equalToConstant: width).isActive = true
        actionButtons[a] = b
        return b
    }

    @objc private func actionPressed(_ sender: NSButton) {
        if let a = InspectorAction(rawValue: sender.tag) { delegate?.inspector(self, perform: a) }
    }

    private func arrowHeadPicked(_ i: Int) {
        style.arrowHead = i
        delegate?.inspector(self, didChange: .arrowHead)
    }

    private func shadowSizePicked(_ i: Int) {
        style.shadowLevel = i
        if !style.shadowEnabled { style.shadowEnabled = true; shadowCheck.state = .on }
        updateShadowSummary()
        delegate?.inspector(self, didChange: .shadow)
    }

    @objc private func shadowChanged(_ sender: Any?) {
        if let sl = sender as? NSSlider, sl === shadowOpacitySlider {
            style.shadowOpacity = CGFloat(sl.doubleValue.rounded() / 100)
            if !style.shadowEnabled { style.shadowEnabled = true; shadowCheck.state = .on }
        } else {
            style.shadowEnabled = shadowCheck.state == .on
        }
        shadowOpacityLabel.stringValue = "\(Int((style.shadowOpacity * 100).rounded()))%"
        updateShadowSummary()
        delegate?.inspector(self, didChange: .shadow)
    }

    func updateVisibility(selection: Annotation?) {
        var showWidth = false, showColor = false, showOutline = false, showText = false, showPixel = false
        var showArrow = false, showShadow = false, showSpotlight = false, showBullet = false
        var showFill = false, showShapeCorners = false, showSymbol = false
        if let a = selection, tool != .crop {
            showWidth = a.usesWidth
            showColor = a.usesColor
            showOutline = a.supportsOutline
            showText = a is TextAnnotation
            showPixel = a is PixelateAnnotation
            showArrow = a is ArrowAnnotation
            showShadow = a.supportsShadow
            showSpotlight = a is SpotlightAnnotation
            showBullet = a is BulletAnnotation
            showFill = a is ShapeAnnotation
            showSymbol = a is SymbolAnnotation
            showShapeCorners = (a as? ShapeAnnotation)?.kind == .rounded
        } else {
            switch tool {
            case .pen, .line, .highlighter, .highlightLine, .rectangle, .roundedRect, .ellipse:
                showWidth = true; showColor = true; showShadow = true
                showOutline = tool != .highlighter && tool != .highlightLine
                showFill = ShapeKind.allCases.contains { $0.tool == tool }
                showShapeCorners = tool == .roundedRect
            case .arrow:
                showWidth = true; showColor = true; showOutline = true; showArrow = true; showShadow = true
            case .text:
                showColor = true; showOutline = true; showText = true; showShadow = true
            case .pixelate:
                showPixel = true
            case .spotlight:
                showWidth = true; showSpotlight = true
            case .bullet:
                showColor = true; showOutline = true; showShadow = true; showBullet = true
            case .symbol:
                showColor = true; showShadow = true; showSymbol = true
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
        spotlightSection.isHidden = !showSpotlight
        blurSection.isHidden = !showSpotlight
        cornerSection.isHidden = !showSpotlight
        lineSection.isHidden = !showSpotlight
        fillSection.isHidden = !showFill
        lineTypeSection.isHidden = !showFill || style.shapeFilled
        shapeCornerSection.isHidden = !showShapeCorners
        if showSpotlight { syncLineOptions() }
        bulletSection.isHidden = !showBullet
        symbolSection.isHidden = !showSymbol
        bulletLabel.stringValue = selection is BulletAnnotation ? "Number:" : "Next number:"
        shadowSection.isHidden = !showShadow
        cropSection.isHidden = tool != .crop
        selectionSection.isHidden = selection == nil || tool == .crop
    }

    // MARK: Actions

    private func toolPicked(_ idx: Int) {
        guard let t = Tool(rawValue: idx) else {
            setResizing(false)   // the editor marks Resize for as long as its dialog is open
            delegate?.inspector(self, perform: .resize)
            return
        }
        setTool(t)
        delegate?.inspector(self, didSelect: t)
    }

    private func widthPicked(_ i: Int) {
        style.widthLevel = i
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

    private func outlineWidthPicked(_ i: Int) {
        style.outlineLevel = i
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
