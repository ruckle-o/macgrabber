import AppKit
import Carbon.HIToolbox

// MARK: - Quick-save settings

enum QuickSaveMode: Int, CaseIterable {
    case entireScreen, region, window, activeWindow   // the raw value is stored, so add new ones last

    var title: String {
        switch self {
        case .entireScreen: return "Entire screen (all displays)"
        case .region: return "Region (drag to select)"
        case .window: return "Window (click to pick)"
        case .activeWindow: return "Active window (no clicking)"
        }
    }
}

/// A global keyboard shortcut: Carbon key code + Carbon modifier flags, plus a display key.
struct Shortcut: Equatable {
    var keyCode: Int
    var modifiers: Int
    var key: String

    static let defaultQuickSave = Shortcut(keyCode: kVK_ANSI_D, modifiers: cmdKey | optionKey | controlKey, key: "D")

    /// MacGrabber's built-in capture shortcuts, which the quick-save shortcut must not reuse.
    static let reserved: [Shortcut] = [
        Shortcut(keyCode: kVK_ANSI_3, modifiers: cmdKey | optionKey | controlKey, key: "3"),
        Shortcut(keyCode: kVK_ANSI_4, modifiers: cmdKey | optionKey | controlKey, key: "4"),
        Shortcut(keyCode: kVK_ANSI_5, modifiers: cmdKey | optionKey | controlKey, key: "5"),
        Shortcut(keyCode: kVK_ANSI_T, modifiers: cmdKey | optionKey | controlKey, key: "T"),
    ]

    var display: String {
        var s = ""
        if modifiers & controlKey != 0 { s += "⌃" }
        if modifiers & optionKey != 0 { s += "⌥" }
        if modifiers & shiftKey != 0 { s += "⇧" }
        if modifiers & cmdKey != 0 { s += "⌘" }
        return s + key
    }

    func conflicts(with other: Shortcut) -> Bool { keyCode == other.keyCode && modifiers == other.modifiers }

    /// Builds a shortcut from a key press; nil unless it includes ⌘, ⌃ or ⌥.
    init?(event: NSEvent) {
        let f = event.modifierFlags
        var m = 0
        if f.contains(.command) { m |= cmdKey }
        if f.contains(.option) { m |= optionKey }
        if f.contains(.control) { m |= controlKey }
        if f.contains(.shift) { m |= shiftKey }
        guard m & (cmdKey | optionKey | controlKey) != 0 else { return nil }
        keyCode = Int(event.keyCode)
        modifiers = m
        key = Shortcut.keyName(event)
    }

    init(keyCode: Int, modifiers: Int, key: String) {
        self.keyCode = keyCode; self.modifiers = modifiers; self.key = key
    }

    private static func keyName(_ e: NSEvent) -> String {
        switch Int(e.keyCode) {
        case kVK_Space: return "Space"
        case kVK_Return: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_F1: return "F1"; case kVK_F2: return "F2"; case kVK_F3: return "F3"; case kVK_F4: return "F4"
        case kVK_F5: return "F5"; case kVK_F6: return "F6"; case kVK_F7: return "F7"; case kVK_F8: return "F8"
        case kVK_F9: return "F9"; case kVK_F10: return "F10"; case kVK_F11: return "F11"; case kVK_F12: return "F12"
        default:
            let c = (e.charactersIgnoringModifiers ?? "?").uppercased()
            return c.isEmpty ? "?" : c
        }
    }
}

enum Settings {
    private static var d: UserDefaults { .standard }

    static var defaultFolder: URL {
        FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("MacGrabber", isDirectory: true)
    }

    static var quickSaveFolder: URL {
        get { d.string(forKey: "quickSaveFolder").map { URL(fileURLWithPath: $0, isDirectory: true) } ?? defaultFolder }
        set { d.set(newValue.path, forKey: "quickSaveFolder") }
    }

    static var quickSaveFormat: ExportFormat {
        get { ExportFormat(rawValue: d.object(forKey: "quickSaveFormat") as? Int ?? ExportFormat.png.rawValue) ?? .png }
        set { d.set(newValue.rawValue, forKey: "quickSaveFormat") }
    }

