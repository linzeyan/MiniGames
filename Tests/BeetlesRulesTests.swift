import Foundation
import Testing
@testable import SmallGame

struct BeetlesRulesTests {
    private typealias Rules = BeetlesRules
    private typealias Game = BeetlesRules.Game

    private func save(stage: Int = 1, honey: Double = 0, levels: Int = 0) -> BeetlesSave {
        var save = BeetlesSave.initial
        save.stage = stage
        save.runBest = stage
        save.bestStage = stage
        save.honey = honey
        for line in Rules.Line.allCases {
            save.lines[line.rawValue]?.level = levels
        }
        return save
    }

    private func run(_ game: inout Game, seconds: Double, until done: (Game) -> Bool = { _ in false }) {
        for _ in 0..<Int(seconds / Rules.tick) where !done(game) {
            game.step()
        }
    }

    // MARK: - Hatching

    /// A beetle takes `hatchCost` taps, five to begin with, and the taps
    /// left over carry to the next.
    @Test func aBeetleTakesFiveTaps() {
        var game = Game(save: .initial, seed: 1)
        for _ in 0..<4 { game.tap() }
        #expect(game.beetles.isEmpty)
        #expect(game.hatchProgress == 4)
        game.tap()
        #expect(!game.beetles.isEmpty)
        #expect(game.hatchProgress == 0)
    }

    /// The hatch upgrade takes it down a tap at a time, never below one.
    @Test func hatchUpgradeBottomsOutAtOneTap() {
        var game = Game(save: save(honey: 1e9), seed: 1)
        while game.upgradeHatch() {}
        #expect(game.save.hatchCost == 1)
        #expect(game.save.hatchUpgradeCost == nil)
        game.tap()
        #expect(!game.beetles.isEmpty)
    }

    /// Thirty beetles at most; a tap past that cheers instead of hatching,
    /// and the cheer wears off after a second.
    @Test func aFullTrunkCheersInsteadOfHatching() {
        var game = Game(save: .initial, seed: 2)
        game.fillField()
        #expect(game.beetles.count == Rules.fieldCap)
        game.tap()
        #expect(game.beetles.count == Rules.fieldCap)
        #expect(game.isCheering)
        run(&game, seconds: Rules.cheerTime + 0.05)
        #expect(!game.isCheering)
    }

    /// The hatch pool: each line's share is its weight over the total, so a
    /// favored line (3) comes three times as often as each of the others.
    @Test func hatchPoolFollowsTheWeights() {
        #expect(Rules.hatchLine(roll: 0, weights: [1, 1, 1, 1, 1]) == .rhino)
        #expect(Rules.hatchLine(roll: 0.999, weights: [1, 1, 1, 1, 1]) == .glow)
        var counts: [Rules.Line: Int] = [:]
        var rng = SeededRandom(seed: 9)
        for _ in 0..<7000 {
            counts[Rules.hatchLine(roll: rng.unit(), weights: [3, 1, 1, 1, 1]), default: 0] += 1
        }
        #expect((2850...3150).contains(counts[.rhino] ?? 0))
        #expect((850...1150).contains(counts[.glow] ?? 0))
    }

    /// The beetle book fills as species hatch, announcing each species once.
    @Test func hatchingFillsTheDexOnce() {
        var game = Game(save: .initial, seed: 3)
        game.fillField()
        let firsts = game.events.filter { if case .hatched(_, true) = $0 { true } else { false } }
        #expect(firsts.count == game.save.dex.count)
        #expect(game.save.dex.isSubset(of: Rules.allSpecies))
        #expect(game.save.dex.allSatisfy { $0.hasSuffix("_1") })
        #expect(game.save.dex.count > 1)
    }

    // MARK: - Spending

    /// Evolving waits for the run to reach stage 10 × (tier − 1); after it,
    /// new hatches are the new tier and the ones already out stay as they were.
    @Test func evolutionIsGatedByStageAndOnlyChangesNewHatches() {
        var game = Game(save: save(stage: 9, honey: 1e9), seed: 4)
        #expect(game.save.evolveLock(.stag) == 10)
        let lockedEvolve = game.evolve(.stag)
        #expect(!lockedEvolve)
        var later = save(stage: 10, honey: 1e9)
        for line in Rules.Line.allCases where line != .stag {
            later.lines[line.rawValue]?.weight = 0
        }
        game = Game(save: later, seed: 4)
        game.fillField()
        let evolved = game.evolve(.stag)
        #expect(evolved)
        #expect(game.save.honey == 1e9 - Rules.evolveCost(toTier: 2))
        #expect(game.beetles.allSatisfy { $0.kind == .beetle(.stag, tier: 1) })
        #expect(game.save.evolveLock(.stag) == 20)
    }

