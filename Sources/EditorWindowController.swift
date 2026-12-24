import AppKit

final class EditorWindowController: NSWindowController, NSWindowDelegate, CanvasViewDelegate, InspectorDelegate,
    NSMenuItemValidation {
    let canvas: CanvasView
    let inspector = InspectorView()
    let scrollView = NSScrollView()
    private var closeAfterSave = false

    init(image: CGImage, unit: CGFloat) {
        canvas = CanvasView(image: image, unit: unit)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        super.init(window: window)
        window.delegate = self
        buildContent()
        updateTitle()
        sizeWindow()

        canvas.delegate = self
        inspector.delegate = self
        inspector.setTool(.pen)
        inspector.setUndoState(canUndo: false, canRedo: false)
        canvas.setTool(.pen)
        canvas.style = inspector.style
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func buildContent() {
        guard let window = window else { return }
        let root = NSView()
        inspector.translatesAutoresizingMaskIntoConstraints = false

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.contentView = CenteringClipView()
        scrollView.documentView = canvas
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.allowsMagnification = true
        scrollView.minMagnification = 0.05
        scrollView.maxMagnification = 16
        scrollView.backgroundColor = Theme.canvasBackground
        scrollView.drawsBackground = true

        let divider = DividerView()
        divider.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(inspector)
        root.addSubview(divider)
        root.addSubview(scrollView)
        NSLayoutConstraint.activate([
            inspector.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            inspector.topAnchor.constraint(equalTo: root.topAnchor),
            inspector.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: inspector.trailingAnchor),
            divider.topAnchor.constraint(equalTo: root.topAnchor),
            divider.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            divider.widthAnchor.constraint(equalToConstant: 1),
            scrollView.leadingAnchor.constraint(equalTo: divider.trailingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: root.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        window.contentView = root
        window.titlebarAppearsTransparent = true
        window.backgroundColor = Theme.titlebar
        window.minSize = NSSize(width: 760, height: 560)
    }

    private func sizeWindow() {
        guard let window = window else { return }
        let screen = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let img = canvas.imageSize
        let ptW = img.width / canvas.unit, ptH = img.height / canvas.unit
        let w = min(screen.width * 0.92, max(980, ptW + InspectorView.panelWidth + 60))
        let h = min(screen.height * 0.92, max(680, ptH + 140))
        window.setContentSize(NSSize(width: w, height: h))
        window.center()
    }

    func updateTitle() {
        let s = canvas.imageSize
        window?.title = "MacGrabber — \(Int(s.width)) × \(Int(s.height)) px"
    }

    // MARK: Zoom

    func zoomToFit() {
        scrollView.layoutSubtreeIfNeeded()
        let avail = scrollView.contentSize
        let img = canvas.imageSize
        guard img.width > 0, img.height > 0 else { return }
        let fit = min((avail.width - 32) / img.width, (avail.height - 32) / img.height)
        let mag = max(scrollView.minMagnification, min(fit, 1 / canvas.unit))
        scrollView.magnification = mag
        canvas.needsDisplay = true
    }

    @objc func zoomToFitAction(_ sender: Any?) { zoomToFit() }

    @objc func zoomIn(_ sender: Any?) {
        scrollView.animator().magnification = min(scrollView.maxMagnification, scrollView.magnification * 1.25)
    }

    @objc func zoomOut(_ sender: Any?) {
        scrollView.animator().magnification = max(scrollView.minMagnification, scrollView.magnification / 1.25)
    }

    @objc func zoomActualSize(_ sender: Any?) {
        scrollView.animator().magnification = 1 / canvas.unit
    }

    // MARK: Commands

    @objc func copy(_ sender: Any?) {
        guard let img = canvas.renderFinal() else { NSSound.beep(); return }
        Exporter.copyToPasteboard(img, unit: canvas.unit)
        if let v = window?.contentView { showToast("Image copied — paste it anywhere with ⌘V", in: v) }
    }

    @objc func paste(_ sender: Any?) {
        AppDelegate.shared.editFromClipboard(sender)
    }

    @objc func saveImage(_ sender: Any?) {
        guard let window = window else { return }
        Exporter.runSavePanel(window: window, canvas: canvas) { [weak self] ok in
            if ok, self?.closeAfterSave == true { self?.window?.close() }
            self?.closeAfterSave = false
        }
    }

    @objc func printImage(_ sender: Any?) {
        guard let window = window, let img = canvas.renderFinal() else { return }
        Exporter.print(image: img, unit: canvas.unit, window: window)
    }

    @objc func resizeImage(_ sender: Any?) {
        guard let window = window else { return }
        canvas.commitTextEditing()
        inspector.setResizing(true)
        ResizePanel(original: canvas.imageSize).run(on: window, onClose: { [weak self] in
            self?.inspector.setResizing(false)
        }, completion: { [weak self] size in
            self?.canvas.resizeImage(to: size)
        })
    }

    @objc func cropTool(_ sender: Any?) { select(tool: .crop) }

    @objc func extractText(_ sender: Any?) {
        guard var img = canvas.renderFinal(watermarked: false, spotlights: false) else { return }   // OCR: leave the stamp and grey layer out
        if canvas.tool == .crop, let r = canvas.cropRect, r.width > 4, r.height > 4, let c = img.cropping(to: r.integral) {
            img = c
        }
        if let v = window?.contentView { showToast("Recognising text…", in: v) }
        TextRecognizer.recognize(img) { result in
            AppDelegate.shared.showRecognizedText(result)
        }
    }

    @objc func selectToolFromMenu(_ sender: NSMenuItem) {
        if let t = Tool(rawValue: sender.tag) { select(tool: t) }
    }

    func select(tool t: Tool) {
        inspector.setTool(t)
        canvas.setTool(t)
        inspector.updateVisibility(selection: canvas.selected)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(selectToolFromMenu(_:)) {
            menuItem.state = canvas.tool.rawValue == menuItem.tag ? .on : .off
        }
        return true
    }

    // MARK: CanvasViewDelegate

    func canvasSelectionDidChange(_ canvas: CanvasView) {
        if let s = canvas.selected {
            inspector.reflect(s)
            canvas.style = inspector.style
        } else {
            inspector.showNextBullet(canvas.nextBullet)
        }
        inspector.updateVisibility(selection: canvas.selected)
    }

    func canvasDidChange(_ canvas: CanvasView) {
        if canvas.selected == nil { inspector.showNextBullet(canvas.nextBullet) }
        if let s = canvas.annotations.lazy.compactMap({ $0 as? SpotlightAnnotation }).first { inspector.showLayer(dim: s.dim, blur: s.blur) }
        window?.isDocumentEdited = canvas.isDirty
        inspector.setUndoState(canUndo: canvas.canUndo, canRedo: canvas.canRedo)
    }

    func canvasImageSizeDidChange(_ canvas: CanvasView) {
        updateTitle()
        DispatchQueue.main.async { self.zoomToFit() }
    }

    func canvas(_ canvas: CanvasView, requestsTool tool: Tool) { select(tool: tool) }

    // MARK: InspectorDelegate

    func inspector(_ inspector: InspectorView, didSelect tool: Tool) {
        canvas.setTool(tool)
        inspector.updateVisibility(selection: canvas.selected)
        window?.makeFirstResponder(canvas)
    }

    func inspector(_ inspector: InspectorView, didChange field: StyleField) {
        canvas.style = inspector.style
        canvas.applyStyle(field)
    }

    func inspectorApplyCrop(_ inspector: InspectorView) { canvas.applyCrop() }
    func inspectorCancelCrop(_ inspector: InspectorView) { canvas.cancelCrop() }
    func inspectorDeleteSelection(_ inspector: InspectorView) { canvas.deleteSelection() }
    func inspectorBringToFront(_ inspector: InspectorView) { canvas.bringSelectionToFront() }

    func inspector(_ inspector: InspectorView, perform action: InspectorAction) {
        switch action {
        case .undo: canvas.undo(nil)
        case .redo: canvas.redo(nil)
        case .resize: resizeImage(nil)
        case .fit: zoomToFit()
        case .ocr: extractText(nil)
        case .copy: copy(nil)
        case .print: printImage(nil)
        case .save: saveImage(nil)
        }
        if action != .ocr && action != .save && action != .print { window?.makeFirstResponder(canvas) }
    }

    // MARK: Window

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        canvas.commitTextEditing()
        guard canvas.isDirty else { return true }
        let alert = NSAlert()
        alert.messageText = "Save your edited image before closing?"
        alert.informativeText = "Your edits will be lost if you close without saving."
        alert.addButton(withTitle: "Save…")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Don't Save")
        alert.beginSheetModal(for: sender) { [weak self] resp in
            guard let self = self else { return }
            switch resp {
            case .alertFirstButtonReturn:
                self.closeAfterSave = true
                DispatchQueue.main.async { self.saveImage(nil) }
            case .alertThirdButtonReturn:
                self.canvas.markSaved()
                sender.close()
            default:
                break
            }
        }
        return false
    }

    @objc func undoAction(_ sender: Any?) { canvas.undo(sender) }
    @objc func redoAction(_ sender: Any?) { canvas.redo(sender) }
}

/// A 1-pt vertical line with no intrinsic size (an NSBox separator would collapse the window).
final class DividerView: NSView {
    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric) }
    override func draw(_ dirtyRect: NSRect) {
        Theme.line.setFill()
        bounds.fill()
    }
}

