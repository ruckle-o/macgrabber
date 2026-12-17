import AppKit
import ImageIO
import UniformTypeIdentifiers

enum ExportFormat: Int, CaseIterable {
    case png, jpeg, gif, pdf, tiff, heic

    var title: String {
        switch self {
        case .png: return "PNG"
        case .jpeg: return "JPEG"
        case .gif: return "GIF"
        case .pdf: return "PDF"
        case .tiff: return "TIFF"
        case .heic: return "HEIC"
        }
    }

    var type: UTType {
        switch self {
        case .png: return .png
        case .jpeg: return .jpeg
        case .gif: return .gif
        case .pdf: return .pdf
        case .tiff: return .tiff
        case .heic: return .heic
        }
    }

    var supportsQuality: Bool { self == .jpeg || self == .heic || self == .pdf }

    var note: String {
        switch self {
        case .png: return "Lossless. Use Scale to make the file smaller."
        case .jpeg: return "Lower quality = smaller file."
        case .gif: return "256 colours. Best for simple graphics."
        case .pdf: return "100% = lossless image; lower = JPEG-compressed."
        case .tiff: return "Lossless, LZW compressed."
        case .heic: return "Very small files, high quality."
        }
    }
}

/// Accessory view shown at the bottom of the Save panel.
final class ExportAccessory: NSView {
    let formatPopup = NSPopUpButton()
    let qualitySlider = NSSlider(value: 85, minValue: 10, maxValue: 100, target: nil, action: nil)
    let qualityLabel = NSTextField(labelWithString: "")
    let scalePopup = NSPopUpButton()
    let noteLabel = NSTextField(labelWithString: "")
    weak var panel: NSSavePanel?

    static let scales: [CGFloat] = [1.0, 0.75, 0.5, 0.25]

    var format: ExportFormat { ExportFormat(rawValue: formatPopup.indexOfSelectedItem) ?? .png }
    var quality: CGFloat { CGFloat(qualitySlider.doubleValue / 100) }
    var scale: CGFloat { ExportAccessory.scales[max(0, scalePopup.indexOfSelectedItem)] }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 460, height: 110))
        formatPopup.addItems(withTitles: ExportFormat.allCases.map { $0.title })
        formatPopup.target = self
        formatPopup.action = #selector(formatChanged(_:))
        qualitySlider.target = self
        qualitySlider.action = #selector(qualityChanged(_:))
        qualitySlider.isContinuous = true
        scalePopup.addItems(withTitles: ["100%", "75%", "50%", "25%"])
        noteLabel.font = .systemFont(ofSize: 11)
        noteLabel.textColor = .secondaryLabelColor

        let defaults = UserDefaults.standard
        formatPopup.selectItem(at: defaults.object(forKey: "exportFormat") as? Int ?? 0)
        qualitySlider.doubleValue = defaults.object(forKey: "exportQuality") as? Double ?? 85

        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "Format:"), formatPopup],
            [NSTextField(labelWithString: "Quality:"), NSStackView(views: [qualitySlider, qualityLabel])],
            [NSTextField(labelWithString: "Scale:"), scalePopup],
            [NSGridCell.emptyContentView, noteLabel],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowSpacing = 8
        grid.translatesAutoresizingMaskIntoConstraints = false
        qualitySlider.widthAnchor.constraint(equalToConstant: 200).isActive = true
        addSubview(grid)
        NSLayoutConstraint.activate([
            grid.centerXAnchor.constraint(equalTo: centerXAnchor),
            grid.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            grid.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
        ])
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func formatChanged(_ sender: Any?) {
        refresh()
        panel?.allowedContentTypes = [format.type]
    }

    @objc private func qualityChanged(_ sender: Any?) { refresh() }

    private func refresh() {
        qualitySlider.isEnabled = format.supportsQuality
        qualityLabel.stringValue = format.supportsQuality ? "\(Int(qualitySlider.doubleValue))%" : "—"
        noteLabel.stringValue = format.note
    }

    func remember() {
        UserDefaults.standard.set(formatPopup.indexOfSelectedItem, forKey: "exportFormat")
        UserDefaults.standard.set(qualitySlider.doubleValue, forKey: "exportQuality")
    }
}

enum ExportError: LocalizedError {
    case renderFailed, writeFailed(String)
    var errorDescription: String? {
        switch self {
        case .renderFailed: return "The image could not be rendered."
        case let .writeFailed(f): return "The image could not be written as \(f)."
        }
    }
}

enum Exporter {
    /// Shows a Save panel as a sheet and writes the edited image.
    static func runSavePanel(window: NSWindow, canvas: CanvasView, completion: ((Bool) -> Void)? = nil) {
        let panel = NSSavePanel()
        let accessory = ExportAccessory()
        accessory.panel = panel
        panel.accessoryView = accessory
        panel.allowedContentTypes = [accessory.format.type]
        panel.nameFieldStringValue = timestampedName()
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.title = "Save Image"
        panel.prompt = "Save"
        if let dir = UserDefaults.standard.url(forKey: "exportDirectory") { panel.directoryURL = dir }
        panel.beginSheetModal(for: window) { resp in
            guard resp == .OK, let url = panel.url else { completion?(false); return }
            accessory.remember()
            UserDefaults.standard.set(url.deletingLastPathComponent(), forKey: "exportDirectory")
            do {
                try write(canvas: canvas, format: accessory.format, quality: accessory.quality,
                          scale: accessory.scale, to: url)
                canvas.markSaved()
                if let content = window.contentView { showToast("Saved \(url.lastPathComponent)", in: content) }
                completion?(true)
            } catch {
                NSAlert(error: error).beginSheetModal(for: window, completionHandler: nil)
                completion?(false)
            }
        }
    }