    /// Prices and curves as planned.
    @Test func pricesAndCurves() {
        #expect(Rules.levelCost(0) == 10)
        #expect(abs(Rules.levelCost(10) - 10 * pow(1.13, 10)) < 1e-9)
        #expect(Rules.evolveCost(toTier: 2) == 200)
        #expect(Rules.evolveCost(toTier: 5) == 200 * 27000)
        #expect(abs(Rules.foeHP(stage: 1) - 8 * 1.16 * Rules.foeStrength(stage: 1)) < 1e-9)
        #expect(Rules.bossHP(stage: 10) == 6 * Double(Rules.waveSlots(stage: 10)) * Rules.foeHP(stage: 10))
        #expect(Rules.sapGain(runBest: 39) == 0)
        #expect(Rules.sapGain(runBest: 40) == 9)
        #expect(Rules.sapGain(runBest: 100) == 39)
        #expect(Rules.sapScale(9) == 1.9)
        #expect(Rules.boss(for: 10) == .hornet)
        #expect(Rules.boss(for: 20) == .frog)
        #expect(Rules.boss(for: 30) == .king)
        #expect(Rules.boss(for: 40) == .hornet)
    }

    /// A purchase the honey can't cover changes nothing.
    @Test func purchasesNeedTheHoney() {
        var game = Game(save: save(honey: 9), seed: 1)
        let brokeBuy = game.levelUp(.rhino)
        #expect(!brokeBuy)
        #expect(game.save.line(.rhino).level == 0)
        #expect(game.save.honey == 9)
        game.receive(1)
        let paidBuy = game.levelUp(.rhino)
        #expect(paidBuy)
        #expect(game.save.honey == 0)
        #expect(game.save.line(.rhino).level == 1)
    }

    // MARK: - Stages and bosses

    /// Clearing a wave moves the run up a stage and reports the record.
    @Test func clearingAWaveReachesTheNextStage() {
        var game = Game(save: save(levels: 30), seed: 5)
        game.fillField()
        var reached: [Rules.Event] = []
        run(&game, seconds: 60) { game in
            reached += game.events.filter { if case .stageReached = $0 { true } else { false } }
            return game.save.stage >= 3
        }
        #expect(reached.first == .stageReached(stage: 2, isRecord: true))
        #expect(game.save.bestStage == game.save.stage)
        #expect(game.save.honey > 0)
    }

    /// A boss not beaten in 30 seconds gets away: the run falls back one
    /// stage and farms it, wave after wave, until the boss is challenged.
    @Test func anEscapedBossLeavesTheRunFarmingUntilChallenged() {
        var game = Game(save: save(stage: 10, honey: 1e15), seed: 6)
        run(&game, seconds: Rules.waveGap + 0.05)
        #expect(game.foes.count == 1)
        #expect(game.foes.first?.isBoss == true)
        #expect(game.bossTimeLeft != nil)
        run(&game, seconds: Rules.bossTime + 1) { $0.save.farming }
        #expect(game.save.stage == 9)
        #expect(game.save.farming)
        #expect(game.save.runBest == 10)

        for line in Rules.Line.allCases {
            for _ in 0..<60 { game.levelUp(line) }
        }
        game.fillField()
        run(&game, seconds: 120) { $0.farmedWaves >= 2 }
        #expect(game.farmedWaves >= 2)
        #expect(game.save.stage == 9)

        game.challengeBoss()
        #expect(game.save.stage == 10)
        run(&game, seconds: 60) { $0.save.stage == 11 }
        #expect(game.save.stage == 11)
        #expect(!game.save.farming)
    }

    // MARK: - Emerging

    /// Emerging starts the run over for sap; the record, the dex and the
    /// sap stay. Not before stage 40.
    @Test func emergingResetsTheRunAndKeepsTheSap() {
        var early = Game(save: save(stage: 39, honey: 100), seed: 1)
        let earlyEmerge = early.emerge()
        #expect(!earlyEmerge)
        var start = save(stage: 45, honey: 5e6, levels: 50)
        start.sap = 3
        start.hatchLevel = 2
        start.dex = ["beetle.rhino_1", "beetle.glow_3"]
        start.lines["stag"]?.tier = 4
        start.lines["glow"]?.weight = 3
        var game = Game(save: start, seed: 1)
        game.fillField()
        let emerged = game.emerge()
        #expect(emerged)
        let after = game.save
        #expect(after.sap == 3 + 11)
        #expect(after.stage == 1 && after.runBest == 1)
        #expect(after.bestStage == 45)
        #expect(after.honey == 0)
        #expect(after.hatchLevel == 0)
        #expect(after.lines == BeetlesSave.initial.lines)
        #expect(after.dex.isSuperset(of: start.dex))
        #expect(after.emergences == 1)
        #expect(game.beetles.isEmpty)
    }

