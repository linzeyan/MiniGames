import Foundation

/// Scout Camp in play: the clock, the scout walking and gathering, the
/// store, the buildings and lanterns, and at night the forest spirits. The
/// scene steps it every frame and draws what it reads; the demo bot and the
/// tests step it the same way, so what's measured is what's played. Things
/// the scene reacts to (sounds, banners, saving) come out as `events`.
nonisolated struct CampGame {
    typealias Cell = CampRules.Cell

    enum Event: Equatable {
        case gathered(CampRules.Item, Int, Cell)
        case full
        case deposited
        case dusk
        case nightfall
        case dawn
        case caught(lost: Int)
        case upgraded(CampRules.Building)
        case lanternsChanged
    }

    enum Task: Equatable {
        case idle
        case walk
        case gather(CampRules.NodeKind)
        /// Heading back to camp; afterwards it goes on gathering `resume`.
        case home(resume: CampRules.NodeKind?)
    }

    nonisolated struct Spirit: Equatable {
        var x: Double
        var y: Double
        var path: [Cell] = []
        var think: Double = 0
        var isChasing = false

        var cell: Cell { Cell(x: Int(x.rounded()), y: Int(y.rounded())) }
    }

    private(set) var terrain: [CampRules.Terrain]
    private(set) var nodes: [CampRules.Node]
    private(set) var levels: [CampRules.Building: Int]
    private(set) var storage: [CampRules.Item: Int]
    private(set) var carrying: [CampRules.Item: Int]
    private(set) var lanterns: [CampRules.Cell]
    private(set) var day: Int
    private(set) var clock: Double
    /// The scout's position in cells, between two cell centers while walking.
    private(set) var x: Double
    private(set) var y: Double
    /// The cell last stood on; the save keeps this one.
    private(set) var cell: Cell
    private(set) var path: [Cell] = []
    private(set) var task = Task.idle
    /// The node being gathered and how far along (0...1).
    private(set) var target: Int?
    private(set) var progress: Double = 0
    var spirits: [Spirit] = []
    var caughtTonight = 0
    var caughtTotal = 0
    /// Seconds left of the grace after being caught.
    var grace: Double = 0
    /// Half the screen in cells: spirits appear beyond it, out of sight.
    var view = (width: 6, height: 12)
    var events: [Event] = []
    var rng: SeededRandom
    var spawnPending = false
    private(set) var lit: Set<Cell> = []
    private var nodeAt: [Int: Int] = [:]

    /// Picks up `save`; a save without a map gets the seed-1 map generated now.
    init(save: CampSave, seed: UInt64 = UInt64.random(in: 1...UInt64.max)) {
        var save = save
        let size = CampRules.size
        if save.terrain.count != size * size {
            let map = CampRules.generate()
            save.terrain = map.terrain.map(\.rawValue)
            save.resources = map.nodes.map { .init(kind: $0.kind.rawValue, x: $0.cell.x, y: $0.cell.y, regrow: 0) }
        }
        terrain = save.terrain.map { CampRules.Terrain(rawValue: $0) ?? .grass }
        nodes = save.resources.compactMap { resource in
            CampRules.NodeKind(rawValue: resource.kind).map {
                CampRules.Node(kind: $0, cell: Cell(x: resource.x, y: resource.y), regrow: max(0, resource.regrow))
            }
        }
        levels = Dictionary(save.buildings.compactMap { key, value in
            CampRules.Building(rawValue: key).map { ($0, min(max(value, 0), CampRules.maxLevel)) }
        }, uniquingKeysWith: max)
        storage = Self.items(save.storage)
        carrying = Self.items(save.carrying)
        lanterns = save.lanterns
        day = max(1, save.day)
        clock = min(max(0, save.clock), CampRules.cycle - 0.001)
        cell = save.player
        x = Double(cell.x)
        y = Double(cell.y)
        rng = SeededRandom(seed: seed)
        indexNodes()
        if !isPassable(cell) {
            moveTo(CampRules.home)
        }
        lanterns = Array(lanterns.filter(isPassable).prefix(lanternLimit))
        relight()
        spawnPending = isNight
    }

    private static func items(_ raw: [String: Int]) -> [CampRules.Item: Int] {
        Dictionary(raw.compactMap { key, value in CampRules.Item(rawValue: key).map { ($0, max(0, value)) } },
                   uniquingKeysWith: +)
    }

    var save: CampSave {
        CampSave(terrain: terrain.map(\.rawValue),
                 resources: nodes.map { .init(kind: $0.kind.rawValue, x: $0.cell.x, y: $0.cell.y, regrow: $0.regrow) },
                 buildings: Dictionary(uniqueKeysWithValues: levels.map { ($0.key.rawValue, $0.value) }),
                 storage: Dictionary(uniqueKeysWithValues: storage.map { ($0.key.rawValue, $0.value) }),
                 carrying: Dictionary(uniqueKeysWithValues: carrying.map { ($0.key.rawValue, $0.value) }),
                 lanterns: lanterns, day: day, clock: clock, player: cell)
    }

    // MARK: - Reading

    var campLevel: Int { CampRules.campLevel(levels) }
    var isNight: Bool { clock >= CampRules.dayLength }
    var isDusk: Bool { !isNight && clock >= CampRules.dayLength - CampRules.duskWarning }
    var capacity: Int { CampRules.capacity(backpack: levels[.backpack, default: 0]) }
    var carried: Int { carrying.values.reduce(0, +) }
    var fenceRing: Int? { CampRules.fenceRing(fence: levels[.fence, default: 0]) }
    var lanternLimit: Int { CampRules.lanternCount(lantern: levels[.lantern, default: 0]) }

    func node(at cell: Cell) -> Int? { nodeAt[cell.index] }

    func terrain(at cell: Cell) -> CampRules.Terrain { terrain[cell.index] }

    /// The fire, and the tent and workbench once built, stand in the camp.
    func isStructure(_ cell: Cell) -> Bool {
        cell == CampRules.center
            || (cell == CampRules.tentCell && levels[.tent, default: 0] > 0)
            || (cell == CampRules.workbenchCell && levels[.workbench, default: 0] > 0)
    }

    func isPassable(_ cell: Cell) -> Bool {
        cell.isOnMap && terrain[cell.index] == .grass && nodeAt[cell.index] == nil && !isStructure(cell)
    }

    /// A fence cell: open grass on the fence's ring. Spirits can't cross it;
    /// the scout walks through the gate.
    func isFence(_ cell: Cell) -> Bool {
        guard let ring = fenceRing else { return false }
        return cell.ring(from: CampRules.center) == ring && isPassable(cell)
    }

    /// Spirits never get here: inside a light, or inside the fence.
    func isSafe(_ cell: Cell) -> Bool {
        lit.contains(cell) || cell.ring(from: CampRules.center) <= (fenceRing ?? -1)
    }

    func check(_ building: CampRules.Building) -> CampRules.UpgradeCheck {
        CampRules.check(building, levels: levels, storage: storage)
    }

    // MARK: - Commands

    /// A tap on the map: a node to gather from, or open ground to walk to.
    /// Water, boulders, the camp's structures and unreachable spots do nothing.
    mutating func tap(_ cell: Cell) {
        guard cell.isOnMap else { return }
        if let index = nodeAt[cell.index] {
            gather(index)
        } else if isPassable(cell), let route = CampRules.path(from: self.cell, to: [cell], passable: isPassable) {
            stopGathering()
            path = route
            task = route.isEmpty ? .idle : .walk
        }
    }

    /// Walks up beside `index` and gathers it, then the nearest of its kind
    /// after it, until the backpack is full.
    mutating func gather(_ index: Int) {
        let node = nodes[index]
        let beside = Set(node.cell.neighbors)
        guard let route = CampRules.path(from: cell, to: beside, passable: isPassable) else { return }
        stopGathering()
        task = .gather(node.kind)
        target = index
        path = route
    }

    /// Heads for the nearest ready node of `kind`; idles when there's none.
    mutating func gatherNearest(_ kind: CampRules.NodeKind) {
        let route = CampRules.nearest(from: cell, passable: isPassable) { [self] spot in
            spot.neighbors.contains { neighbor in
                nodeAt[neighbor.index].map { nodes[$0].kind == kind && nodes[$0].isReady } ?? false
            }
        }
        stopGathering()
        guard let route else {
            task = .idle
            return
        }
        let spot = route.last ?? cell
        target = spot.neighbors.compactMap { nodeAt[$0.index] }.first { nodes[$0].kind == kind && nodes[$0].isReady }
        task = .gather(kind)
        path = route
    }

    mutating func goHome(resume: CampRules.NodeKind? = nil) {
        stopGathering()
        path = CampRules.path(from: cell, to: [CampRules.home], passable: isPassable) ?? []
        task = path.isEmpty ? .idle : .home(resume: resume)
    }

    @discardableResult
    mutating func upgrade(_ building: CampRules.Building) -> Bool {
        guard check(building) == .ready else { return false }
        let level = levels[building, default: 0]
        for (item, amount) in CampRules.cost(building, from: level) {
            storage[item, default: 0] -= amount
        }
        levels[building] = level + 1
        // A new tent or workbench may stand where the scout is or across his way.
        if !isPassable(cell) {
            moveTo(CampRules.home)
        }
        if path.contains(where: { !isPassable($0) }) {
            path = []
            task = .idle
        }
        relight()
        events.append(.upgraded(building))
        return true
    }

    /// Places a lantern on open ground, or picks up the one already there.
    @discardableResult
    mutating func toggleLantern(at cell: Cell) -> Bool {
        if let index = lanterns.firstIndex(of: cell) {
            lanterns.remove(at: index)
        } else if lanterns.count < lanternLimit, isPassable(cell) {
            lanterns.append(cell)
        } else {
            return false
        }
        relight()
        events.append(.lanternsChanged)
        return true
    }

    /// Debug: a store of `amount` of everything.
    mutating func fillStorage(_ amount: Int) {
        for item in CampRules.Item.allCases {
            storage[item] = amount
        }
    }

    /// Debug: jumps to nightfall.
    mutating func startNight() {
        clock = CampRules.dayLength
        spawnPending = true
    }

    // MARK: - Internals shared with the clock

    mutating func moveTo(_ spot: Cell) {
        cell = spot
        x = Double(spot.x)
        y = Double(spot.y)
        path = []
    }

    mutating func stopGathering() {
        target = nil
        progress = 0
    }

    mutating func setTask(_ newTask: Task) { task = newTask }

    mutating func advanceClock(_ dt: Double) { clock += dt }

    mutating func wrapDay() {
        clock -= CampRules.cycle
        day += 1
    }

    mutating func regrow(_ dt: Double) {
        for index in nodes.indices where nodes[index].regrow > 0 {
            nodes[index].regrow = max(0, nodes[index].regrow - dt)
        }
    }

    mutating func popStep() -> Cell? {
        path.isEmpty ? nil : path.removeFirst()
    }

    mutating func place(x newX: Double, y newY: Double) {
        x = newX
        y = newY
    }

    mutating func arrive(at spot: Cell) { cell = spot }

    mutating func addProgress(_ amount: Double) { progress += amount }

    /// Takes the target's yield into the backpack, as much as fits.
    mutating func harvestTarget() -> (CampRules.Item, Int)? {
        guard let target else { return nil }
        let node = nodes[target]
        let amount = min(node.kind.yield, capacity - carried)
        guard amount > 0 else { return nil }
        carrying[node.kind.item, default: 0] += amount
        nodes[target].regrow = node.kind.regrowTime
        progress = 0
        return (node.kind.item, amount)
    }

    mutating func deposit() {
        for (item, amount) in carrying where amount > 0 {
            storage[item, default: 0] += amount
        }
        carrying = [:]
    }

    /// Keeps the tent's share of what's carried; returns how much was lost.
    mutating func dropCarrying() -> Int {
        let before = carried
        let kept = CampRules.keptShare(tent: levels[.tent, default: 0])
        carrying = carrying.mapValues { Int(Double($0) * kept) }.filter { $0.value > 0 }
        return before - carried
    }

    private mutating func indexNodes() {
        nodeAt = Dictionary(nodes.enumerated().map { ($1.cell.index, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private mutating func relight() {
        lit = CampRules.litCells(campfire: levels[.campfire, default: 0], lanterns: lanterns)
    }
}
