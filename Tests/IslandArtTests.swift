import Testing
import UIKit
@testable import SmallGame

@MainActor
struct IslandArtTests {
    /// Every land tile draws its landmark picture; a land without one would
    /// show SpriteKit's red-cross placeholder on the board.
    @Test(arguments: IslandContent.maps.indices)
    func everyLandOfEveryMapHasALandmarkPicture(map: Int) {
        let missing = IslandContent.maps[map].lands.indices
            .map { IslandStyle.landPictureName($0, map: map) }
            .filter { UIImage(named: $0) == nil }
        #expect(missing.isEmpty, "\(IslandContent.maps[map].id) lacks \(missing)")
    }

    /// One picture per land: two lands sharing a name would show one place's
    /// landmark on the other's tile.
    @Test func landPictureNamesAreUnique() {
        let names = IslandContent.maps.indices.flatMap { map in
            IslandContent.maps[map].lands.indices.map { IslandStyle.landPictureName($0, map: map) }
        }
        #expect(Set(names).count == names.count)
    }
}
