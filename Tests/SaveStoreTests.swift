import Foundation
import Testing
@testable import SmallGame

/// The intent behind every test here: a save that has shipped always loads
/// again, whatever later versions change.
struct SaveStoreTests {
    /// Stand-in for a game's save: a counter, unlocked cards by string id,
    /// a board in progress, nested options. Schema 1 called `laps` "rounds".
    nonisolated private struct TestSave: GameSave, Equatable {
        nonisolated struct Options: Codable, Equatable {
            var hard: Bool
            var speed: Int
        }

        static let schema = 2
        static let knownCards: Set<String> = ["card.a", "card.b", "card.c"]
        static var initial: TestSave {
            TestSave(laps: 0, cards: [], board: nil, options: Options(hard: false, speed: 1))
        }

        var laps: Int
        var cards: [String]
        var board: [Int]?
        var options: Options

        static func migrate(_ json: inout [String: Any], from schema: Int) {
            if schema == 1 { json["laps"] = json.removeValue(forKey: "rounds") }
        }

        /// Unlocks are a union and counters a maximum, so neither device's
        /// offline progress is lost; the board in progress is the newer one.
        static func merge(newer: TestSave, older: TestSave) -> TestSave {
            var merged = newer
            merged.laps = max(newer.laps, older.laps)
            merged.cards = newer.cards + older.cards.filter { !newer.cards.contains($0) }
            return merged
        }

        mutating func dropUnknownContent() {
            cards = cards.filter(Self.knownCards.contains)
        }
    }

