import Foundation
import os

/// One game's saved state: a base, a deck, unlocks, a half-finished board.
/// Numbers that only grow (levels cleared, wins, laps) go to `ScoreStore` as
/// well, so the menu keeps the record even if a save is ever lost.
///
/// Saves must load after every update without the player resetting anything:
/// - Adding or removing a field needs nothing: missing fields come from
///   `initial`, extra keys are ignored. That overlay only reaches nested
///   dictionaries, not array elements, so a field added inside an array
///   element is optional or gets a migration.
/// - Renaming a field, or changing its type or meaning: bump `schema` and
///   convert the old JSON in `migrate`.
/// - Refer to content by stable string id (`"card.tiger_claw"`), never by
///   index or Int enum; enums in a save use String raw values.
/// - Store the content itself (the whole puzzle), not the seed that made it,
///   so a changed generator can't swap the puzzle under the player's moves.
/// - Before bumping `schema`, save a fixture of the current version to
///   `Tests/SaveFixtures/<code>/schema-<N>.json`; fixtures are never edited.
///
/// Declare save types `nonisolated struct` (nested types too): under the app's
/// default main-actor isolation their Codable conformance would otherwise be
/// main-actor only, which a GameSave can't build on.
protocol GameSave: Codable {
    /// Format version, from 1.
    static var schema: Int { get }
    /// A brand-new game.
    static var initial: Self { get }
    /// Rewrites JSON saved under `schema` into the next version's shape.
    static func migrate(_ json: inout [String: Any], from schema: Int)
    /// Combines this device's save with the other device's. Games with
    /// unlocks or counters override this to take the union / the maximum.
    static func merge(newer: Self, older: Self) -> Self
    /// Drops content ids the current content tables no longer know, so a
    /// removed card or beetle drops out instead of failing the whole save.
    mutating func dropUnknownContent()
}

extension GameSave {
    static func migrate(_ json: inout [String: Any], from schema: Int) {}
    static func merge(newer: Self, older: Self) -> Self { newer }
    mutating func dropUnknownContent() {}
}

/// Persists each game's `GameSave` in UserDefaults under `save.<code>`,
/// mirrored to iCloud when sync is on. A save that can't be read is backed up
/// to `save.<code>.unreadable` and never silently dropped.
struct SaveStore {
    enum ReadError: Error {
        case malformed
        /// Written by a newer version of the app.
        case newerSchema(Int)
        case undecodable(Error)
    }

    private let defaults: UserDefaults
    private let cloud: KeyValueSyncStore?
    private let now: () -> Date

    private static let log = Logger(subsystem: "com.zeyanlin.smallgame", category: "save")

    init(defaults: UserDefaults = .standard,
         cloud: KeyValueSyncStore? = ScoreStore.defaultCloud(),
         now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.cloud = cloud
        self.now = now
    }

    /// This device's save merged with iCloud's; `initial` when there is none.
    func load<S: GameSave>(_ type: S.Type = S.self, for game: GameID) -> S {
        let local = defaults.data(forKey: Self.key(for: game)).flatMap { readOrBackUp($0, as: type, for: game) }
        let remote = cloud?.data(forKey: Self.key(for: game)).flatMap { readOrBackUp($0, as: type, for: game) }
        switch (local, remote) {
        case let (local?, remote?):
            return local.updatedAt >= remote.updatedAt
                ? S.merge(newer: local.save, older: remote.save)
                : S.merge(newer: remote.save, older: local.save)
        case let (local?, nil): return local.save
        case let (nil, remote?): return remote.save
        case (nil, nil): return S.initial
        }
    }

    func save<S: GameSave>(_ save: S, for game: GameID) {
        let data: [String: Any]
        do {
            let encoded = try JSONEncoder().encode(save)
            guard let object = try JSONSerialization.jsonObject(with: encoded) as? [String: Any] else {
                throw ReadError.malformed
            }
            data = object
        } catch {
            let reason = String(describing: error)
            Self.log.error("save.\(game.rawValue, privacy: .public): encode failed: \(reason, privacy: .public)")
            return
        }
        let envelope: [String: Any] = ["schema": S.schema, "updatedAt": Self.formatDate(now()), "data": data]
        guard let raw = try? JSONSerialization.data(withJSONObject: envelope, options: [.sortedKeys]) else { return }
        defaults.set(raw, forKey: Self.key(for: game))
        if let cloud, !cloudIsNewer(than: S.schema, for: game) {
            cloud.set(raw, forKey: Self.key(for: game))
            cloud.synchronize()
        }
    }

