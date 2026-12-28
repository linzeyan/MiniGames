import SpriteKit
import Testing
@testable import SmallGame

/// The art pass drew the kid and the bugs 1.6x, with every hit and pick-up
/// distance grown with them. The real scene plays round 1's field and today's
/// on the same seeds, dropped in at a level where the swarm can win: a kid
/// who stands still and the walking bot must each last about as long.
@MainActor
struct SwarmSimulationTests {
    struct Run {
        let seconds: Double
        let squashed: Int
    }

    static func play(field: SwarmRules.Field, seed: UInt64, level: Int, walks: Bool, limit: Double = 240) -> Run {
        let scene = SwarmScene(size: CGSize(width: 402, height: 874))
        scene.field = field
        scene.demo = true
        scene.demoWalks = walks
        scene.restart()
        scene.rng = SeededRandom(seed: seed)
        let start = SwarmRules.start(level: level)
        scene.elapsed = start
        var time = 1.0
        while !scene.gameEnded, scene.elapsed - start < limit {
            scene.update(time)
            time += 1.0 / 60
        }
        return Run(seconds: scene.elapsed - start, squashed: scene.squashed)
    }

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        return sorted[sorted.count / 2]
    }

    static let seeds: [UInt64] = Array(1...11)

    @Test(arguments: [(100, false), (200, false), (300, false), (200, true), (300, true)])
    func theSwarmTakesAboutAsLongToWin(level: Int, walks: Bool) {
        let roundOne = SwarmRules.Field(scale: 1, pace: 1)
        let before = Self.seeds.map { Self.play(field: roundOne, seed: $0, level: level, walks: walks) }
        let after = Self.seeds.map { Self.play(field: .current, seed: $0, level: level, walks: walks) }
        let beforeSeconds = Self.median(before.map(\.seconds))
        let afterSeconds = Self.median(after.map(\.seconds))
        let who = walks ? "bot" : "still"
        print("swarm L\(level) \(who) s round 1 \(before.map { Int($0.seconds) })",
              "today \(after.map { Int($0.seconds) })")
        print("swarm L\(level) \(who) squashed round 1 \(before.map(\.squashed))",
              "today \(after.map(\.squashed))")
        #expect(abs(afterSeconds - beforeSeconds) <= max(3, beforeSeconds * 0.2), "\(beforeSeconds) → \(afterSeconds)")
    }
}
