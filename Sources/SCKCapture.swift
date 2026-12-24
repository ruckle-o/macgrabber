import AppKit
import ScreenCaptureKit

/// A frozen image of one display, taken just before the selection overlay appears.
struct DisplayShot {
    let image: CGImage
    let displayID: CGDirectDisplayID
    let cgBounds: CGRect   // global display coordinates (points, y-down)
}

/// An on-screen window that can be picked in window mode.
struct PickableWindow {
    let id: CGWindowID
    let cgFrame: CGRect    // global display coordinates (points, y-down)
}

enum SelectionMode { case region, window }

/// In-process capture with ScreenCaptureKit (macOS 14+).
@available(macOS 14.0, *)
enum SCKCapture {
    private static func content() async throws -> SCShareableContent {
        try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    }

    private static func shots(_ content: SCShareableContent, only ids: Set<CGDirectDisplayID>?) async throws -> [DisplayShot] {
        var result: [DisplayShot] = []
        for d in content.displays where ids?.contains(d.displayID) ?? true {
            let filter = SCContentFilter(display: d, excludingWindows: [])
            let scale = CGFloat(filter.pointPixelScale)
            let cfg = SCStreamConfiguration()
            cfg.width = Int(CGFloat(d.width) * scale)
            cfg.height = Int(CGFloat(d.height) * scale)
            cfg.showsCursor = false
            cfg.captureResolution = .best
            let img = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
            result.append(DisplayShot(image: img, displayID: d.displayID, cgBounds: CGDisplayBounds(d.displayID)))
        }
        return result
    }

    /// Whole displays (all of them when `only` is nil), stitched in their real arrangement.
    static func displays(only ids: Set<CGDirectDisplayID>?, completion: @escaping ((CGImage, CGFloat)?) -> Void) {
        Task {
            do {
                let shots = try await shots(try await content(), only: ids)
                let parts = shots.map { ($0.image, $0.cgBounds) }
                let result: (CGImage, CGFloat)?
                if parts.count == 1, let s = shots.first {
                    result = (s.image, max(1, (CGFloat(s.image.width) / max(1, s.cgBounds.width)).rounded()))
                } else {
                    result = ScreenCapture.stitch(parts)
                }
                await MainActor.run { completion(result) }
            } catch {
                await MainActor.run {
                    ScreenCapture.reportFailure(error)
                    completion(nil)
                }
            }
        }
    }

    /// Freezes every display, then lets the user drag a region or pick a window.
    static func interactive(mode: SelectionMode, completion: @escaping ((CGImage, CGFloat)?) -> Void) {
        Task {
            do {
                let content = try await content()
                let shots = try await shots(content, only: nil)
                let scWindows = Dictionary(content.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { a, _ in a })
                let pickable = orderedWindows().filter { scWindows[$0.id] != nil }
                await MainActor.run {
                    let overlay = SelectionOverlay(shots: shots, windows: pickable, mode: mode)
                    overlay.onRegion = { completion($0) }
                    overlay.onCancel = { completion(nil) }
                    overlay.onWindow = { id in
                        guard let w = scWindows[id] else { completion(nil); return }
                        captureWindow(w, completion: completion)
                    }
                    overlay.show()
                }
            } catch {
                await MainActor.run {
                    ScreenCapture.reportFailure(error)
                    completion(nil)
                }
            }
        }
    }

    /// One window, straight away.
    static func window(_ id: CGWindowID, completion: @escaping ((CGImage, CGFloat)?) -> Void) {
        Task {
            do {
                let found = try await content().windows.first { $0.windowID == id }
                await MainActor.run {
                    // It can have closed in the meantime.
                    if let w = found { captureWindow(w, completion: completion) } else { NSSound.beep(); completion(nil) }
                }
            } catch {
                await MainActor.run {
                    ScreenCapture.reportFailure(error)
                    completion(nil)
                }
            }
        }
    }

    private static func captureWindow(_ w: SCWindow, completion: @escaping ((CGImage, CGFloat)?) -> Void) {
        Task {
            do {
                let filter = SCContentFilter(desktopIndependentWindow: w)
                let scale = CGFloat(filter.pointPixelScale)
                let cfg = SCStreamConfiguration()
                cfg.width = Int(w.frame.width * scale)
                cfg.height = Int(w.frame.height * scale)
                cfg.showsCursor = false
                cfg.captureResolution = .best
                let img = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
                await MainActor.run { completion((img, max(1, scale.rounded()))) }
            } catch {
                await MainActor.run {
                    ScreenCapture.reportFailure(error)
                    completion(nil)
                }
            }
        }
    }

