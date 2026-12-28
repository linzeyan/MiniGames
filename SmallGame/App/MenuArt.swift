import ImageIO
import UIKit

/// The menu cards' backdrops at card size. The scenes' own art is several
/// times larger than a card, and UIKit keeps every decoded image it hands out.
@MainActor enum MenuArt {
    private static var cards: [String: UIImage] = [:]
    private static var icons: [String: UIImage] = [:]

    /// A card icon cropped to what's drawn, so every icon fills its frame by
    /// its drawing and not by the margin around it.
    static func icon(_ name: String) -> UIImage {
        if let made = icons[name] { return made }
        let image = UIImage(named: name) ?? UIImage()
        let made = image.cgImage.flatMap(opaqueBounds).flatMap { image.cgImage?.cropping(to: $0) }
            .map { UIImage(cgImage: $0, scale: image.scale, orientation: .up) } ?? image
        icons[name] = made
        return made
    }

    /// The box of pixels more than a tenth opaque.
    nonisolated static func opaqueBounds(of image: CGImage) -> CGRect? {
        let width = image.width, height = image.height
        var alpha = [UInt8](repeating: 0, count: width * height)
        guard let context = CGContext(data: &alpha, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        var box = (minX: width, minY: height, maxX: -1, maxY: -1)
        for row in 0..<height {
            for col in 0..<width where alpha[row * width + col] > 25 {
                box = (min(box.minX, col), min(box.minY, row), max(box.maxX, col), max(box.maxY, row))
            }
        }
        guard box.maxX >= box.minX else { return nil }
        return CGRect(x: box.minX, y: box.minY, width: box.maxX - box.minX + 1, height: box.maxY - box.minY + 1)
    }

    static func card(_ name: String, scale: CGFloat) -> UIImage {
        if let made = cards[name] { return made }
        let made = render(name, width: cardWidth * scale) ?? UIImage()
        cards[name] = made
        return made
    }

    /// Makes every card's art ahead of the scroll, off the main thread.
    static func warm(scale: CGFloat) async {
        let width = cardWidth * scale
        for name in GameID.allCases.map(\.backdrop) where cards[name] == nil {
            let made = await Task.detached(priority: .utility) { render(name, width: width) }.value
            if cards[name] == nil { cards[name] = made }
        }
    }

    /// Two columns with the grid's margins, on the screen the menu is on.
    private static var cardWidth: CGFloat {
        let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene
        return ((scene?.screen.bounds.width ?? 440) - 56) / 2
    }

    /// Fills a card `width` pixels wide and up to half again as tall; a tall
    /// backdrop keeps only its top, the part the card shows.
    nonisolated private static func render(_ name: String, width: CGFloat) -> UIImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: nil),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let full = CGSize(width: image.width, height: image.height)
        let tallest = width * 1.5
        let fill = min(1, max(width / full.width, tallest / full.height))
        let drawn = CGSize(width: (full.width * fill).rounded(), height: (full.height * fill).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let size = CGSize(width: drawn.width, height: min(drawn.height, tallest.rounded()))
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIImage(cgImage: image).draw(in: CGRect(origin: .zero, size: drawn))
        }
    }
}
