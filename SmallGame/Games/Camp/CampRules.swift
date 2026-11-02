import Foundation

/// Pure rules for "Scout Camp": the 40×40 map and how it's generated, the
/// seven buildings with their costs and effects, light and fence geometry,
/// and the grid path finding the scout and the forest spirits share. No
/// SpriteKit; `CampGame` runs the clock on top of this.
nonisolated enum CampRules {
    static let size = 40
    /// The camp is the 7×7 clearing around the fire.
    static let center = Cell(x: 20, y: 20)
    static let campRadius = 3
    /// Where the scout waits out the night, beside the fire and always lit.
    static let home = Cell(x: 20, y: 19)
    static let tentCell = Cell(x: 18, y: 22)
    static let workbenchCell = Cell(x: 22, y: 22)
    /// The map is generated once with this seed, then lives in the save.
    static let mapSeed: UInt64 = 1

    static let dayLength: Double = 180
    static let nightLength: Double = 60
    static var cycle: Double { dayLength + nightLength }
    /// Dusk: the sky darkens, a warning shows and the scout heads home.
    static let duskWarning: Double = 15

    /// Cells per second.
    static let playerSpeed: Double = 2.5
    static let spiritWander: Double = 0.4
    static let chaseRange: Double = 6
    static let catchDistance: Double = 0.55
    static let lanternRadius: Double = 3
    static let maxLevel = 5
    static let costGrowth: Double = 2.2

    nonisolated struct Cell: Hashable, Codable {
        var x: Int
        var y: Int

        init(x: Int, y: Int) {
            self.x = x
            self.y = y
        }

        var neighbors: [Cell] {
            [Cell(x: x + 1, y: y), Cell(x: x - 1, y: y), Cell(x: x, y: y + 1), Cell(x: x, y: y - 1)]
        }

        var isOnMap: Bool { (0..<CampRules.size).contains(x) && (0..<CampRules.size).contains(y) }

        var index: Int { y * CampRules.size + x }

        func distance(to other: Cell) -> Double {
            Double((x - other.x) * (x - other.x) + (y - other.y) * (y - other.y)).squareRoot()
        }

        /// Rings around the camp are squares: the fence is one of these.
        func ring(from other: Cell) -> Int { max(abs(x - other.x), abs(y - other.y)) }
    }

    enum Terrain: String, CaseIterable {
        case grass, water, boulder
    }

    enum Item: String, CaseIterable {
        case wood, stone, fruit
    }

    enum NodeKind: String, CaseIterable {
        case tree
        case rock
        case fruitTree = "fruit_tree"

        var item: Item {
            switch self {
            case .tree: .wood
            case .rock: .stone
            case .fruitTree: .fruit
            }
        }

        /// Items one gather brings in.
        var yield: Int { 1 }

        /// Seconds of play before a gathered node is ready again.
        var regrowTime: Double {
            switch self {
            case .tree: 90
            case .rock: 150
            case .fruitTree: 60
            }
        }
    }

    /// A tree, rock or fruit tree: ready to gather when `regrow` is 0.
    nonisolated struct Node: Equatable {
        var kind: NodeKind
        var cell: Cell
        var regrow: Double

        var isReady: Bool { regrow <= 0 }
    }

    enum Building: String, CaseIterable {
        case axe = "building.axe"
        case backpack = "building.backpack"
        case campfire = "building.campfire"
        case tent = "building.tent"
        case workbench = "building.workbench"
        case fence = "building.fence"
        case lantern = "building.lantern"

        /// What the first level costs; each level after costs `costGrowth` times more.
        var baseCost: [Item: Int] {
            switch self {
            case .axe: [.wood: 10]
            case .backpack: [.wood: 15, .fruit: 5]
            case .campfire: [.wood: 20, .stone: 5]
            case .tent: [.wood: 30, .fruit: 10]
            case .workbench: [.wood: 25, .stone: 15]
            case .fence: [.stone: 30, .wood: 20]
            case .lantern: [.wood: 15, .stone: 10, .fruit: 5]
            }
        }
    }

    /// The camp starts with its fire lit and nothing else.
    static let startLevels: [Building: Int] = [.campfire: 1]

    /// Going from `level` to `level + 1`.
    static func cost(_ building: Building, from level: Int) -> [Item: Int] {
        building.baseCost.mapValues { Int((Double($0) * pow(costGrowth, Double(level))).rounded()) }
    }

    // MARK: - Effects by level

    /// Seconds per gather: 1.2 at level 1 down to 0.4 at level 5.
    static func gatherTime(axe level: Int) -> Double {
        [2.0, 1.2, 1.0, 0.8, 0.6, 0.4][min(max(level, 0), maxLevel)]
    }

    /// 10 at level 1, doubling to 160 at level 5.
    static func capacity(backpack level: Int) -> Int {
        level <= 0 ? 5 : 10 << (min(level, maxLevel) - 1)
    }

    /// Cells of firelight: 3 at level 1, 7 at level 5.
    static func fireRadius(campfire level: Int) -> Double {
        level <= 0 ? 0 : Double(2 + min(level, maxLevel))
    }

    /// Share of carried items the scout keeps when a spirit catches him.
    static func keptShare(tent level: Int) -> Double {
        0.08 * Double(min(max(level, 0), maxLevel))
    }

    /// The square ring the fence stands on, farther out each level; nil
    /// before the first.
    static func fenceRing(fence level: Int) -> Int? {
        level <= 0 ? nil : campRadius + min(level, maxLevel)
    }

    static func lanternCount(lantern level: Int) -> Int {
        min(max(level, 0), maxLevel)
    }

    enum UpgradeCheck: Equatable {
        case ready
        case maxed
        /// The workbench has to reach this level first.
        case locked(workbench: Int)
        /// Items still missing.
        case short([Item: Int])
    }

    /// Only the workbench goes past the workbench's level + 1.
    static func check(_ building: Building, levels: [Building: Int], storage: [Item: Int]) -> UpgradeCheck {
        let level = levels[building, default: 0]
        guard level < maxLevel else { return .maxed }
        let bench = levels[.workbench, default: 0]
        if building != .workbench, level + 1 > bench + 1 {
            return .locked(workbench: level)
        }
        var missing: [Item: Int] = [:]
        for (item, need) in cost(building, from: level) where need > storage[item, default: 0] {
            missing[item] = need - storage[item, default: 0]
        }
        return missing.isEmpty ? .ready : .short(missing)
    }

    static func campLevel(_ levels: [Building: Int]) -> Int {
        levels.values.reduce(0, +)
    }

    static func isInCamp(_ cell: Cell) -> Bool {
        cell.ring(from: center) <= campRadius
    }

    /// Cells inside any light: the fire's and each lantern's.
    static func litCells(campfire level: Int, lanterns: [Cell]) -> Set<Cell> {
        var lit = Set<Cell>()
        let lights = [(center, fireRadius(campfire: level))] + lanterns.map { ($0, lanternRadius) }
        for (origin, radius) in lights where radius > 0 {
            let reach = Int(radius)
            for dy in -reach...reach {
                for dx in -reach...reach {
                    let cell = Cell(x: origin.x + dx, y: origin.y + dy)
                    if cell.isOnMap, cell.distance(to: origin) <= radius {
                        lit.insert(cell)
                    }
                }
            }
        }
        return lit
    }
}
