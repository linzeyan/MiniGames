import Foundation
import Testing
@testable import SmallGame

struct IslandSaveTests {
    private typealias Rules = IslandRules

    private static let fixtures = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "SaveFixtures")

    /// A game in progress saves and comes back exactly, open question and all.
    @Test func gameRoundTripsThroughTheSave() {
        var rng = SeededRandom(seed: 5)
        var table = Rules.newGame(IslandSave.Setup(humans: 1, computers: 5, characters: ["char.student"],
                                                   map: "map.east"), cycle: 3, using: &rng)
        while table.round < 6, !table.isOver {
            _ = IslandAI.step(&table, using: &rng)
        }
        let saved = IslandSave.SavedGame(table)
        #expect(saved.restored() == table)
        let raw = try? JSONEncoder().encode(IslandSave(setup: .standard, game: saved))
        #expect((raw?.count ?? .max) < 64 * 1024)
    }

    /// Content that's gone drops out instead of failing the save: an unknown
    /// character becomes the student, an unknown card leaves the deck and
    /// the missing ones join it, an unknown land is unowned, and a game on
    /// an unknown map is dropped.
    @Test func unknownContentDropsOut() {
        var rng = SeededRandom(seed: 6)
        let table = Rules.newGame(.standard, cycle: 0, using: &rng)
        var saved = IslandSave.SavedGame(table)
        saved.players[1].character = "char.astronaut"
        saved.deck = ["card.moon_landing"] + saved.deck.dropLast()
        saved.lands["land.north.atlantis"] = IslandSave.SavedLand(owner: 1, level: 1, spent: 0)
        saved.lands["land.north.keelung"] = IslandSave.SavedLand(owner: 1, level: 2, spent: 50)
        var save = IslandSave(setup: IslandSave.Setup(humans: 1, computers: 1, characters: ["char.ghost"],
                                                      map: "map.mars"), game: saved)
        save.dropUnknownContent()
        #expect(save.setup.characters == ["char.student"])
        #expect(save.setup.map == "map.north")
        #expect(save.game?.players[1].character == "char.student")
        #expect(save.game?.deck.count == 16)
        #expect(save.game?.lands.keys.sorted() == ["land.north.keelung"])
        #expect(save.game?.restored()?.holdings[0] == Rules.Holding(owner: 1, level: 2, spent: 50))

        save.game?.map = "map.atlantis"
        save.dropUnknownContent()
        #expect(save.game == nil)
    }

    /// A save that doesn't hold together isn't played: it would crash on
    /// every launch.
    @Test func brokenGameIsNotRestored() {
        var rng = SeededRandom(seed: 7)
        let saved = IslandSave.SavedGame(Rules.newGame(.standard, cycle: 0, using: &rng))
        var badTurn = saved
        badTurn.turn = 9
        var badPosition = saved
        badPosition.players[0].position = 40
        var badOwner = saved
        badOwner.lands["land.north.keelung"] = IslandSave.SavedLand(owner: 7, level: 1, spent: 0)
        var badPhase = saved
        badPhase.phase = "buy"
        for broken in [badTurn, badPosition, badOwner, badPhase] {
            #expect(broken.restored() == nil)
        }
    }

    /// Two devices: the newer game in progress wins.
    @Test func mergeKeepsTheNewerGame() {
        let suite = "IslandSaveTests.merge"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let other = UserDefaults(suiteName: suite + ".other")!
        other.removePersistentDomain(forName: suite + ".other")
        let cloud = FakeCloud()
        var rng = SeededRandom(seed: 8)
        let older = IslandSave(setup: .standard,
                               game: IslandSave.SavedGame(Rules.newGame(.standard, cycle: 0, using: &rng)))
        var newerSetup = IslandSave.Setup.standard
        newerSetup.computers = 6
        let newer = IslandSave(setup: newerSetup,
                               game: IslandSave.SavedGame(Rules.newGame(newerSetup, cycle: 0, using: &rng)))
        SaveStore(defaults: defaults, cloud: nil, now: { Date(timeIntervalSince1970: 1000) })
            .save(older, for: .island)
        SaveStore(defaults: other, cloud: cloud, now: { Date(timeIntervalSince1970: 2000) }).save(newer, for: .island)
        let loaded = SaveStore(defaults: defaults, cloud: cloud).load(IslandSave.self, for: .island)
        #expect(loaded == newer)
    }

    /// The shipped schema-1 save, written mid-game by the rules: it loads
    /// back with its table, its lands and its deck.
    @Test func schema1FixtureKeepsItsGame() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "island/schema-1.json"))
        let save = try SaveStore.read(raw, as: IslandSave.self).save
        #expect(save.setup == IslandFixture.setup)
        let game = try #require(save.game?.restored())
        #expect(game.round == IslandFixture.round)
        #expect(game.turn == IslandFixture.turn)
        #expect(game.players.map(\.cash) == IslandFixture.cash)
        #expect(game.players.map(\.character.rawValue) == IslandFixture.characters)
        #expect(game.holdings.compactMap { $0 }.count == IslandFixture.owned)
        #expect(game.deck.first?.rawValue == IslandFixture.topCard)
    }
}

/// Key values of `SaveFixtures/island/schema-1.json`. Never edited, like
/// the fixture.
private enum IslandFixture {
    static let setup = IslandSave.Setup(humans: 2, computers: 4, characters: ["char.grandma", "char.student"],
                                        map: "map.central")
    static let round = 9
    static let turn = 0
    static let cash = [1649, 1093, 1050, 1368, 1243, 2022]
    static let characters = ["char.grandma", "char.student", "char.student", "char.sales", "char.engineer",
                             "char.grandma"]
    static let owned = 12
    static let topCard = "card.rail_ticket"
}
