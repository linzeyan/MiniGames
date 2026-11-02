import Foundation

/// Scout Camp's save: the whole map as it now stands (generated once from
/// `CampRules.mapSeed`, then only ever read back from here, so a changed
/// generator can't move a tree under the camp), the buildings, what's in
/// store and in the backpack, the lanterns out, the day and the time of day,
/// and where the scout stands. Every id is a string; anything the current
/// content tables don't know drops out on load. The camp level is also the
/// game's record in `ScoreStore`.
nonisolated struct CampSave: GameSave, Equatable {
    /// A tree, rock or fruit tree, with the seconds left until it's ready
    /// again (0 = ready).
    nonisolated struct Resource: Codable, Equatable {
        var kind: String
        var x: Int
        var y: Int
        var regrow: Double
    }

    static let schema = 1
    /// No map yet: the first load generates it.
    static var initial: CampSave {
        CampSave(terrain: [], resources: [],
                 buildings: Dictionary(uniqueKeysWithValues: CampRules.startLevels.map { ($0.key.rawValue, $0.value) }),
                 storage: [:], carrying: [:], lanterns: [], day: 1, clock: 0, player: CampRules.home)
    }

    /// One `CampRules.Terrain` id per cell, row by row from the bottom.
    var terrain: [String]
    var resources: [Resource]
    /// `building.<name>` → level.
    var buildings: [String: Int]
    var storage: [String: Int]
    var carrying: [String: Int]
    var lanterns: [CampRules.Cell]
    var day: Int
    /// Seconds into the day; night starts at `CampRules.dayLength`.
    var clock: Double
    var player: CampRules.Cell

    // Only one camp exists, so the default merge stands: the newer save wins
    // whole. Mixing two devices' maps and stores would let a building be paid
    // for once and kept twice.

    mutating func dropUnknownContent() {
        // A cell can't drop out of the grid, so unknown ground becomes grass.
        terrain = terrain.map { CampRules.Terrain(rawValue: $0) == nil ? CampRules.Terrain.grass.rawValue : $0 }
        resources = resources.filter {
            CampRules.NodeKind(rawValue: $0.kind) != nil && CampRules.Cell(x: $0.x, y: $0.y).isOnMap
        }
        buildings = buildings.filter { CampRules.Building(rawValue: $0.key) != nil }
        storage = storage.filter { CampRules.Item(rawValue: $0.key) != nil }
        carrying = carrying.filter { CampRules.Item(rawValue: $0.key) != nil }
        lanterns = lanterns.filter(\.isOnMap)
    }
}
