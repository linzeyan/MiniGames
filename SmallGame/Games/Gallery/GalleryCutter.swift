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
    }

    static func easel(for name: String, by cut: GalleryRules.Cut) -> Easel? {
        guard let picture = image(named: name), let pieces = Self.cut(picture, by: cut) else { return nil }
        return Easel(pieces: pieces, textures: pieces.images.map { SKTexture(cgImage: $0) },
                     ghost: image(named: name, maxPixels: 1024).map { SKTexture(cgImage: $0) })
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
        // Clipped, so only the inner half of each stroke shows: a dark rim
        // with a lighter line inside it reads as a cut edge.
        context.addPath(path)
        context.setStrokeColor(CGColor(gray: 1, alpha: 0.22))
        context.setLineWidth(bevel * 3)
        context.strokePath()
        context.addPath(path)
        context.setStrokeColor(CGColor(gray: 0, alpha: 0.55))
        context.setLineWidth(bevel)
        context.strokePath()
        return context.makeImage()
    }
}
