import Foundation

/// After-School Quest's save: the stage, the class leaders who've joined,
/// their gear and the bag. The best stage also goes to `ScoreStore` as the
/// game's record. Heroes and gear are kept by string id (`arts`, `ruler_3`).
nonisolated struct QuestSave: GameSave, Equatable {
    /// One hero who has joined, saved under its `QuestRules.Hero` raw value.
    nonisolated struct HeroState: Codable, Equatable {
        var level: Int
        var stars: Int
        /// Star stickers toward the next star.
        var shards: Int
        /// Slot raw value → gear id.
        var gear: [String: String]

        static let fresh = HeroState(level: 1, stars: 0, shards: 0, gear: [:])
    }

    static let schema = 1
    nonisolated static var initial: QuestSave {
        QuestSave(stage: 1, bestStage: 1, coins: 0,
                  heroes: Dictionary(uniqueKeysWithValues: QuestRules.starters.map { ($0.rawValue, HeroState.fresh) }),
                  party: QuestRules.starters.map(\.rawValue), bag: [:], savedAt: 0, farming: false,
                  autoUltimate: false)
    }

    var stage: Int
    /// The record.
    var bestStage: Int
    /// Pocket money.
    var coins: Double
    /// Only the heroes who have joined.
    var heroes: [String: HeroState]
    /// Hero ids out fighting, at most `QuestRules.partySize`.
    var party: [String]
    /// Gear id → how many in the bag (equipped gear isn't counted).
    var bag: [String: Int]
    /// Seconds since 1970 at the last save; offline earnings count from it.
    var savedAt: Double
    /// Looping the stage below the one that pushed the party back, until
    /// challenged again.
    var farming: Bool
    var autoUltimate: Bool

    typealias Hero = QuestRules.Hero

    func hero(_ hero: Hero) -> HeroState? { heroes[hero.rawValue] }

    var joined: [Hero] { Hero.allCases.filter { heroes[$0.rawValue] != nil } }

    /// In `Hero.allCases` order, so the formation never depends on the order
    /// they were picked in.
    var partyHeroes: [Hero] { Hero.allCases.filter { party.contains($0.rawValue) && heroes[$0.rawValue] != nil } }

    /// Devices merge by the newer save, but the record is the maximum and
    /// every hero either device has stays, at the higher level and stars, so
    /// neither device's lasting progress is lost.
    static func merge(newer: QuestSave, older: QuestSave) -> QuestSave {
        var merged = newer
        merged.bestStage = max(newer.bestStage, older.bestStage)
        for (id, old) in older.heroes {
            guard var state = newer.heroes[id] else {
                merged.heroes[id] = old
                continue
            }
            state.level = max(state.level, old.level)
            state.stars = max(state.stars, old.stars)
            merged.heroes[id] = state
        }
        return merged
    }

    /// Heroes, slots and gear this version doesn't know drop out; numbers an
    /// edited save could break are pulled back into range; a party left
    /// empty is filled again.
    mutating func dropUnknownContent() {
        heroes = heroes.filter { Hero(rawValue: $0.key) != nil }
        for hero in QuestRules.starters where heroes[hero.rawValue] == nil {
            heroes[hero.rawValue] = .fresh
        }
        for (id, var state) in heroes {
            state.level = max(1, state.level)
            state.stars = min(max(0, state.stars), QuestRules.maxStars)
            state.shards = max(0, state.shards)
            state.gear = state.gear.filter { slot, gear in
                QuestRules.parseGear(gear).map { $0.gear.slot.rawValue == slot } ?? false
            }
            heroes[id] = state
        }
        bag = bag.filter { QuestRules.allGear.contains($0.key) && $0.value > 0 }
        var seen = Set<String>()
        party = party.filter { heroes[$0] != nil && seen.insert($0).inserted }
        party = Array(party.prefix(QuestRules.partySize))
        if party.isEmpty {
            party = Array(joined.prefix(QuestRules.partySize).map(\.rawValue))
        }
        stage = max(stage, 1)
        bestStage = max(bestStage, stage)
        if !coins.isFinite || coins < 0 { coins = 0 }
    }
}

nonisolated extension QuestRules {
    /// What the party gathered while the app was closed.
    nonisolated struct Offline: Equatable {
        /// Seconds counted, after the cap.
        let seconds: TimeInterval
        let coins: Double
        /// Gear ids, at most `offlineGearCap`.
        let gear: [String]
    }

    /// Half of what farming the current stage earns, coins and gear, for the
    /// time since the save, at most `offlineCap`. A clock set back earns
    /// nothing. The gear is rolled from the save time, so the same absence
    /// always brings the same pieces.
    static func offline(_ save: QuestSave, now: Date) -> Offline {
        let away = now.timeIntervalSince1970 - save.savedAt
        guard save.savedAt > 0, away > 0 else { return Offline(seconds: 0, coins: 0, gear: []) }
        let seconds = min(away, offlineCap)
        let farm = farmRate(save)
        let pieces = min(offlineGearCap, Int(farm.gearPerSecond * offlineShare * seconds))
        var rng = SeededRandom(seed: UInt64(max(1, save.savedAt.rounded())))
        let gear = (0..<pieces).map { _ in
            Self.gear(kindRoll: rng.unit(), rarityRoll: rng.unit(), stage: save.stage, boss: false)
        }
        return Offline(seconds: seconds, coins: farm.coins * offlineShare * seconds, gear: gear)
    }

    /// Seconds of fight `farmRate` measures.
    static let farmSample = 60.0

    /// Coins and gear a second from farming the stage the save is on (the
    /// one below, if that's a boss), measured by running the fight itself
    /// with a fixed seed and no ultimates.
    static func farmRate(_ save: QuestSave) -> (coins: Double, gearPerSecond: Double) {
        var farm = save
        if isBossStage(farm.stage) {
            farm.stage = max(1, farm.stage - 1)
        }
        farm.farming = true
        farm.autoUltimate = false
        var game = Game(save: farm, seed: 1)
        for _ in 0..<ticks(farmSample) {
            game.step()
        }
        return (game.coinsEarned / farmSample, Double(game.wavesCleared) * gearChance / farmSample)
    }
}
