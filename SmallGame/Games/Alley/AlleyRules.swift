import Foundation

enum AlleyRules {
    static let tick = 1.0 / 60
    static let catSpeed = 5.5
    static let startLives = 3
    static let maxLives = 5
    static let lifeEvery = 10_000
    static let fishScore = 10
    static let flakesScore = 50
    static let chaseScores = [200, 400, 800, 1600]
    static let snackScores = [100, 300, 500, 700, 1000, 2000, 3000, 5000]
    static let snackLife = 9.0
    static let readyTime = 2.0
    static let caughtTime = 1.6
    static let clearTime = 2.2
    static let returnRest = 1.0
    static let scaredSpeed = 0.5
    static let returnSpeed = 2.0
    static let leaveSpeed = 0.5
    static let catchDistance = 0.6
    static let lateTurn = 0.3

    typealias Direction = SwipeReader.Direction

    static let directions: [Direction] = [.up, .left, .down, .right]

    struct Cell: Hashable {
        let x: Int
        let y: Int
    }

    static func opposite(_ direction: Direction) -> Direction {
        switch direction {
        case .up: .down
        case .down: .up
        case .left: .right
        case .right: .left
        }
    }

    static func offset(_ direction: Direction) -> (dx: Int, dy: Int) {
        switch direction {
        case .up: (0, 1)
        case .down: (0, -1)
        case .left: (-1, 0)
        case .right: (1, 0)
        }
    }

    struct Tuning: Equatable {
        let dogSpeed: Double
        let frightTime: Double
        let patrolTime: Double
        let chaseTime: Double
        let releaseGap: Double
        let loops: Int

        init(level: Int) {
            dogSpeed = DifficultyCurve.value(at: level, from: 0.75, to: 1.05)
            frightTime = DifficultyCurve.value(at: level, from: 8, to: 1)
            patrolTime = DifficultyCurve.value(at: level, from: 7, to: 3)
            chaseTime = DifficultyCurve.value(at: level, from: 12, to: 30)
            releaseGap = DifficultyCurve.value(at: level, from: 6, to: 1)
            loops = Int(DifficultyCurve.value(at: level, from: 8, to: 0).rounded())
        }
    }

    struct Maze {
        static let width = 13
        static let height = 17
        static let tunnelRow = 7
        static let catStart = Cell(x: 6, y: 3)
        static let door = Cell(x: 6, y: 9)
        static let den = Cell(x: 6, y: 8)
        static let denCells = [Cell(x: 5, y: 8), den, Cell(x: 7, y: 8)]
        static let tunnelEnds = [Cell(x: 0, y: tunnelRow), Cell(x: width - 1, y: tunnelRow)]
        static let corners = [Cell(x: 1, y: 1), Cell(x: width - 2, y: 1),
                              Cell(x: 1, y: height - 2), Cell(x: width - 2, y: height - 2)]

        let level: Int
        let cells: [Cell]
        private let open: [Bool]
        private let distances: [Int16]

        init(level: Int, open: [Bool]) {
            self.level = level
            self.open = open
            cells = (0..<Self.height).flatMap { y in (0..<Self.width).map { Cell(x: $0, y: y) } }
                .filter { open[Self.index($0)] }
            distances = Self.allDistances(open)
        }

        static func contains(_ cell: Cell) -> Bool {
            (0..<width).contains(cell.x) && (0..<height).contains(cell.y)
        }

        static func index(_ cell: Cell) -> Int {
            cell.y * width + cell.x
        }

        static func neighbor(of cell: Cell, toward direction: Direction) -> Cell {
            let step = AlleyRules.offset(direction)
            var x = cell.x + step.dx
            if cell.y == tunnelRow {
                x = (x + width) % width
            }
            return Cell(x: x, y: cell.y + step.dy)
        }

        static func mirror(_ cell: Cell) -> Cell {
            Cell(x: width - 1 - cell.x, y: cell.y)
        }

        func isOpen(_ cell: Cell) -> Bool {
            Self.contains(cell) && open[Self.index(cell)]
        }

        func exits(from cell: Cell) -> [Direction] {
            AlleyRules.directions.filter { isOpen(Self.neighbor(of: cell, toward: $0)) }
        }

        var fishCells: [Cell] {
            let skipped = Set(Self.corners + Self.tunnelEnds + [Self.catStart])
            return cells.filter { !skipped.contains($0) }
        }

        func distance(_ from: Cell, _ to: Cell) -> Int {
            guard isOpen(from), isOpen(to) else { return .max }
            let value = distances[Self.index(from) * Self.width * Self.height + Self.index(to)]
            return value < 0 ? .max : Int(value)
        }

