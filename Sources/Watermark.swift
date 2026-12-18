import AppKit
import ImageIO
import UniformTypeIdentifiers

/// The optional watermark/stamp drawn in one or more corners of every capture.
enum Watermark {
    /// Watermarks are scaled down (never up) to fit inside this many image pixels.
    static let maxSize: CGFloat = 200

    struct Corners: OptionSet {
        let rawValue: Int
        static let topLeft = Corners(rawValue: 1)
        static let topRight = Corners(rawValue: 2)
        static let bottomLeft = Corners(rawValue: 4)
        static let bottomRight = Corners(rawValue: 8)
        static let all: [(Corners, String)] = [(.topLeft, "Upper left"), (.topRight, "Upper right"),
                                               (.bottomLeft, "Lower left"), (.bottomRight, "Lower right")]
    }

    /// A snapshot of the watermark settings, taken when a capture is made.
    struct Config {
        let image: CGImage
        let corners: Corners
        let padding: CGFloat
    }

    /// Where MacGrabber keeps its own copy of the chosen image.
    static var storedURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("MacGrabber", isDirectory: true)
            .appendingPathComponent("watermark.png")
    }

    /// The stored watermark image, if one has been chosen.
    static var storedImage: CGImage? {
        guard let src = CGImageSourceCreateWithURL(storedURL as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    /// The current settings, or nil when the watermark is off or incomplete.
    static var current: Config? {
        guard Settings.watermarkEnabled, let img = storedImage else { return nil }
        let corners = Corners(rawValue: Settings.watermarkCorners)
        guard !corners.isEmpty else { return nil }
        return Config(image: img, corners: corners, padding: CGFloat(Settings.watermarkPadding))
    }

    /// Reads a PNG or GIF (first frame) and stores it as PNG, keeping transparency.
    static func importImage(from url: URL) throws -> CGImage {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            throw NSError(domain: "MacGrabber", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "The file could not be read as a PNG or GIF image."])
        }
        try FileManager.default.createDirectory(at: storedURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let dest = CGImageDestinationCreateWithURL(storedURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw NSError(domain: "MacGrabber", code: 2, userInfo: [NSLocalizedDescriptionKey: "The watermark could not be saved."])
        }
        CGImageDestinationAddImage(dest, img, nil)
        guard CGImageDestinationFinalize(dest) else {
            throw NSError(domain: "MacGrabber", code: 2, userInfo: [NSLocalizedDescriptionKey: "The watermark could not be saved."])
        }
        return img
    }

    static func removeStoredImage() { try? FileManager.default.removeItem(at: storedURL) }

    /// The size the watermark is drawn at: its own pixel size, scaled down to fit 200 × 200.
    static func drawSize(of img: CGImage) -> CGSize {
        let w = CGFloat(img.width), h = CGFloat(img.height)
        let k = min(1, maxSize / w, maxSize / h)
        return CGSize(width: (w * k).rounded(), height: (h * k).rounded())
    }

    /// Rects (in image pixels, y-down) for each chosen corner.
    static func rects(_ c: Config, imageSize: CGSize) -> [CGRect] {
        let s = drawSize(of: c.image), p = c.padding
        let left = p, right = imageSize.width - p - s.width
        let top = p, bottom = imageSize.height - p - s.height
        var out: [CGRect] = []
        if c.corners.contains(.topLeft) { out.append(CGRect(x: left, y: top, width: s.width, height: s.height)) }
        if c.corners.contains(.topRight) { out.append(CGRect(x: right, y: top, width: s.width, height: s.height)) }
        if c.corners.contains(.bottomLeft) { out.append(CGRect(x: left, y: bottom, width: s.width, height: s.height)) }
        if c.corners.contains(.bottomRight) { out.append(CGRect(x: right, y: bottom, width: s.width, height: s.height)) }
        return out
    }

    /// Draws the watermark into a flipped (y-down) context whose units are image pixels.
    static func draw(_ c: Config, in ctx: CGContext, imageSize: CGSize) {
        ctx.saveGState()
        ctx.interpolationQuality = .high
        for r in rects(c, imageSize: imageSize) { drawImage(ctx, c.image, in: r) }
        ctx.restoreGState()
    }

    /// Returns the image with the watermark applied (used by Quick Save).
    static func apply(_ c: Config, to image: CGImage) -> CGImage {
        let w = image.width, h = image.height
        guard let ctx = makeBitmapContext(width: w, height: h) else { return image }
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)
        drawImage(ctx, image, in: CGRect(x: 0, y: 0, width: w, height: h))
        draw(c, in: ctx, imageSize: CGSize(width: w, height: h))
        return ctx.makeImage() ?? image
    }
}
