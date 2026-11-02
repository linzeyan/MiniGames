import Foundation
import Testing
@testable import SmallGame

/// After-School Quest's save: a run left at any point comes back, two devices
/// never lose each other's heroes or record, and removed content can't break
/// a save.
struct QuestSaveTests {
    private static let fixtures = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "SaveFixtures")

    private func store(_ suite: String) -> SaveStore {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SaveStore(defaults: defaults, cloud: nil)
    }

    /// A run played by the demo bot for a while, as the game would save it.
    private func playedSave(minutes: Double = 10) -> QuestSave {
        var game = QuestRules.Game(save: .initial, seed: 3)
        let bot = QuestRules.Bot()
        for _ in 0..<QuestRules.ticks(minutes * 60) {
            bot.act(on: &game)
            game.step()
        }
        game.stamp(Date(timeIntervalSince1970: 1_800_000_000))
        return game.save
    }

    @Test func aPlayedRunSurvivesTheSaveStore() {
        let store = store(#function)
        let save = playedSave()
        #expect(save.joined.count > 2, "the run should have met a friend")
        store.save(save, for: .quest)
        #expect(store.load(QuestSave.self, for: .quest) == save)
    }

    /// Record a maximum, every hero kept at the higher level and stars, the
    /// rest (stage, coins, gear, party) from the newer device.
    @Test func mergeKeepsBothDevicesHeroesAndRecord() {
        var newer = QuestSave.initial
        newer.stage = 5
        newer.bestStage = 12
        newer.coins = 40
        newer.heroes["arts"] = .init(level: 30, stars: 1, shards: 2, gear: ["weapon": "ruler_2"])
        newer.heroes["hygiene"] = .init(level: 9, stars: 0, shards: 0, gear: [:])
        var older = QuestSave.initial
        older.stage = 33
        older.bestStage = 35
        older.coins = 9000
        older.heroes["arts"] = .init(level: 12, stars: 3, shards: 0, gear: ["weapon": "marker_4"])
        older.heroes["discipline"] = .init(level: 20, stars: 1, shards: 0, gear: [:])
        let merged = QuestSave.merge(newer: newer, older: older)
        #expect(merged.bestStage == 35)
        #expect(merged.stage == 5 && merged.coins == 40)
        #expect(merged.hero(.arts) == .init(level: 30, stars: 3, shards: 2, gear: ["weapon": "ruler_2"]))
        #expect(merged.hero(.discipline)?.level == 20)
        #expect(merged.hero(.hygiene)?.level == 9)
        #expect(Set(merged.joined) == [.sports, .arts, .hygiene, .discipline])
    }

    /// A hero, slot or piece of gear a later version removed drops out alone;
    /// the rest of the save loads, numbers out of range come back in, and a
    /// party of nobody is filled again.
    @Test func unknownContentDropsOnlyThatItem() throws {
        let json = #"""
        {"schema":1,"data":{"stage":14,"bestStage":16,"coins":321,"savedAt":1800000000,"farming":true,
        "autoUltimate":true,"party":["wizard","wizard"],
        "bag":{"ruler_2":3,"wand_1":1,"pad_9":2,"eraser_1":0},
        "heroes":{"arts":{"level":12,"stars":9,"shards":4,"gear":{"weapon":"compass_3","hat":"ruler_1",
        "armor":"ruler_1"}},"wizard":{"level":50,"stars":5,"shards":0,"gear":{}},
        "hygiene":{"level":-3,"stars":1,"shards":-1,"gear":{}}}}}
        """#
        let save = try SaveStore.read(Data(json.utf8), as: QuestSave.self).save
        #expect(save.heroes["wizard"] == nil)
        #expect(save.hero(.arts) == .init(level: 12, stars: QuestRules.maxStars, shards: 4,
                                          gear: ["weapon": "compass_3"]))
        #expect(save.hero(.hygiene) == .init(level: 1, stars: 1, shards: 0, gear: [:]))
        #expect(save.hero(.sports) == .fresh, "a starter the save lacks starts fresh")
        #expect(save.bag == ["ruler_2": 3])
        #expect(save.partyHeroes == [.sports, .arts, .hygiene])
        #expect(save.stage == 14 && save.bestStage == 16 && save.coins == 321 && save.farming)
    }

    /// Every hero at five stars and every piece of gear in the bag still fits
    /// iCloud's per-save budget.
    @Test func aFullSaveStaysUnder64KB() throws {
        var save = playedSave(minutes: 1)
        for hero in QuestRules.Hero.allCases {
            save.heroes[hero.rawValue] = .init(level: 99999, stars: QuestRules.maxStars, shards: 999,
                                              gear: ["weapon": "ruler_4", "armor": "pad_4"])
        }
        save.bag = Dictionary(uniqueKeysWithValues: QuestRules.allGear.map { ($0, 999) })
        save.coins = 1.234e250
        let data = try JSONEncoder().encode(save)
        #expect(data.count < 64 * 1024, "\(data.count) bytes")
    }

    /// The shipped schema-1 save, written by the app on the simulator while
    /// the demo played stage 34: the record, all four heroes with their
    /// levels, stars and gear, the bag and the coins load as they were.
    @Test func schema1FixtureKeepsItsProgress() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "quest/schema-1.json"))
        let save = try SaveStore.read(raw, as: QuestSave.self).save
        #expect(save.bestStage == QuestFixture.stage && save.stage == QuestFixture.stage)
        #expect(save.partyHeroes == [.sports, .discipline, .arts, .hygiene])
        #expect(save.heroes.values.allSatisfy { $0.level == QuestFixture.level })
        #expect(save.hero(.sports) == .init(level: QuestFixture.level, stars: 1, shards: 2,
                                            gear: ["weapon": "marker_2", "armor": "eraser_3"]))
        #expect(save.hero(.hygiene)?.shards == 4)
        #expect(save.hero(.monitor) == nil)
        #expect(save.bag == QuestFixture.bag)
        #expect(abs(save.coins - QuestFixture.coins) < 1e-9)
        #expect(save.savedAt == QuestFixture.savedAt)
        #expect(save.autoUltimate && !save.farming)
    }
}

/// Key values of `SaveFixtures/quest/schema-1.json`. Never edited, like the
/// fixture.
private enum QuestFixture {
    static let stage = 34
    static let level = 27
    static let bag = ["eraser_1": 1, "glue_1": 1, "marker_1": 2, "pad_1": 1, "pencilcase_1": 2]
    static let coins = 134.54059908999955
    static let savedAt = 1_793_741_267.968_973_2
}
