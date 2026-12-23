import AppKit

/// MacGrabber's dark look: near-black panels with mint-green, softly rounded controls.
enum Theme {
    static func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    static let green = rgb(0x3EE59B)
    static let greenTint = rgb(0x3EE59B, 0.12)
    static let greenTintPressed = rgb(0x3EE59B, 0.24)
    static let greenTintHover = rgb(0x3EE59B, 0.18)
    static let panel = rgb(0x0B0E12)          // inspector and window background
    static let titlebar = rgb(0x14181E)
    static let canvasBackground = rgb(0x06080A) // around the image
    static let line = rgb(0x262B33)           // hairlines and control borders
    static let well = rgb(0x11151A)           // background of option bars
    static let ink = rgb(0xE7EAEE)
    static let muted = rgb(0x7D8590)
    static let disabledInk = rgb(0x4A515B)

    static let buttonRadius: CGFloat = 7
    static let barRadius: CGFloat = 8
    static let segmentRadius: CGFloat = 6
    static let swatchRadius: CGFloat = 5

    /// Applied at launch: every window, panel, alert and menu is dark.
    static func applyAppearance() {
        NSApp.appearance = NSAppearance(named: .darkAqua)
    }
}

extension NSImage {
    /// A copy drawn in a single colour (for template images and SF Symbols).
    func tinted(_ color: NSColor) -> NSImage {
        let img = NSImage(size: size, flipped: false) { r in
            self.draw(in: r)
            color.set()
            r.fill(using: .sourceAtop)
            return true
        }
        img.isTemplate = false
        return img
    }
}

/// Draws an image and/or a title centred in a rect.
private func drawContent(image: NSImage?, title: String?, font: NSFont, color: NSColor, in rect: NSRect, gap: CGFloat = 6) {
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
    let text = title.map { NSAttributedString(string: $0, attributes: attrs) }
    let ts = text?.size() ?? .zero
    let iSize = image?.size ?? .zero
    let total = iSize.width + ts.width + (image != nil && text != nil ? gap : 0)
    var x = rect.midX - total / 2
    if let img = image {
        let r = NSRect(x: x.rounded(), y: (rect.midY - iSize.height / 2).rounded(), width: iSize.width, height: iSize.height)
        img.tinted(color).draw(in: r)
        x += iSize.width + (text != nil ? gap : 0)
    }
    if let t = text {
        t.draw(at: NSPoint(x: x.rounded(), y: (rect.midY - ts.height / 2).rounded()))
    }
}

// MARK: - Button

/// A green-outlined button with a faint green fill; grey when disabled.
final class ThemedButton: NSButton {
    private var hovering = false { didSet { needsDisplay = true } }
    private let height: CGFloat

    init(title: String, symbol: String? = nil, height: CGFloat = 36, target: AnyObject?, action: Selector?) {
        self.height = height
        super.init(frame: .zero)
        self.title = title
        self.target = target
        self.action = action
        if let s = symbol {
            image = NSImage(systemSymbolName: s, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        }
        isBordered = false
        setButtonType(.momentaryPushIn)
        focusRingType = .none
        translatesAutoresizingMaskIntoConstraints = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isEnabled: Bool { didSet { needsDisplay = true } }

    /// AppKit's own insets depend on the icon, which gave every button a slightly different height.
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsetsZero }

    override var intrinsicContentSize: NSSize {
        let w = NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold)]).size().width
        return NSSize(width: ceil(w + (image != nil ? 20 : 0) + 28), height: height)
    }

    override func updateTrackingAreas() {
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 0.75, dy: 0.75)
        let path = NSBezierPath(roundedRect: r, xRadius: Theme.buttonRadius, yRadius: Theme.buttonRadius)
        path.lineWidth = 1.5
        let ink: NSColor
        if isEnabled {
            (isHighlighted ? Theme.greenTintPressed : hovering ? Theme.greenTintHover : Theme.greenTint).setFill()
            Theme.green.setStroke()
            ink = Theme.green
        } else {
            Theme.well.setFill()
            Theme.line.setStroke()
            ink = Theme.disabledInk
        }
        path.fill()
        path.stroke()
        drawContent(image: image, title: title, font: .systemFont(ofSize: 12, weight: .semibold), color: ink, in: bounds)
    }
}

// MARK: - Checkbox