    /// 0.1 … 1.0
    static var quickSaveQuality: CGFloat {
        get { CGFloat(d.object(forKey: "quickSaveQuality") as? Double ?? 0.9) }
        set { d.set(Double(newValue), forKey: "quickSaveQuality") }
    }

    static var quickSaveMode: QuickSaveMode {
        get { QuickSaveMode(rawValue: d.integer(forKey: "quickSaveMode")) ?? .entireScreen }
        set { d.set(newValue.rawValue, forKey: "quickSaveMode") }
    }

    static var quickSaveSound: Bool {
        get { d.object(forKey: "quickSaveSound") as? Bool ?? true }
        set { d.set(newValue, forKey: "quickSaveSound") }
    }

    static var watermarkEnabled: Bool {
        get { d.bool(forKey: "watermarkEnabled") }
        set { d.set(newValue, forKey: "watermarkEnabled") }
    }

    /// Bitmask of Watermark.Corners; default lower right.
    static var watermarkCorners: Int {
        get { d.object(forKey: "watermarkCorners") as? Int ?? Watermark.Corners.bottomRight.rawValue }
        set { d.set(newValue, forKey: "watermarkCorners") }
    }

    /// Distance from the image edges, in image pixels.
    static var watermarkPadding: Int {
        get { d.object(forKey: "watermarkPadding") as? Int ?? 20 }
        set { d.set(newValue, forKey: "watermarkPadding") }
    }

    /// Ask GitHub for a newer release at launch and every 24 hours.
    static var checkForUpdates: Bool {
        get { d.object(forKey: "checkForUpdates") as? Bool ?? true }
        set { d.set(newValue, forKey: "checkForUpdates") }
    }

    /// true = the colour MG logo in the menu bar; false = the plain one-colour symbol.
    static var colourMenuBarIcon: Bool {
        get { d.object(forKey: "colourMenuBarIcon") as? Bool ?? true }
        set { d.set(newValue, forKey: "colourMenuBarIcon") }
    }

    /// nil = shortcut switched off.
    static var quickSaveShortcut: Shortcut? {
        get {
            if d.bool(forKey: "quickSaveShortcutOff") { return nil }
            guard let code = d.object(forKey: "quickSaveKeyCode") as? Int,
                  let mods = d.object(forKey: "quickSaveModifiers") as? Int,
                  let key = d.string(forKey: "quickSaveKey") else { return .defaultQuickSave }
            return Shortcut(keyCode: code, modifiers: mods, key: key)
        }
        set {
            if let s = newValue {
                d.set(false, forKey: "quickSaveShortcutOff")
                d.set(s.keyCode, forKey: "quickSaveKeyCode")
                d.set(s.modifiers, forKey: "quickSaveModifiers")
                d.set(s.key, forKey: "quickSaveKey")
            } else {
                d.set(true, forKey: "quickSaveShortcutOff")
            }
        }
    }
}

extension ExportFormat {
    /// File extension used for quick-save names (.jpg rather than .jpeg).
    var fileExtension: String {
        switch self {
        case .png: return "png"
        case .jpeg: return "jpg"
        case .gif: return "gif"
        case .pdf: return "pdf"
        case .tiff: return "tiff"
        case .heic: return "heic"
        }
    }
}

// MARK: - Quick-save file naming

enum QuickSave {
    /// "MacGrabber_2026-12-17_0001.jpg". The number continues from the highest
    /// MacGrabber_<date>_<number> file already in the folder (any date, any format),
    /// so nothing is ever overwritten and numbering never goes backwards.
    static func nextURL(in folder: URL, format: ExportFormat, date: Date = Date()) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        var highest = 0
        for name in names {
            if let n = sequenceNumber(of: name) { highest = max(highest, n) }
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let day = f.string(from: date)
        var n = highest + 1
        while true {
            let url = folder.appendingPathComponent(
                String(format: "MacGrabber_%@_%04d.%@", day, n, format.fileExtension))
            if !FileManager.default.fileExists(atPath: url.path) { return url }
            n += 1
        }
    }

