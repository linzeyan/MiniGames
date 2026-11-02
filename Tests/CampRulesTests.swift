import Foundation
import Testing
@testable import SmallGame

/// The map, the buildings and the path finding: the parts of Scout Camp a
/// player builds a whole camp on, so they must not shift under a save.
struct CampRulesTests {
    typealias Cell = CampRules.Cell

    // MARK: - Map

    /// The seed-1 map is what every new camp starts from: the same every
    /// time, with the camp clear and every resource within reach.
    @Test func seedOneMapIsStableAndPlayable() {
        let map = CampRules.generate()
        #expect(map == CampRules.generate())
        #expect(map.terrain.count == CampRules.size * CampRules.size)
        #expect(map.terrain.contains(.water))
        #expect(map.terrain.contains(.boulder))
        for kind in CampRules.NodeKind.allCases {
            #expect(map.nodes.contains { $0.kind == kind }, "no \(kind) on the map")
        }
        let taken = Set(map.nodes.map(\.cell))
        let open = { (cell: Cell) in map.terrain[cell.index] == .grass && !taken.contains(cell) }
        for y in 17...23 {
            for x in 17...23 {
                #expect(open(Cell(x: x, y: y)), "camp cell \(x),\(y) is blocked")
            }
        }
        let reached = CampRules.reachable(from: CampRules.home, passable: open)
        for node in map.nodes {
            #expect(node.cell.neighbors.contains(where: reached.contains), "\(node.kind) at \(node.cell) is stranded")
        }
    }

    /// The stream splits the map; its fords keep the far bank reachable.
    @Test func streamHasFordsToTheFarBank() {
        let map = CampRules.generate()
        let taken = Set(map.nodes.map(\.cell))
        let reached = CampRules.reachable(from: CampRules.home) {
            map.terrain[$0.index] == .grass && !taken.contains($0)
        }
        #expect(reached.contains { $0.x >= 35 })
    }

    // MARK: - Path finding

    /// A* walks around water and boulders through the one gap, never onto them.
    @Test func pathGoesAroundObstacles() throws {
        // A wall at x = 5 from y = 0 to 8; the gap is at y = 9.
        let wall = Set((0...8).map { Cell(x: 5, y: $0) })
        let passable = { (cell: Cell) in cell.isOnMap && !wall.contains(cell) }
        let path = try #require(CampRules.path(from: Cell(x: 3, y: 0), to: [Cell(x: 7, y: 0)], passable: passable))
        #expect(path.allSatisfy(passable))
        #expect(path.last == Cell(x: 7, y: 0))
        #expect(path.contains(Cell(x: 5, y: 9)))
        // 4 across plus 9 up and 9 back down.
        #expect(path.count == 22)
        for (from, to) in zip([Cell(x: 3, y: 0)] + path, path) {
            #expect(abs(from.x - to.x) + abs(from.y - to.y) == 1, "jumped from \(from) to \(to)")
        }
    }

    /// No way through means no path at all, not a path to somewhere near.
    @Test func noPathWhenWalledIn() {
        let ring = Set(Cell(x: 10, y: 10).neighbors)
        let passable = { (cell: Cell) in cell.isOnMap && !ring.contains(cell) }
        #expect(CampRules.path(from: Cell(x: 0, y: 0), to: [Cell(x: 10, y: 10)], passable: passable) == nil)
        #expect(CampRules.path(from: Cell(x: 0, y: 0), to: [Cell(x: 0, y: 0)], passable: passable) == [])
    }

    /// "The nearest tree" is nearest on foot: a tree just across a wall loses
    /// to one farther away in a straight line but closer to walk to.
    @Test func nearestIsByWalkingDistance() throws {
        let wall = Set((0...30).map { Cell(x: 6, y: $0) })
        let passable = { (cell: Cell) in cell.isOnMap && !wall.contains(cell) }
        let goals: Set<Cell> = [Cell(x: 7, y: 0), Cell(x: 0, y: 6)]
        let path = try #require(CampRules.nearest(from: Cell(x: 5, y: 0), passable: passable, isGoal: goals.contains))
        #expect(path.last == Cell(x: 0, y: 6))
    }

    // MARK: - Buildings