/// A checkbox with a green box when on.
final class ThemedCheckbox: NSButton {
    init(title: String) {
        super.init(frame: .zero)
        self.title = title
        setButtonType(.switch)
        isBordered = false
        focusRingType = .none
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isEnabled: Bool { didSet { needsDisplay = true } }

    private var font12: NSFont { .systemFont(ofSize: 12.5) }

    override var intrinsicContentSize: NSSize {
        let w = NSAttributedString(string: title, attributes: [.font: font12]).size().width
        return NSSize(width: ceil(16 + 7 + w + 2), height: 20)
    }

    override func draw(_ dirtyRect: NSRect) {
        let box = NSRect(x: 1, y: (bounds.height - 15) / 2, width: 15, height: 15)
        let p = NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4)
        if state == .on {
            (isEnabled ? Theme.green : Theme.disabledInk).setFill()
            p.fill()
            let check = NSBezierPath()
            // Buttons draw top-down (flipped), so "down" is +y here.
            let down: CGFloat = isFlipped ? 1 : -1
            check.move(to: NSPoint(x: box.minX + 3.5, y: box.midY))
            check.line(to: NSPoint(x: box.minX + 6.5, y: box.midY + down * 3.8))
            check.line(to: NSPoint(x: box.maxX - 3.2, y: box.midY - down * 4))
            check.lineWidth = 2
            check.lineCapStyle = .round
            check.lineJoinStyle = .round
            Theme.panel.setStroke()
            check.stroke()
        } else {
            (isHighlighted ? Theme.greenTint : Theme.well).setFill()
            p.fill()
            p.lineWidth = 1.2
            Theme.muted.setStroke()
            p.stroke()
        }
        let attrs: [NSAttributedString.Key: Any] = [.font: font12, .foregroundColor: isEnabled ? Theme.ink : Theme.disabledInk]
        let s = NSAttributedString(string: title, attributes: attrs)
        s.draw(at: NSPoint(x: box.maxX + 7, y: (bounds.height - s.size().height) / 2))
    }
}

/// An on/off switch with a label, green when on.
final class ThemedSwitch: NSButton {
    private static let track = NSSize(width: 34, height: 19)

    init(title: String) {
        super.init(frame: .zero)
        self.title = title
        setButtonType(.switch)
        isBordered = false
        focusRingType = .none
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var label: NSAttributedString {
        NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 12.5),
                                                       .foregroundColor: isEnabled ? Theme.ink : Theme.disabledInk])
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: ceil(ThemedSwitch.track.width + 2 + 8 + label.size().width + 2), height: 22)
    }

    override func draw(_ dirtyRect: NSRect) {
        let t = ThemedSwitch.track
        let track = NSRect(x: 1, y: (bounds.height - t.height) / 2, width: t.width, height: t.height)
        let p = NSBezierPath(roundedRect: track, xRadius: t.height / 2, yRadius: t.height / 2)
        let on = state == .on
        (on ? (isEnabled ? Theme.green : Theme.disabledInk) : (isHighlighted ? Theme.greenTint : Theme.well)).setFill()
        p.fill()
        if !on {
            p.lineWidth = 1.2
            Theme.muted.setStroke()
            p.stroke()
        }
        let d = t.height - 6
        (on ? Theme.panel : Theme.muted).setFill()
        NSBezierPath(ovalIn: NSRect(x: on ? track.maxX - d - 3 : track.minX + 3, y: track.midY - d / 2, width: d, height: d)).fill()
        label.draw(at: NSPoint(x: track.maxX + 8, y: (bounds.height - label.size().height) / 2))
    }
}

// MARK: - Segments

/// A row (or grid) of choices in a dark bar; the chosen one gets a green outline.
final class ThemedSegments: NSView {
    enum Item {
        case image(NSImage)
        case label(String)
    }

    private let items: [Item]
    private let columns: Int
    private let cell: NSSize
    private let gap: CGFloat
    private let pad: CGFloat
    private let radius: CGFloat
    private let selRadius: CGFloat
    private var hover = -1 { didSet { if hover != oldValue { needsDisplay = true } } }

    var selectedSegment = -1 { didSet { needsDisplay = true } }
    var onSelect: ((Int) -> Void)?