    /// Normal app windows, front-most first, excluding MacGrabber's own.
    private static func orderedWindows() -> [PickableWindow] {
        let myPID = Int(ProcessInfo.processInfo.processIdentifier)
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] else { return [] }
        var out: [PickableWindow] = []
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowOwnerPID as String] as? Int) != myPID,
                  let num = info[kCGWindowNumber as String] as? Int,
                  let b = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: b),
                  rect.width > 30, rect.height > 30 else { continue }
            if let alpha = info[kCGWindowAlpha as String] as? Double, alpha <= 0 { continue }
            out.append(PickableWindow(id: CGWindowID(num), cgFrame: rect))
        }
        return out
    }
}

// MARK: - Selection overlay

private final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Full-screen overlay on every display showing the frozen screen. Drag to select a region,
/// press Space to switch to window picking, Esc to cancel.
final class SelectionOverlay {
    private static var active: SelectionOverlay?

    let shots: [DisplayShot]
    let windows: [PickableWindow]
    var mode: SelectionMode
    var hovered: PickableWindow?
    var onRegion: (((CGImage, CGFloat)) -> Void)?
    var onWindow: ((CGWindowID) -> Void)?
    var onCancel: (() -> Void)?
    private var overlayWindows: [NSWindow] = []
    private var finished = false

    init(shots: [DisplayShot], windows: [PickableWindow], mode: SelectionMode) {
        self.shots = shots
        self.windows = windows
        self.mode = mode
    }

    static var mainScreenHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    func show() {
        SelectionOverlay.active?.cancel()
        SelectionOverlay.active = self
        let mouse = NSEvent.mouseLocation
        var keyWindow: NSWindow?
        for shot in shots {
            guard let screen = NSScreen.screens.first(where: {
                ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == shot.displayID
            }) else { continue }
            let w = OverlayWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.setFrame(screen.frame, display: false)
            w.level = .screenSaver
            w.isOpaque = true
            w.hasShadow = false
            w.isReleasedWhenClosed = false
            w.acceptsMouseMovedEvents = true
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            let view = OverlayView(shot: shot, screenFrame: screen.frame, owner: self)
            w.contentView = view
            w.orderFrontRegardless()
            overlayWindows.append(w)
            if screen.frame.contains(mouse) { keyWindow = w }
        }
        NSApp.activate(ignoringOtherApps: true)
        let k = keyWindow ?? overlayWindows.first
        k?.makeKeyAndOrderFront(nil)
        k?.makeFirstResponder(k?.contentView)
        NSCursor.crosshair.set()
        if mode == .window { updateHover(cgPoint: SelectionOverlay.cgPoint(fromCocoa: mouse)) }
    }

    static func cgPoint(fromCocoa p: CGPoint) -> CGPoint { CGPoint(x: p.x, y: mainScreenHeight - p.y) }

    func updateHover(cgPoint p: CGPoint) {
        let h = windows.first { $0.cgFrame.contains(p) }
        if h?.id != hovered?.id {
            hovered = h
            redraw()
        }
    }

    func toggleMode() {
        mode = mode == .region ? .window : .region
        hovered = nil
        if mode == .window { updateHover(cgPoint: SelectionOverlay.cgPoint(fromCocoa: NSEvent.mouseLocation)) }
        redraw()
    }

    func redraw() { overlayWindows.forEach { $0.contentView?.needsDisplay = true } }

    private func close() {
        finished = true
        for w in overlayWindows {
            (w.contentView as? OverlayView)?.detach()
            w.ignoresMouseEvents = true
            w.orderOut(nil)
        }
        overlayWindows.removeAll()
        NSCursor.arrow.set()
        SelectionOverlay.active = nil
    }

    func cancel() {
        guard !finished else { return }
        close()
        onCancel?()
    }

    func finishRegion(_ image: CGImage, scale: CGFloat) {
        guard !finished else { return }
        close()
        onRegion?((image, scale))
    }

    func finishWindow(_ id: CGWindowID) {
        guard !finished else { return }
        close()
        // Let the overlay leave the screen before the window is captured.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.onWindow?(id) }
    }
}

private final class OverlayView: NSView {
    let shot: DisplayShot
    let screenFrame: CGRect
    /// Weak: macOS can still deliver a late mouse event to a view after its overlay has
    /// closed and been freed (an `unowned` reference crashed the app in that case).
    weak var owner: SelectionOverlay?
    private var dragStart: CGPoint?
    private var dragCurrent: CGPoint?

