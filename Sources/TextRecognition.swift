import AppKit
import UniformTypeIdentifiers
import Vision

enum TextRecognizer {
    /// Runs Apple's on-device Vision text recognition. Nothing leaves the Mac.
    static func recognize(_ image: CGImage, completion: @escaping (Result<String, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            if #available(macOS 13.0, *) { request.automaticallyDetectsLanguage = true }
            let handler = VNImageRequestHandler(cgImage: image, options: [:])
            do {
                try handler.perform([request])
                let observations = request.results ?? []
                let text = joinLines(observations)
                DispatchQueue.main.async { completion(.success(text)) }
            } catch {
                DispatchQueue.main.async { completion(.failure(error)) }
            }
        }
    }

    /// Joins recognised lines, inserting blank lines where there is a large vertical gap.
    private static func joinLines(_ obs: [VNRecognizedTextObservation]) -> String {
        var out: [String] = []
        var lastBox: CGRect?
        for o in obs {
            guard let s = o.topCandidates(1).first?.string else { continue }
            let box = o.boundingBox
            if let lb = lastBox {
                let gap = lb.minY - box.maxY
                if gap > max(lb.height, box.height) * 1.2 { out.append("") }
            }
            out.append(s)
            lastBox = box
        }
        return out.joined(separator: "\n")
    }
}

enum TextFormat: Int, CaseIterable {
    case txt, rtf, pdf, odt, docx, markdown, html

    var title: String {
        switch self {
        case .txt: return "Plain Text (.txt)"
        case .rtf: return "Rich Text (.rtf)"
        case .pdf: return "PDF (.pdf)"
        case .odt: return "OpenDocument Text (.odt)"
        case .docx: return "Word (.docx)"
        case .markdown: return "Markdown (.md)"
        case .html: return "HTML (.html)"
        }
    }

    var type: UTType {
        switch self {
        case .txt: return .plainText
        case .rtf: return .rtf
        case .pdf: return .pdf
        case .odt: return UTType(filenameExtension: "odt") ?? .data
        case .docx: return UTType(filenameExtension: "docx") ?? .data
        case .markdown: return UTType(filenameExtension: "md") ?? .plainText
        case .html: return .html
        }
    }
}

/// Window showing recognised text, editable, with Copy and Save As.
final class TextResultWindowController: NSWindowController, NSWindowDelegate {
    private let textView: NSTextView
    private let statusLabel = NSTextField(labelWithString: "")
    private let formatPopup = NSPopUpButton()

