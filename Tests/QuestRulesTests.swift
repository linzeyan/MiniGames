import Foundation
import Testing
@testable import SmallGame

struct QuestRulesTests {
    private typealias Rules = QuestRules
    private typealias Game = QuestRules.Game

    /// A save on `stage` with every joined hero at `level`; `heroes` picks
    /// who has joined (all in the party, up to four).
    private func save(stage: Int = 1, level: Int = 1, coins: Double = 0,
                      heroes: [Rules.Hero] = Rules.starters) -> QuestSave {
        var save = QuestSave.initial
        save.stage = stage
        save.bestStage = stage
        save.coins = coins
        save.heroes = [:]
        save.party = []
        for hero in heroes {
            var state = QuestSave.HeroState.fresh
            state.level = level
            save.heroes[hero.rawValue] = state
            if save.party.count < Rules.partySize { save.party.append(hero.rawValue) }
        }
        return save
    }

    private func run(_ game: inout Game, seconds: Double, until done: (Game) -> Bool = { _ in false }) {
        for _ in 0..<Rules.ticks(seconds) where !done(game) {
            game.step()
        }
    }

    private func unit(_ game: Game, _ hero: Rules.Hero) -> Rules.Unit? {
        game.heroes.first { $0.hero == hero }
    }

    // MARK: - The party

    /// Two leaders start; the others come along as the bosses at 10, 30 and
    /// 60 fall, at the party's level, taking a free place — the fifth waits
    /// on the bench.
    @Test func friendsJoinAfterTheirBossAtThePartysLevel() {
        var game = Game(save: save(stage: 10, level: 40), seed: 1)
        #expect(game.save.partyHeroes == [.sports, .arts])
        run(&game, seconds: 60) { $0.save.stage == 11 }
        #expect(game.save.hero(.hygiene)?.level == 40)
        #expect(game.save.partyHeroes == [.sports, .arts, .hygiene])
        #expect(game.events.contains(.joined(.hygiene)))

        game = Game(save: save(stage: 60, level: 120, heroes: [.sports, .discipline, .arts, .hygiene]), seed: 1)
        run(&game, seconds: 60) { $0.save.stage == 61 }
        #expect(game.save.hero(.monitor)?.level == 120)
        #expect(game.save.party.count == Rules.partySize)
        #expect(!game.save.party.contains("monitor"))
    }

    /// The party is never empty and never more than four.
    @Test func thePartyKeepsBetweenOneAndFour() {
        var save = self.save(heroes: Rules.Hero.allCases)
        #expect(save.party.count == 4)
        let fifthJoins = save.toggleParty(.monitor)
        #expect(!fifthJoins)
        let captainRests = save.toggleParty(.sports)
        #expect(captainRests)
        let presidentGoesOut = save.toggleParty(.monitor)
        #expect(presidentGoesOut)
        #expect(save.partyHeroes == [.discipline, .arts, .hygiene, .monitor])
        var lone = self.save(heroes: [.arts])
        let lastLeaves = lone.toggleParty(.arts)
        #expect(!lastLeaves)
        let strangerJoins = lone.toggleParty(.monitor)
        #expect(!strangerJoins, "not joined yet")
    }

    // MARK: - Levels, gear, stars

    /// A level costs pocket money that grows 11% a level and makes the hero
    /// 8% stronger at once, mid-wave included.
    @Test func levelsCostCoinsAndApplyAtOnce() {
        #expect(Rules.levelCost(1) == 5)
        #expect(abs(Rules.levelCost(11) - 5 * pow(1.11, 10)) < 1e-9)
        var game = Game(save: save(coins: 4), seed: 1)
        let broke = game.levelUp(.arts)
        #expect(!broke)
        game.receive(coins: 1, gear: [])
        let before = unit(game, .arts)?.attack ?? 0
        let bought = game.levelUp(.arts)
        #expect(bought)
        #expect(game.save.coins == 0)
        #expect(abs((unit(game, .arts)?.attack ?? 0) - before * 1.08) < 1e-9)
    }

