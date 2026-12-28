import Testing
import UIKit
@testable import SmallGame

/// Menu icons are scaled by what's drawn, not by the empty margin a sprite
/// canvas carries, so every card's icon fills its frame the same way.
struct MenuArtTests {
    @Test func opaqueBoundsIsTheDrawnBoxInImageCoordinates() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10), format: format).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 2, y: 6, width: 3, height: 3))
        }
        let cgImage = try #require(image.cgImage)
        #expect(MenuArt.opaqueBounds(of: cgImage) == CGRect(x: 2, y: 6, width: 3, height: 3),
                "top-left origin, the same space CGImage.cropping(to:) uses")
    }

    @Test func aBlankImageHasNoBounds() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4), format: format).image { _ in }
        #expect(MenuArt.opaqueBounds(of: try #require(image.cgImage)) == nil)
    }
}
