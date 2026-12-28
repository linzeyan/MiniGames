import SpriteKit
import Testing
@testable import SmallGame

/// Gone Fishing played headless on seeded water by two bots with a player's
/// pace: a sharp one that casts under the most valuable fish it can reach,
/// and a casual one that goes for any fish, slower and with a wider miss.
/// How many fish swim changes how full the sea looks; these runs show what
/// it does to a run, so a fuller sea doesn't hand out easier records.
@MainActor
struct FishingBalanceTests {
    struct Player {
        /// Seconds before each cast, and before reeling once the hook settles.
        let think: Double
        let reelDelay: Double
        /// Full width and height of the aim's error, in points.
        let miss: CGSize
        let picksBest: Bool

        static let sharp = Player(think: 0.5, reelDelay: 0.3, miss: CGSize(width: 48, height: 24), picksBest: true)
        static let casual = Player(think: 0.9, reelDelay: 0.5, miss: CGSize(width: 90, height: 40), picksBest: false)
    }

    struct Run {
        /// Score when the first 90 s ran out, before any bonus time.
        let scoreAt90: Int
        /// Score and length of the whole run, bonus time included (capped at 600 s).
        let score: Int
        let seconds: Double
        let fish: Int
    }

    static func play(seed: UInt64, tuning: FishingRules.Tuning, player: Player) -> Run {
        let size = CGSize(width: 402, height: 874)
        let scene = FishingScene(size: size)
        scene.rng = SeededRandom(seed: seed)
        scene.tuning = tuning
        var final: Int?
        scene.onGameOver = { final = $0 }
        let view = SKView(frame: CGRect(origin: .zero, size: size))
        view.presentScene(scene)
        var hand = SeededRandom(seed: seed &+ 7919)
        var time = 1.0
        var at90 = 0
        var nextMove = 1.0 + player.think
        var last = 0
        while final == nil, time < 601 {
            scene.update(time)
            time += 1.0 / 60
            if time - 1 < 90 { at90 = scene.score }
            let phase: Int
            switch scene.state {
            case .idle: phase = 0
            case .casting: phase = 1
            case .waiting: phase = 2
            case .reeling: phase = 3
            }
            if phase != last {
                if phase == 0 { nextMove = time + player.think }
                if phase == 2 { nextMove = time + player.reelDelay }
                last = phase
            }
            guard time >= nextMove else { continue }
            switch scene.state {
            case .idle:
                if let target = aim(in: scene, player: player, hand: &hand) {
                    scene.tap(at: CGPoint(x: target.x + (hand.unit() - 0.5) * player.miss.width,
                                          y: target.y + (hand.unit() - 0.5) * player.miss.height))
                }
            case .waiting: scene.tap(at: .zero)
            case .casting, .reeling: break
            }
        }
        return Run(scoreAt90: at90, score: final ?? scene.score, seconds: time - 1,
                   fish: scene.overTally.reduce(0) { $0 + $1.count })
    }

    /// Below a fish, where it will be when the sinking hook gets there.
    private static func aim(in scene: FishingScene, player: Player, hand: inout SeededRandom) -> CGPoint? {
        let start = scene.hookRest
        var spots: [(points: Int, spot: CGPoint)] = []
        for fish in scene.fishes where !fish.hooked && !fish.species.isJunk {
            let below = CGPoint(x: fish.position.x, y: fish.position.y - 14)
            let sink = hypot(below.x - start.x, below.y - start.y) / 160
            let spot = CGPoint(x: below.x + fish.direction * CGFloat(fish.species.swimSpeed) * sink, y: below.y)
            guard spot.x > 30, spot.x < scene.size.width - 30, spot.y > 30 else { continue }
            spots.append((fish.species.points, spot))
        }
        guard !spots.isEmpty else { return nil }
        if player.picksBest { return spots.max { $0.points < $1.points }?.spot }
        return spots[min(spots.count - 1, Int(hand.unit() * Double(spots.count)))].spot
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        return sorted.count.isMultiple(of: 2)
            ? (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2 : sorted[sorted.count / 2]
    }

    /// Medians over seeded runs.
    struct Summary: CustomStringConvertible {
        let at90: Double
        let score: Double
        let seconds: Double
        let fish: Double

        var description: String { "at 90 s \(at90), run \(score) in \(seconds) s, fish \(fish)" }
    }

    static func summary(_ tuning: FishingRules.Tuning, _ player: Player, seeds: ClosedRange<UInt64> = 1...20)
        -> Summary {
        let runs = seeds.map { play(seed: $0, tuning: tuning, player: player) }
        return Summary(at90: median(runs.map { Double($0.scoreAt90) }), score: median(runs.map { Double($0.score) }),
                       seconds: median(runs.map(\.seconds)), fish: median(runs.map { Double($0.fish) }))
    }

    /// The tuning before the sea was filled (2026-12-27): 6 fish, a 52×44 pt hook box.
    static let before = FishingRules.Tuning(fishCount: 6, frenzyBurst: 8, reachX: 26, reachY: 22)

    /// Twice the fish, a smaller hook box: a run pays what it paid before,
    /// so records set on the emptier sea stay fair to beat.
    @Test func aFullerSeaPaysWhatTheEmptierOneDid() {
        #expect(FishingRules.tuning.fishCount >= 2 * Self.before.fishCount)
        for (who, player) in [("sharp", Player.sharp), ("casual", Player.casual)] {
            let old = Self.summary(Self.before, player, seeds: 1...30)
            let new = Self.summary(FishingRules.tuning, player, seeds: 1...30)
            print("FISHING \(who) before: \(old)")
            print("FISHING \(who) after: \(new)")
            #expect(abs(new.at90 / old.at90 - 1) < 0.1, "\(who) 90 s score \(old.at90) -> \(new.at90)")
            if who == "casual" {
                #expect(abs(new.score / old.score - 1) < 0.15, "casual run \(old.score) -> \(new.score)")
            }
        }
    }

    /// The numbers behind the shipped tuning: `FISHING_TABLE=1` (as
    /// TEST_RUNNER_FISHING_TABLE for xcodebuild) prints every candidate.
    @Test(.disabled(if: ProcessInfo.processInfo.environment["FISHING_TABLE"] == nil))
    func tuningTable() {
        func tuning(_ count: Int, burst: Int = 8, reach: (Double, Double) = (26, 22)) -> FishingRules.Tuning {
            FishingRules.Tuning(fishCount: count, frenzyBurst: burst, reachX: reach.0, reachY: reach.1)
        }
        var candidates: [(String, FishingRules.Tuning)] = []
        for count in [6, 8, 10, 12] {
            candidates.append(("count \(count)", tuning(count)))
        }
        for (count, burst) in [(10, 4), (12, 2)] {
            candidates.append(("count \(count) burst \(burst)", tuning(count, burst: burst)))
        }
        for (count, reachX, reachY) in [(10, 22.0, 19.0), (10, 21.0, 18.5), (10, 21.0, 18.0), (10, 20.0, 18.0),
                                        (12, 20.0, 17.0), (12, 19.0, 16.5), (12, 18.0, 16.0)] {
            candidates.append(("count \(count) reach \(reachX)x\(reachY)", tuning(count, reach: (reachX, reachY))))
        }
        for (name, tuning) in candidates {
            for (who, player) in [("sharp", Player.sharp), ("casual", Player.casual)] {
                print("FISHING \(name) \(who): \(Self.summary(tuning, player))")
            }
        }
    }
}