    /// Weapons raise attack, armor raises hp; equipping puts the old piece
    /// back in the bag.
    @Test func gearRaisesItsSlotsStatAndSwaps() {
        var game = Game(save: save(), seed: 1)
        game.receive(coins: 0, gear: ["ruler_2", "stapler_1", "pad_3", "unicorn_1"])
        #expect(game.save.bag["unicorn_1"] == nil)
        let base = game.stats(.arts)
        let wornRuler = game.equip("ruler_2", on: .arts)
        #expect(wornRuler)
        #expect(abs(game.stats(.arts).attack - base.attack * (1 + 0.1 * 2)) < 1e-9)
        #expect(game.stats(.arts).hp == base.hp)
        let wornStapler = game.equip("stapler_1", on: .arts)
        #expect(wornStapler)
        #expect(game.save.gear(.arts, .weapon) == "stapler_1")
        #expect(game.save.bag["ruler_2"] == 1)
        let wornPad = game.equip("pad_3", on: .sports)
        #expect(wornPad)
        #expect(abs(game.stats(.sports).hp - Rules.Hero.sports.stats.hp * (1 + 0.1 * 4)) < 1e-9)
        let secondPad = game.equip("pad_3", on: .sports)
        #expect(!secondPad, "none left in the bag")
    }

    /// Three of a kind become one a rarity up, as far as they go; the top
    /// rarity never merges.
    @Test func threeOfAKindMergeUp() {
        var save = self.save()
        save.bag = ["ruler_1": 10, "eraser_4": 5, "glue_2": 2]
        #expect(save.canMerge)
        let merged = save.mergeGear()
        #expect(merged)
        #expect(save.bag["ruler_1"] == 1)
        #expect(save.bag["ruler_2"] == nil)
        #expect(save.bag["ruler_3"] == 1)
        #expect(save.bag["eraser_4"] == 5)
        #expect(save.bag["glue_2"] == 2)
        #expect(!save.canMerge)
        let mergedAgain = save.mergeGear()
        #expect(!mergedAgain)
    }

    /// "Wear the best": the hitter gets the strongest weapon, the tank the
    /// strongest armor, and nobody swaps down.
    @Test func equipBestFollowsThePriority() {
        var save = self.save()
        save.bag = ["stapler_3": 1, "ruler_1": 1, "dictionary_2": 1, "pad_1": 1]
        let equipped = save.equipBest()
        #expect(equipped)
        #expect(save.gear(.arts, .weapon) == "stapler_3")
        #expect(save.gear(.sports, .weapon) == "ruler_1")
        #expect(save.gear(.sports, .armor) == "dictionary_2")
        #expect(save.gear(.arts, .armor) == "pad_1")
        #expect(save.bag.isEmpty)
        save.bag = ["ruler_1": 1]
        let swappedDown = save.equipBest()
        #expect(!swappedDown)
    }

    /// Bosses drop star stickers; stars cost 5, 10, 15… and from the third
    /// a hero's passive works (the tank shrugs off a quarter of every blow).
    @Test func bossesDropStarsAndThirdStarUnlocksThePassive() {
        var game = Game(save: save(stage: 10, level: 60), seed: 2)
        run(&game, seconds: 60) { $0.save.stage == 11 }
        let shards = game.save.joined.compactMap { game.save.hero($0)?.shards }.reduce(0, +)
        #expect(shards == Rules.bossStars(stage: 10))
        #expect(game.save.bag.values.reduce(0, +) == 1, "a boss always drops gear")

        var save = self.save()
        save.heroes["sports"]?.shards = 5 + 10 + 15
        for _ in 0..<3 {
            let added = save.starUp(.sports)
            #expect(added)
        }
        #expect(save.hero(.sports)?.stars == 3 && save.hero(.sports)?.shards == 0)
        let fourthStar = save.starUp(.sports)
        #expect(!fourthStar)
        #expect(abs(Rules.starScale(3) - 1.75) < 1e-9)

        // A three-star tank takes three quarters of each blow, half that
        // while drawing every blow with his ultimate.
        var game3 = Game(save: save, seed: 3)
        #expect(game3.damageScale(for: .sports) == Rules.toughPassive)
        #expect(game3.damageScale(for: .arts) == 1)
        #expect(Game(save: self.save(), seed: 3).damageScale(for: .sports) == 1)
        var early = save
        early.stage = 5
        game3 = Game(save: early, seed: 3)
        run(&game3, seconds: 60) { $0.isReady(.sports) }
        let taunted = game3.unleash(.sports)
        #expect(taunted)
        #expect(game3.damageScale(for: .sports) == Rules.toughPassive * Rules.tauntGuard)
    }

