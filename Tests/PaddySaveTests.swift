import Foundation
import Testing
@testable import SmallGame

/// Paddy Patrol's save: a run comes back at the wave it was saved at, two
/// devices never lose each other's maps or bests, and removed content can't
/// break a save.
struct PaddySaveTests {
    private static let fixtures = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "SaveFixtures")

    private func store(_ suite: String) -> SaveStore {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SaveStore(defaults: defaults, cloud: nil)
    }

    /// The demo bot's game when wave `wave` begins on the terraces.
    private func playedGame(upTo wave: Int) -> PaddyRules.Game {
        var game = PaddyRules.Game(map: PaddyRules.maps[1])
        while !game.isOver, game.wave < wave {
            PaddyRules.Bot.demo.act(on: &game)
            game.step()
        }
        return game
    }

    @Test func aPlayedRunSurvivesTheSaveStore() {
        let store = store(#function)
        var save = PaddySave.initial
        save.run = playedGame(upTo: 12).checkpoint
        save.reached(wave: 12, on: "terrace")
        store.save(save, for: .paddy)
        #expect(store.load(PaddySave.self, for: .paddy) == save)
    }

    /// A run saved as wave 12 began comes back before wave 12 with the same
    /// coins, barn and towers, and wave 12 sends the same critters.
    @Test func aResumedRunMeetsTheWaveItWasSavedAt() throws {
        let store = store(#function)
        let game = playedGame(upTo: 12)
        #expect(game.wave == 12)
        var save = PaddySave.initial
        save.run = game.checkpoint
        store.save(save, for: .paddy)
        let run = try #require(store.load(PaddySave.self, for: .paddy).run)
        var resumed = PaddyRules.Game(run: run, map: PaddyRules.maps[1])
        #expect(resumed.nextWave == 12)
        #expect(resumed.checkpoint == game.checkpoint)
        #expect(resumed.coins == game.checkpoint.coins && resumed.barn == game.checkpoint.barn)
        #expect(resumed.towers.count == game.checkpoint.towers.count && !resumed.towers.isEmpty)
        resumed.callWave()
        #expect(resumed.wave == 12)
        var sent = 0
        for _ in 0..<PaddyRules.ticks(60) {
            resumed.step()
            guard resumed.wave == 12 else { break }
            sent += resumed.events.filter { if case .spawned = $0 { true } else { false } }.count
        }
        #expect(sent == PaddyRules.plan(wave: 12).count)
    }

    /// Bests a maximum and maps a union; the run from the newer device.
    @Test func mergeKeepsBothDevicesMapsAndBests() {
        var newer = PaddySave.initial
        newer.reached(wave: 8, on: "plain")
        newer.run = .init(map: "plain", wave: 8, coins: 90, barn: 17, towers: [:])
        var older = PaddySave.initial
        older.reached(wave: 31, on: "plain")
        older.reached(wave: 22, on: "terrace")
        older.run = .init(map: "terrace", wave: 22, coins: 400, barn: 20, towers: [:])
        let merged = PaddySave.merge(newer: newer, older: older)
        #expect(merged.bestWave == ["plain": 31, "terrace": 22])
        #expect(merged.unlocked == ["plain", "terrace", "river"])
        #expect(merged.run?.map == "plain" && merged.run?.wave == 8)
        #expect(merged.record == 31)
    }

    @Test func reachingWaveTwentyOpensTheNextMap() {
        var save = PaddySave.initial
        save.reached(wave: 19, on: "plain")
        #expect(!save.isUnlocked("terrace"))
        save.reached(wave: 20, on: "plain")
        #expect(save.isUnlocked("terrace") && !save.isUnlocked("river"))
        save.reached(wave: 3, on: "plain")
        #expect(save.bestWave["plain"] == 20, "a shorter run never lowers the best")
    }

    /// A map, plot or tower a later version removed drops out alone.
    @Test func unknownContentDropsOnlyThatItem() throws {
        let json = #"""
        {"schema":1,"data":{"bestWave":{"plain":25,"volcano":80},"unlocked":["plain","volcano"],
        "run":{"map":"plain","wave":26,"coins":310,"barn":40,
        "towers":{"2-9":{"kind":"slingshot","level":7,"spent":210},"6-6":{"kind":"cannon","level":1,"spent":50},
        "0-0":{"kind":"goose","level":1,"spent":70},"3-7":{"kind":"goose","level":2,"spent":150}}}}}
        """#
        let save = try SaveStore.read(Data(json.utf8), as: PaddySave.self).save
        #expect(save.bestWave == ["plain": 25])
        #expect(save.unlocked == ["plain", "terrace"])
        let run = try #require(save.run)
        #expect(run.towers == ["2-9": .init(kind: "slingshot", level: 3, spent: 210),
                               "3-7": .init(kind: "goose", level: 2, spent: 150)])
        #expect(run.barn == PaddyRules.barnHP && run.wave == 26 && run.coins == 310)
    }

    @Test func aRunOnAnUnknownMapIsDroppedButTheBestsStay() throws {
        let json = #"{"schema":1,"data":{"bestWave":{"plain":12},"unlocked":["plain"],"#
            + #""run":{"map":"volcano","wave":3,"coins":10,"barn":20,"towers":{}}}}"#
        let save = try SaveStore.read(Data(json.utf8), as: PaddySave.self).save
        #expect(save.run == nil)
        #expect(save.bestWave == ["plain": 12])
    }

    @Test func aFullSaveStaysUnder64KB() throws {
        var save = PaddySave.initial
        let map = PaddyRules.maps[2]
        let towers = Dictionary(uniqueKeysWithValues: map.slots.map {
            ($0.id, PaddySave.Built(kind: "firecracker", level: 3, spent: 9999))
        })
        save.run = .init(map: map.id, wave: 9999, coins: 9_999_999, barn: 20, towers: towers)
        for map in PaddyRules.maps {
            save.reached(wave: 9999, on: map.id)
        }
        let data = try JSONEncoder().encode(save)
        #expect(data.count < 64 * 1024, "\(data.count) bytes")
    }

    /// A real save the simulator wrote (`-paddy.dumpSave`) as the demo bot's
    /// wave 26 began on the plain: the run, its nine towers, the best wave
    /// and the terraces it opened all load as they were.
    @Test func schema1FixtureKeepsTheRun() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "paddy/schema-1.json"))
        let save = try SaveStore.read(raw, as: PaddySave.self).save
        let run = try #require(save.run)
        #expect(run.map == "plain" && run.wave == 26 && run.coins == 42 && run.barn == 20)
        #expect(run.towers == PaddyFixture.towers)
        #expect(save.bestWave == ["plain": 26] && save.record == 26)
        #expect(save.unlocked == ["plain", "terrace"])
        let game = PaddyRules.Game(run: run, map: PaddyRules.maps[0])
        #expect(game.nextWave == 26 && game.towers.count == 9)
    }
}

/// Key values of `SaveFixtures/paddy/schema-1.json`. Never edited, like the
/// fixture.
private enum PaddyFixture {
    static let towers: [String: PaddySave.Built] = [
        "0-3": .init(kind: "goose", level: 2, spent: 150), "0-7": .init(kind: "goose", level: 3, spent: 280),
        "2-1": .init(kind: "firecracker", level: 2, spent: 170), "2-4": .init(kind: "slingshot", level: 2, spent: 110),
        "2-9": .init(kind: "slingshot", level: 3, spent: 210), "3-6": .init(kind: "slingshot", level: 2, spent: 110),
        "3-7": .init(kind: "firecracker", level: 2, spent: 170), "4-1": .init(kind: "scarecrow", level: 2, spent: 130),
        "6-6": .init(kind: "scarecrow", level: 2, spent: 130)
    ]
}
