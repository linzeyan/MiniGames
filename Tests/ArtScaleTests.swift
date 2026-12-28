import SpriteKit
import Testing
@testable import SmallGame

/// Sprites drawn bigger for readability must not make a game easier or
/// harder: what the rules collide with stays the size it was before.
@MainActor
struct ArtScaleTests {
    @Test func biggerToysKeepTheirOldHitBodies() {
        let before: [RaidRules.Toy: CGSize] = [
            .copter: CGSize(width: 16, height: 12), .crane: CGSize(width: 20, height: 14),
            .kite: CGSize(width: 20, height: 24), .balloon: CGSize(width: 16, height: 20),
            .blimp: CGSize(width: 95, height: 40)
        ]
        for kind in RaidRules.Toy.allCases {
            let toy = RaidStyle.makeToy(kind)
            #expect(toy.body == before[kind], "\(kind) hit body")
            let far = CGPoint(x: toy.body.width + 6, y: 0)
            #expect(!toy.touches(far, pad: 4), "\(kind): a near miss beside the body still misses")
        }
    }
}
