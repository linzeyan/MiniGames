import CoreGraphics
import SpriteKit
import Testing
@testable import SmallGame

/// What each game's own secret does. Off, every number is the shipped one,
/// so the balance the other suites measure still holds.
@MainActor
struct SecretRulesTests {
    private func present(_ scene: MiniGameScene) -> SKView {
        let view = SKView(frame: CGRect(origin: .zero, size: scene.size))
        view.presentScene(scene)
        return view
    }

    private let size = CGSize(width: 402, height: 874)

    @Test func theNumbersBendOnlyWhileOn() {
        #expect(TowerRules.gravity(moonShoes: false) == TowerRules.gravity)
        #expect(TowerRules.gravity(moonShoes: true) == TowerRules.gravity / 2)
        #expect(ShaftRules.fallSpeed(parasol: false) == 900)
        #expect(FishingRules.fishScale(whoppers: false) == 1 && FishingRules.fishScale(whoppers: true) > 2)
        #expect(SnowballRules.ballScale(snowmanHeads: false) == 1 && SnowballRules.ballScale(snowmanHeads: true) > 2)
        #expect(DefenseRules.pay(25, doubled: false) == 25 && DefenseRules.pay(25, doubled: true) == 50)
        #expect(FruitRules.bounce(jelly: false) == 0.15 && FruitRules.bounce(jelly: true) > 0.6)
        #expect(FloodRules.rise(floor: 12, pumped: true) == FloodRules.rise(floor: 12) / 2)
    }

    /// Under the parasol the hero still falls faster than the shaft climbs at
    /// its quickest, or the ceiling would take him whatever he did.
    @Test func theParasolStillOutrunsTheShaft() {
        #expect(ShaftRules.fallSpeed(parasol: true) > 85 * ShaftRules.scrollMultiplier(depth: 100_000) * 1.2)
    }

    /// The bag fills at once, stays filled into the next run while the secret
    /// is on, and the tops it hangs are the ones the level says.
    @Test func theFullBagHoldsEveryWeapon() {
        let scene = SwarmScene(size: size)
        let view = present(scene)
        #expect(scene.levels == [.marbles: 1])
        scene.isSecretOn = true
        #expect(scene.levels == SwarmRules.fullBag)
        #expect(!scene.tops.isEmpty)
        let tops = scene.tops.count
        scene.restart()
        #expect(scene.levels == SwarmRules.fullBag && scene.tops.count == tops)
        scene.isSecretOn = false
        scene.restart()
        #expect(scene.levels == [.marbles: 1] && scene.tops.isEmpty)
        view.presentScene(nil)
    }

    /// Nobody steering: the plane is shot down soon enough, and never while
    /// it can't break.
    @Test func theUnbreakablePlaneNeverGoesDown() {
        func secondsAloft(unbreakable: Bool) -> Double? {
            let scene = RaidScene(size: size)
            let view = present(scene)
            scene.isSecretOn = unbreakable
            var isOver = false
            scene.onGameOver = { _ in isOver = true }
            var time = 1.0
            while !isOver, time < 181 {
                scene.update(time)
                time += 1.0 / 60
            }
            view.presentScene(nil)
            return isOver ? time : nil
        }
        #expect(secondsAloft(unbreakable: false) != nil)
        #expect(secondsAloft(unbreakable: true) == nil)
    }

    /// A long train curled round on itself: the next beat runs the engine
    /// into its own car.
    @Test func theGhostTrainRunsThroughItselfButNotTheRidge() {
        let coil = [(2, 2), (2, 1), (1, 1), (1, 2), (1, 3), (2, 3), (3, 3)].map { TrainRules.Cell(x: $0.0, y: $0.1) }
        for isGhost in [false, true] {
            var board = TrainRules.Board(columns: 9, rows: 12, train: coil, heading: .up,
                                         cane: TrainRules.Cell(x: 8, y: 11))
            board.isGhost = isGhost
            _ = board.step()
            #expect(board.isOver != isGhost)
            for _ in 0..<12 { _ = board.step() }
            #expect(board.isOver, "the ridge stops a ghost too")
        }
    }

    @Test func endlessSweetsNeverRunOutOfMoves() throws {
        var game = SweetsRules.Game(seed: 5)
        game.isEndless = true
        for _ in 0..<60 {
            let before = game.moves
            let swap = try #require(game.board.hint())
            _ = game.play(swap)
            #expect(game.moves >= before)
        }
        #expect(!game.isOver && game.score > 0)
    }

    /// Tripping on everything at top speed, forever.
    @Test func theTruckWaitsHoweverOftenHeTrips() {
        var gap = DashRules.Gap()
        gap.truckWaits = true
        for _ in 0..<50 {
            _ = gap.trip(at: 400)
            _ = gap.advance(by: DashRules.Gap.stumbleTime)
            #expect(gap.value <= DashRules.Gap.waitsAt)
        }
        #expect(!gap.isLost)
    }

    /// Switched on when the truck is already further off, it isn't pulled back.
    @Test func theTruckWaitsWhereItIs() {
        var gap = DashRules.Gap()
        for _ in 0..<2 {
            _ = gap.trip(at: 400)
            _ = gap.advance(by: DashRules.Gap.stumbleTime)
        }
        let far = gap.value
        #expect(far > DashRules.Gap.waitsAt)
        gap.truckWaits = true
        _ = gap.trip(at: 400)
        #expect(gap.value == far)
    }

    /// One more jump in the air, and only one before the next landing.
    @Test func springLegsJumpOnceMoreInTheAir() {
        func jumps(springs: Bool) -> Int {
            let roof = RooftopRules.Building(level: 1, blocks: [RooftopRules.Block(x0: -10, x1: 400, top: 0)])
            var session = RooftopRules.Session(course: RooftopRules.Course(buildings: [roof]),
                                               runner: RooftopRules.Runner(x: 0, y: 0, speed: 8))
            session.hasSpringLegs = springs
            var count = 0
            for _ in 0..<3 {
                session.press()
                session.release()
                for _ in 0..<Int(0.15 / RooftopRules.step) {
                    count += session.advance(by: RooftopRules.step).filter { $0 == .jumped }.count
                }
            }
            return count
        }
        #expect(jumps(springs: false) == 1)
        #expect(jumps(springs: true) == 2)
    }

    /// The demo bot in the late alleys, which cost it lives when it's seen.
    @Test func noDogCatchesTheUnseenCat() {
        func livesLost(unseen: Bool) -> Int {
            (201...206).map { level in
                var game = AlleyRules.Game(level: level)
                game.isCatUnseen = unseen
                for tick in 0..<(60 * 300) where game.level == level && game.stage != .over {
                    AlleyRulesTests.drive(&game, tick: tick)
                    _ = game.step()
                }
                return AlleyRules.startLives - game.lives
            }.filter { $0 > 0 }.count
        }
        #expect(livesLost(unseen: false) > 0)
        #expect(livesLost(unseen: true) == 0)
    }

    @Test func thePumpKeepsTheWaterHalfAsHigh() throws {
        func water(pumped: Bool) throws -> Double {
            var game = FloodRules.Game(board: FloodFixtures.fourInARow)
            game.isPumped = pumped
            let result = game.play(FloodRules.Swap(from: FloodRules.Cell(2, 1), to: FloodRules.Cell(2, 2)))
            _ = try #require(result)
            return game.water
        }
        #expect(try water(pumped: true) < water(pumped: false))
    }
}
