import AppKit

/// "About MacGrabber": the logotype, version, author and the global shortcuts.
final class AboutWindowController: NSWindowController {
    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 400),
                              styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "About MacGrabber"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        super.init(window: window)
        build()
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The logotype shipped in the app bundle (Contents/Resources/Logo.png).
    static var logo: NSImage? { Bundle.main.image(forResource: "Logo") }

    private func label(_ s: String, size: CGFloat, weight: NSFont.Weight = .regular,
                       color: NSColor = .labelColor) -> NSTextField {
        let l = NSTextField(wrappingLabelWithString: s)
        l.font = .systemFont(ofSize: size, weight: weight)
        l.textColor = color
        l.alignment = .center
        l.isSelectable = false
        return l
    }

    private func build() {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let buildNo = info["CFBundleVersion"] as? String ?? "?"

        var views: [NSView] = []
        if let logo = AboutWindowController.logo {
            let iv = NSImageView(image: logo)
            iv.imageScaling = .scaleProportionallyUpOrDown
            iv.translatesAutoresizingMaskIntoConstraints = false
            let w: CGFloat = 380
            iv.widthAnchor.constraint(equalToConstant: w).isActive = true
            iv.heightAnchor.constraint(equalToConstant: w * logo.size.height / max(1, logo.size.width)).isActive = true
            views.append(iv)
        } else {
            views.append(label("MacGrabber", size: 28, weight: .bold))
        }
        views.append(label("Version \(version) (\(buildNo))", size: 12, color: .secondaryLabelColor))
        views.append(label("Written by: Oskar Ruckle", size: 13, weight: .semibold))
        views.append(label("Screen capture, annotation and text recognition for macOS.", size: 12))

        var shortcuts = "⌃⌥⌘4  Capture region\n⌃⌥⌘3  Capture entire screen\n⌃⌥⌘5  Capture window\n⌃⌥⌘T  Capture text (OCR)"
        if let qs = Settings.quickSaveShortcut { shortcuts += "\n\(qs.display)  Quick Save to folder" }
        // A left-aligned block (centred as a whole) so the keys line up.
        let sc = NSTextField(labelWithString: shortcuts)
        sc.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        sc.textColor = .secondaryLabelColor
        sc.alignment = .left
        views.append(sc)

        if let copyright = info["NSHumanReadableCopyright"] as? String {
            views.append(label(copyright, size: 10, color: .tertiaryLabelColor))
        }

        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        stack.setCustomSpacing(6, after: views[0])
        stack.edgeInsets = NSEdgeInsets(top: 36, left: 30, bottom: 24, right: 30)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let root = NSView()
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            stack.topAnchor.constraint(equalTo: root.topAnchor),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            root.widthAnchor.constraint(equalToConstant: 440),
        ])
        window?.contentView = root
    }
}
