import CoreGraphics
import Foundation
import ImageIO
import SpriteKit

/// Cuts a painting into its pieces once, as bitmaps: each piece is the
/// picture clipped to its outline with a thin bevel, so a scene draws plain
/// sprites instead of a crop node per piece.
nonisolated enum GalleryCutter {
    nonisolated struct Pieces {
        /// One per piece, in piece order; all the same size.
        let images: [CGImage]
        /// A piece's bitmap rect around its own cell, in picture pixels (y down).
        let pad: CGFloat
        let cell: CGSize
        let picture: CGSize
    }

    /// The painting decoded at once, `maxPixels` on its long edge (nil: as shipped).
    static func image(named name: String, maxPixels: Int? = nil) -> CGImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: nil),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        if let maxPixels {
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
                                            kCGImageSourceShouldCacheImmediately: true]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }

    /// Everything the easel draws for a painting, decoded, cut and wrapped as
    /// textures; a tenth of a second or more, so call it off the main actor.
    nonisolated struct Easel: @unchecked Sendable {
        let pieces: Pieces
        let textures: [SKTexture]
        let ghost: SKTexture?
        let picture: SKTexture
        /// The painting's mean luminance, 0...1.
        let brightness: CGFloat
    }

    static func easel(for name: String, by cut: GalleryRules.Cut) -> Easel? {
        guard let picture = image(named: name), let pieces = Self.cut(picture, by: cut) else { return nil }
        let ghost = image(named: name, maxPixels: 1024)
        return Easel(pieces: pieces, textures: pieces.images.map { SKTexture(cgImage: $0) },
                     ghost: ghost.map { SKTexture(cgImage: $0) }, picture: SKTexture(cgImage: picture),
                     brightness: ghost.map { brightness(of: $0) } ?? 0.5)
    }

    /// Mean luminance, from the picture drawn down to one pixel.
    static func brightness(of picture: CGImage) -> CGFloat {
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0.5 }
        context.interpolationQuality = .medium
        context.draw(picture, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (0.2126 * CGFloat(pixel[0]) + 0.7152 * CGFloat(pixel[1]) + 0.0722 * CGFloat(pixel[2])) / 255
    }

    static func cut(_ picture: CGImage, by cut: GalleryRules.Cut) -> Pieces? {
        let size = CGSize(width: picture.width, height: picture.height)
        let cell = CGSize(width: size.width / Double(cut.cols), height: size.height / Double(cut.rows))
        let pad = ceil(min(cell.width, cell.height) * GalleryRules.Cut.reach) + 2
        let bevel = max(1.5, min(cell.width, cell.height) / 70)
        var rendered = [CGImage?](repeating: nil, count: cut.count)
        rendered.withUnsafeMutableBufferPointer { buffer in
            nonisolated(unsafe) let out = buffer
            DispatchQueue.concurrentPerform(iterations: cut.count) { piece in
                let box = cut.frame(of: piece, cell: cell).insetBy(dx: -pad, dy: -pad)
                out[piece] = render(picture, size: size, box: box,
                                    outline: cut.outline(of: piece, cell: cell), bevel: bevel)
            }
        }
        let images = rendered.compactMap { $0 }
        guard images.count == cut.count else { return nil }
        return Pieces(images: images, pad: pad, cell: cell, picture: size)
    }

    private static func render(_ picture: CGImage, size: CGSize, box: CGRect, outline: [GalleryRules.Curve],
                               bevel: CGFloat) -> CGImage? {
        let width = Int(box.width.rounded(.up)), height = Int(box.height.rounded(.up))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // Core Graphics is y up: flip the outline's y-down points into it.
        let up = { (point: CGPoint) in CGPoint(x: point.x - box.minX, y: box.maxY - point.y) }
        let path = CGMutablePath()
        if let first = outline.first { path.move(to: up(first.start)) }
        for curve in outline {
            path.addCurve(to: up(curve.end), control1: up(curve.control1), control2: up(curve.control2))
        }
        path.closeSubpath()
        context.addPath(path)
        context.clip()
        context.interpolationQuality = .high
        context.draw(picture, in: CGRect(x: -box.minX, y: box.maxY - size.height, width: size.width,
                                         height: size.height))
        // Clipped, so only the inner half of each stroke shows. Shifted down
        // right, the light stroke shows along the top left edges; shifted up
        // left, the dark one along the bottom right: a raised, cut piece.
        for (shift, gray, alpha) in [(CGFloat(1), CGFloat(1), CGFloat(0.5)), (-1, 0, 0.45)] {
            context.saveGState()
            context.translateBy(x: shift * bevel, y: -shift * bevel)
            context.addPath(path)
            context.setStrokeColor(CGColor(gray: gray, alpha: alpha))
            context.setLineWidth(bevel * 4)
            context.strokePath()
            context.restoreGState()
        }
        context.addPath(path)
        context.setStrokeColor(CGColor(gray: 0, alpha: 0.6))
        context.setLineWidth(bevel)
        context.strokePath()
        return context.makeImage()
    }
}
