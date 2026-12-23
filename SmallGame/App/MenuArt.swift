import ImageIO
import UIKit

/// The menu cards' backdrops at card size. The scenes' own art is several
/// times larger than a card, and UIKit keeps every decoded image it hands out.
@MainActor enum MenuArt {
    private static var cards: [String: UIImage] = [:]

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