    init(items: [Item], columns: Int? = nil, cell: NSSize, gap: CGFloat = 2, pad: CGFloat = 2,
         radius: CGFloat = Theme.barRadius, selectedRadius: CGFloat = Theme.segmentRadius, tips: [String]? = nil) {
        self.items = items
        self.columns = columns ?? items.count
        self.cell = cell
        self.gap = gap
        self.pad = pad
        self.radius = radius
        self.selRadius = selectedRadius
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
        if let tips = tips {
            for (i, t) in tips.enumerated() where i < items.count {
                addToolTip(rect(for: i), owner: t as NSString, userData: nil)
            }
        }
        setAccessibilityRole(.radioGroup)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    private var rows: Int { (items.count + columns - 1) / columns }

    override var intrinsicContentSize: NSSize {
        NSSize(width: CGFloat(columns) * cell.width + CGFloat(columns - 1) * gap + 2 * pad,
               height: CGFloat(rows) * cell.height + CGFloat(rows - 1) * gap + 2 * pad)
    }

    private func rect(for i: Int) -> NSRect {
        let c = i % columns, r = i / columns
        return NSRect(x: pad + CGFloat(c) * (cell.width + gap), y: pad + CGFloat(r) * (cell.height + gap),
                      width: cell.width, height: cell.height)
    }

    private func index(at p: NSPoint) -> Int {
        for i in items.indices where rect(for: i).insetBy(dx: -gap / 2, dy: -gap / 2).contains(p) { return i }
        return -1
    }

    override func updateTrackingAreas() {
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseMoved(with event: NSEvent) { hover = index(at: convert(event.locationInWindow, from: nil)) }
    override func mouseExited(with event: NSEvent) { hover = -1 }

    override func mouseDown(with event: NSEvent) {
        let i = index(at: convert(event.locationInWindow, from: nil))
        guard i >= 0 else { return }
        selectedSegment = i
        onSelect?(i)
    }

    override func draw(_ dirtyRect: NSRect) {
        let bg = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
        Theme.well.setFill()
        bg.fill()
        Theme.line.setStroke()
        bg.lineWidth = 1
        bg.stroke()

        for (i, item) in items.enumerated() {
            let r = rect(for: i)
            let selected = i == selectedSegment
            if selected {
                let p = NSBezierPath(roundedRect: r.insetBy(dx: 0.75, dy: 0.75), xRadius: selRadius, yRadius: selRadius)
                Theme.greenTint.setFill()
                p.fill()
                p.lineWidth = 1.5
                Theme.green.setStroke()
                p.stroke()
            } else if i == hover {
                Theme.rgb(0xFFFFFF, 0.06).setFill()
                NSBezierPath(roundedRect: r, xRadius: selRadius, yRadius: selRadius).fill()
            }
            let color = selected ? Theme.green : (i == hover ? Theme.ink : Theme.muted)
            switch item {
            case .image(let img):
                drawContent(image: img, title: nil, font: .systemFont(ofSize: 12), color: color, in: r)
            case .label(let s):
                drawContent(image: nil, title: s, font: .systemFont(ofSize: 11.5, weight: selected ? .semibold : .regular),
                            color: color, in: r)
            }
        }
    }
}

// MARK: - Sections

/// The small upper-case header of a panel section. Collapsible headers show a chevron and,
/// optionally, a short summary (such as "On · 45°") that stays visible when folded.
final class SectionHeader: NSView {
    let summary = NSTextField(labelWithString: "")
    private let chevron = NSImageView()
    var onClick: (() -> Void)?
    var collapsible: Bool

    init(title: String, collapsible: Bool) {
        self.collapsible = collapsible
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        let label = NSTextField(labelWithAttributedString: NSAttributedString(string: title.uppercased(), attributes: [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: Theme.muted,
            .kern: 0.8,
        ]))
        summary.font = .systemFont(ofSize: 11, weight: .medium)
        summary.textColor = Theme.green
        chevron.isHidden = !collapsible
        for v in [label, summary, chevron] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 22),
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevron.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            chevron.centerYAnchor.constraint(equalTo: centerYAnchor),
            summary.trailingAnchor.constraint(equalTo: collapsible ? chevron.leadingAnchor : trailingAnchor, constant: collapsible ? -8 : 0),
            summary.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        if collapsible {
            setAccessibilityRole(.disclosureTriangle)
            setAccessibilityLabel(title)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setCollapsed(_ c: Bool) {
        // Points down when open, right when folded.
        chevron.image = NSImage(systemSymbolName: c ? "chevron.right" : "chevron.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .semibold))?.tinted(Theme.muted)
        setAccessibilityExpanded(!c)
    }

    override func resetCursorRects() {
        if collapsible { addCursorRect(bounds, cursor: .pointingHand) }
    }

    override func mouseDown(with event: NSEvent) {
        if collapsible { onClick?() }
    }
}

/// A titled panel section; when given an id it can be folded and remembers that state.
final class PanelSection: NSStackView {
    let header: SectionHeader
    let body: NSStackView
    private let foldKey: String?

    init(title: String, views: [NSView], spacing: CGFloat = 7, width: CGFloat, foldID: String? = nil) {
        header = SectionHeader(title: title, collapsible: foldID != nil)
        body = NSStackView(views: views)
        body.orientation = .vertical
        body.alignment = .leading
        body.spacing = spacing
        foldKey = foldID.map { "panelFolded.\($0)" }
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        self.spacing = 6
        addArrangedSubview(header)
        addArrangedSubview(body)
        header.widthAnchor.constraint(equalToConstant: width).isActive = true
        header.onClick = { [weak self] in self?.toggle() }
        setCollapsed(isCollapsed, animated: false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var isCollapsed: Bool {
        guard let k = foldKey else { return false }
        return UserDefaults.standard.bool(forKey: k)
    }

    private func toggle() { setCollapsed(!body.isHidden, animated: true) }

    func setCollapsed(_ c: Bool, animated: Bool) {
        if let k = foldKey { UserDefaults.standard.set(c, forKey: k) }
        header.setCollapsed(c)
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.15
                ctx.allowsImplicitAnimation = true
                body.isHidden = c
                window?.layoutIfNeeded()
            }
        } else {
            body.isHidden = c
        }
    }
}