    /// Ends a game's save, e.g. a finished puzzle; the backup is kept.
    func clear(for game: GameID) {
        defaults.removeObject(forKey: Self.key(for: game))
        if let cloud {
            cloud.removeObject(forKey: Self.key(for: game))
            cloud.synchronize()
        }
    }

    /// Part of Settings → reset: every save and backup, on both sides. The
    /// caller synchronizes the cloud.
    func removeAll() {
        for game in GameID.allCases {
            defaults.removeObject(forKey: Self.key(for: game))
            defaults.removeObject(forKey: Self.backupKey(for: game))
            cloud?.removeObject(forKey: Self.key(for: game))
        }
    }

    /// Envelope → migrate step by step → overlay on `initial` → decode.
    static func read<S: GameSave>(_ raw: Data, as type: S.Type = S.self) throws -> (save: S, updatedAt: Date) {
        guard let envelope = try? JSONSerialization.jsonObject(with: raw) as? [String: Any],
              let schema = envelope["schema"] as? Int,
              var data = envelope["data"] as? [String: Any] else { throw ReadError.malformed }
        guard schema <= S.schema else { throw ReadError.newerSchema(schema) }
        for version in schema..<S.schema {
            S.migrate(&data, from: version)
        }
        do {
            let initial = try JSONSerialization.jsonObject(with: JSONEncoder().encode(S.initial)) as? [String: Any]
            let merged = overlay(data, on: initial ?? [:])
            var save = try JSONDecoder().decode(S.self, from: JSONSerialization.data(withJSONObject: merged))
            save.dropUnknownContent()
            // Only a tie-break between devices: a bad date loses, it doesn't fail the save.
            let updatedAt = (envelope["updatedAt"] as? String).flatMap(parseDate) ?? .distantPast
            return (save, updatedAt)
        } catch {
            throw ReadError.undecodable(error)
        }
    }

    /// The save's own fields win; `base` fills what it lacks, nested
    /// dictionaries included. Swift's synthesized Decodable fails on any
    /// missing key, even one with a default value, so this is what lets a
    /// save type grow fields without a hand-written `init(from:)`.
    private static func overlay(_ save: [String: Any], on base: [String: Any]) -> [String: Any] {
        base.merging(save) { baseValue, saveValue in
            if let baseDict = baseValue as? [String: Any], let saveDict = saveValue as? [String: Any] {
                return overlay(saveDict, on: baseDict)
            }
            return saveValue
        }
    }

    private func readOrBackUp<S: GameSave>(_ raw: Data, as type: S.Type,
                                           for game: GameID) -> (save: S, updatedAt: Date)? {
        do {
            return try Self.read(raw, as: type)
        } catch ReadError.newerSchema(let schema) {
            // Another device runs a newer app; this one leaves that save alone.
            Self.log.notice("save.\(game.rawValue, privacy: .public): schema \(schema) is newer, skipped")
            return nil
        } catch {
            // Kept for a later version whose fixed migration can recover it.
            if defaults.object(forKey: Self.backupKey(for: game)) == nil {
                defaults.set(raw, forKey: Self.backupKey(for: game))
            }
            let reason = String(describing: error)
            Self.log.error("save.\(game.rawValue, privacy: .public) unreadable, backed up: \(reason, privacy: .public)")
            return nil
        }
    }

    /// Writing an older format over a newer one would lose the other device's
    /// progress, so this device stays local until it updates too.
    private func cloudIsNewer(than schema: Int, for game: GameID) -> Bool {
        guard let raw = cloud?.data(forKey: Self.key(for: game)),
              let envelope = try? JSONSerialization.jsonObject(with: raw) as? [String: Any],
              let cloudSchema = envelope["schema"] as? Int else { return false }
        return cloudSchema > schema
    }

    static func key(for game: GameID) -> String { "save.\(game.rawValue)" }
    static func backupKey(for game: GameID) -> String { "save.\(game.rawValue).unreadable" }

    private static let dateStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    private static func formatDate(_ date: Date) -> String { dateStyle.format(date) }

    private static func parseDate(_ text: String) -> Date? { try? dateStyle.parse(text) }
}