    /// The trailing number of "MacGrabber_<anything>_<digits>.<ext>", or nil.
    static func sequenceNumber(of name: String) -> Int? {
        guard name.hasPrefix("MacGrabber_") else { return nil }
        let stem = (name as NSString).deletingPathExtension
        guard let last = stem.split(separator: "_").last, last.count >= 4, last.allSatisfy(\.isNumber) else { return nil }
        return Int(last)
    }
}

// MARK: - Shortcut recorder

/// Click, then press a key combination (must include ⌘, ⌃ or ⌥). Esc cancels; Delete clears.
final class ShortcutField: NSButton {
    var shortcut: Shortcut? { didSet { refresh() } }
    var onChange: ((Shortcut?) -> Void)?
    var validate: ((Shortcut) -> String?)?   // returns an error message to reject
    private var recording = false { didSet { refresh(); needsDisplay = true } }

    init() {
        super.init(frame: .zero)
        isBordered = false
        setButtonType(.momentaryPushIn)
        focusRingType = .none
        target = self
        action = #selector(startRecording)
        widthAnchor.constraint(equalToConstant: 160).isActive = true
        heightAnchor.constraint(equalToConstant: 26).isActive = true
        refresh()
    }

    override func draw(_ dirtyRect: NSRect) {
        let p = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75), xRadius: Theme.buttonRadius, yRadius: Theme.buttonRadius)
        p.lineWidth = 1.5
        (recording ? Theme.greenTint : Theme.well).setFill()
        (recording ? Theme.green : Theme.line).setStroke()
        p.fill()
        p.stroke()
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: shortcut == nil && !recording ? .regular : .semibold),
            .foregroundColor: recording ? Theme.green : (shortcut == nil ? Theme.muted : Theme.ink),
        ]
        let t = NSAttributedString(string: title, attributes: attrs)
        let sz = t.size()
        t.draw(at: NSPoint(x: (bounds.width - sz.width) / 2, y: (bounds.height - sz.height) / 2))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var acceptsFirstResponder: Bool { true }

    private func refresh() {
        if recording {
            title = "Type shortcut…"
        } else {
            title = shortcut?.display ?? "Click to set"
        }
    }

    @objc private func startRecording() {
        recording = true
        window?.makeFirstResponder(self)
    }

    override func resignFirstResponder() -> Bool {
        recording = false
        return super.resignFirstResponder()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard recording else { return super.performKeyEquivalent(with: event) }
        keyDown(with: event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard recording else { super.keyDown(with: event); return }
        switch Int(event.keyCode) {
        case kVK_Escape:
            recording = false
            return
        case kVK_Delete, kVK_ForwardDelete:
            recording = false
            shortcut = nil
            onChange?(nil)
            return
        default:
            break
        }
        guard let s = Shortcut(event: event) else { NSSound.beep(); return }
        if let problem = validate?(s) {
            NSSound.beep()
            recording = false
            if let w = window {
                let a = NSAlert()
                a.messageText = "Can't use \(s.display)"
                a.informativeText = problem
                a.beginSheetModal(for: w, completionHandler: nil)
            }
            return
        }
        recording = false
        shortcut = s
        onChange?(s)
    }
}

