import Testing
@testable import SmallGame

struct AlleySimulationTests {
    /// Lives the demo bot loses on each level, played from a fresh start
    /// with three lives.
    static func livesLost(levels: ClosedRange<Int>) -> [Int] {
        levels.map { level in
            var game = AlleyRules.Game(level: level)
            for tick in 0..<(60 * 600) where game.level == level && game.stage != .over {
                AlleyRulesTests.drive(&game, tick: tick)
                _ = game.step()
            }
            return AlleyRules.startLives - game.lives
        }
    }

    /// The shared curve's promise: anyone gets through the first forty
    /// alleys, and past 200 a level is clearly harder to finish on one life.
    @Test func earlyAlleysCostUnderALifeAndLateOnesMore() {
        let early = Self.livesLost(levels: 1...40)
        let late = Self.livesLost(levels: 201...240)
        let average = { (lost: [Int]) in Double(lost.reduce(0, +)) / Double(lost.count) }
        let share = { (lost: [Int]) in Double(lost.filter { $0 > 0 }.count) / Double(lost.count) }
        #expect(average(early) < 1, "early \(early)")
        #expect(average(late) > 2 * average(early), "late \(late)")
        #expect(share(late) > share(early) + 0.2)
    }
}