    @Test func firstLevelCostsMatchThePlan() {
        #expect(CampRules.cost(.axe, from: 0) == [.wood: 10])
        #expect(CampRules.cost(.backpack, from: 0) == [.wood: 15, .fruit: 5])
        #expect(CampRules.cost(.campfire, from: 0) == [.wood: 20, .stone: 5])
        #expect(CampRules.cost(.tent, from: 0) == [.wood: 30, .fruit: 10])
        #expect(CampRules.cost(.workbench, from: 0) == [.wood: 25, .stone: 15])
        #expect(CampRules.cost(.fence, from: 0) == [.stone: 30, .wood: 20])
        #expect(CampRules.cost(.lantern, from: 0) == [.wood: 15, .stone: 10, .fruit: 5])
    }

    /// Each level costs 2.2 times the one before.
    @Test func costsGrowByTwoPointTwo() {
        #expect(CampRules.cost(.axe, from: 1) == [.wood: 22])
        #expect(CampRules.cost(.tent, from: 2) == [.wood: 145, .fruit: 48])
        #expect(CampRules.cost(.axe, from: 4) == [.wood: 234])
    }

    @Test func effectsRunFromLevelOneToFive() {
        #expect(CampRules.gatherTime(axe: 1) == 1.2)
        #expect(CampRules.gatherTime(axe: 5) == 0.4)
        #expect(CampRules.capacity(backpack: 1) == 10)
        #expect(CampRules.capacity(backpack: 5) == 160)
        #expect(CampRules.fireRadius(campfire: 1) == 3)
        #expect(CampRules.fireRadius(campfire: 5) == 7)
        #expect(CampRules.keptShare(tent: 0) == 0)
        #expect(abs(CampRules.keptShare(tent: 5) - 0.4) < 1e-9)
        #expect(CampRules.lanternCount(lantern: 1) == 1)
        #expect(CampRules.lanternCount(lantern: 5) == 5)
        #expect(CampRules.fenceRing(fence: 0) == nil)
        #expect(CampRules.fenceRing(fence: 1)! < CampRules.fenceRing(fence: 5)!)
    }

    /// Nothing but the workbench goes more than one level past it.
    @Test func workbenchGatesTheOthers() {
        let rich: [CampRules.Item: Int] = [.wood: 9999, .stone: 9999, .fruit: 9999]
        #expect(CampRules.check(.axe, levels: [.axe: 1], storage: rich) == .locked(workbench: 1))
        #expect(CampRules.check(.axe, levels: [.axe: 1, .workbench: 1], storage: rich) == .ready)
        #expect(CampRules.check(.workbench, levels: [.workbench: 3], storage: rich) == .ready)
        #expect(CampRules.check(.axe, levels: [.axe: 5, .workbench: 5], storage: rich) == .maxed)
        #expect(CampRules.check(.tent, levels: [:], storage: [.wood: 12]) == .short([.wood: 18, .fruit: 10]))
    }

    /// The record is the sum of every building's level: 1 at the start
    /// (the fire), 35 with everything at level 5.
    @Test func campLevelIsTheSumOfLevels() {
        #expect(CampRules.campLevel(CampRules.startLevels) == 1)
        let maxed = Dictionary(uniqueKeysWithValues: CampRules.Building.allCases.map { ($0, CampRules.maxLevel) })
        #expect(CampRules.campLevel(maxed) == 35)
    }

    /// Building ids are persisted; renaming one would drop its level.
    @Test func contentIdsAreStable() {
        #expect(CampRules.Building.allCases.map(\.rawValue) == [
            "building.axe", "building.backpack", "building.campfire", "building.tent",
            "building.workbench", "building.fence", "building.lantern"
        ])
        #expect(CampRules.NodeKind.allCases.map(\.rawValue) == ["tree", "rock", "fruit_tree"])
        #expect(CampRules.Item.allCases.map(\.rawValue) == ["wood", "stone", "fruit"])
        #expect(CampRules.Terrain.allCases.map(\.rawValue) == ["grass", "water", "boulder"])
    }

    @Test func lightReachesItsRadius() {
        let lit = CampRules.litCells(campfire: 1, lanterns: [Cell(x: 5, y: 5)])
        #expect(lit.contains(CampRules.center))
        #expect(lit.contains(Cell(x: 23, y: 20)))
        #expect(!lit.contains(Cell(x: 24, y: 20)))
        #expect(lit.contains(Cell(x: 8, y: 5)))
        #expect(!lit.contains(Cell(x: 8, y: 7)))
    }
}
