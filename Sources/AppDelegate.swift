import AppKit
import Carbon.HIToolbox
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static private(set) var shared: AppDelegate!

    private var statusItem: NSStatusItem!
    private let statusMenu = NSMenu()
    private var controllers: [NSWindowController] = []
    private var countdownTimer: Timer?
    private var countdownRemaining = 0
    private var pendingCapture: (() -> Void)?
    private var quickSaveHotKey: UInt32?
    private var settingsController: SettingsWindowController?
    private var aboutController: AboutWindowController?
    private let updateChecker = UpdateChecker()

    private let hotKeyMods = cmdKey | optionKey | controlKey

    // MARK: Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        buildMainMenu()
        setupStatusItem()
        registerHotKeys()
        registerQuickSaveShortcut()
        updateChecker.applySetting()
        // Ask macOS for Screen Recording only on the very first launch. Asking again on every
        // launch just re-opens the system prompt in a loop.
        let defaults = UserDefaults.standard
        // Diagnostic, readable with: defaults read app.macgrabber.MacGrabber screenRecordingGranted
        defaults.set(ScreenCapture.hasPermission, forKey: "screenRecordingGranted")
        if !ScreenCapture.hasPermission, !defaults.bool(forKey: "didRequestScreenCapture") {
            defaults.set(true, forKey: "didRequestScreenCapture")
            CGRequestScreenCaptureAccess()
        }
    }

    /// Set once the user has seen the permission warning this launch, so it never repeats.
    private var warnedAboutPermission = false

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: Status item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.imagePosition = .imageLeading
            button.toolTip = "MacGrabber"
        }
        updateStatusIcon()
        statusMenu.delegate = self
        statusMenu.autoenablesItems = false
        statusItem.menu = statusMenu
        rebuildStatusMenu()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === statusMenu { rebuildStatusMenu() }
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector?, key: String = "",
                     mods: NSEvent.ModifierFlags = [.control, .option, .command], tag: Int = 0,
                     symbol: String? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = key.isEmpty ? [] : mods
        item.target = self
        item.tag = tag
        if let s = symbol { item.image = NSImage(systemSymbolName: s, accessibilityDescription: nil) }
        menu.addItem(item)
        return item
    }

    private func header(_ menu: NSMenu, _ title: String) {
        if #available(macOS 14.0, *) {
            menu.addItem(NSMenuItem.sectionHeader(title: title))
        } else {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
    }

    private func rebuildStatusMenu() {
        let m = statusMenu
        m.removeAllItems()

        if countdownTimer != nil {
            add(m, "Cancel Timer (\(countdownRemaining)s left)", #selector(cancelCountdown(_:)), symbol: "xmark.circle")
            m.addItem(.separator())
        }

        if let r = updateChecker.available {
            header(m, "New version available: \(r.version)")
            add(m, "Download MacGrabber \(r.version)…", #selector(downloadUpdate(_:)), symbol: "arrow.down.circle")
            m.addItem(.separator())
        }

        add(m, "Capture Region…", #selector(captureRegion(_:)), key: "4", symbol: "rectangle.dashed")

        let fullItem = NSMenuItem(title: "Capture Entire Screen", action: nil, keyEquivalent: "")
        fullItem.image = NSImage(systemSymbolName: "display", accessibilityDescription: nil)
        let fullMenu = NSMenu()
        let displays = ScreenCapture.displays()
        add(fullMenu, displays.count > 1 ? "All Displays" : "Entire Screen", #selector(captureAllDisplays(_:)), key: "3",
            symbol: displays.count > 1 ? "display.2" : "display")
        if displays.count > 1 {
            fullMenu.addItem(.separator())
            for d in displays {
                add(fullMenu, "Display \(d.index): \(d.name)  (\(Int(d.bounds.width))×\(Int(d.bounds.height)))",
                    #selector(captureDisplay(_:)), tag: d.index, symbol: "display")
            }
        }
        fullItem.submenu = fullMenu
        m.addItem(fullItem)

        add(m, "Capture Window…", #selector(captureWindow(_:)), key: "5", symbol: "macwindow")

        let timedItem = NSMenuItem(title: "Timed Capture", action: nil, keyEquivalent: "")
        timedItem.image = NSImage(systemSymbolName: "timer", accessibilityDescription: nil)
        let timed = NSMenu()
        header(timed, displays.count > 1 ? "Entire screen (all displays)" : "Entire screen")
        for s in [3, 5, 10] { add(timed, "In \(s) seconds", #selector(timedFullScreen(_:)), tag: s) }
        timed.addItem(.separator())
        header(timed, "Region (select when the timer ends)")
        for s in [3, 5, 10] { add(timed, "In \(s) seconds", #selector(timedRegion(_:)), tag: s) }
        timed.addItem(.separator())
        header(timed, "Window (pick when the timer ends)")
        for s in [3, 5, 10] { add(timed, "In \(s) seconds", #selector(timedWindow(_:)), tag: s) }
        timedItem.submenu = timed
        m.addItem(timedItem)

        m.addItem(.separator())
        add(m, "Capture Text (OCR)…", #selector(captureText(_:)), key: "t", symbol: "text.viewfinder")

        m.addItem(.separator())
        let qsTitle = Settings.quickSaveShortcut.map { "Quick Save to Folder   \($0.display)" } ?? "Quick Save to Folder"
        add(m, qsTitle, #selector(quickSave(_:)), symbol: "square.and.arrow.down.on.square")
        add(m, "Open Quick-Save Folder", #selector(openQuickSaveFolder(_:)), symbol: "folder")
        let clip = add(m, "Edit Image from Clipboard", #selector(editFromClipboard(_:)), symbol: "doc.on.clipboard")
        clip.isEnabled = NSPasteboard.general.canReadObject(forClasses: [NSImage.self], options: nil)
        add(m, "Open Image…", #selector(openImage(_:)), symbol: "photo")

        m.addItem(.separator())
        if !ScreenCapture.hasPermission {
            add(m, "Grant Screen Recording Permission…", #selector(openPermissionSettings(_:)), symbol: "exclamationmark.triangle")
        }
        add(m, "Settings…", #selector(showSettings(_:)), key: ",", mods: .command, symbol: "gearshape")
        add(m, "About MacGrabber", #selector(showAbout(_:)))
        m.addItem(.separator())
        let quit = NSMenuItem(title: "Quit MacGrabber", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.keyEquivalentModifierMask = .command
        quit.image = NSImage(systemSymbolName: "power", accessibilityDescription: nil)
        m.addItem(quit)
    }

    /// The colour MG logo, or the plain one-colour symbol (Settings › Menu bar icon).
    private func updateStatusIcon() {
        guard let button = statusItem.button else { return }
        if Settings.colourMenuBarIcon, let art = Bundle.main.image(forResource: "MenuBarIcon") {
            // Redrawn at each screen scale for a crisp result.
            let side: CGFloat = 22
            let icon = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
                NSGraphicsContext.current?.imageInterpolation = .high
                let a = art.size
                let k = min(rect.width / a.width, rect.height / a.height)
                let r = NSRect(x: rect.midX - a.width * k / 2, y: rect.midY - a.height * k / 2,
                               width: a.width * k, height: a.height * k)
                art.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1)
                return true
            }
            icon.isTemplate = false
            icon.accessibilityDescription = "MacGrabber"
            button.image = icon
        } else {
            let img = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "MacGrabber")
            img?.isTemplate = true
            button.image = img
        }
    }

    // MARK: Hot keys

    private func registerHotKeys() {
        let hk = HotKeyCenter.shared
        hk.register(keyCode: kVK_ANSI_4, modifiers: hotKeyMods) { [weak self] in self?.captureRegion(nil) }
        hk.register(keyCode: kVK_ANSI_3, modifiers: hotKeyMods) { [weak self] in self?.captureAllDisplays(nil) }
        hk.register(keyCode: kVK_ANSI_5, modifiers: hotKeyMods) { [weak self] in self?.captureWindow(nil) }
        hk.register(keyCode: kVK_ANSI_T, modifiers: hotKeyMods) { [weak self] in self?.captureText(nil) }
    }

    // MARK: Permission

    /// macOS only refreshes the permission check after a relaunch, so the check can be stale:
    /// warn at most once per launch and otherwise always go ahead with the capture.
    private func withPermission(_ action: @escaping () -> Void) {
        // macOS 14+: ScreenCaptureKit reports a real error if permission is missing, so no guessing.
        if #available(macOS 14.0, *) { action(); return }
        if ScreenCapture.hasPermission || warnedAboutPermission { action(); return }
        warnedAboutPermission = true
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "MacGrabber may not have Screen Recording permission"
        alert.informativeText = "If captures only show the desktop background, open System Settings › Privacy & Security › Screen & System Audio Recording, turn MacGrabber on (remove any older MacGrabber entry with the – button first), then quit and reopen MacGrabber.\n\nIf you have already done this, choose Capture — you won't be asked again until MacGrabber restarts."
        alert.addButton(withTitle: "Capture")
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        switch alert.runModal() {
        case .alertFirstButtonReturn: action()
        case .alertSecondButtonReturn: openPermissionSettings(nil)
        default: break
        }
    }

    @objc func openPermissionSettings(_ sender: Any?) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Captures

    /// Small delay so the menu has faded out before the screen is grabbed.
    private func afterMenuCloses(_ block: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: block)
    }

    private func handle(_ result: (CGImage, CGFloat)?) {
        guard let (img, unit) = result else { return } // cancelled
        openEditor(image: img, unit: unit, watermark: Watermark.current)
    }

    @objc func captureRegion(_ sender: Any?) {
        withPermission { self.afterMenuCloses { ScreenCapture.captureRegion { self.handle($0) } } }
    }

    @objc func captureWindow(_ sender: Any?) {
        withPermission { self.afterMenuCloses { ScreenCapture.captureWindow { self.handle($0) } } }
    }

    @objc func captureAllDisplays(_ sender: Any?) {
        withPermission { self.afterMenuCloses { ScreenCapture.captureAllDisplays { self.handle($0) } } }
    }

    @objc func captureDisplay(_ sender: NSMenuItem) {
        let index = sender.tag
        withPermission { self.afterMenuCloses { ScreenCapture.captureDisplay(index) { self.handle($0) } } }
    }

    @objc func timedFullScreen(_ sender: NSMenuItem) {
        let s = sender.tag
        withPermission { self.startCountdown(s) { ScreenCapture.captureAllDisplays { self.handle($0) } } }
    }

    @objc func timedRegion(_ sender: NSMenuItem) {
        let s = sender.tag
        withPermission { self.startCountdown(s) { ScreenCapture.captureRegion { self.handle($0) } } }
    }

    @objc func timedWindow(_ sender: NSMenuItem) {
        let s = sender.tag
        withPermission { self.startCountdown(s) { ScreenCapture.captureWindow { self.handle($0) } } }
    }

    @objc func captureText(_ sender: Any?) {
        withPermission {
            self.afterMenuCloses {
                ScreenCapture.captureRegion { result in
                    guard let (img, _) = result else { return }
                    TextRecognizer.recognize(img) { self.showRecognizedText($0, autoCopy: true) }
                }
            }
        }
    }

    // MARK: Countdown

    private func startCountdown(_ seconds: Int, then action: @escaping () -> Void) {
        cancelCountdown(nil)
        countdownRemaining = seconds
        pendingCapture = action
        updateCountdownTitle()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] t in
            guard let self = self else { t.invalidate(); return }
            self.countdownRemaining -= 1
            if self.countdownRemaining <= 0 {
                t.invalidate()
                self.countdownTimer = nil
                self.statusItem.button?.title = ""
                let a = self.pendingCapture
                self.pendingCapture = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { a?() }
            } else {
                NSSound(named: "Tink")?.play()
                self.updateCountdownTitle()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        countdownTimer = timer
    }

    private func updateCountdownTitle() {
        statusItem.button?.title = " \(countdownRemaining)"
    }

    @objc func cancelCountdown(_ sender: Any?) {
        countdownTimer?.invalidate()
        countdownTimer = nil
        pendingCapture = nil
        statusItem.button?.title = ""
    }

    // MARK: Quick save (capture straight to a folder)

    /// (Re)registers the user's quick-save shortcut. Returns false if macOS refused it.
    @discardableResult
    private func registerQuickSaveShortcut() -> Bool {
        if let id = quickSaveHotKey { HotKeyCenter.shared.unregister(id) }
        quickSaveHotKey = nil
        guard let s = Settings.quickSaveShortcut else { return true }
        quickSaveHotKey = HotKeyCenter.shared.register(keyCode: s.keyCode, modifiers: s.modifiers) { [weak self] in
            self?.quickSave(nil)
        }
        return quickSaveHotKey != nil
    }

    @objc func quickSave(_ sender: Any?) {
        let save: ((CGImage, CGFloat)?) -> Void = { [weak self] result in
            guard let (img, unit) = result else { return } // cancelled
            self?.writeQuickSave(img, unit: unit)
        }
        withPermission {
            self.afterMenuCloses {
                switch Settings.quickSaveMode {
                case .entireScreen: ScreenCapture.captureAllDisplays(completion: save)
                case .region: ScreenCapture.captureRegion(completion: save)
                case .window: ScreenCapture.captureWindow(completion: save)
                case .activeWindow:
                    if !ScreenCapture.captureActiveWindow(completion: save) {
                        NSSound.beep()
                        self.flashStatus(" No window")
                    }
                }
            }
        }
    }

    private func writeQuickSave(_ image: CGImage, unit: CGFloat) {
        let format = Settings.quickSaveFormat
        do {
            let url = try QuickSave.nextURL(in: Settings.quickSaveFolder, format: format)
            let stamped = Watermark.current.map { Watermark.apply($0, to: image) } ?? image
            try Exporter.write(image: stamped, unit: unit, format: format, quality: Settings.quickSaveQuality,
                               scale: 1, to: url)
            if Settings.quickSaveSound { NSSound(named: "Glass")?.play() }
            flashStatus(" Saved \(url.deletingPathExtension().lastPathComponent.split(separator: "_").last ?? "")")
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            let a = NSAlert()
            a.messageText = "Quick Save failed"
            a.informativeText = "\(error.localizedDescription)\n\nFolder: \(Settings.quickSaveFolder.path)\nYou can choose another folder in MacGrabber Settings."
            a.addButton(withTitle: "Open Settings")
            a.addButton(withTitle: "OK")
            if a.runModal() == .alertFirstButtonReturn { showSettings(nil) }
        }
    }

    /// Briefly shows a message next to the menu bar icon.
    private func flashStatus(_ text: String) {
        guard countdownTimer == nil else { return }
        statusItem.button?.title = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self = self, self.countdownTimer == nil else { return }
            self.statusItem.button?.title = ""
        }
    }

    @objc func openQuickSaveFolder(_ sender: Any?) {
        let url = Settings.quickSaveFolder
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }

    /// Opens the download link in the browser; nothing is installed automatically.
    @objc func downloadUpdate(_ sender: Any?) {
        if let r = updateChecker.available { NSWorkspace.shared.open(r.downloadURL) }
    }

    @objc func showSettings(_ sender: Any?) {
        if settingsController == nil {
            let sc = SettingsWindowController()
            sc.onShortcutChange = { [weak self] _ in self?.registerQuickSaveShortcut() ?? false }
            sc.onMenuBarIconChange = { [weak self] in self?.updateStatusIcon() }
            sc.onUpdateCheckChange = { [weak self] in self?.updateChecker.applySetting() }
            settingsController = sc
        }
        guard let sc = settingsController else { return }
        if !controllers.contains(where: { $0 === sc }) { register(sc) }
        sc.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        sc.window?.makeKeyAndOrderFront(nil)
    }

    // MARK: Opening images

    @objc func editFromClipboard(_ sender: Any?) {
        guard let images = NSPasteboard.general.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage],
              let first = images.first, let (cg, unit) = cgImage(from: first) else {
            NSSound.beep()
            return
        }
        openEditor(image: cg, unit: unit)
    }

    @objc func openImage(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let (img, unit) = loadImage(at: url) { openEditor(image: img, unit: unit) }
        }
    }

    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        guard let (img, unit) = loadImage(at: URL(fileURLWithPath: filename)) else { return false }
        openEditor(image: img, unit: unit)
        return true
    }

    // MARK: Windows

    func openEditor(image: CGImage, unit: CGFloat, watermark: Watermark.Config? = nil) {
        let wc = EditorWindowController(image: image, unit: unit)
        wc.canvas.watermark = watermark
        register(wc)
        wc.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        wc.window?.makeKeyAndOrderFront(nil)
        wc.window?.makeFirstResponder(wc.canvas)
        DispatchQueue.main.async { wc.zoomToFit() }
    }

    func showRecognizedText(_ result: Result<String, Error>, autoCopy: Bool = false) {
        switch result {
        case let .success(text):
            if autoCopy, !text.isEmpty {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
            let wc = TextResultWindowController(text: text)
            register(wc)
            wc.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
            if autoCopy, !text.isEmpty, let v = wc.window?.contentView {
                showToast("Text copied to the clipboard", in: v)
            }
        case let .failure(error):
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
    }

    private func register(_ wc: NSWindowController) {
        controllers.append(wc)
        if let w = wc.window {
            NotificationCenter.default.addObserver(self, selector: #selector(windowWillClose(_:)),
                                                   name: NSWindow.willCloseNotification, object: w)
        }
        updateActivationPolicy()
    }

    @objc private func windowWillClose(_ n: Notification) {
        guard let w = n.object as? NSWindow else { return }
        NotificationCenter.default.removeObserver(self, name: NSWindow.willCloseNotification, object: w)
        DispatchQueue.main.async {
            self.controllers.removeAll { $0.window === w }
            self.updateActivationPolicy()
        }
    }

    /// Shows a Dock icon and menu bar only while an editor or text window is open.
    private func updateActivationPolicy() {
        NSApp.setActivationPolicy(controllers.isEmpty ? .accessory : .regular)
    }

    @objc func showAbout(_ sender: Any?) {
        // Rebuilt each time so the Quick Save shortcut shown is current.
        aboutController?.close()   // its willClose notification removes it from `controllers`
        let ac = AboutWindowController()
        aboutController = ac
        register(ac)
        NSApp.activate(ignoringOtherApps: true)
        ac.showWindow(nil)
        ac.window?.makeKeyAndOrderFront(nil)
    }

    // MARK: Main menu (shown while an editor is open)

    private func buildMainMenu() {
        let main = NSMenu()

        func item(_ menu: NSMenu, _ title: String, _ action: Selector?, _ key: String = "",
                  _ mods: NSEvent.ModifierFlags = .command, target: AnyObject? = nil, tag: Int = 0) {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.keyEquivalentModifierMask = mods
            i.target = target
            i.tag = tag
            menu.addItem(i)
        }
        func top(_ title: String) -> NSMenu {
            let m = NSMenu(title: title)
            let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            i.submenu = m
            main.addItem(i)
            return m
        }

        let appMenu = top("MacGrabber")
        item(appMenu, "About MacGrabber", #selector(showAbout(_:)), target: self)
        appMenu.addItem(.separator())
        item(appMenu, "Settings…", #selector(showSettings(_:)), ",", target: self)
        appMenu.addItem(.separator())
        item(appMenu, "Hide MacGrabber", #selector(NSApplication.hide(_:)), "h")
        item(appMenu, "Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
        appMenu.addItem(.separator())
        item(appMenu, "Quit MacGrabber", #selector(NSApplication.terminate(_:)), "q")

        let file = top("File")
        item(file, "Capture Region…", #selector(captureRegion(_:)), "4", [.control, .option, .command], target: self)
        item(file, "Capture Entire Screen", #selector(captureAllDisplays(_:)), "3", [.control, .option, .command], target: self)
        item(file, "Capture Window…", #selector(captureWindow(_:)), "5", [.control, .option, .command], target: self)
        item(file, "Capture Text (OCR)…", #selector(captureText(_:)), "t", [.control, .option, .command], target: self)
        file.addItem(.separator())
        item(file, "Open Image…", #selector(openImage(_:)), "o", target: self)
        item(file, "New from Clipboard", #selector(editFromClipboard(_:)), "n", target: self)
        file.addItem(.separator())
        item(file, "Close", #selector(NSWindow.performClose(_:)), "w")
        item(file, "Save As…", #selector(EditorWindowController.saveImage(_:)), "s")
        item(file, "Print…", #selector(EditorWindowController.printImage(_:)), "p")

        let edit = top("Edit")
        item(edit, "Undo", #selector(CanvasView.undo(_:)), "z")
        item(edit, "Redo", #selector(CanvasView.redo(_:)), "z", [.command, .shift])
        edit.addItem(.separator())
        item(edit, "Cut", #selector(NSText.cut(_:)), "x")
        item(edit, "Copy", #selector(NSText.copy(_:)), "c")
        item(edit, "Paste", #selector(NSText.paste(_:)), "v")
        item(edit, "Delete", #selector(NSText.delete(_:)), "")
        item(edit, "Select All", #selector(NSText.selectAll(_:)), "a")

        let tools = top("Tools")
        for t in Tool.allCases {
            // No key equivalents here: single letters are handled by the canvas so they never steal typing.
            item(tools, t.title, #selector(EditorWindowController.selectToolFromMenu(_:)), "", [], tag: t.rawValue)
        }

        let image = top("Image")
        item(image, "Crop", #selector(EditorWindowController.cropTool(_:)), "k")
        item(image, "Resize Image…", #selector(EditorWindowController.resizeImage(_:)), "i", [.command, .option])
        item(image, "Extract Text (OCR)", #selector(EditorWindowController.extractText(_:)), "t", [.command, .shift])

        let view = top("View")
        item(view, "Zoom In", #selector(EditorWindowController.zoomIn(_:)), "=")
        item(view, "Zoom Out", #selector(EditorWindowController.zoomOut(_:)), "-")
        item(view, "Zoom to Fit", #selector(EditorWindowController.zoomToFitAction(_:)), "0")
        item(view, "Actual Size", #selector(EditorWindowController.zoomActualSize(_:)), "1")

        let window = top("Window")
        item(window, "Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")
        item(window, "Zoom", #selector(NSWindow.performZoom(_:)))
        NSApp.windowsMenu = window

        NSApp.mainMenu = main
    }
}
