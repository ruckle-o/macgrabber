import AppKit

struct DisplayInfo {
    let id: CGDirectDisplayID
    let index: Int          // 1-based, as used by `screencapture -D`
    let name: String
    let bounds: CGRect      // global display coordinates (points, y-down)
}

/// Screen capture built on macOS's own `screencapture` tool, which gives the native
/// crosshair selection (press Space to switch to window mode) on every connected display.
enum ScreenCapture {
    static let tool = URL(fileURLWithPath: "/usr/sbin/screencapture")

    static var hasPermission: Bool { CGPreflightScreenCaptureAccess() }

    static func displays() -> [DisplayInfo] {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &ids, &count)
        var names: [CGDirectDisplayID: String] = [:]
        for s in NSScreen.screens {
            if let n = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
                names[CGDirectDisplayID(n.uint32Value)] = s.localizedName
            }
        }
        return ids.enumerated().map { i, id in
            DisplayInfo(id: id, index: i + 1, name: names[id] ?? "Display \(i + 1)", bounds: CGDisplayBounds(id))
        }
    }

    private static func tempURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("macgrabber-\(UUID().uuidString).png")
    }

    private static func run(_ args: [String], completion: @escaping (Bool) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = tool
            p.arguments = args
            do {
                try p.run()
                p.waitUntilExit()
                let ok = p.terminationStatus == 0
                DispatchQueue.main.async { completion(ok) }
            } catch {
                DispatchQueue.main.async { completion(false) }
            }
        }
    }

    private static func take(_ url: URL) -> (CGImage, CGFloat)? {
        defer { try? FileManager.default.removeItem(at: url) }
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return loadImage(at: url)
    }

    // MARK: Public entry points
    // On macOS 14+ MacGrabber captures in-process with ScreenCaptureKit, so macOS checks
    // MacGrabber's own Screen Recording permission directly (the `screencapture` tool, run as a
    // child process, silently returns black images on recent macOS). macOS 13 uses the tool.

    /// Interactive crosshair selection. Space toggles window picking; Esc cancels (returns nil).
    static func captureRegion(completion: @escaping ((CGImage, CGFloat)?) -> Void) {
        if #available(macOS 14.0, *) { SCKCapture.interactive(mode: .region, completion: completion); return }
        legacyRegion(completion: completion)
    }

    /// Starts directly in window-picking mode.
    static func captureWindow(completion: @escaping ((CGImage, CGFloat)?) -> Void) {
        if #available(macOS 14.0, *) { SCKCapture.interactive(mode: .window, completion: completion); return }
        legacyWindow(completion: completion)
    }

    /// Captures the window being worked in, without asking. Returns false if there is none.
    static func captureActiveWindow(completion: @escaping ((CGImage, CGFloat)?) -> Void) -> Bool {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        guard let id = activeWindow(in: list ?? [], frontPID: NSWorkspace.shared.frontmostApplication?.processIdentifier,
                                    ownPID: ProcessInfo.processInfo.processIdentifier) else { return false }
        if #available(macOS 14.0, *) {
            SCKCapture.window(id, completion: completion)
        } else {
            let url = tempURL()
            run(["-x", "-o", "-l", "\(id)", url.path]) { _ in completion(take(url)) }
        }
        return true
    }

    /// Picks the front app's front-most window from a front-to-back window list.
    /// With MacGrabber itself in front, that is the top window of any other app.
    static func activeWindow(in list: [[String: Any]], frontPID: pid_t?, ownPID: pid_t) -> CGWindowID? {
        struct Window { let id: CGWindowID, frame: CGRect, titled: Bool, pid: Int }
        let all: [Window] = list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? Int, pid != Int(ownPID),
                  let num = info[kCGWindowNumber as String] as? Int,
                  let b = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: b), frame.width > 30, frame.height > 30,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0 else { return nil }
            return Window(id: CGWindowID(num), frame: frame, titled: !(info[kCGWindowName as String] as? String ?? "").isEmpty, pid: pid)
        }
        let pid = frontPID == ownPID ? all.first?.pid : frontPID.map { Int($0) }
        let windows = all.filter { $0.pid == pid }
        guard let first = windows.first else { return nil }
        if first.titled { return first.id }
        // Sheets, link previews and the like are untitled windows on top of the real one.
        let middle = CGPoint(x: first.frame.midX, y: first.frame.midY)
        let parent = windows.first {
            $0.titled && $0.frame.contains(middle) && $0.frame.width >= first.frame.width && $0.frame.height >= first.frame.height
        }
        return (parent ?? first).id
    }

    static func captureDisplay(_ index: Int, completion: @escaping ((CGImage, CGFloat)?) -> Void) {
        if #available(macOS 14.0, *) {
            let ds = displays()
            guard index >= 1, index <= ds.count else { completion(nil); return }
            SCKCapture.displays(only: [ds[index - 1].id], completion: completion)
            return
        }
        legacyDisplay(index, completion: completion)
    }

    static func captureAllDisplays(completion: @escaping ((CGImage, CGFloat)?) -> Void) {
        if #available(macOS 14.0, *) { SCKCapture.displays(only: nil, completion: completion); return }
        legacyAllDisplays(completion: completion)
    }

    /// Explains a capture failure; almost always a missing or stale Screen Recording permission.
    static func reportFailure(_ error: Error) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "MacGrabber couldn't capture the screen"
        alert.informativeText = """
        macOS refused the capture (\(error.localizedDescription)).

        Open System Settings › Privacy & Security › Screen & System Audio Recording. \
        Remove every MacGrabber entry with the – button, add /Applications/MacGrabber.app with +, \
        turn it on, then quit and reopen MacGrabber.
        """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "OK")
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Legacy (macOS 13): Apple's screencapture tool

    private static func legacyRegion(completion: @escaping ((CGImage, CGFloat)?) -> Void) {
        let url = tempURL()
        run(["-i", "-x", url.path]) { _ in completion(take(url)) }
    }

    private static func legacyWindow(completion: @escaping ((CGImage, CGFloat)?) -> Void) {
        let url = tempURL()
        run(["-i", "-W", "-x", url.path]) { _ in completion(take(url)) }
    }

    private static func legacyDisplay(_ index: Int, completion: @escaping ((CGImage, CGFloat)?) -> Void) {
        let url = tempURL()
        run(["-x", "-D", "\(index)", url.path]) { _ in completion(take(url)) }
    }

    /// Captures every display and stitches them together in their real arrangement.
    private static func legacyAllDisplays(completion: @escaping ((CGImage, CGFloat)?) -> Void) {
        let ds = displays()
        if ds.count <= 1 { legacyDisplay(1, completion: completion); return }
        let urls = ds.map { _ in tempURL() }
        run(["-x"] + urls.map { $0.path }) { _ in
            let shots = urls.map { take($0) }
            var images: [(CGImage, CGRect)] = []
            for (i, s) in shots.enumerated() {
                if let s = s { images.append((s.0, ds[i].bounds)) }
            }
            guard !images.isEmpty else { completion(nil); return }
            completion(stitch(images))
        }
    }

    static func stitch(_ parts: [(CGImage, CGRect)]) -> (CGImage, CGFloat)? {
        let union = parts.map { $0.1 }.reduce(CGRect.null) { $0.union($1) }
        let scale = parts.map { CGFloat($0.0.width) / max(1, $0.1.width) }.max() ?? 1
        let W = Int((union.width * scale).rounded()), H = Int((union.height * scale).rounded())
        guard let ctx = makeBitmapContext(width: W, height: H) else { return nil }
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
        ctx.interpolationQuality = .high
        for (img, b) in parts {
            let x = (b.minX - union.minX) * scale
            let yTop = (b.minY - union.minY) * scale
            let w = b.width * scale, h = b.height * scale
            ctx.draw(img, in: CGRect(x: x, y: CGFloat(H) - yTop - h, width: w, height: h))
        }
        guard let out = ctx.makeImage() else { return nil }
        return (out, max(1, scale.rounded()))
    }
}