    init(text: String) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 480),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "MacGrabber — Recognised Text"
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 420, height: 300)

        let scroll = NSTextView.scrollableTextView()
        textView = scroll.documentView as! NSTextView
        super.init(window: window)
        window.delegate = self

        textView.isRichText = false
        textView.font = .systemFont(ofSize: 14)
        textView.textContainerInset = NSSize(width: 10, height: 10)
        textView.allowsUndo = true
        textView.string = text

        let lines = text.isEmpty ? 0 : text.components(separatedBy: "\n").filter { !$0.isEmpty }.count
        statusLabel.stringValue = text.isEmpty
            ? "No text was found in the image."
            : "\(lines) line\(lines == 1 ? "" : "s") recognised. You can edit the text before copying or saving."
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.font = .systemFont(ofSize: 12)
        statusLabel.lineBreakMode = .byTruncatingTail

        let copyButton = NSButton(title: "Copy Text", target: self, action: #selector(copyText(_:)))
        let saveButton = NSButton(title: "Save As…", target: self, action: #selector(saveText(_:)))
        saveButton.keyEquivalent = "s"
        saveButton.keyEquivalentModifierMask = .command
        let bar = NSStackView(views: [statusLabel, NSView(), copyButton, saveButton])
        bar.spacing = 8
        bar.edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 10, right: 12)
        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let root = NSView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        bar.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(scroll)
        root.addSubview(bar)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: root.topAnchor),
            bar.topAnchor.constraint(equalTo: scroll.bottomAnchor),
            bar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        window.contentView = root
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc func copyText(_ sender: Any?) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(textView.string, forType: .string)
        if let v = window?.contentView { showToast("Text copied to the clipboard", in: v) }
    }

    @objc func saveText(_ sender: Any?) {
        guard let window = window else { return }
        let panel = NSSavePanel()
        formatPopup.removeAllItems()
        formatPopup.addItems(withTitles: TextFormat.allCases.map { $0.title })
        formatPopup.selectItem(at: UserDefaults.standard.object(forKey: "textFormat") as? Int ?? 0)
        formatPopup.target = self
        formatPopup.action = #selector(textFormatChanged(_:))
        let label = NSTextField(labelWithString: "Format:")
        let acc = NSStackView(views: [label, formatPopup])
        acc.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        panel.accessoryView = acc
        currentPanel = panel
        let format = TextFormat(rawValue: formatPopup.indexOfSelectedItem) ?? .txt
        panel.allowedContentTypes = [format.type]
        panel.nameFieldStringValue = timestampedName("MacGrabber Text")
        panel.isExtensionHidden = false
        panel.beginSheetModal(for: window) { [weak self] resp in
            guard let self = self, resp == .OK, let url = panel.url else { return }
            let fmt = TextFormat(rawValue: self.formatPopup.indexOfSelectedItem) ?? .txt
            UserDefaults.standard.set(fmt.rawValue, forKey: "textFormat")
            do {
                try TextResultWindowController.write(self.textView.string, format: fmt, to: url)
                if let v = window.contentView { showToast("Saved \(url.lastPathComponent)", in: v) }
            } catch {
                NSAlert(error: error).beginSheetModal(for: window, completionHandler: nil)
            }
        }
    }

    private weak var currentPanel: NSSavePanel?

    @objc private func textFormatChanged(_ sender: Any?) {
        let f = TextFormat(rawValue: formatPopup.indexOfSelectedItem) ?? .txt
        currentPanel?.allowedContentTypes = [f.type]
    }

    static func write(_ text: String, format: TextFormat, to url: URL) throws {
        let attr = NSAttributedString(string: text, attributes: [
            .font: NSFont(name: "Helvetica", size: 12) ?? NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor.black,
        ])
        let range = NSRange(location: 0, length: attr.length)
        switch format {
        case .txt, .markdown:
            try text.write(to: url, atomically: true, encoding: .utf8)
        case .rtf:
            try attr.data(from: range, documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]).write(to: url)
        case .odt:
            try attr.data(from: range, documentAttributes: [.documentType: NSAttributedString.DocumentType.openDocument]).write(to: url)
        case .docx:
            try attr.data(from: range, documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML]).write(to: url)
        case .html:
            try attr.data(from: range, documentAttributes: [.documentType: NSAttributedString.DocumentType.html]).write(to: url)
        case .pdf:
            try writePDF(attr, to: url)
        }
    }

    /// Lays the text out on A4/Letter pages (from the default printer settings) and saves it as PDF.
    private static func writePDF(_ attr: NSAttributedString, to url: URL) throws {
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL.rawValue] = url
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.topMargin = 54; info.bottomMargin = 54; info.leftMargin = 54; info.rightMargin = 54
        let width = info.paperSize.width - info.leftMargin - info.rightMargin
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 100))
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.textContainer?.widthTracksTextView = true
        tv.textStorage?.setAttributedString(attr)
        if let lm = tv.layoutManager, let tc = tv.textContainer {
            lm.ensureLayout(for: tc)
            let used = lm.usedRect(for: tc)
            tv.frame.size.height = max(used.height + 20, 100)
        }
        let op = NSPrintOperation(view: tv, printInfo: info)
        op.showsPrintPanel = false
        op.showsProgressPanel = false
        if !op.run() { throw ExportError.writeFailed("PDF") }
    }
}
