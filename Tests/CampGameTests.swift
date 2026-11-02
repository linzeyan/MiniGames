import Foundation
import Testing
@testable import SmallGame

/// Scout Camp in play: gathering, the night, the spirits and the save.
struct CampGameTests {
    typealias Cell = CampRules.Cell

    private static let fixtures = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "SaveFixtures")

    /// An open grass map with only the given features: lets a test put a
    /// tree or a wall exactly where it needs one.
    private func makeGame(water: Set<Cell> = [], trees: [Cell] = [], levels: [String: Int] = [:],
                          player: Cell = CampRules.home, clock: Double = 0) -> CampGame {
        var save = CampSave.initial
        save.terrain = (0..<CampRules.size * CampRules.size).map { index in
            water.contains(Cell(x: index % CampRules.size, y: index / CampRules.size)) ? "water" : "grass"
        }
        save.resources = trees.map { .init(kind: "tree", x: $0.x, y: $0.y, regrow: 0) }
        save.buildings.merge(levels) { $1 }
        save.player = player
        save.clock = clock
        return CampGame(save: save, seed: 7)
    }

    private func run(_ game: inout CampGame, seconds: Double, dt: Double = 0.05) {
        for _ in 0..<Int(seconds / dt) {
            game.step(dt)
        }
    }

    // MARK: - Walking and gathering

    /// Tapping a spot the scout can't reach leaves him where he is.
    @Test func unreachableTapDoesNotMove() {
        let target = Cell(x: 5, y: 5)
        var game = makeGame(water: Set(target.neighbors))
        game.tap(target)
        run(&game, seconds: 3)
        #expect(game.cell == CampRules.home)
        #expect(game.task == .idle)
        game.tap(Cell(x: 5, y: 6)) // water: nothing either
        #expect(game.path.isEmpty)
    }

    /// Tapping a tree walks up beside it, gathers it, moves on to the next
    /// nearest tree, and heads home when the backpack is full; walking into
    /// camp empties the backpack into the store.
    @Test func gatheringFillsTheBackpackThenStores() {
        let trees = (0..<6).map { Cell(x: 10 + $0 * 2, y: 30) }
        var game = makeGame(trees: trees)
        game.tap(trees[0])
        #expect(game.task == .gather(.tree))
        run(&game, seconds: 12)
        #expect(game.nodes.filter { !$0.isReady }.count >= 2, "gathered more than one tree in a row")
        run(&game, seconds: 30)
        #expect(game.storage[.wood, default: 0] >= CampRules.capacity(backpack: 0))
        #expect(game.events.contains(.full))
        #expect(game.events.contains(.deposited))
    }

    @Test func gatheredNodesRegrow() {
        let tree = Cell(x: 20, y: 25)
        var game = makeGame(trees: [tree])
        game.tap(tree)
        run(&game, seconds: 6)
        #expect(!game.nodes[0].isReady)
        run(&game, seconds: CampRules.NodeKind.tree.regrowTime)
        #expect(game.nodes[0].isReady)
    }

    // MARK: - Night

    /// Each night is a level on the shared curve. The first forty nights
    /// are the novice zone: one spirit (the old first night had two), slow
    /// enough to outwalk easily.
    @Test func theFirstFortyNightsStayANovicesGame() {
        for night in 1...40 {
            #expect(CampGame.spiritCount(night: night) == 1)
            #expect(CampGame.spiritChase(night: night) <= 0.65)
        }
    }

    /// Past night 200 the spirits come in steps: flat for 25 nights, then
    /// one more; nine by night 400, chasing at 90% of the scout's pace.
    @Test func pastNightTwoHundredSpiritsComeInSteps() {
        #expect([41, 120, 200, 224, 225, 300, 400, 1000].map(CampGame.spiritCount) == [1, 3, 5, 5, 6, 7, 9, 9])
        #expect(CampGame.spiritChase(night: 201) == CampGame.spiritChase(night: 224))
        #expect(CampGame.spiritChase(night: 225) > CampGame.spiritChase(night: 224))
        #expect(abs(CampGame.spiritChase(night: 400) - 0.9) < 1e-9)
    }

    /// At dusk the scout walks himself home, and he's back by nightfall.
    @Test func duskSendsTheScoutHome() {
        var game = makeGame(player: Cell(x: 20, y: 36), clock: CampRules.dayLength - CampRules.duskWarning - 1)
        run(&game, seconds: CampRules.duskWarning + 1.5)
        #expect(game.isNight)
        #expect(game.cell == CampRules.home)
        #expect(game.events.contains(.dusk))
        #expect(game.events.contains(.nightfall))
    }

    /// A whole night beside the fire: spirits come, never step into the
    /// light, and never catch the scout.
    @Test func spiritsStayOutOfTheLight() {
        var game = makeGame(clock: CampRules.dayLength)
        game.startNight()
        var seen = 0
        for _ in 0..<Int(CampRules.nightLength / 0.05) - 1 {
            game.step(0.05)
            seen = max(seen, game.spirits.count)
            for spirit in game.spirits {
                #expect(!game.lit.contains(spirit.cell), "spirit in the light at \(spirit.cell)")
            }
        }
        #expect(seen == CampGame.spiritCount(night: 1))
        #expect(game.caughtTotal == 0)
    }

    /// The fence stops spirits: none ever gets inside its ring, even with the
    /// scout standing just inside it, out of the firelight.
    @Test func spiritsCannotCrossTheFence() throws {
        let inside = Cell(x: 20, y: 27)
        var game = makeGame(levels: ["building.fence": 5, "building.workbench": 4], player: inside)
        let ring = try #require(game.fenceRing)
        #expect(inside.ring(from: CampRules.center) < ring)
        #expect(!game.lit.contains(inside))
        game.startNight()
        for _ in 0..<Int(CampRules.nightLength / 0.05) - 1 {
            game.step(0.05)
            for spirit in game.spirits {
                #expect(spirit.cell.ring(from: CampRules.center) > ring, "spirit got in at \(spirit.cell)")
            }
        }
        #expect(game.caughtTotal == 0)
    }

    /// Caught out in the dark: the backpack spills (the tent keeps its share)
    /// and the scout is back at camp.
    @Test func caughtScoutLosesTheLoadAndGoesHome() {
        let far = Cell(x: 3, y: 3)
        var game = makeGame(trees: far.neighbors, levels: ["building.tent": 5, "building.backpack": 5], player: far)
        game.tap(Cell(x: 3, y: 4))
        run(&game, seconds: 9) // four gathers from the trees around him
        let carried = game.carried
        #expect(carried == 4)
        game.startNight()
        game.step(0.01)
        game.spirits = [CampGame.Spirit(x: Double(far.x), y: Double(far.y))]
        game.step(0.01)
        #expect(game.caughtTotal == 1)
        #expect(game.cell == CampRules.home)
        #expect(game.carried == Int(Double(carried) * 0.4))
        #expect(game.events.contains(.caught(lost: carried - game.carried)))
    }

    /// Daybreak clears the spirits and starts the next day.
    @Test func dawnClearsTheSpirits() {
        var game = makeGame()
        game.startNight()
        run(&game, seconds: 1)
        #expect(!game.spirits.isEmpty)
        run(&game, seconds: CampRules.nightLength)
        #expect(game.day == 2)
        #expect(game.spirits.isEmpty)
        #expect(game.events.contains(.dawn))
    }

    // MARK: - Lanterns

    @Test func lanternsLightOnlyAsManyAsTheLevelAllows() {
        var game = makeGame(levels: ["building.lantern": 1])
        let placed = game.toggleLantern(at: Cell(x: 5, y: 5))
        #expect(placed)
        #expect(game.lit.contains(Cell(x: 7, y: 5)))
        let second = game.toggleLantern(at: Cell(x: 30, y: 5))
        #expect(!second, "only one lantern at level 1")
        let pickedUp = game.toggleLantern(at: Cell(x: 5, y: 5))
        #expect(pickedUp)
        #expect(game.lanterns.isEmpty)
    }

    // MARK: - Balance

    /// The demo bot over 20 game days, on the real seed-1 map: the camp
    /// should land between level 8 and 20, and the first night should be
    /// safe for a scout who sits by the fire. Retune the numbers when this
    /// goes red, not the range.
    @Test func twentyDaysOfTheBot() {
        var game = CampGame(save: .initial, seed: 1)
        var bot = CampBot()
        var firstNightCaught = 0
        var levelByDay: [Int] = []
        let dt = 0.1
        while game.day <= 20 {
            let day = game.day
            bot.act(on: &game, dt: dt)
            game.step(dt)
            if day == 1 { firstNightCaught = game.caughtTonight }
            if game.day != day { levelByDay.append(game.campLevel) }
            game.events.removeAll()
        }
        let levels = game.levels.map { "\($0.key.rawValue)=\($0.value)" }.sorted()
        print("camp balance: level by day \(levelByDay), \(levels), store \(game.storage), caught \(game.caughtTotal)")
        #expect((8...20).contains(game.campLevel), "camp level \(game.campLevel) after 20 days")
        #expect(firstNightCaught <= 2)
    }
}