    // MARK: - Ultimates

    /// Each ultimate needs its charge; then: the whistle freezes every
    /// spirit, the blackboard hits them all, the broom heals everyone, the
    /// captain draws every blow, the president doubles the pace.
    @Test func ultimatesNeedTheirChargeAndDoTheirThing() {
        // A boss the party can hold but not beat quickly: the fight lasts
        // long enough for the slowest ultimate to fill.
        var game = Game(save: save(stage: 30, level: 25, heroes: Rules.Hero.allCases), seed: 4)
        #expect(game.save.partyHeroes == [.sports, .discipline, .arts, .hygiene])
        run(&game, seconds: Rules.waveGap + 0.05)
        #expect(game.isWaveOn)
        let tooEarly = game.unleash(.arts)
        #expect(!tooEarly)
        run(&game, seconds: 25) { $0.isReady(.discipline) && $0.isReady(.arts) && $0.isReady(.sports) }
        let bossHP = game.foes.first?.hp ?? 0
        let whistled = game.unleash(.discipline)
        #expect(whistled)
        #expect(game.foes.allSatisfy { $0.stunTicks >= Rules.ticks(Rules.stunAll) })
        let wrote = game.unleash(.arts)
        #expect(wrote)
        #expect(abs((bossHP - (game.foes.first?.hp ?? 0))
                    - game.stats(.arts).attack * game.attackScale * Rules.blackboardScale) < 1e-6)
        let called = game.unleash(.sports)
        #expect(called)
        #expect(game.tauntTicks == Rules.ticks(Rules.tauntTime))
        #expect(game.charge(.arts) == 0)
        #expect(!game.isReady(.arts))
        // The broom heals everyone by 30% of their own health.
        run(&game, seconds: 25) { $0.isReady(.hygiene) && $0.heroes.contains { $0.isAlive && $0.hp < $0.maxHP * 0.7 } }
        let before = game.heroes.map(\.hp)
        let swept = game.unleash(.hygiene)
        #expect(swept)
        for (unit, old) in zip(game.heroes, before) where unit.isAlive {
            #expect(unit.hp == min(unit.maxHP, old + unit.maxHP * Rules.cheerAll))
        }
    }

    /// With "auto" on, a full ultimate fires by itself; off, it waits.
    @Test func autoUltimatesFireOnTheirOwn() {
        func play(auto: Bool) -> (fired: Bool, wasFull: Bool) {
            var save = self.save(stage: 5, level: 30)
            save.autoUltimate = auto
            var game = Game(save: save, seed: 5)
            var fired = false, wasFull = false
            run(&game, seconds: 40) { game in
                fired = fired || game.events.contains(.ultimate(.arts))
                wasFull = wasFull || game.isReady(.arts)
                return false
            }
            return (fired, wasFull)
        }
        let manual = play(auto: false)
        #expect(manual.wasFull && !manual.fired)
        #expect(play(auto: true).fired)
    }

    // MARK: - Stages

    /// Clearing a wave moves the party up a stage and pays for each spirit.
    @Test func clearingAWaveReachesTheNextStage() {
        var game = Game(save: save(level: 5), seed: 6)
        var reached: [Rules.Event] = []
        run(&game, seconds: 60) { game in
            reached += game.events.filter { if case .stageReached = $0 { true } else { false } }
            return game.save.stage >= 3
        }
        #expect(reached.first == .stageReached(stage: 2, isRecord: true))
        #expect(game.save.bestStage == 3)
        #expect(game.save.coins > 0)
    }

    /// A boss not beaten in 30 seconds gets away: the party falls back a
    /// stage and farms it until it challenges again.
    @Test func anEscapedBossLeavesThePartyFarmingUntilChallenged() {
        var game = Game(save: save(stage: 20, level: 12, heroes: [.sports, .arts, .hygiene]), seed: 7)
        run(&game, seconds: Rules.waveGap + 0.05)
        #expect(game.foes.count == 1 && game.foes.first?.isBoss == true)
        run(&game, seconds: Rules.bossTime + 1) { $0.save.farming }
        #expect(game.events.contains(.pushedBack(boss: true)))
        #expect(game.save.stage == 19)
        #expect(game.save.bestStage == 20)
        run(&game, seconds: 120) { $0.farmedWaves >= 2 }
        #expect(game.farmedWaves >= 2)
        #expect(game.save.stage == 19)
        game.challenge()
        #expect(game.save.stage == 20 && !game.save.farming)
    }

    /// A party that falls on an ordinary wave is pushed back a stage to
    /// farm, like a boss that got away.
    @Test func aFallenPartyIsPushedBack() {
        var game = Game(save: save(stage: 25, level: 1, heroes: [.arts]), seed: 8)
        run(&game, seconds: 120) { $0.save.farming }
        #expect(game.events.contains(.pushedBack(boss: false)))
        #expect(game.save.stage == 24 && game.save.bestStage == 25)
    }

    // MARK: - Offline

    /// Half the farming rate for the time away, never past eight hours and
    /// never more than 20 pieces of gear; nothing for a clock set back.
    @Test func offlineEarningsAreCappedAndIgnoreAClockSetBack() {
        var save = self.save(stage: 12, level: 20, heroes: [.sports, .arts, .hygiene])
        save.savedAt = 1_000_000
        let rate = Rules.farmRate(save)
        #expect(rate.coins > 0 && rate.gearPerSecond > 0)
        let hour = Rules.offline(save, now: Date(timeIntervalSince1970: 1_000_000 + 3600))
        #expect(hour.seconds == 3600)
        #expect(abs(hour.coins - rate.coins * 0.5 * 3600) < 1e-6 * hour.coins)
        #expect(hour.gear.count == min(Rules.offlineGearCap, Int(rate.gearPerSecond * 0.5 * 3600)))
        #expect(hour.gear.allSatisfy(Rules.allGear.contains))
        let eight = Rules.offline(save, now: Date(timeIntervalSince1970: 1_000_000 + 8 * 3600))
        let hundred = Rules.offline(save, now: Date(timeIntervalSince1970: 1_000_000 + 100 * 3600))
        #expect(eight == hundred)
        #expect(hundred.seconds == 8 * 3600)
        #expect(hundred.gear.count == Rules.offlineGearCap)
        let back = Rules.offline(save, now: Date(timeIntervalSince1970: 1_000_000 - 3600))
        #expect(back == Rules.Offline(seconds: 0, coins: 0, gear: []))
        var never = save
        never.savedAt = 0
        #expect(Rules.offline(never, now: Date(timeIntervalSince1970: 2_000_000)).coins == 0)
    }

    /// The farm rate measures the stage below a boss, which can be farmed.
    @Test func farmRateOnABossStageFarmsTheStageBelow() {
        let onBoss = save(stage: 20, level: 25, heroes: [.sports, .arts, .hygiene])
        var below = onBoss
        below.stage = 19
        #expect(Rules.farmRate(onBoss) == Rules.farmRate(below))
    }

    // MARK: - Content

    /// Gear ids name a kind and a rarity 1–4; anything else isn't gear.
    @Test func gearIdsRoundTrip() {
        #expect(Rules.allGear.count == 12 * 4)
        for id in Rules.allGear {
            let (gear, rarity) = Rules.parseGear(id)!
            #expect(Rules.gearID(gear, rarity: rarity) == id)
        }
        #expect(Rules.parseGear("ruler_5") == nil)
        #expect(Rules.parseGear("ruler") == nil)
        #expect(Rules.parseGear("crayon_1") == nil)
        #expect(Rules.gear(kindRoll: 0, rarityRoll: 0.99, stage: 1, boss: false) == "ruler_1")
        #expect(Rules.gear(kindRoll: 0.999, rarityRoll: 0.99, stage: 1, boss: true) == "sharpener_2")
    }

    /// The legends come round every eighty stages, one per ten.
    @Test func bossesCycleThroughTheEightLegends() {
        #expect(Rules.boss(for: 10) == .homework)
        #expect(Rules.boss(for: 80) == .tank)
        #expect(Rules.boss(for: 90) == .homework)
        #expect(Rules.area(of: 1) == 0 && Rules.area(of: 10) == 0 && Rules.area(of: 11) == 1)
        #expect(Rules.Foe.bosses.count == 8)
    }

    /// The same seed plays the same fight.
    @Test func sameSeedSameFight() {
        func play() -> QuestSave {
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
