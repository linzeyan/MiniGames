import Testing
@testable import SmallGame

/// The numbers Puppet Stage is tuned by: the demo bot (or a first-timer)
/// plays 200 runs a play with a fixed starting hand (the hero's first four
/// cards) and fixed seeds. Retuning a monster, a card or a price moves these
/// rates; games/puppets.md has the measured values.
struct PuppetsSimulationTests {
    private static let runs = 200

    private static func starters(_ hero: String) -> [String] {
        Array(PuppetsContent.hero(hero)?.starters.prefix(PuppetsRules.Tuning.startingCards) ?? [])
    }

    /// The campaign is one run along the difficulty curve: the plays in
    /// order, then the endless rounds, 18 layers each.
    @Test func mapLayersRunAlongTheCurve() {
        typealias Rules = PuppetsRules
        #expect(Rules.level(play: PuppetsContent.tiger, round: 1, act: 0, layer: 0) == 1)
        #expect(Rules.level(play: PuppetsContent.tiger, round: 1, act: 2, layer: 5) == 18)
        #expect(Rules.level(play: PuppetsContent.liao, round: 1, act: 0, layer: 0) == 19)
        #expect(Rules.level(play: PuppetsContent.wulin, round: 1, act: 0, layer: 3) == 40)
        #expect(Rules.level(play: PuppetsContent.endless, round: 1, act: 0, layer: 0) == 55)
        #expect(Rules.level(play: PuppetsContent.endless, round: 9, act: 0, layer: 0) == 199)
        #expect(Rules.monsterScale(level: 1) == Rules.Tuning.monsterScale.easiest)
        #expect(Rules.monsterScale(level: 40) <= 0.5)
        #expect(Rules.monsterScale(level: 201) == Rules.monsterScale(level: 224))
        #expect(Rules.monsterScale(level: 225) > Rules.monsterScale(level: 224))
    }

    /// The share of `runs` runs that clear their play (or endless round).
    private static func clearRate(play: String, hero: String, round: Int = 1, naive: Bool = false) -> Double {
        let cleared = (1...runs).filter { seed in
            let run = PuppetsRules.newRun(play: play, hero: hero, cards: starters(hero), seed: seed, round: round)
            return PuppetsBot.playOut(run, naive: naive).roundsCleared > 0
        }
        return Double(cleared.count) / Double(runs)
    }

    /// The user's rule: anyone gets through the first forty levels. Those are
    /// Grandaunt Tiger (1–18), Liao Tianding (19–36) and the Martial Meet's
    /// first act; a first-timer who never plans ahead, plays no skill and
    /// buys nothing clears the first two most of the time and the third
    /// often. Measured 2026-11-03: 0.94, 0.92, 0.73 (before the curve:
    /// 0.00 for all three; 150 of 200 fell in the first act).
    @Test func aFirstTimerGetsThroughTheFirstFortyLevels() {
        let tiger = Self.clearRate(play: PuppetsContent.tiger, hero: "hero.sister", naive: true)
        let liao = Self.clearRate(play: PuppetsContent.liao, hero: "hero.liao", naive: true)
        let wulin = Self.clearRate(play: PuppetsContent.wulin, hero: "hero.swallow", naive: true)
        #expect(tiger >= 0.85, "Grandaunt Tiger \(tiger)")
        #expect(liao >= 0.8, "Liao Tianding \(liao)")
        #expect(wulin >= 0.6, "Martial Meet \(wulin)")
    }

    /// Endless rounds get harder along the curve: past level 200 (round 9
    /// starts at 199) the planning bot, which clears round 1 nearly always,
    /// starts to fall, and by level 400 (round 20) it almost never wins.
    /// Measured 2026-11-03: round 1 1.00, round 12 0.51, round 20 0.01.
    @Test func endlessRoundsGetDeadlierAlongTheCurve() {
        let first = Self.clearRate(play: PuppetsContent.endless, hero: "hero.swallow")
        let twelfth = Self.clearRate(play: PuppetsContent.endless, hero: "hero.swallow", round: 12)
        let twentieth = Self.clearRate(play: PuppetsContent.endless, hero: "hero.swallow", round: 20)
        #expect(first > 0.9, "round 1 \(first)")
        #expect(twelfth < first - 0.2, "round 1 \(first), round 12 \(twelfth)")
        #expect(twentieth < 0.1, "round 20 \(twentieth)")
    }
}
