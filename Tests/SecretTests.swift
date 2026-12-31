import SpriteKit
import Testing
@testable import SmallGame

/// The secrets themselves: each spelled one way, findable in the game's own
/// pictures on every phone, and gone when the game is left.
@MainActor
struct SecretTests {
    /// One spelling inside another, or shared by two, would switch on the
    /// wrong thing.
    @Test func everySecretIsSpelledItsOwnWay() {
        #expect(Secret.allCases.allSatisfy { $0.flicks.count == Secret.length })
        #expect(Set(Secret.allCases.map(\.flicks)).count == Secret.allCases.count)
        #expect(Set(Secret.allCases.compactMap(\.game)).count == Secret.allCases.compactMap(\.game).count)
    }

    @Test func onlyTheLastFlicksCountAndOnlyInTheirGame() {
        let shoes = Secret.moonShoes.flicks
        #expect(Secret.spelled(by: [.left, .down] + shoes, in: .tower) == .moonShoes)
        #expect(Secret.spelled(by: shoes, in: .shaft) == nil)
        #expect(Secret.spelled(by: Array(shoes.dropLast()), in: .tower) == nil)
        for game in GameID.allCases {
            #expect(Secret.spelled(by: Secret.mirror.flicks, in: game) == .mirror)
        }
    }

    /// A finger drags or taps a side; a tap in the middle is no flick.
    @Test func aFlickIsReadFromADragOrATapOnASide() {
        let middle = CGPoint(x: 46, y: 46)
        #expect(Secret.Flick(from: middle, by: CGSize(width: 3, height: -40), side: 92) == .up)
        #expect(Secret.Flick(from: middle, by: CGSize(width: -30, height: 12), side: 92) == .left)
        #expect(Secret.Flick(from: CGPoint(x: 84, y: 50), by: .zero, side: 92) == .right)
        #expect(Secret.Flick(from: CGPoint(x: 44, y: 88), by: CGSize(width: 2, height: 1), side: 92) == .down)
        #expect(Secret.Flick(from: middle, by: .zero, side: 92) == nil)
    }

    @Test func everySecretHasANameInBothLanguages() throws {
        for language in ["zh-Hant", "en"] {
            let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for secret in Secret.allCases {
                let key = "secret." + secret.rawValue
                #expect(bundle.localizedString(forKey: key, value: "?", table: nil) != "?", "\(language) \(key)")
            }
        }
    }

    // MARK: - Clues

    private static let phones = [CGSize(width: 375, height: 667), CGSize(width: 402, height: 874),
                                 CGSize(width: 440, height: 956)]

    private static func clues(in node: SKNode) -> [SKSpriteNode] {
        node.children.flatMap { child in
            (child.name?.hasPrefix("clue.") == true ? [child as? SKSpriteNode].compactMap { $0 } : [])
                + clues(in: child)
        }
    }

    /// The arrows a game shows as soon as it opens spell a secret that works
    /// there, and none is cropped away on the smallest or the tallest phone.
    @Test(arguments: GameID.allCases)
    func everyGameHidesAWorkingClueInPlainSight(_ game: GameID) throws {
        for size in Self.phones {
            let scene = MenuView.sceneFactory(for: game)(size)
            let view = SKView(frame: CGRect(origin: .zero, size: size))
            view.presentScene(scene)
            let clues = Self.clues(in: scene)
            let corner = scene.camera.map { CGPoint(x: $0.position.x - size.width / 2,
                                                    y: $0.position.y - size.height / 2) }
            let screen = CGRect(origin: corner ?? .zero, size: size)
            #expect(!clues.isEmpty, "\(game) \(size)")
            let shown = clues.filter { clue in
                guard let parent = clue.parent else { return false }
                let half = CGSize(width: clue.size.width / 2, height: clue.size.height / 2)
                let corners = [-1.0, 1.0].flatMap { side in
                    [-1.0, 1.0].map { CGPoint(x: clue.position.x + half.width * side,
                                              y: clue.position.y + half.height * $0) }
                }
                return corners.allSatisfy { screen.contains(scene.convert($0, from: parent)) }
            }
            #expect(!shown.isEmpty, "\(game) \(size): \(clues.map { $0.convert(CGPoint.zero, to: scene) })")
            for clue in clues {
                let secret = try #require(clue.name.flatMap { Secret(rawValue: String($0.dropFirst(5))) })
                #expect(secret.game == nil || secret.game == game, "\(game) hides \(secret)")
            }
        }
    }

    /// A clue for a picture that was renamed would silently never be drawn.
    @Test func everyCluesPictureShips() {
        for picture in SecretClue.all.keys where picture.hasSuffix(".jpg") {
            #expect(UIImage(named: picture) != nil, "\(picture)")
        }
        #expect(Set(SecretClue.all.values.map(\.secret)) == Set(Secret.allCases))
    }
}