    init(shot: DisplayShot, screenFrame: CGRect, owner: SelectionOverlay) {
        self.shot = shot
        self.screenFrame = screenFrame
        self.owner = owner
        super.init(frame: CGRect(origin: .zero, size: screenFrame.size))
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect, .cursorUpdate],
                                       owner: self, userInfo: nil))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func cursorUpdate(with event: NSEvent) { NSCursor.crosshair.set() }

    private var pixelScale: CGFloat { CGFloat(shot.image.width) / max(1, bounds.width) }

    private var selection: CGRect? {
        guard let a = dragStart, let b = dragCurrent else { return nil }
        return rectFrom(a, b)
    }

    /// Global y-down rect → this view's local (y-up) coordinates.
    private func local(_ cg: CGRect) -> CGRect {
        let cocoaY = SelectionOverlay.mainScreenHeight - cg.maxY
        return CGRect(x: cg.minX - screenFrame.minX, y: cocoaY - screenFrame.minY, width: cg.width, height: cg.height)
    }

    private func globalCG(_ p: CGPoint) -> CGPoint {
        SelectionOverlay.cgPoint(fromCocoa: CGPoint(x: p.x + screenFrame.minX, y: p.y + screenFrame.minY))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, let owner = owner else { return }
        ctx.interpolationQuality = .high
        ctx.draw(shot.image, in: bounds)

        var hole: CGRect?
        if owner.mode == .region { hole = selection } else if let h = owner.hovered { hole = local(h.cgFrame) }

        let dim = CGMutablePath()
        dim.addRect(bounds)
        if let h = hole { dim.addRect(h) }
        ctx.addPath(dim)
        ctx.setFillColor(NSColor.black.withAlphaComponent(owner.mode == .window ? 0.25 : 0.35).cgColor)
        ctx.fillPath(using: .evenOdd)

        if let h = hole {
            if owner.mode == .window {
                ctx.setFillColor(Theme.green.withAlphaComponent(0.18).cgColor)
                ctx.fill(h)
            }
            ctx.setStrokeColor(owner.mode == .window ? Theme.green.cgColor : NSColor.white.cgColor)
            ctx.setLineWidth(owner.mode == .window ? 3 : 1)
            ctx.stroke(h.insetBy(dx: 0.5, dy: 0.5))
            if owner.mode == .region {
                let s = pixelScale
                label("\(Int(h.width * s)) × \(Int(h.height * s))",
                      at: CGPoint(x: h.minX + 4, y: h.minY - 22 >= 0 ? h.minY - 22 : h.maxY + 6))
            }
        }

        let hint = owner.mode == .region
            ? "Drag to select an area  ·  Space: pick a window  ·  Esc: cancel"
            : "Click a window to capture it  ·  Space: select an area  ·  Esc: cancel"
        let size = (hint as NSString).size(withAttributes: hintAttrs)
        label(hint, at: CGPoint(x: (bounds.width - size.width) / 2, y: bounds.height - 60), big: true)
    }

    private var hintAttrs: [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: 14, weight: .medium), .foregroundColor: NSColor.white]
    }

    private func label(_ text: String, at p: CGPoint, big: Bool = false) {
        let attrs: [NSAttributedString.Key: Any] = big ? hintAttrs
            : [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.white]
        let size = (text as NSString).size(withAttributes: attrs)
        let pad: CGFloat = big ? 10 : 5
        let bg = CGRect(x: p.x - pad, y: p.y - pad / 2, width: size.width + pad * 2, height: size.height + pad)
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: bg, xRadius: 6, yRadius: 6).fill()
        (text as NSString).draw(at: p, withAttributes: attrs)
    }

    override func mouseMoved(with event: NSEvent) {
        guard let owner = owner else { return }
        if owner.mode == .window { owner.updateHover(cgPoint: globalCG(convert(event.locationInWindow, from: nil))) }
    }

    override func mouseDown(with event: NSEvent) {
        guard let owner = owner else { return }
        let p = convert(event.locationInWindow, from: nil)
        if owner.mode == .region {
            dragStart = p
            dragCurrent = p
            needsDisplay = true
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let owner = owner, owner.mode == .region, dragStart != nil else { return }
        let p = convert(event.locationInWindow, from: nil)
        dragCurrent = CGPoint(x: max(0, min(bounds.width, p.x)), y: max(0, min(bounds.height, p.y)))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let owner = owner else { return }
        if owner.mode == .window {
            owner.updateHover(cgPoint: globalCG(convert(event.locationInWindow, from: nil)))
            if let h = owner.hovered { owner.finishWindow(h.id) }
            return
        }
        defer { dragStart = nil; dragCurrent = nil; needsDisplay = true }
        guard let r = selection, r.width >= 4, r.height >= 4 else { return }
        let s = pixelScale
        let px = CGRect(x: r.minX * s, y: (bounds.height - r.maxY) * s, width: r.width * s, height: r.height * s).integral
        guard let cropped = shot.image.cropping(to: px) else { return }
        owner.finishRegion(cropped, scale: max(1, s.rounded()))
    }

    override func keyDown(with event: NSEvent) {
        guard let owner = owner else { return }
        switch event.keyCode {
        case 53: owner.cancel()                    // Esc
        case 49: dragStart = nil; owner.toggleMode() // Space
        default: super.keyDown(with: event)
        }
    }

    override func rightMouseDown(with event: NSEvent) { owner?.cancel() }

    /// Stops all mouse tracking; called when the overlay closes.
    func detach() {
        trackingAreas.forEach { removeTrackingArea($0) }
        owner = nil
    }
}
