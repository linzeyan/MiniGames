import SpriteKit
import Testing
@testable import SmallGame

/// Play again, in every game: the over card's button calls `restart()` on the
/// scene that just ended, and a node still attached from the first run makes
/// SpriteKit raise, which closes the app.
@MainActor
struct SceneRestartTests {
    // fb20261229a: 「再玩一次」 on Tower's over card closed the app: the
    // charge bar was added to its track again without being taken off first.
    // An exception from SpriteKit can't be caught here; it ends the test run.
    @Test("regression fb20261229a: play again works in every game", arguments: GameID.allCases)
    func regression_fb20261229a_restarts(game: GameID) {
        let size = CGSize(width: 402, height: 874)
        let scene = MenuView.sceneFactory(for: game)(size)
        let view = SKView(frame: CGRect(origin: .zero, size: size))
        view.presentScene(scene)
        let nodes = scene.children.count
        #expect(nodes > 0)
        scene.restart()
        let first = scene.children.count
        for _ in 0..<3 { scene.restart() }
        // Fishing deals a random number of far-off fish.
        #expect(scene.children.count <= first * 2, "\(game.rawValue) keeps nodes of the earlier runs")
    }

    // The lab's stars asked for a new icon size each, and every size stays
    // cached: 137 textures became 599 in 100 seconds of play.
    @Test("the lab's sparkles share their star pictures")
    func labSparklesShareTextures() {
        var pictures: Set<SKTexture> = []
        for _ in 0..<60 {
            for case let star as SKSpriteNode in LabStyle.sparkle(at: .zero, count: 6, reach: 30).children {
                if let texture = star.texture { pictures.insert(texture) }
            }
        }
        #expect(pictures.count <= 7)
    }
}
