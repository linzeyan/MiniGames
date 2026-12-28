import Foundation
import Testing
@testable import SmallGame

/// The pictures on the shared cards: a how-to card whose rows and pictures
/// fall out of step shows the wrong picture beside every rule after the gap.
struct HostCardArtTests {
    private func rules(_ game: GameID, _ language: String) -> [Substring] {
        guard let path = Bundle.main.path(forResource: "Localizable", ofType: "strings", inDirectory: nil,
                                          forLocalization: language),
              let table = NSDictionary(contentsOfFile: path) as? [String: String],
              let text = table["instructions.\(game.rawValue)"] else { return [] }
        return text.split(separator: "\n")
    }

    @Test(arguments: GameID.allCases)
    func everyRuleHasItsPicture(_ game: GameID) {
        let source = rules(game, "zh-Hant")
        #expect(source.count == game.rulePictures.count, "\(game): \(source.count) rules")
        // English Idiom Cross opens with a line on what a chengyu is; the
        // pictures sit on the last lines, so a translation may only add.
        let english = rules(game, "en")
        #expect(english.count >= source.count && english.count <= source.count + 1, "\(game) en: \(english.count)")
        for picture in game.rulePictures {
            if case .sprite(let name) = picture.art {
                #expect(Bundle.main.url(forResource: name, withExtension: "png") != nil, "\(game) \(name)")
            }
        }
    }

    /// The games that end on the over card (the scenes calling `onGameOver`)
    /// each cheer and fall with a picture that ships.
    @Test func everyOverCardHasBothPoses() {
        let ending: [GameID] = [.tower, .shaft, .fishing, .snowball, .defense, .swarm, .raid, .train, .dash, .paddy,
                                .alley, .rooftop, .sweets, .fruit, .envelopes, .flood]
        for game in GameID.allCases {
            let poses = [game.overPose(cheering: true), game.overPose(cheering: false)]
            if ending.contains(game) {
                for pose in poses {
                    #expect(pose.map { Bundle.main.url(forResource: $0, withExtension: "png") != nil } == true,
                            "\(game)")
                }
                #expect(poses[0] != poses[1], "\(game) cheers and falls alike")
            } else {
                #expect(poses == [nil, nil], "\(game)")
            }
        }
    }

    /// The over card lists the run's fish best first, and only what was caught.
    @Test func fishingTallyListsTheCatchBestFirst() {
        let tally = FishingRules.tally(["fish_anchovy": 4, "fish_golden": 1, "fish_tuna": 2])
        #expect(tally.map(\.sprite) == ["fish_golden", "fish_tuna", "fish_anchovy"])
        #expect(tally.map(\.count) == [1, 2, 4])
        #expect(tally.allSatisfy { !$0.name.hasPrefix("fish.") })
    }
}
