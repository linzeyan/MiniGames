import CoreGraphics
import Testing
import UIKit
@testable import SmallGame

struct BeetlesFieldTests {
    private typealias Field = BeetlesFieldNode

    /// On an 874-pt iPhone screen a hatchling has to read as a beetle, about
    /// 6% of the height, and the strongest still stand under the boss.
    @Test func unitsReadAtArmySize() {
        let screen: CGFloat = 874
        #expect(Field.side(tier: 1) / screen >= 0.06)
        #expect(Field.side(tier: BeetlesRules.tiers) / screen <= 0.11)
        for tier in 2...BeetlesRules.tiers {
            #expect(Field.side(tier: tier) > Field.side(tier: tier - 1))
        }
        #expect(Field.side(.ant) < Field.side(.spider))
        #expect(Field.side(.spider) > Field.side(tier: 1))
        let boss = BeetlesRules.Foe.allCases.first(where: \.isBoss)!
        #expect(Field.side(boss) >= 3 * Field.side(.spider))
        #expect(Field.side(boss) > Field.side(tier: BeetlesRules.tiers) * 2)
    }

    /// The trunk is seen from in front, so every climber is drawn from above
    /// (`_top`); a species without one would climb as SpriteKit's red cross.
    @Test(arguments: BeetlesRules.allSpecies.sorted())
    func everySpeciesHasAClimbingPicture(species: String) {
        #expect(UIImage(named: species.replacingOccurrences(of: ".", with: "_") + "_top") != nil)
    }
}