        private static func allDistances(_ open: [Bool]) -> [Int16] {
            let count = width * height
            var table = [Int16](repeating: -1, count: count * count)
            for start in 0..<count where open[start] {
                let row = start * count
                table[row + start] = 0
                var queue = [Cell(x: start % width, y: start / width)]
                var head = 0
                while head < queue.count {
                    let cell = queue[head]
                    head += 1
                    let here = table[row + index(cell)]
                    for direction in AlleyRules.directions {
                        let next = neighbor(of: cell, toward: direction)
                        guard contains(next), open[index(next)], table[row + index(next)] < 0 else { continue }
                        table[row + index(next)] = here + 1
                        queue.append(next)
                    }
                }
            }
            return table
        }

        // MARK: - Generation

        private struct Edge {
            let from: Int
            let to: Int?
            let tile: Cell
        }

        private static let nodeColumns = 3
        private static let nodeRows = (height - 1) / 2

        private static func nodeCell(_ node: Int) -> Cell {
            Cell(x: 2 * (node % nodeColumns) + 1, y: 2 * (node / nodeColumns) + 1)
        }

        private static let edges: [Edge] = {
            var edges: [Edge] = []
            for row in 0..<nodeRows {
                for column in 0..<nodeColumns - 1 {
                    let node = row * nodeColumns + column
                    edges.append(Edge(from: node, to: node + 1, tile: Cell(x: 2 * column + 2, y: 2 * row + 1)))
                }
                edges.append(Edge(from: row * nodeColumns + nodeColumns - 1, to: nil,
                                  tile: Cell(x: width / 2, y: 2 * row + 1)))
            }
            for row in 0..<nodeRows - 1 {
                for column in 0..<nodeColumns {
                    let tile = Cell(x: 2 * column + 1, y: 2 * row + 2)
                    guard !denCells.contains(tile) else { continue }
                    let node = row * nodeColumns + column
                    edges.append(Edge(from: node, to: node + nodeColumns, tile: tile))
                }
            }
            return edges
        }()

        static func generate(level: Int) -> Maze {
            var rng = SeededRandom(seed: UInt64(max(1, level)))
            var isOpen = [Bool](repeating: false, count: edges.count)
            var parent = Array(0..<nodeColumns * nodeRows)
            func root(_ node: Int) -> Int {
                var node = node
                while parent[node] != node {
                    node = parent[node]
                }
                return node
            }
            for index in shuffled(Array(edges.indices), using: &rng) {
                guard let to = edges[index].to else { continue }
                let (rootA, rootB) = (root(edges[index].from), root(to))
                if rootA != rootB {
                    parent[rootA] = rootB
                    isOpen[index] = true
                }
            }
            for index in edges.indices where [catStart.y, door.y].contains(edges[index].tile.y)
                && edges[index].to == nil {
                isOpen[index] = true
            }
            let closed = shuffled(edges.indices.filter { !isOpen[$0] }, using: &rng)
            for index in closed.prefix(Tuning(level: level).loops) {
                isOpen[index] = true
            }
            braid(&isOpen, using: &rng)
            var open = [Bool](repeating: false, count: width * height)
            var tiles = (0..<nodeColumns * nodeRows).map(nodeCell) + tunnelEnds
            tiles += edges.indices.filter { isOpen[$0] }.map { edges[$0].tile }
            for tile in tiles {
                open[index(tile)] = true
                open[index(mirror(tile))] = true
            }
            return Maze(level: level, open: open)
        }

        private static func braid(_ isOpen: inout [Bool], using rng: inout SeededRandom) {
            let tunnelNode = (tunnelRow / 2) * nodeColumns
            func touches(_ index: Int, _ node: Int) -> Bool {
                edges[index].from == node || edges[index].to == node
            }
            func degree(_ node: Int) -> Int {
                edges.indices.filter { isOpen[$0] && touches($0, node) }.count + (node == tunnelNode ? 1 : 0)
            }
            for node in shuffled(Array(0..<nodeColumns * nodeRows), using: &rng) where degree(node) < 2 {
                let candidates = edges.indices.filter { !isOpen[$0] && touches($0, node) }
                let other = { (index: Int) in edges[index].from == node ? edges[index].to : edges[index].from }
                let preferred = candidates.filter { other($0).map { degree($0) < 2 } ?? false }
                let pool = preferred.isEmpty ? candidates : preferred
                guard !pool.isEmpty else { continue }
                isOpen[pool[Int(rng.next() % UInt64(pool.count))]] = true
            }
        }
    }

    private static func shuffled<T>(_ items: [T], using rng: inout SeededRandom) -> [T] {
        var items = items
        for index in stride(from: items.count - 1, to: 0, by: -1) {
            items.swapAt(index, Int(rng.next() % UInt64(index + 1)))
        }
        return items
    }
}