    private static let fixtures = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "SaveFixtures")
    private let game = GameID.tower
    private let key = SaveStore.key(for: .tower)

    private func makeDefaults(_ suite: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    private func raw(_ json: String) -> Data { Data(json.utf8) }

    // MARK: - Fixtures

    /// Every save type that has shipped has a fixture for its current schema,
    /// and every fixture it ever had still loads and fits iCloud's budget.
    @Test func everyShippedSaveTypeHasLoadableFixtures() throws {
        for game in GameID.allCases {
            if let type = game.saveType {
                try checkFixtures(type, folder: game.rawValue)
            }
        }
    }

    /// Runs the same check on the test type, so the fixture machinery is
    /// exercised before any game has a save.
    @Test func testTypeFixturesLoad() throws {
        try checkFixtures(TestSave.self, folder: "_test")
    }

    private func checkFixtures<S: GameSave>(_ type: S.Type, folder: String) throws {
        let dir = Self.fixtures.appending(path: folder)
        #expect(FileManager.default.fileExists(atPath: dir.appending(path: "schema-\(S.schema).json").path),
                "\(folder) has no fixture for its current schema \(S.schema)")
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        for file in files where file.pathExtension == "json" {
            let data = try Data(contentsOf: file)
            #expect(data.count < 64 * 1024, "\(file.lastPathComponent) is \(data.count) bytes")
            #expect(throws: Never.self, "\(folder)/\(file.lastPathComponent)") { try SaveStore.read(data, as: type) }
        }
    }

    /// The key fields of each test fixture survive migration and overlay.
    @Test func testTypeFixtureValuesSurvive() throws {
        let old = try SaveStore.read(Data(contentsOf: Self.fixtures.appending(path: "_test/schema-1.json")),
                                     as: TestSave.self).save
        #expect(old == TestSave(laps: 7, cards: ["card.a"], board: nil, options: .init(hard: true, speed: 1)))
        let current = try SaveStore.read(Data(contentsOf: Self.fixtures.appending(path: "_test/schema-2.json")),
                                         as: TestSave.self).save
        #expect(current == TestSave(laps: 3, cards: ["card.b"], board: [1, 2, 3],
                                    options: .init(hard: false, speed: 2)))
    }

    // MARK: - Reading

    @Test func emptyLoadsInitial() {
        let store = SaveStore(defaults: makeDefaults(#function), cloud: nil)
        #expect(store.load(TestSave.self, for: game) == TestSave.initial)
    }

    @Test func savedLoadsBack() {
        let store = SaveStore(defaults: makeDefaults(#function), cloud: nil)
        let save = TestSave(laps: 4, cards: ["card.c"], board: [9], options: .init(hard: true, speed: 3))
        store.save(save, for: game)
        #expect(store.load(TestSave.self, for: game) == save)
    }

    /// A field added after a save was written takes its `initial` value,
    /// nested ones included, instead of failing the whole save.
    @Test func missingFieldsComeFromInitial() {
        let defaults = makeDefaults(#function)
        defaults.set(raw(#"{"schema":2,"data":{"laps":5,"options":{"hard":true}}}"#), forKey: key)
        let loaded = SaveStore(defaults: defaults, cloud: nil).load(TestSave.self, for: game)
        #expect(loaded == TestSave(laps: 5, cards: [], board: nil, options: .init(hard: true, speed: 1)))
    }

    /// A field a later version removed is ignored.
    @Test func removedFieldsAreIgnored() {
        let defaults = makeDefaults(#function)
        defaults.set(raw(#"{"schema":2,"data":{"laps":5,"retiredField":[1,2]}}"#), forKey: key)
        #expect(SaveStore(defaults: defaults, cloud: nil).load(TestSave.self, for: game).laps == 5)
    }

    /// Content removed from the game drops out of the save on its own; the
    /// rest of the save still loads.
    @Test func unknownContentIdDropsOnlyThatItem() {
        let defaults = makeDefaults(#function)
        defaults.set(raw(#"{"schema":2,"data":{"laps":2,"cards":["card.a","card.gone","card.c"]}}"#), forKey: key)
        let loaded = SaveStore(defaults: defaults, cloud: nil).load(TestSave.self, for: game)
        #expect(loaded.cards == ["card.a", "card.c"])
        #expect(loaded.laps == 2)
    }

    // MARK: - Unreadable saves

    /// A save that can't be read is kept for a later fix, never dropped: the
    /// backup survives the next save and a second unreadable save.
    @Test func unreadableSaveIsBackedUpAndKept() {
        let defaults = makeDefaults(#function)
        let store = SaveStore(defaults: defaults, cloud: nil)
        let broken = raw(#"{"schema":2,"data":{"laps":"seven"}}"#)
        defaults.set(broken, forKey: key)
        #expect(store.load(TestSave.self, for: game) == TestSave.initial)
        #expect(defaults.data(forKey: SaveStore.backupKey(for: game)) == broken)

        store.save(TestSave(laps: 1, cards: [], board: nil, options: .init(hard: false, speed: 1)), for: game)
        #expect(defaults.data(forKey: SaveStore.backupKey(for: game)) == broken)

        defaults.set(raw("not json"), forKey: key)
        _ = store.load(TestSave.self, for: game)
        #expect(defaults.data(forKey: SaveStore.backupKey(for: game)) == broken)
    }

    // MARK: - Two devices

    /// The newer of the two copies leads the merge.
    @Test func newerCloudSaveLeadsTheMerge() {
        let cloud = FakeCloud()
        let defaults = makeDefaults(#function)
        let early = SaveStore(defaults: defaults, cloud: nil, now: { Date(timeIntervalSince1970: 1000) })
        early.save(TestSave(laps: 5, cards: ["card.a"], board: [1], options: .init(hard: false, speed: 1)), for: game)
        let otherDevice = SaveStore(defaults: makeDefaults(#function + ".other"), cloud: cloud,
                                    now: { Date(timeIntervalSince1970: 2000) })
        otherDevice.save(TestSave(laps: 3, cards: ["card.b"], board: [2], options: .init(hard: true, speed: 1)),
                         for: game)

        let loaded = SaveStore(defaults: defaults, cloud: cloud).load(TestSave.self, for: game)
        #expect(loaded.board == [2])
        #expect(loaded.options.hard)
        #expect(loaded.laps == 5)
        #expect(Set(loaded.cards) == ["card.a", "card.b"])
    }

    /// A save from a newer app on another device is neither read nor
    /// overwritten with this device's older format.
    @Test func newerCloudSchemaIsLeftAlone() {
        let cloud = FakeCloud()
        let future = raw(#"{"schema":99,"updatedAt":"2099-01-01T00:00:00.000Z","data":{"lapCount":50}}"#)
        cloud.blobs[key] = future
        let defaults = makeDefaults(#function)
        let store = SaveStore(defaults: defaults, cloud: cloud)
        store.save(TestSave(laps: 1, cards: [], board: nil, options: .init(hard: false, speed: 1)), for: game)
        #expect(store.load(TestSave.self, for: game).laps == 1)
        #expect(cloud.blobs[key] == future)
        #expect(defaults.data(forKey: SaveStore.backupKey(for: game)) == nil)
    }

    @Test func savePushesToCloud() {
        let cloud = FakeCloud()
        let store = SaveStore(defaults: makeDefaults(#function), cloud: cloud)
        store.save(TestSave.initial, for: game)
        #expect(cloud.blobs[key] != nil)
        #expect(cloud.synchronizeCount == 1)
    }

    /// With sync off neither store gets a cloud, so nothing leaves the device.
    @Test func syncOffMeansNoCloud() {
        let settings = SettingsStore(defaults: makeDefaults(#function))
        settings.isCloudSyncEnabled = false
        #expect(ScoreStore.defaultCloud(settings: settings) == nil)
    }

    // MARK: - Clearing

    @Test func clearRemovesBothCopies() {
        let cloud = FakeCloud()
        let store = SaveStore(defaults: makeDefaults(#function), cloud: cloud)
        store.save(TestSave(laps: 3, cards: [], board: [1], options: .init(hard: false, speed: 1)), for: game)
        store.clear(for: game)
        #expect(store.load(TestSave.self, for: game) == TestSave.initial)
        #expect(cloud.blobs[key] == nil)
    }

    /// Settings → reset clears saves and backups on both sides, so the next
    /// read can't bring back what was just deleted.
    @Test func resetRecordsClearsSavesEverywhere() {
        let cloud = FakeCloud()
        let defaults = makeDefaults(#function)
        let store = SaveStore(defaults: defaults, cloud: cloud)
        store.save(TestSave(laps: 3, cards: [], board: nil, options: .init(hard: false, speed: 1)), for: game)
        defaults.set(raw("broken"), forKey: SaveStore.backupKey(for: game))

        ScoreStore(defaults: defaults, cloud: cloud).resetAll()
        #expect(store.load(TestSave.self, for: game) == TestSave.initial)
        #expect(cloud.blobs[key] == nil)
        #expect(defaults.object(forKey: SaveStore.backupKey(for: game)) == nil)
    }
}
