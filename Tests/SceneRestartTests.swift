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

    // fb20261231a: after 「再玩一次」 in Down We Go the hero stood on his head
    // for the whole run, and with Reduce Motion on he couldn't be seen: the
    // tumble that ends a run leaves him turned over, or faded out.
    @Test("regression fb20261231a: the hero is back on his feet after play again", arguments: [GameID.tower, .shaft])
    func regression_fb20261231a_heroUpright(game: GameID) throws {
        let size = CGSize(width: 402, height: 874)
        let scene = MenuView.sceneFactory(for: game)(size)
        let view = SKView(frame: CGRect(origin: .zero, size: size))
        view.presentScene(scene)
        func hero(in node: SKNode) -> SKNode? {
            if node.childNode(withName: "contactShadow") != nil { return node }
            return node.children.lazy.compactMap { hero(in: $0) }.first
        }
        let fallen = try #require(hero(in: scene))
        fallen.zRotation = .pi
        fallen.alpha = 0
        scene.restart()
        let next = try #require(hero(in: scene))
        #expect(next.zRotation == 0, "still upside down")
        #expect(next.alpha == 1, "still faded out")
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