// MARK: - Settings window

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let folderLabel = NSPathControl()
    private let formatPopup = NSPopUpButton()
    private let qualitySlider = NSSlider(value: 90, minValue: 10, maxValue: 100, target: nil, action: nil)
    private let qualityLabel = NSTextField(labelWithString: "")
    private let modePopup = NSPopUpButton()
    private let shortcutField = ShortcutField()
    private let shortcutStatus = NSTextField(wrappingLabelWithString: "")
    private let soundCheck = ThemedCheckbox(title: "Play a sound when a capture is saved")
    private let exampleLabel = NSTextField(labelWithString: "")

    private let wmCheck = ThemedCheckbox(title: "Stamp every capture with a watermark")
    private let wmPreview = NSImageView()
    private let wmInfo = NSTextField(labelWithString: "")
    private let wmChoose = ThemedButton(title: "Choose Image…", symbol: "photo", height: 30, target: nil, action: nil)
    private let wmRemove = ThemedButton(title: "Remove", symbol: "trash", height: 30, target: nil, action: nil)
    private var wmCornerChecks: [NSButton] = []
    private let wmPadding = NSTextField()
    private let wmStepper = NSStepper()
    private let iconPopup = NSPopUpButton()
    private let updateCheck = ThemedCheckbox(title: "Check for new versions every 24 hours")

    /// Called when update checking is switched on or off.
    var onUpdateCheckChange: (() -> Void)?

    /// Called when the menu bar icon style changes.
    var onMenuBarIconChange: (() -> Void)?

    /// Called when the shortcut changes; returns false if macOS refused to register it.
    var onShortcutChange: ((Shortcut?) -> Bool)?

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 360),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "MacGrabber Settings"
        window.backgroundColor = Theme.panel
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        build()
        load()
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func label(_ s: String) -> NSTextField {
        let l = NSTextField(labelWithString: s)
        l.alignment = .right
        return l
    }

    private func note(_ s: String) -> NSTextField {
        let l = NSTextField(wrappingLabelWithString: s)
        l.font = .systemFont(ofSize: 11)
        l.textColor = .secondaryLabelColor
        l.preferredMaxLayoutWidth = 360
        return l
    }

    private func build() {
        folderLabel.pathStyle = .standard
        folderLabel.isEditable = false
        folderLabel.widthAnchor.constraint(equalToConstant: 215).isActive = true
        let choose = ThemedButton(title: "Choose…", symbol: "folder", height: 30, target: self, action: #selector(chooseFolder(_:)))
        let reveal = ThemedButton(title: "Show", height: 30, target: self, action: #selector(revealFolder(_:)))
        let folderRow = NSStackView(views: [folderLabel, choose, reveal])
        folderRow.spacing = 6

        formatPopup.addItems(withTitles: ExportFormat.allCases.map { "\($0.title)  (.\($0.fileExtension))" })
        formatPopup.target = self
        formatPopup.action = #selector(formatChanged(_:))
        qualitySlider.target = self
        qualitySlider.action = #selector(qualityChanged(_:))
        qualitySlider.isContinuous = true
        qualitySlider.trackFillColor = Theme.green
        qualitySlider.widthAnchor.constraint(equalToConstant: 200).isActive = true
        qualityLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        let qualityRow = NSStackView(views: [qualitySlider, qualityLabel])

        modePopup.addItems(withTitles: QuickSaveMode.allCases.map { $0.title })
        modePopup.target = self
        modePopup.action = #selector(modeChanged(_:))

        shortcutField.onChange = { [weak self] s in self?.shortcutChanged(s) }
        shortcutField.validate = { s in
            Shortcut.reserved.contains { $0.conflicts(with: s) }
                ? "\(s.display) is already one of MacGrabber's capture shortcuts. Please choose another combination."
                : nil
        }
        let clear = ThemedButton(title: "Turn Off", height: 30, target: self, action: #selector(clearShortcut(_:)))
        let reset = ThemedButton(title: "Default", height: 30, target: self, action: #selector(resetShortcut(_:)))
        let shortcutRow = NSStackView(views: [shortcutField, clear, reset])
        shortcutRow.spacing = 6
        shortcutStatus.font = .systemFont(ofSize: 11)
        shortcutStatus.preferredMaxLayoutWidth = 360

        soundCheck.target = self
        soundCheck.action = #selector(soundChanged(_:))
        exampleLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        exampleLabel.textColor = .secondaryLabelColor

        let header = NSTextField(labelWithString: "Quick Save — capture straight to a folder, skipping the editor")
        header.font = .boldSystemFont(ofSize: 13)

        // Watermark
        wmCheck.target = self
        wmCheck.action = #selector(watermarkToggled(_:))
        wmPreview.imageScaling = .scaleProportionallyDown
        wmPreview.wantsLayer = true
        wmPreview.layer?.backgroundColor = NSColor.quaternaryLabelColor.cgColor
        wmPreview.layer?.cornerRadius = 6
        wmPreview.translatesAutoresizingMaskIntoConstraints = false
        wmPreview.widthAnchor.constraint(equalToConstant: 56).isActive = true
        wmPreview.heightAnchor.constraint(equalToConstant: 56).isActive = true
        wmChoose.target = self
        wmChoose.action = #selector(chooseWatermark(_:))
        wmRemove.target = self
        wmRemove.action = #selector(removeWatermark(_:))
        wmInfo.font = .systemFont(ofSize: 11)
        wmInfo.textColor = .secondaryLabelColor
        let wmButtons = NSStackView(views: [wmChoose, wmRemove])
        wmButtons.spacing = 6
        let wmRight = NSStackView(views: [wmButtons, wmInfo])
        wmRight.orientation = .vertical
        wmRight.alignment = .leading
        wmRight.spacing = 4
        let wmImageRow = NSStackView(views: [wmPreview, wmRight])
        wmImageRow.spacing = 10
        wmImageRow.alignment = .centerY

        for (corner, title) in Watermark.Corners.all {
            let b = ThemedCheckbox(title: title)
            b.target = self
            b.action = #selector(cornersChanged(_:))
            b.tag = corner.rawValue
            wmCornerChecks.append(b)
        }
        let cornerGrid = NSGridView(views: [[wmCornerChecks[0], wmCornerChecks[1]],
                                            [wmCornerChecks[2], wmCornerChecks[3]]])
        cornerGrid.columnSpacing = 18
        cornerGrid.rowSpacing = 4

        let f = NumberFormatter()
        f.minimum = 0
        f.maximum = 2000
        f.allowsFloats = false
        wmPadding.formatter = f
        wmPadding.alignment = .right
        wmPadding.target = self
        wmPadding.action = #selector(paddingTyped(_:))
        wmPadding.widthAnchor.constraint(equalToConstant: 56).isActive = true
        wmStepper.minValue = 0
        wmStepper.maxValue = 2000
        wmStepper.increment = 1
        wmStepper.valueWraps = false
        wmStepper.target = self
        wmStepper.action = #selector(paddingStepped(_:))
        let paddingRow = NSStackView(views: [wmPadding, wmStepper, NSTextField(labelWithString: "pixels from the edges")])
        paddingRow.spacing = 4

        let wmHeader = NSTextField(labelWithString: "Watermark — a stamp added to every capture (optional)")
        wmHeader.font = .boldSystemFont(ofSize: 13)

        let wmGrid = NSGridView(views: [
            [NSGridCell.emptyContentView, wmCheck],
            [label("Image:"), wmImageRow],
            [label("Corners:"), cornerGrid],
            [label("Padding:"), paddingRow],
            [NSGridCell.emptyContentView, note("Use a PNG or GIF; transparent areas stay transparent. Images larger than \(Int(Watermark.maxSize)) × \(Int(Watermark.maxSize)) pixels are scaled down to fit. The watermark is shown in the editor and included when you save, copy or print, and in Quick Save files.")],
        ])
        wmGrid.column(at: 0).xPlacement = .trailing
        wmGrid.rowAlignment = .firstBaseline
        wmGrid.row(at: 1).rowAlignment = .none
        wmGrid.row(at: 1).yPlacement = .center
        wmGrid.rowSpacing = 10
        wmGrid.columnSpacing = 10

        // Menu bar icon
        iconPopup.addItems(withTitles: ["MG logo (colour)", "Simple symbol (one colour)"])
        iconPopup.target = self
        iconPopup.action = #selector(iconStyleChanged(_:))
        let genHeader = NSTextField(labelWithString: "General")
        genHeader.font = .boldSystemFont(ofSize: 13)
        updateCheck.target = self
        updateCheck.action = #selector(updateCheckToggled(_:))
        let genGrid = NSGridView(views: [
            [label("Menu bar icon:"), iconPopup],
            [label("Updates:"), updateCheck],
            [NSGridCell.emptyContentView, note("Asks GitHub for the latest release. A new version appears in the menu bar menu with a download link; nothing is installed automatically.")],
        ])
        genGrid.rowSpacing = 10
        genGrid.column(at: 0).xPlacement = .trailing
        genGrid.rowAlignment = .firstBaseline
        genGrid.columnSpacing = 10

        // Line up the label columns of all three sections.
        for g in [wmGrid, genGrid] { g.column(at: 0).width = 110 }

        let grid = NSGridView(views: [
            [label("Save to folder:"), folderRow],
            [label("File format:"), formatPopup],
            [label("Quality:"), qualityRow],
            [label("Capture:"), modePopup],
            [label("Shortcut:"), shortcutRow],
            [NSGridCell.emptyContentView, shortcutStatus],
            [NSGridCell.emptyContentView, soundCheck],
            [label("File names:"), exampleLabel],
            [NSGridCell.emptyContentView, note("Numbers continue from the highest MacGrabber_… file in the folder, so existing files are never overwritten. Quick Save is also in the menu bar menu.")],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 0).width = 110
        grid.rowAlignment = .firstBaseline
        grid.rowSpacing = 10
        grid.columnSpacing = 10

        func separator() -> NSView {
            let b = NSBox()
            b.boxType = .separator
            return b
        }
        let sep1 = separator(), sep2 = separator()
        let stack = NSStackView(views: [header, grid, sep1, wmHeader, wmGrid, sep2, genHeader, genGrid])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let root = NSView()
        root.addSubview(stack)
        for s in [sep1, sep2] {
            s.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -40).isActive = true
        }
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            stack.topAnchor.constraint(equalTo: root.topAnchor),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        window?.contentView = root
    }

    private func load() {
        folderLabel.url = Settings.quickSaveFolder
        formatPopup.selectItem(at: Settings.quickSaveFormat.rawValue)
        qualitySlider.doubleValue = Double(Settings.quickSaveQuality * 100)
        modePopup.selectItem(at: Settings.quickSaveMode.rawValue)
        shortcutField.shortcut = Settings.quickSaveShortcut
        soundCheck.state = Settings.quickSaveSound ? .on : .off
        wmCheck.state = Settings.watermarkEnabled ? .on : .off
        for b in wmCornerChecks { b.state = Settings.watermarkCorners & b.tag != 0 ? .on : .off }
        wmPadding.integerValue = Settings.watermarkPadding
        wmStepper.integerValue = Settings.watermarkPadding
        iconPopup.selectItem(at: Settings.colourMenuBarIcon ? 0 : 1)
        updateCheck.state = Settings.checkForUpdates ? .on : .off
        refreshWatermark()
        refresh()
    }

    private func refresh() {
        let f = Settings.quickSaveFormat
        qualitySlider.isEnabled = f.supportsQuality
        qualityLabel.stringValue = f.supportsQuality ? "\(Int(qualitySlider.doubleValue))%" : "lossless"
        let next = (try? QuickSave.nextURL(in: Settings.quickSaveFolder, format: f).lastPathComponent)
            ?? "MacGrabber_<date>_0001.\(f.fileExtension)"
        exampleLabel.stringValue = "Next: \(next)"
        if let s = Settings.quickSaveShortcut {
            if shortcutStatus.textColor != .systemRed {
                shortcutStatus.stringValue = "Press \(s.display) in any app to capture and save."
                shortcutStatus.textColor = .secondaryLabelColor
            }
        } else {
            shortcutStatus.stringValue = "No shortcut — use Quick Save in the menu bar menu."
            shortcutStatus.textColor = .secondaryLabelColor
        }
    }

    @objc private func chooseFolder(_ sender: Any?) {
        guard let w = window else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use Folder"
        panel.directoryURL = Settings.quickSaveFolder
        panel.beginSheetModal(for: w) { [weak self] r in
            guard r == .OK, let url = panel.url else { return }
            Settings.quickSaveFolder = url
            self?.folderLabel.url = url
            self?.refresh()
        }
    }

    @objc private func revealFolder(_ sender: Any?) {
        let url = Settings.quickSaveFolder
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @objc private func formatChanged(_ sender: Any?) {
        Settings.quickSaveFormat = ExportFormat(rawValue: formatPopup.indexOfSelectedItem) ?? .png
        refresh()
    }

    @objc private func qualityChanged(_ sender: Any?) {
        Settings.quickSaveQuality = CGFloat(qualitySlider.doubleValue.rounded() / 100)
        refresh()
    }

    @objc private func modeChanged(_ sender: Any?) {
        Settings.quickSaveMode = QuickSaveMode(rawValue: modePopup.indexOfSelectedItem) ?? .entireScreen
    }

    @objc private func soundChanged(_ sender: Any?) { Settings.quickSaveSound = soundCheck.state == .on }

    @objc private func clearShortcut(_ sender: Any?) {
        shortcutField.shortcut = nil
        shortcutChanged(nil)
    }

    @objc private func resetShortcut(_ sender: Any?) {
        shortcutField.shortcut = .defaultQuickSave
        shortcutChanged(.defaultQuickSave)
    }

    private func shortcutChanged(_ s: Shortcut?) {
        Settings.quickSaveShortcut = s
        let ok = onShortcutChange?(s) ?? true
        if !ok, let s = s {
            shortcutStatus.stringValue = "macOS refused \(s.display) — another app is probably using it. Choose a different combination."
            shortcutStatus.textColor = .systemRed
        } else {
            shortcutStatus.textColor = .secondaryLabelColor
        }
        refresh()
    }

    func windowDidBecomeKey(_ notification: Notification) { refresh() }

    // MARK: Watermark

    private func refreshWatermark() {
        let on = Settings.watermarkEnabled
        if let img = Watermark.storedImage {
            wmPreview.image = NSImage(cgImage: img, size: .zero)
            let s = Watermark.drawSize(of: img)
            let scaled = img.width > Int(s.width) || img.height > Int(s.height)
            wmInfo.stringValue = "\(img.width) × \(img.height) px" + (scaled ? " — drawn at \(Int(s.width)) × \(Int(s.height))" : "")
            wmRemove.isEnabled = true
        } else {
            wmPreview.image = nil
            wmInfo.stringValue = "No image chosen"
            wmRemove.isEnabled = false
        }
        wmInfo.textColor = on && Watermark.storedImage == nil ? .systemRed : .secondaryLabelColor
        for c in [wmChoose, wmRemove] + wmCornerChecks as [NSControl] { if c !== wmRemove { c.isEnabled = on } }
        wmRemove.isEnabled = on && Watermark.storedImage != nil
        wmPadding.isEnabled = on
        wmStepper.isEnabled = on
        wmPreview.alphaValue = on ? 1 : 0.4
    }

    @objc private func watermarkToggled(_ sender: Any?) {
        Settings.watermarkEnabled = wmCheck.state == .on
        refreshWatermark()
        if Settings.watermarkEnabled && Watermark.storedImage == nil { chooseWatermark(nil) }
    }

    @objc private func chooseWatermark(_ sender: Any?) {
        guard let w = window else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .gif]
        panel.canChooseDirectories = false
        panel.prompt = "Use Image"
        panel.message = "Choose a PNG or GIF to stamp on your captures"
        panel.beginSheetModal(for: w) { [weak self] r in
            guard r == .OK, let url = panel.url else { return }
            do {
                _ = try Watermark.importImage(from: url)
            } catch {
                NSAlert(error: error).beginSheetModal(for: w, completionHandler: nil)
            }
            self?.refreshWatermark()
        }
    }

    @objc private func removeWatermark(_ sender: Any?) {
        Watermark.removeStoredImage()
        refreshWatermark()
    }

    @objc private func cornersChanged(_ sender: Any?) {
        var mask = 0
        for b in wmCornerChecks where b.state == .on { mask |= b.tag }
        Settings.watermarkCorners = mask
    }

    @objc private func paddingTyped(_ sender: Any?) {
        let v = max(0, min(2000, wmPadding.integerValue))
        Settings.watermarkPadding = v
        wmStepper.integerValue = v
    }

    @objc private func paddingStepped(_ sender: Any?) {
        Settings.watermarkPadding = wmStepper.integerValue
        wmPadding.integerValue = wmStepper.integerValue
    }

    @objc private func updateCheckToggled(_ sender: Any?) {
        Settings.checkForUpdates = updateCheck.state == .on
        onUpdateCheckChange?()
    }

    @objc private func iconStyleChanged(_ sender: Any?) {
        Settings.colourMenuBarIcon = iconPopup.indexOfSelectedItem == 0
        onMenuBarIconChange?()
    }

    /// Saves a padding value that was typed but not yet confirmed with Return.
    func windowWillClose(_ notification: Notification) {
        if wmPadding.currentEditor() != nil { paddingTyped(nil) }
    }
}
