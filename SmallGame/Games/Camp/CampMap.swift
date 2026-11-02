import Foundation

nonisolated extension CampRules {
    /// A freshly generated map: terrain per cell (row-major) and its nodes.
    nonisolated struct Map: Equatable {
        var terrain: [Terrain]
        var nodes: [Node]
    }

    /// The camp clearing in the middle, a stream down the east side with two
    /// fords, a boulder field to the south-west where most of the stone is,
    /// and forest thickening toward the edges with fruit trees through it.
    /// Anything the scout couldn't walk up to is cleared away, so every node
    /// can be gathered.
    static func generate(seed: UInt64 = mapSeed) -> Map {
        var rng = SeededRandom(seed: seed)
        var terrain = Array(repeating: Terrain.grass, count: size * size)
        var kinds = [NodeKind?](repeating: nil, count: size * size)
        let fords = digStream(&terrain, rng: &rng)

        let quarry = Cell(x: 9, y: 9)
        for y in 0..<size {
            for x in 0..<size {
                let cell = Cell(x: x, y: y)
                guard terrain[cell.index] == .grass else { continue }
                let ring = cell.ring(from: center)
                // Leave the camp and the first fence ring open, and the
                // banks either side of each ford.
                guard ring > campRadius + 1, fords[y].map({ abs(x - $0) > 3 }) ?? true else { continue }
                let roll = rng.unit()
                if cell.distance(to: quarry) < 6.5 {
                    if roll < 0.18 {
                        terrain[cell.index] = .boulder
                    } else if roll < 0.42 {
                        kinds[cell.index] = .rock
                    }
                    continue
                }
                let forest = min(0.32, Double(ring - campRadius - 1) * 0.05)
                if roll < 0.035 && ring > campRadius + 2 {
                    kinds[cell.index] = .fruitTree
                } else if roll < 0.045 {
                    kinds[cell.index] = .rock
                } else if roll < 0.045 + forest {
                    kinds[cell.index] = .tree
                }
            }
        }

        carveWaysIn(terrain: terrain, kinds: &kinds)
        clearUnreachable(terrain: terrain, kinds: &kinds)
        let nodes = (0..<size * size).compactMap { index in
            kinds[index].map { Node(kind: $0, cell: Cell(x: index % size, y: index / size), regrow: 0) }
        }
        return Map(terrain: terrain, nodes: nodes)
    }

    /// The stream wanders down from the top edge, one or two cells wide;
    /// two rows are left dry as fords so the far bank stays reachable.
    /// Returns each ford's row and the stream's column there.
    private static func digStream(_ terrain: inout [Terrain], rng: inout SeededRandom) -> [Int: Int] {
        var streamX = 29
        var fords: [Int: Int] = [11: 0, 28: 0]
        for y in stride(from: size - 1, through: 0, by: -1) {
            let roll = rng.unit()
            streamX = min(max(streamX + (roll < 0.3 ? -1 : roll > 0.7 ? 1 : 0), 27), 33)
            guard fords[y] == nil else {
                fords[y] = streamX
                continue
            }
            terrain[Cell(x: streamX, y: y).index] = .water
            if rng.unit() < 0.45 {
                terrain[Cell(x: streamX + 1, y: y).index] = .water
            }
        }
        return fords
    }

    /// Opens a way into every patch of open ground the scout can't reach,
    /// felling the fewest trees and rocks on the way in; patches walled in
    /// by water and boulders alone stay as they are.
    private static func carveWaysIn(terrain: [Terrain], kinds: inout [NodeKind?]) {
        var hopeless = Set<Cell>()
        while true {
            let standing = kinds
            let open = { (cell: Cell) in terrain[cell.index] == .grass && standing[cell.index] == nil }
            let reached = reachable(from: home, passable: open)
            let cells = (0..<size * size).map { Cell(x: $0 % size, y: $0 / size) }
            guard let lost = cells.first(where: { open($0) && !reached.contains($0) && !hopeless.contains($0) }) else {
                return
            }
            guard let way = cheapestWay(from: lost, to: reached, terrain: terrain, kinds: kinds) else {
                hopeless.formUnion(self.reachable(from: lost, passable: open))
                continue
            }
            for cell in way {
                kinds[cell.index] = nil
            }
        }
    }

    /// The nodes to clear between `start` and `goal` ground, as few as can
    /// be: Dijkstra over grass where a node costs 1 and open ground 0.
    private static func cheapestWay(from start: Cell, to goal: Set<Cell>, terrain: [Terrain],
                                    kinds: [NodeKind?]) -> [Cell]? {
        var cost = [Int](repeating: .max, count: size * size)
        var came = [Int](repeating: -1, count: size * size)
        var open = MinHeap()
        cost[start.index] = 0
        open.push(0, start.index)
        while let current = open.pop() {
            let cell = Cell(x: current % size, y: current / size)
            if goal.contains(cell) {
                return trace(came, from: current, to: start.index).filter { kinds[$0.index] != nil }
            }
            for next in cell.neighbors where next.isOnMap && terrain[next.index] == .grass {
                let step = cost[current] + (kinds[next.index] == nil ? 0 : 1)
                guard step < cost[next.index] else { continue }
                cost[next.index] = step
                came[next.index] = current
                open.push(step, next.index)
            }
        }
        return nil
    }

    /// Drops every node with no walkable cell beside it that the scout can
    /// reach from camp. Its cell becomes grass the scout still can't reach —
    /// a clearing in the woods, not a way in — so one pass is enough.
    private static func clearUnreachable(terrain: [Terrain], kinds: inout [NodeKind?]) {
        let reached = reachable(from: home) { terrain[$0.index] == .grass && kinds[$0.index] == nil }
        for index in 0..<size * size where kinds[index] != nil
            && !Cell(x: index % size, y: index / size).neighbors.contains(where: reached.contains) {
            kinds[index] = nil
        }
    }

    /// Every cell a walker starting at `start` can get to.
    static func reachable(from start: Cell, passable: (Cell) -> Bool) -> Set<Cell> {
        var reached = Set<Cell>([start])
        var frontier = [start]
        while let cell = frontier.popLast() {
            for next in cell.neighbors where next.isOnMap && !reached.contains(next) && passable(next) {
                reached.insert(next)
                frontier.append(next)
            }
        }
        return reached
    }

    // MARK: - Path finding

    /// Shortest four-way path from `start` to any of `goals`, not counting
    /// `start`; empty when already there, nil when no path exists.
    static func path(from start: Cell, to goals: Set<Cell>, passable: (Cell) -> Bool) -> [Cell]? {
        guard !goals.isEmpty else { return nil }
        if goals.contains(start) { return [] }
        let targets = goals.filter { $0.isOnMap && passable($0) }
        guard !targets.isEmpty else { return nil }
        let estimate = { (cell: Cell) in targets.map { abs($0.x - cell.x) + abs($0.y - cell.y) }.min() ?? 0 }
        var cost = [Int](repeating: .max, count: size * size)
        var came = [Int](repeating: -1, count: size * size)
        var open = MinHeap()
        cost[start.index] = 0
        open.push(estimate(start), start.index)
        while let current = open.pop() {
            let cell = Cell(x: current % size, y: current / size)
            if targets.contains(cell) {
                return trace(came, from: current, to: start.index)
            }
            for next in cell.neighbors where next.isOnMap && passable(next) {
                let step = cost[current] + 1
                guard step < cost[next.index] else { continue }
                cost[next.index] = step
                came[next.index] = current
                open.push(step + estimate(next), next.index)
            }
        }
        return nil
    }

    /// Breadth-first from `start` to the nearest passable cell `isGoal`
    /// accepts: "the closest tree" by walking distance, not as the crow flies.
    static func nearest(from start: Cell, passable: (Cell) -> Bool, isGoal: (Cell) -> Bool) -> [Cell]? {
        if isGoal(start) { return [] }
        var came = [Int](repeating: -1, count: size * size)
        came[start.index] = start.index
        var queue = [start.index]
        var head = 0
        while head < queue.count {
            let current = queue[head]
            head += 1
            let cell = Cell(x: current % size, y: current / size)
            for next in cell.neighbors where next.isOnMap && came[next.index] < 0 && passable(next) {
                came[next.index] = current
                if isGoal(next) {
                    return trace(came, from: next.index, to: start.index)
                }
                queue.append(next.index)
            }
        }
        return nil
    }

    private static func trace(_ came: [Int], from end: Int, to start: Int) -> [Cell] {
        var path: [Cell] = []
        var index = end
        while index != start {
            path.append(Cell(x: index % size, y: index / size))
            index = came[index]
        }
        return path.reversed()
    }
}

/// Binary heap of (priority, cell index) for A*.
nonisolated private struct MinHeap {
    private var items: [(Int, Int)] = []

    mutating func push(_ priority: Int, _ value: Int) {
        items.append((priority, value))
        var child = items.count - 1
        while child > 0 {
            let parent = (child - 1) / 2
            guard items[child].0 < items[parent].0 else { break }
            items.swapAt(child, parent)
            child = parent
        }
    }

    mutating func pop() -> Int? {
        guard !items.isEmpty else { return nil }
        let top = items[0].1
        let last = items.removeLast()
        guard !items.isEmpty else { return top }
        items[0] = last
        var parent = 0
        while true {
            let left = 2 * parent + 1, right = left + 1
            var smallest = parent
            if left < items.count, items[left].0 < items[smallest].0 { smallest = left }
            if right < items.count, items[right].0 < items[smallest].0 { smallest = right }
            guard smallest != parent else { return top }
            items.swapAt(parent, smallest)
            parent = smallest
        }
    }
}
