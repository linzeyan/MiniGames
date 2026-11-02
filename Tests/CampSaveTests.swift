import Foundation
import Testing
@testable import SmallGame

/// The intent: a camp built over weeks always comes back, whatever later
/// versions change about the map generator or the content tables.
struct CampSaveTests {
    private static let fixtures = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "SaveFixtures")

    private func makeDefaults(_ suite: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    /// A few days of the demo bot: a camp with buildings, stock, lanterns
    /// out and regrowing nodes, the way a real save looks.
    private func playedGame(days: Int) -> CampGame {
        var game = CampGame(save: .initial, seed: 3)
        var bot = CampBot()
        while game.day <= days {
            bot.act(on: &game, dt: 0.1)
            game.step(0.1)
            game.events.removeAll()
        }
        return game
    }

    /// Everything the camp is comes back from the store as it was.
    @Test func playedCampSurvivesTheSaveStore() {
        let game = playedGame(days: 2)
        let store = SaveStore(defaults: makeDefaults(#function), cloud: nil)
        store.save(game.save, for: .camp)
        let loaded = store.load(CampSave.self, for: .camp)
        #expect(loaded == game.save)
        let again = CampGame(save: loaded, seed: 9)
        #expect(again.campLevel == game.campLevel)
        #expect(again.nodes == game.nodes)
        #expect(again.cell == game.cell)
    }

    /// The map is stored, not its seed: a save's own map is what loads, even
    /// where it differs from what the generator makes today.
    @Test func savedMapIsUsedNotRegenerated() {
        var save = CampGame(save: .initial, seed: 1).save
        let spot = CampRules.Cell(x: 2, y: 38)
        save.terrain[spot.index] = "water"
        save.resources.removeAll { $0.x == 2 && $0.y == 38 }
        #expect(CampGame(save: save, seed: 1).terrain(at: spot) == .water)
    }

    /// Content this version doesn't know drops out item by item; the rest
    /// of the camp loads.
    @Test func unknownContentDropsOnlyThatItem() throws {
        var save = CampGame(save: .initial, seed: 1).save
        save.buildings["building.observatory"] = 3
        save.buildings["building.axe"] = 2
        save.storage["item.gold"] = 50
        save.storage["wood"] = 40
        save.resources.append(.init(kind: "mushroom", x: 1, y: 1, regrow: 0))
        save.terrain[0] = "lava"
        let raw = try JSONSerialization.data(withJSONObject: [
            "schema": 1, "data": JSONSerialization.jsonObject(with: JSONEncoder().encode(save))
        ])
        let loaded = try SaveStore.read(raw, as: CampSave.self).save
        #expect(loaded.buildings["building.observatory"] == nil)
        #expect(loaded.buildings["building.axe"] == 2)
        #expect(loaded.storage == ["wood": 40])
        #expect(!loaded.resources.contains { $0.kind == "mushroom" })
        #expect(loaded.resources.count == save.resources.count - 1)
        #expect(loaded.terrain[0] == "grass")
    }

    /// There's one camp: the newer device's camp wins whole, never a mix of
    /// two stores that would pay for a building once and keep it twice.
    @Test func newerCampWinsTheMerge() {
        let cloud = FakeCloud()
        let defaults = makeDefaults(#function)
        var older = CampGame(save: .initial, seed: 1).save
        older.storage = ["wood": 500]
        SaveStore(defaults: defaults, cloud: nil, now: { Date(timeIntervalSince1970: 1000) }).save(older, for: .camp)
        var newer = older
        newer.storage = ["wood": 20]
        newer.buildings["building.axe"] = 1
        SaveStore(defaults: makeDefaults(#function + ".other"), cloud: cloud,
                  now: { Date(timeIntervalSince1970: 2000) }).save(newer, for: .camp)
        #expect(SaveStore(defaults: defaults, cloud: cloud).load(CampSave.self, for: .camp) == newer)
    }

    /// iCloud's budget is 1 MB for everything; one camp stays under 64 KB.
    @Test func saveFitsTheCloudBudget() throws {
        let raw = try JSONEncoder().encode(playedGame(days: 3).save)
        #expect(raw.count < 64 * 1024, "\(raw.count) bytes")
    }

    /// The schema-1 fixture, saved from a real camp (three days of the demo
    /// bot), still loads with its camp intact.
    @Test func schema1FixtureKeepsItsCamp() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "camp/schema-1.json"))
        let save = try SaveStore.read(raw, as: CampSave.self).save
        let game = CampGame(save: save, seed: 1)
        #expect(save.terrain.count == 1600)
        #expect(save.day == CampFixture.day)
        #expect(game.campLevel == CampFixture.campLevel)
        #expect(save.buildings == CampFixture.buildings)
        #expect(save.storage == CampFixture.storage)
        #expect(save.lanterns.count == CampFixture.lanterns)
        #expect(save.resources.count == CampFixture.resources)
        #expect(save.resources.filter { $0.regrow > 0 }.count == CampFixture.regrowing)
        #expect(save.player == CampFixture.player)
    }
}

/// The key fields of `SaveFixtures/camp/schema-1.json`.
private enum CampFixture {
    static let day = 4
    static let campLevel = 5
    static let buildings = ["building.axe": 1, "building.backpack": 1, "building.campfire": 1, "building.tent": 1,
                            "building.lantern": 1]
    static let storage = ["wood": 56, "stone": 0, "fruit": 10]
    static let lanterns = 1
    static let resources = 434
    static let regrowing = 19
    static let player = CampRules.Cell(x: 11, y: 4)
}