/// "Resize Image" sheet with linked width/height fields.
final class ResizePanel: NSObject, NSTextFieldDelegate {
    private let original: CGSize
    private let widthField = NSTextField()
    private let heightField = NSTextField()
    private let keepAspect = NSButton(checkboxWithTitle: "Keep proportions", target: nil, action: nil)
    private let percentPopup = NSPopUpButton()
    private static let percents = [25, 50, 75, 100, 150, 200]

    init(original: CGSize) {
        self.original = original
        super.init()
    }

    func run(on window: NSWindow, onClose: @escaping () -> Void, completion: @escaping (CGSize) -> Void) {
        widthField.integerValue = Int(original.width)
        heightField.integerValue = Int(original.height)
        widthField.delegate = self
        heightField.delegate = self
        widthField.widthAnchor.constraint(equalToConstant: 90).isActive = true
        heightField.widthAnchor.constraint(equalToConstant: 90).isActive = true
        keepAspect.state = .on
        percentPopup.addItems(withTitles: ResizePanel.percents.map { "\($0)%" })
        percentPopup.selectItem(withTitle: "100%")
        percentPopup.target = self
        percentPopup.action = #selector(percentChanged(_:))

        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "Scale:"), percentPopup, NSGridCell.emptyContentView],
            [NSTextField(labelWithString: "Width:"), widthField, NSTextField(labelWithString: "px")],
            [NSTextField(labelWithString: "Height:"), heightField, NSTextField(labelWithString: "px")],
            [NSGridCell.emptyContentView, keepAspect, NSGridCell.emptyContentView],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowSpacing = 8
        grid.layoutSubtreeIfNeeded()
        grid.frame = NSRect(origin: .zero, size: grid.fittingSize)

        let alert = NSAlert()
        alert.messageText = "Resize Image"
        alert.informativeText = "Current size: \(Int(original.width)) × \(Int(original.height)) pixels. Annotations are scaled too."
        alert.accessoryView = grid
        alert.addButton(withTitle: "Resize")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { resp in
            onClose()
            guard resp == .alertFirstButtonReturn else { return }
            let w = max(1, self.widthField.integerValue), h = max(1, self.heightField.integerValue)
            guard w <= 20000, h <= 20000 else { NSSound.beep(); return }
            if w != Int(self.original.width) || h != Int(self.original.height) {
                completion(CGSize(width: w, height: h))
            }
        }
    }

    @objc private func percentChanged(_ sender: Any?) {
        let p = CGFloat(ResizePanel.percents[max(0, percentPopup.indexOfSelectedItem)]) / 100
        widthField.integerValue = Int((original.width * p).rounded())
        heightField.integerValue = Int((original.height * p).rounded())
    }

    func controlTextDidChange(_ obj: Notification) {
        guard keepAspect.state == .on, let field = obj.object as? NSTextField else { return }
        if field === widthField {
            heightField.integerValue = Int((CGFloat(widthField.integerValue) * original.height / original.width).rounded())
        } else if field === heightField {
            widthField.integerValue = Int((CGFloat(heightField.integerValue) * original.width / original.height).rounded())
        }
    }
}
