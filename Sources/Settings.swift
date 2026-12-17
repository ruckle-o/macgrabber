import AppKit
import Carbon.HIToolbox

// MARK: - Quick-save settings

enum QuickSaveMode: Int, CaseIterable {
    case entireScreen, region, window

    var title: String {
        switch self {
        case .entireScreen: return "Entire screen (all displays)"
        case .region: return "Region (drag to select)"
        case .window: return "Window (click to pick)"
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
    private var recording = false { didSet { refresh() } }

    init() {
        super.init(frame: .zero)
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        target = self
        action = #selector(startRecording)
        widthAnchor.constraint(equalToConstant: 160).isActive = true
        refresh()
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
    private let soundCheck = NSButton(checkboxWithTitle: "Play a sound when a capture is saved", target: nil, action: nil)
    private let exampleLabel = NSTextField(labelWithString: "")

    /// Called when the shortcut changes; returns false if macOS refused to register it.
    var onShortcutChange: ((Shortcut?) -> Bool)?

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 360),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "MacGrabber Settings"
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
        folderLabel.widthAnchor.constraint(equalToConstant: 260).isActive = true
        let choose = NSButton(title: "Choose…", target: self, action: #selector(chooseFolder(_:)))
        let reveal = NSButton(title: "Show", target: self, action: #selector(revealFolder(_:)))
        let folderRow = NSStackView(views: [folderLabel, choose, reveal])
        folderRow.spacing = 6

        formatPopup.addItems(withTitles: ExportFormat.allCases.map { "\($0.title)  (.\($0.fileExtension))" })
        formatPopup.target = self
        formatPopup.action = #selector(formatChanged(_:))
        qualitySlider.target = self
        qualitySlider.action = #selector(qualityChanged(_:))
        qualitySlider.isContinuous = true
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
        let clear = NSButton(title: "Turn Off", target: self, action: #selector(clearShortcut(_:)))
        let reset = NSButton(title: "Default", target: self, action: #selector(resetShortcut(_:)))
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
        grid.rowAlignment = .firstBaseline
        grid.rowSpacing = 10
        grid.columnSpacing = 10

        let stack = NSStackView(views: [header, grid])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let root = NSView()
        root.addSubview(stack)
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
}
