import Foundation
import Testing
@testable import SmallGame

/// After-School Quest's numbers, checked by playing them: the first forty
/// stages let anyone through, 41–200 get harder slowly, and every boss on
/// the way can be farmed for.
struct QuestBalanceTests {
    private typealias Rules = QuestRules
    private typealias Game = QuestRules.Game

    /// The spirits follow the shared curve as a share of "par" (a party one
    /// level a stage): a third to two thirds of it through stage 40, flat within
    /// each 25 stages past 200 and then a step up, 3.5 times par at 400.
    @Test func foeStrengthFollowsTheCurve() {
        #expect(Rules.foeStrength(stage: 1) == 0.35)
        #expect(Rules.foeStrength(stage: 40) < 0.67)
        #expect(Rules.foeStrength(stage: 201) == Rules.foeStrength(stage: 224))
        #expect(Rules.foeStrength(stage: 225) > Rules.foeStrength(stage: 224))
        #expect(abs(Rules.foeStrength(stage: 400) - 3.5) < 1e-9)
    }

    /// The player who only ever levels up — never touches gear or stars,
    /// never fires an ultimate — still reaches stage 40 within half an hour.
    /// Measured 2026-11-04 (`balance-sim/quest`): 14.4 minutes on seeds 1–3.
    @Test func aPlayerWhoOnlyLevelsReachesStageFortyInHalfAnHour() {
        var game = Game(save: .initial, seed: 7)
        let bot = Rules.Bot(usesGear: false, usesStars: false, usesUltimates: false)
        var ultimates = 0
        for _ in 0..<Rules.ticks(30 * 60) where game.save.bestStage < 40 {
            bot.act(on: &game)
            game.step()
            ultimates += game.events.filter { if case .ultimate = $0 { true } else { false } }.count
        }
        #expect(game.save.bestStage >= 40, "reached \(game.save.bestStage) in \(Int(game.time / 60)) minutes")
        #expect(ultimates == 0)
        #expect(game.save.heroes.values.allSatisfy { $0.gear.isEmpty && $0.stars == 0 })
    }

    /// The demo bot (gear, stars, ultimates on auto) plays half an hour: it
    /// gets well past 40 but not past the slow middle stretch.
    /// Measured 2026-11-04: seeds 1–3 reach 90–117.
    @Test func halfAnHourOfTheDemoBotLandsInTheTargetBand() {
        var game = Game(save: .initial, seed: 7)
        let bot = Rules.Bot()
        for _ in 0..<Rules.ticks(30 * 60) {
            bot.act(on: &game)
            game.step()
        }
        #expect((60...140).contains(game.save.bestStage), "reached \(game.save.bestStage)")
        #expect(game.save.heroes.values.contains { !$0.gear.isEmpty })
    }

    /// Every boss through stage 200 falls to the party that only levels,
    /// once it has farmed the stage below long enough — and "long enough"
    /// is hours at worst, never forever. Each boss is checked from the
    /// lowest level that clears the wave below it: the coins from there to
    /// the lowest level that beats the boss, at that party's farming rate.
    /// Measured 2026-11-04: 2 minutes at 10, 16 at 40, 36 at 100, 352 at 200.
    @Test func everyBossThroughTwoHundredCanBeFarmedFor() {
        var levels = (wave: 1, boss: 1)
        for boss in stride(from: 10, through: 200, by: 10) {
            levels.wave = lowestLevel(clearing: boss - 1, from: levels.boss - 10)
            levels.boss = lowestLevel(clearing: boss, from: levels.wave)
            #expect(levels.boss < 1000, "boss \(boss) can't be beaten")
            let farm = party(on: boss - 1, level: levels.wave)
            let rate = Rules.farmRate(farm).coins
            let coins = Double(farm.partyHeroes.count)
                * (levels.wave..<levels.boss).reduce(0) { $0 + Rules.levelCost($1) }
            #expect(rate > 0)
            #expect(coins / rate < 8 * 3600, "boss \(boss): \(Int(coins / rate / 60)) minutes of farming")
        }
    }

    /// The heroes who have joined by `stage`, all at `level`, no gear.
    private func party(on stage: Int, level: Int) -> QuestSave {
        var save = QuestSave.initial
        save.heroes = [:]
        save.party = []
        for hero in Rules.Hero.allCases where hero.joinsAfter < stage {
            var state = QuestSave.HeroState.fresh
            state.level = level
            save.heroes[hero.rawValue] = state
            if save.party.count < Rules.partySize { save.party.append(hero.rawValue) }
        }
        save.stage = stage
        save.bestStage = stage
        return save
    }

    private func clears(_ stage: Int, level: Int) -> Bool {
        var game = Game(save: party(on: stage, level: level), seed: 5)
        for _ in 0..<Rules.ticks(60) {
            game.step()
            for event in game.events {
                if case .stageReached = event { return true }
                if case .pushedBack = event { return false }
            }
        }
        return false
    }

    /// Steps up from `from`, a level known to be too low: the wave below a
    /// boss never needs ten levels less than the boss before it did.
    private func lowestLevel(clearing stage: Int, from: Int) -> Int {
        var level = max(1, from)
        while level < 1000, !clears(stage, level: level) {
            level += 1
        }
        return level
    }
}
