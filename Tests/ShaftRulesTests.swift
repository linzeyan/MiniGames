import Testing
@testable import SmallGame

struct ShaftRulesTests {
    /// Landing effects are the core health economy, synced to the original
    /// NS-SHAFT 1.2: 12 max HP, normal-family heals +1, spikes cost 4,
    /// springs are neutral, and HP stays within 0...max.
    @Test func landingHealthEffects() {
        #expect(ShaftRules.maxHP == 12)
        #expect(ShaftRules.hpAfterLanding(5, on: .normal) == 6)
        #expect(ShaftRules.hpAfterLanding(ShaftRules.maxHP, on: .normal) == ShaftRules.maxHP)
        #expect(ShaftRules.hpAfterLanding(5, on: .spike) == 1)
        #expect(ShaftRules.hpAfterLanding(1, on: .spike) == 0)
        #expect(ShaftRules.hpAfterLanding(5, on: .spring) == 5)
        #expect(ShaftRules.hpAfterLanding(5, on: .conveyor) == 6)
        #expect(ShaftRules.hpAfterLanding(5, on: .fragile) == 6)
    }

    /// Speed must ramp with depth but stay capped, or the game becomes
    /// physically unplayable instead of hard.
    @Test func scrollSpeedRampsAndCaps() {
        #expect(ShaftRules.scrollMultiplier(depth: 0) == 0.8)
        #expect(ShaftRules.scrollMultiplier(depth: 100) > ShaftRules.scrollMultiplier(depth: 50))
        #expect(ShaftRules.scrollMultiplier(depth: 400) == 2.2)
        #expect(ShaftRules.scrollMultiplier(depth: 100_000) == 2.2)
    }

    /// The user's rule: anyone gets through the first 40 floors. The shaft
    /// still scrolls slower than the old opening at floor 40, and a player who
    /// steers at nothing — landing on whatever comes next, spikes included —
    /// never runs out of hearts on the way, on any seed.
    @Test func aCarelessFallerSurvivesTheFirstFortyFloors() {
        #expect(ShaftRules.scrollMultiplier(depth: 40) < 1.0)
        let weights = ShaftRules.weights(depth: 40)
        let spikeShare = Double(weights[.spike] ?? 0) / Double(weights.values.reduce(0, +))
        #expect(spikeShare <= 0.1)
        for seed in [UInt64(1), 7, 42, 2024, 987_654_321] {
            var generator = ShaftRules.PlatformGenerator(seed: seed)
            var hp = ShaftRules.maxHP
            for depth in 0..<40 {
                hp = ShaftRules.hpAfterLanding(hp, on: generator.next(depth: depth).kind)
                #expect(hp > 0, "seed \(seed): out of hearts at floor \(depth)")
            }
        }
    }

    /// Past floor 200 it hardens in steps: the scroll holds for 25 floors,
    /// then jumps, and the spikes thicken with it.
    @Test func pastTwoHundredItClimbsInSteps() {
        #expect(ShaftRules.scrollMultiplier(depth: 201) == ShaftRules.scrollMultiplier(depth: 224))
        #expect(ShaftRules.scrollMultiplier(depth: 225) > ShaftRules.scrollMultiplier(depth: 224))
        #expect(ShaftRules.weights(depth: 201) == ShaftRules.weights(depth: 224))
        #expect((ShaftRules.weights(depth: 400)[.spike] ?? 0) > (ShaftRules.weights(depth: 200)[.spike] ?? 0))
    }

    /// Same seed must replay the same platform sequence (determinism is what
    /// makes tuning and bug reports reproducible).
    @Test func generatorIsDeterministic() {
        var lhs = ShaftRules.PlatformGenerator(seed: 42)
        var rhs = ShaftRules.PlatformGenerator(seed: 42)
        for depth in 0..<200 {
            let first = lhs.next(depth: depth)
            let second = rhs.next(depth: depth)
            #expect(first.kind == second.kind)
            #expect(first.xRatio == second.xRatio)
        }
    }

    /// Platforms must stay fully on-screen and early floors must never spawn
    /// late-game hazards the player has no HP buffer for.
    @Test func generatorRespectsDepthGating() {
        var generator = ShaftRules.PlatformGenerator(seed: 7)
        for depth in 0..<10 {
            let result = generator.next(depth: depth)
            #expect(result.kind != .conveyor)
            #expect(result.kind != .fragile)
            #expect(result.xRatio >= 0.15 && result.xRatio <= 0.85)
        }
    }
}