    static func write(canvas: CanvasView, format: ExportFormat, quality: CGFloat, scale: CGFloat, to url: URL) throws {
        let opaque = format == .jpeg || format == .gif
        guard let image = canvas.renderFinal(background: opaque ? .white : nil) else { throw ExportError.renderFailed }
        try write(image: image, unit: canvas.unit, format: format, quality: quality, scale: scale, to: url)
    }

    /// Writes any image (used by quick-save, which skips the editor). JPEG and GIF have no
    /// transparency, so transparent areas (e.g. window-capture shadows) are put on white.
    static func write(image source: CGImage, unit: CGFloat, format: ExportFormat, quality: CGFloat,
                      scale: CGFloat, to url: URL) throws {
        var image = source
        if format == .jpeg || format == .gif {
            guard let ctx = makeBitmapContext(width: image.width, height: image.height) else { throw ExportError.renderFailed }
            let r = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fill(r)
            ctx.draw(image, in: r)
            guard let flat = ctx.makeImage() else { throw ExportError.renderFailed }
            image = flat
        }
        if scale < 0.999 {
            guard let s = scaledImage(image, to: CGSize(width: CGFloat(image.width) * scale,
                                                         height: CGFloat(image.height) * scale)) else {
                throw ExportError.renderFailed
            }
            image = s
        }
        let pointScale = unit * scale

        if format == .pdf {
            try writePDF(image: image, quality: quality, pointScale: max(scale, pointScale), to: url)
            return
        }

        var props: [CFString: Any] = [
            kCGImagePropertyDPIWidth: 72 * pointScale,
            kCGImagePropertyDPIHeight: 72 * pointScale,
        ]
        switch format {
        case .jpeg, .heic:
            props[kCGImageDestinationLossyCompressionQuality] = quality
        case .tiff:
            props[kCGImagePropertyTIFFDictionary] = [kCGImagePropertyTIFFCompression: 5]
        default:
            break
        }
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, format.type.identifier as CFString, 1, nil) else {
            throw ExportError.writeFailed(format.title)
        }
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw ExportError.writeFailed(format.title) }
    }

    private static func writePDF(image: CGImage, quality: CGFloat, pointScale: CGFloat, to url: URL) throws {
        var drawImage = image
        if quality < 0.995,
           let jpeg = encodeImage(image, type: .jpeg, properties: [kCGImageDestinationLossyCompressionQuality: quality]),
           let src = CGImageSourceCreateWithData(jpeg as CFData, nil),
           let j = CGImageSourceCreateImageAtIndex(src, 0, nil) {
            drawImage = j
        }
        let s = max(1, pointScale)
        var box = CGRect(x: 0, y: 0, width: CGFloat(image.width) / s, height: CGFloat(image.height) / s)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, [kCGPDFContextCreator: "MacGrabber"] as CFDictionary) else {
            throw ExportError.writeFailed("PDF")
        }
        ctx.beginPDFPage(nil)
        ctx.interpolationQuality = .high
        ctx.draw(drawImage, in: box)
        ctx.endPDFPage()
        ctx.closePDF()
    }

    /// Puts the edited image on the clipboard as PNG and TIFF so any app can paste it.
    static func copyToPasteboard(_ image: CGImage, unit: CGFloat) {
        let pb = NSPasteboard.general
        pb.clearContents()
        let item = NSPasteboardItem()
        if let png = encodeImage(image, type: .png) { item.setData(png, forType: .png) }
        let ns = NSImage(cgImage: image, size: NSSize(width: CGFloat(image.width) / unit, height: CGFloat(image.height) / unit))
        if let tiff = ns.tiffRepresentation { item.setData(tiff, forType: .tiff) }
        pb.writeObjects([item])
    }

    static func print(image: CGImage, unit: CGFloat, window: NSWindow) {
        let size = NSSize(width: CGFloat(image.width) / unit, height: CGFloat(image.height) / unit)
        let imageView = NSImageView(frame: NSRect(origin: .zero, size: size))
        imageView.image = NSImage(cgImage: image, size: size)
        imageView.imageScaling = .scaleProportionallyUpOrDown
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        info.horizontalPagination = .fit
        info.verticalPagination = .fit
        info.isHorizontallyCentered = true
        info.isVerticallyCentered = true
        info.orientation = size.width > size.height ? .landscape : .portrait
        info.jobDisposition = .spool
        let op = NSPrintOperation(view: imageView, printInfo: info)
        op.jobTitle = timestampedName()
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        op.printPanel.options.insert([.showsPaperSize, .showsOrientation, .showsScaling, .showsPreview, .showsCopies])
        op.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
    }
}
