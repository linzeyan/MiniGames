import Foundation
import Testing
@testable import SmallGame

/// Beetle Brigade's save: a run left at any point comes back, two devices
/// never lose each other's lasting progress, and removed content can't
/// break a save.
struct BeetlesSaveTests {
    private static let fixtures = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "SaveFixtures")

    private func store(_ suite: String) -> SaveStore {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SaveStore(defaults: defaults, cloud: nil)
    }

    /// A run played by the bot for a while, as the game would save it.
    private func playedSave(minutes: Double = 5) -> BeetlesSave {
        var game = BeetlesRules.Game(save: .initial, seed: 3)
        let bot = BeetlesRules.Bot()
        for _ in 0..<Int(minutes * 60 / BeetlesRules.tick) {
            bot.act(on: &game)
            game.step()
        }
        game.stamp(Date(timeIntervalSince1970: 1_800_000_000))
        return game.save
    }

    @Test func aPlayedRunSurvivesTheSaveStore() {
        let store = store(#function)
        let save = playedSave()
        store.save(save, for: .beetles)
        #expect(store.load(BeetlesSave.self, for: .beetles) == save)
    }

    /// Dex a union, sap and record a maximum, the rest from the newer device.
    @Test func mergeKeepsBothDevicesLastingProgress() {
        var newer = BeetlesSave.initial
        newer.stage = 3
        newer.bestStage = 12
        newer.sap = 2
        newer.honey = 50
        newer.dex = ["beetle.rhino_1", "beetle.stag_1"]
        var older = BeetlesSave.initial
        older.stage = 30
        older.bestStage = 41
        older.sap = 9
        older.honey = 9000
        older.dex = ["beetle.stag_1", "beetle.glow_2"]
        let merged = BeetlesSave.merge(newer: newer, older: older)
        #expect(merged.dex == ["beetle.rhino_1", "beetle.stag_1", "beetle.glow_2"])
        #expect(merged.sap == 9)
        #expect(merged.bestStage == 41)
        #expect(merged.stage == 3)
        #expect(merged.honey == 50)
    }

    /// A line or species a later version removed drops out alone; the rest
    /// of the save loads, and a line the save lacks starts fresh.
    @Test func unknownContentDropsOnlyThatItem() throws {
        let json = #"""
        {"schema":1,"data":{"stage":7,"bestStage":9,"runBest":9,"honey":120,"sap":1,"hatchLevel":1,
        "savedAt":1800000000,"farming":false,"emergences":1,
        "dex":["beetle.rhino_2","beetle.unicorn_1","beetle.glow_9"],
        "lines":{"rhino":{"tier":2,"level":8,"weight":3},"unicorn":{"tier":1,"level":4,"weight":1},
        "stag":{"tier":9,"level":-2,"weight":1}}}}
        """#
        let save = try SaveStore.read(Data(json.utf8), as: BeetlesSave.self).save
        #expect(save.dex == ["beetle.rhino_2"])
        #expect(save.lines["unicorn"] == nil)
        #expect(save.line(.rhino) == .init(tier: 2, level: 8, weight: 3))
        #expect(save.line(.stag) == .init(tier: 5, level: 0, weight: 1))
        #expect(save.line(.glow) == .init(tier: 1, level: 0, weight: 1))
        #expect(save.stage == 7 && save.honey == 120 && save.sap == 1)
    }

    /// Everything unlocked at once still fits iCloud's per-save budget.
    @Test func aFullSaveStaysUnder64KB() throws {
        var save = playedSave(minutes: 1)
        save.dex = BeetlesRules.allSpecies
        save.honey = 1.234e250
        let data = try JSONEncoder().encode(save)
        #expect(data.count < 64 * 1024, "\(data.count) bytes")
    }

    /// The shipped schema-1 save, written by the app on the simulator just
    /// after the demo emerged at stage 40: the record, the sap, the dex and
    /// the new run's lines all load as they were.
    @Test func schema1FixtureKeepsItsProgress() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "beetles/schema-1.json"))
        let save = try SaveStore.read(raw, as: BeetlesSave.self).save
        #expect(save.bestStage == BeetlesFixture.bestStage)
        #expect(save.stage == BeetlesFixture.stage && save.runBest == BeetlesFixture.stage)
        #expect(save.sap == BeetlesFixture.sap)
        #expect(save.emergences == 1)
        #expect(save.dex.count == BeetlesFixture.dexCount)
        #expect(save.dex.isSuperset(of: BeetlesFixture.someSpecies))
        #expect(save.line(.rhino) == .init(tier: 1, level: 3, weight: 1))
        #expect(save.line(.glow) == .init(tier: 1, level: 2, weight: 1))
        #expect(abs(save.honey - BeetlesFixture.honey) < 1e-9)
        #expect(save.savedAt == BeetlesFixture.savedAt)
    }
}

/// Key values of `SaveFixtures/beetles/schema-1.json`. Never edited, like
/// the fixture.
private enum BeetlesFixture {
    static let bestStage = 40
    static let stage = 8
    static let sap = 9
    static let dexCount = 10
    static let someSpecies: Set<String> = ["beetle.rhino_2", "beetle.stag_2", "beetle.longhorn_2", "beetle.glow_2"]
    static let honey = 8.292734558593715
    static let savedAt = 1_793_653_005.058325
}
