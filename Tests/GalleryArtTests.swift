import CoreGraphics
import Testing
@testable import SmallGame

/// A dark painting's pieces vanish on the dark velvet tray, so the tray
/// turns to pale linen for it; a light painting keeps the velvet.
struct GalleryArtTests {
    private func brightness(_ id: String) throws -> CGFloat {
        let painting = try #require(GalleryCatalog.painting(id))
        let image = try #require(GalleryCutter.image(named: painting.imageName, maxPixels: 256))
        return GalleryCutter.brightness(of: image)
    }

    @Test func theNightWatchGetsThePaleTray() throws {
        #expect(try brightness("night_watch") < GalleryTrayNode.darkPainting)
    }

    @Test func theGreatWaveKeepsTheVelvet() throws {
        #expect(try brightness("great_wave") >= GalleryTrayNode.darkPainting)
    }
}
