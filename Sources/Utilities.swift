import AppKit
import ImageIO
import UniformTypeIdentifiers

/// A plain view with a top-left origin.
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// Keeps the document centred when it is smaller than the visible area.
final class CenteringClipView: NSClipView {
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var rect = super.constrainBoundsRect(proposedBounds)
        if let doc = documentView {
            if rect.width > doc.frame.width {
                rect.origin.x = (doc.frame.width - rect.width) / 2
            }
            if rect.height > doc.frame.height {
                rect.origin.y = (doc.frame.height - rect.height) / 2
            }
        }
        return rect
    }
}

let sRGBSpace = CGColorSpace(name: CGColorSpace.sRGB)!

/// Draws a CGImage upright into a flipped (y-down) context.
func drawImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
    ctx.saveGState()
    ctx.translateBy(x: rect.minX, y: rect.maxY)
    ctx.scaleBy(x: 1, y: -1)
    ctx.draw(image, in: CGRect(origin: .zero, size: rect.size))
    ctx.restoreGState()
}

func makeBitmapContext(width: Int, height: Int) -> CGContext? {
    CGContext(data: nil, width: max(1, width), height: max(1, height), bitsPerComponent: 8,
              bytesPerRow: 0, space: sRGBSpace,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
}

func scaledImage(_ image: CGImage, to size: CGSize) -> CGImage? {
    let w = max(1, Int(size.width.rounded())), h = max(1, Int(size.height.rounded()))
    guard let ctx = makeBitmapContext(width: w, height: h) else { return nil }
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    return ctx.makeImage()
}

func encodeImage(_ image: CGImage, type: UTType, properties: [CFString: Any] = [:]) -> Data? {
    let data = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { return nil }
    CGImageDestinationAddImage(dest, image, properties as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { return nil }
    return data as Data
}

/// Loads an image and works out its pixels-per-point scale from the DPI (screencapture writes 144 DPI on Retina).
func loadImage(at url: URL) -> (CGImage, CGFloat)? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
    var unit: CGFloat = 1
    if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
       let dpi = props[kCGImagePropertyDPIWidth] as? Double, dpi > 72 {
        unit = CGFloat(dpi / 72.0)
    }
    return (img, max(1, min(4, unit.rounded())))
}

func cgImage(from nsImage: NSImage) -> (CGImage, CGFloat)? {
    var rect = CGRect(origin: .zero, size: nsImage.size)
    guard let cg = nsImage.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
    let unit = nsImage.size.width > 0 ? CGFloat(cg.width) / nsImage.size.width : 1
    return (cg, max(1, min(4, unit.rounded())))
}

func timestampedName(_ prefix: String = "MacGrabber") -> String {
    let f = DateFormatter()
    f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
    return "\(prefix) \(f.string(from: Date()))"
}

func boundingRect(_ points: [CGPoint]) -> CGRect {
    guard let f = points.first else { return .zero }
    var minX = f.x, minY = f.y, maxX = f.x, maxY = f.y
    for p in points {
        minX = min(minX, p.x); minY = min(minY, p.y)
        maxX = max(maxX, p.x); maxY = max(maxY, p.y)
    }
    return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
}

func rectFrom(_ a: CGPoint, _ b: CGPoint, square: Bool = false) -> CGRect {
    var dx = b.x - a.x, dy = b.y - a.y
    if square {
        let m = max(abs(dx), abs(dy))
        dx = dx < 0 ? -m : m
        dy = dy < 0 ? -m : m
    }
    return CGRect(x: min(a.x, a.x + dx), y: min(a.y, a.y + dy), width: abs(dx), height: abs(dy))
}

/// Snaps a point to the nearest 45° direction from an anchor.
func snap45(from a: CGPoint, to p: CGPoint) -> CGPoint {
    let dx = p.x - a.x, dy = p.y - a.y
    let len = hypot(dx, dy)
    let step = CGFloat.pi / 4
    let angle = (atan2(dy, dx) / step).rounded() * step
    return CGPoint(x: a.x + len * cos(angle), y: a.y + len * sin(angle))
}

/// Handle order: 0 TL, 1 T, 2 TR, 3 R, 4 BR, 5 B, 6 BL, 7 L (y-down coordinates).
func rectHandles(_ r: CGRect) -> [CGPoint] {
    [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
     CGPoint(x: r.maxX, y: r.midY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.midX, y: r.maxY),
     CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.midY)]
}

func resizeRect(_ r: CGRect, handle: Int, to p: CGPoint) -> CGRect {
    var minX = r.minX, minY = r.minY, maxX = r.maxX, maxY = r.maxY
    switch handle {
    case 0: minX = p.x; minY = p.y
    case 1: minY = p.y
    case 2: maxX = p.x; minY = p.y
    case 3: maxX = p.x
    case 4: maxX = p.x; maxY = p.y
    case 5: maxY = p.y
    case 6: minX = p.x; maxY = p.y
    case 7: minX = p.x
    default: break
    }
    return CGRect(x: min(minX, maxX), y: min(minY, maxY), width: abs(maxX - minX), height: abs(maxY - minY))
}

func strokePath(_ ctx: CGContext, _ path: CGPath, color: NSColor, width: CGFloat,
                cap: CGLineCap = .round, join: CGLineJoin = .round) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.setStrokeColor(color.cgColor)
    ctx.setLineWidth(width)
    ctx.setLineCap(cap)
    ctx.setLineJoin(join)
    ctx.strokePath()
    ctx.restoreGState()
}

extension NSColor {
    func isClose(to other: NSColor) -> Bool {
        guard let a = usingColorSpace(.sRGB), let b = other.usingColorSpace(.sRGB) else { return false }
        return abs(a.redComponent - b.redComponent) < 0.01 &&
            abs(a.greenComponent - b.greenComponent) < 0.01 &&
            abs(a.blueComponent - b.blueComponent) < 0.01
    }
}

/// Shows a short message floating over a view, then fades it out.
func showToast(_ text: String, in view: NSView) {
    let box = NSView()
    box.wantsLayer = true
    box.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.78).cgColor
    box.layer?.cornerRadius = 9
    box.translatesAutoresizingMaskIntoConstraints = false
    let label = NSTextField(labelWithString: text)
    label.font = .systemFont(ofSize: 13, weight: .medium)
    label.textColor = .white
    label.translatesAutoresizingMaskIntoConstraints = false
    box.addSubview(label)
    view.addSubview(box)
    NSLayoutConstraint.activate([
        label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 16),
        label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -16),
        label.topAnchor.constraint(equalTo: box.topAnchor, constant: 9),
        label.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -9),
        box.centerXAnchor.constraint(equalTo: view.centerXAnchor),
        box.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -28),
    ])
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.4
            box.animator().alphaValue = 0
        }, completionHandler: { box.removeFromSuperview() })
    }
}