    // MARK: - Offline

    /// Half the farming rate for the time away, never past eight hours, and
    /// nothing at all for a clock set back.
    @Test func offlineEarningsAreCappedAndIgnoreAClockSetBack() {
        var save = save(stage: 12, levels: 15)
        save.savedAt = 1_000_000
        let rate = Rules.farmRate(save)
        #expect(rate > 0)
        let hour = Rules.offline(save, now: Date(timeIntervalSince1970: 1_000_000 + 3600))
        #expect(hour.seconds == 3600)
        #expect(abs(hour.honey - rate * 0.5 * 3600) < 1e-6 * hour.honey)
        let eight = Rules.offline(save, now: Date(timeIntervalSince1970: 1_000_000 + 8 * 3600))
        let hundred = Rules.offline(save, now: Date(timeIntervalSince1970: 1_000_000 + 100 * 3600))
        #expect(eight == hundred)
        #expect(hundred.seconds == 8 * 3600)
        let back = Rules.offline(save, now: Date(timeIntervalSince1970: 1_000_000 - 3600))
        #expect(back == Rules.Offline(seconds: 0, honey: 0))
        var never = save
        never.savedAt = 0
        #expect(Rules.offline(never, now: Date()).honey == 0)
    }

    /// The farm rate measures the stage below a boss, which the run can farm.
    @Test func farmRateOnABossStageFarmsTheStageBelow() {
        var onBoss = save(stage: 20, levels: 30)
        onBoss.lines["stag"]?.tier = 2
        var below = onBoss
        below.stage = 19
        #expect(Rules.farmRate(onBoss) == Rules.farmRate(below))
        #expect(Rules.farmRate(below) > 0)
    }

    // MARK: - Balance (numbers on paper, checked by the bot)

    /// Foes follow the shared curve as a share of their full strength: a
    /// fifth of it at stage 1, still under a third at stage 40, flat within
    /// each 25 stages past 200 and then a step up.
    @Test func foeStrengthFollowsTheCurve() {
        #expect(Rules.foeStrength(stage: 40) < 0.31)
        #expect(Rules.foeStrength(stage: 201) == Rules.foeStrength(stage: 224))
        #expect(Rules.foeStrength(stage: 225) > Rules.foeStrength(stage: 224))
        #expect(abs(Rules.foeStrength(stage: 400) - 1.2) < 1e-9)
    }

    /// A leisurely player — one tap a second, a tenth of the demo's pace,
    /// buying the cheapest upgrade — gets past the stage-40 boss within 20
    /// minutes. Measured 2026-11-03: 9 of seeds 1–10 past 40 by 9–14
    /// minutes (seed 7 by 13), the tenth by 30.
    @Test func aLeisurelyTapperPassesStageForty() {
        var game = Game(save: .initial, seed: 7)
        let bot = Rules.Bot(emerges: false, tapEvery: 10)
        for _ in 0..<Int(20 * 60 / Rules.tick) where game.save.runBest <= 40 {
            bot.act(on: &game)
            game.step()
        }
        #expect(game.save.runBest > 40, "reached \(game.save.runBest)")
    }

    /// The demo bot plays half an hour of game time: it lands between stage
    /// 50 and 100, and after emerging once the same half hour goes further.
    /// Measured 2026-11-03: seeds 1–3 reach 70 (before the curve: 40).
    @Test func halfAnHourOfTheBotLandsInTheTargetBand() {
        func play(_ save: BeetlesSave) -> Game {
            var game = Game(save: save, seed: 7)
            let bot = Rules.Bot(emerges: false)
            for _ in 0..<Int(30 * 60 / Rules.tick) {
                bot.act(on: &game)
                game.step()
            }
            return game
        }
        var first = play(.initial)
        let firstBest = first.save.runBest
        #expect((50...100).contains(firstBest), "first run reached \(firstBest)")
        let emerged = first.emerge()
        #expect(emerged)
        let second = play(first.save)
        #expect(second.save.runBest > firstBest, "after emerging reached \(second.save.runBest)")
        #expect(second.save.bestStage == second.save.runBest)
    }

    /// The same seed plays the same fight.
    @Test func sameSeedSameFight() {
        func play() -> BeetlesSave {
            var game = Game(save: .initial, seed: 11)
            let bot = Rules.Bot()
            for _ in 0..<1200 {
                bot.act(on: &game)
                game.step()
            }
            return game.save
        }
        #expect(play() == play())
    }
}
