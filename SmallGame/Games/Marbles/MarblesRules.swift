import Foundation

/// Marble Pyramid's rules: strings of glass marbles, fill a flat tray of
/// dimples or stack into a pyramid. The boards grow after the first levels
/// and take more strings. Marbles touch at 60° (`Lattice.triangular`) or on
/// a square grid (`Lattice.square`, see `MarblesLattice.swift`).
///
/// At 60° both boards live in one integer lattice. A point is four
/// coordinates; neighbors differ by +1 in one coordinate and −1 in another.
/// The flat tray uses the first three (summing to 0, the triangular
/// lattice), the pyramid all four (each ≥ 0, summing to 4: a tetrahedron of
/// balls, face-centered cubic packing). Turning and flipping a piece is
/// permuting and negating coordinates.
nonisolated enum MarblesRules {
    enum Mode: String, CaseIterable, Codable, Sendable {
        case flat, pyramid

        var dimensions: Int { self == .flat ? 3 : 4 }
    }

    struct Point: Hashable, Comparable, Sendable {
        var c0: Int, c1: Int, c2: Int, c3: Int

        /// In the pyramid `c3` is the layer, 0 on the floor.
        init(_ c0: Int, _ c1: Int, _ c2: Int, _ c3: Int = 0) {
            self.c0 = c0
            self.c1 = c1
            self.c2 = c2
            self.c3 = c3
        }

        /// A point of the flat tray's axial grid: `x` along a row, `y` up the rows.
        static func axial(_ x: Int, _ y: Int) -> Point { Point(x, y, -x - y) }

        subscript(_ axis: Int) -> Int {
            switch axis {
            case 0: c0
            case 1: c1
            case 2: c2
            default: c3
            }
        }

        static func + (lhs: Point, rhs: Point) -> Point {
            Point(lhs.c0 + rhs.c0, lhs.c1 + rhs.c1, lhs.c2 + rhs.c2, lhs.c3 + rhs.c3)
        }

        static func - (lhs: Point, rhs: Point) -> Point {
            Point(lhs.c0 - rhs.c0, lhs.c1 - rhs.c1, lhs.c2 - rhs.c2, lhs.c3 - rhs.c3)
        }

        static func < (lhs: Point, rhs: Point) -> Bool {
            (lhs.c0, lhs.c1, lhs.c2, lhs.c3) < (rhs.c0, rhs.c1, rhs.c2, rhs.c3)
        }

        func isNeighbor(of other: Point, in lattice: Lattice) -> Bool {
            let delta = [c0 - other.c0, c1 - other.c1, c2 - other.c2, c3 - other.c3]
            if lattice == .square {
                return delta[2] == 0 && delta[0] * delta[0] + delta[1] * delta[1] + 2 * delta[3] * delta[3] == 4
            }
            return delta.filter { $0 == 1 }.count == 1 && delta.filter { $0 == -1 }.count == 1
                && delta.filter { $0 == 0 }.count == 2
        }
    }

    /// A piece's balls as points of the flat grid.
    typealias Shape = [Point]

    struct Board: Sendable, Equatable {
        let mode: Mode
        let lattice: Lattice
        let cells: [Point]
        let index: [Point: Int]
        /// Every way each of the lattice's pieces sits on the board, as sorted cell indices.
        let placements: [[[Int]]]

        init(mode: Mode, lattice: Lattice, cells: [Point]) {
            self.mode = mode
            self.lattice = lattice
            self.cells = cells
            let index = Dictionary(uniqueKeysWithValues: cells.enumerated().map { ($1, $0) })
            self.index = index
            placements = shapes(lattice).map {
                MarblesRules.placements(of: $0, mode: mode, lattice: lattice, cells: cells, index: index)
            }
        }

        var count: Int { cells.count }

        static func == (lhs: Board, rhs: Board) -> Bool {
            lhs.mode == rhs.mode && lhs.lattice == rhs.lattice && lhs.cells == rhs.cells
        }
    }

    // MARK: - Pieces

    /// The first seven were picked by `tools/marbles_search.swift` (hill
    /// climbing over every 4–6-ball piece): the first boards have 1068 flat
    /// and 4632 pyramid fillings with them. The six after them come in on the
    /// larger boards. Written out here so levels never shift.
    static let triangularShapes: [Shape] = [
        [.axial(0, 0), .axial(0, 1), .axial(0, 2), .axial(1, 0)],
        [.axial(0, 0), .axial(0, 1), .axial(0, 2), .axial(1, -1)],
        [.axial(0, 0), .axial(0, 1), .axial(1, -2), .axial(1, -1), .axial(2, -2)],
        [.axial(0, 0), .axial(0, 1), .axial(0, 2), .axial(1, -1), .axial(1, 0)],
        [.axial(0, 0), .axial(0, 1), .axial(0, 2), .axial(1, 0), .axial(1, 1)],
        [.axial(0, 0), .axial(0, 1), .axial(0, 2), .axial(0, 3), .axial(1, 0), .axial(1, 1)],
        [.axial(0, 0), .axial(0, 1), .axial(0, 2), .axial(1, -1), .axial(1, 0), .axial(2, -1)],
        [.axial(0, 0), .axial(0, 1), .axial(0, 2), .axial(1, -1), .axial(1, 1)],
        [.axial(0, 0), .axial(0, 1), .axial(0, 3), .axial(1, 1), .axial(1, 2)],
        [.axial(0, 0), .axial(0, 1), .axial(0, 2), .axial(1, -1), .axial(2, -1)],
        [.axial(0, 0), .axial(0, 1), .axial(0, 2), .axial(1, -1), .axial(1, 1), .axial(2, -1)],
        [.axial(0, 0), .axial(0, 1), .axial(0, 2), .axial(1, 0), .axial(2, -1), .axial(3, -1)],
        [.axial(0, 0), .axial(0, 1), .axial(1, -2), .axial(1, -1), .axial(1, 1), .axial(2, 0)]
    ]

    /// The 60° pieces of the first boards; the 90° levels draw theirs on every board.
    static let firstSet = Array(0..<7)

    /// Sorted, shifted so its smallest point is the origin: equal shapes
    /// compare equal however they were turned.
    static func normalized(_ shape: Shape) -> Shape {
        let sorted = shape.sorted()
        guard let origin = sorted.first else { return [] }
        return sorted.map { $0 - origin }
    }

    /// Every distinct way to turn and flip `shape` on `mode`'s board, the
    /// shape's own (normalized) first. At 60° the flat tray has 12 at most;
    /// in the pyramid a flat piece can lie in any of four plane directions.
    static func orientations(of shape: Shape, in mode: Mode, lattice: Lattice) -> [Shape] {
        if lattice == .square { return squareOrientations(of: shape, in: mode) }
        var seen = Set<Shape>()
        var result: [Shape] = []
        for order in permutations(Array(0..<mode.dimensions)) {
            for sign in [1, -1] {
                let turned = normalized(shape.map { point in
                    let axes = order.map { sign * point[$0] } + [0, 0, 0]
                    return Point(axes[0], axes[1], axes[2], axes[3])
                })
                if seen.insert(turned).inserted { result.append(turned) }
            }
        }
        return result
    }

    /// A flat shape turned clockwise as seen on screen (60°, or 90° on the
    /// square grid), balls in the same order.
    static func turned(_ shape: Shape, in lattice: Lattice) -> Shape {
        lattice == .square ? shape.map { Point($0.c1, -$0.c0, 0, 0) } : shape.map { Point(-$0.c2, -$0.c0, -$0.c1, 0) }
    }

    /// A flat shape flipped over, balls in the same order.
    static func flipped(_ shape: Shape, in lattice: Lattice) -> Shape {
        lattice == .square ? shape.map { Point(-$0.c0, $0.c1, 0, 0) } : shape.map { Point($0.c1, $0.c0, $0.c2, 0) }
    }

    /// The cells of flat `board` that `shape` covers with its ball `held` on
    /// `cell`, or nil when a ball would leave the tray.
    static func cells(of shape: Shape, holding held: Int, on cell: Int, in board: Board) -> [Int]? {
        guard shape.indices.contains(held), board.cells.indices.contains(cell) else { return nil }
        let shift = board.cells[cell] - shape[held]
        var cells: [Int] = []
        for point in shape {
            guard let index = board.index[point + shift] else { return nil }
            cells.append(index)
        }
        return cells
    }

    private static func permutations(_ items: [Int]) -> [[Int]] {
        guard items.count > 1 else { return [items] }
        return items.indices.flatMap { index in
            var rest = items
            let head = rest.remove(at: index)
            return permutations(rest).map { [head] + $0 }
        }
    }

    /// Every way `shape` sits on `board`, as sorted cell indices.
    static func placements(of shape: Shape, on board: Board) -> [[Int]] {
        placements(of: shape, mode: board.mode, lattice: board.lattice, cells: board.cells, index: board.index)
    }

    private static func placements(of shape: Shape, mode: Mode, lattice: Lattice, cells: [Point],
                                   index: [Point: Int]) -> [[Int]] {
        orientations(of: shape, in: mode, lattice: lattice).flatMap { turned in
            cells.compactMap { anchor -> [Int]? in
                var covered: [Int] = []
                for offset in turned {
                    guard let cell = index[anchor + offset] else { return nil }
                    covered.append(cell)
                }
                return covered.sorted()
            }
        }
    }

    // MARK: - Filling

    /// One way to finish a board: piece → cells.
    typealias Filling = [Int: [Int]]

    /// How far a search goes: counting stops at `limit`, the first `keep`
    /// fillings come back; the search gives up after `steps` rows tried.
    struct Counting: Sendable {
        var limit: Int
        var keep: Int
        var steps = Int.max

        static let first = Counting(limit: 1, keep: 1)
    }

    /// Fills the `free` cells of `board` with each piece of `pieces` (piece →
    /// its placements) exactly once. With `rng`, rows are shuffled first, so
    /// the first filling found is a random one.
    static func fill(_ board: Board, free: [Bool], pieces: [Int: [[Int]]], counting: Counting,
                     using rng: inout SeededRandom?) -> (count: Int, fillings: [Filling]) {
        var column = [Int](repeating: -1, count: board.count)
        var columns = 0
        for cell in 0..<board.count where free[cell] {
            column[cell] = columns
            columns += 1
        }
        let freeCount = columns
        let order = pieces.keys.sorted()
        let needed = order.reduce(0) { $0 + (pieces[$1]?.first?.count ?? 0) }
        guard needed == freeCount else { return (0, []) }
        var rows: [(piece: Int, cells: [Int])] = []
        for piece in order {
            for cells in pieces[piece] ?? [] where cells.allSatisfy({ free[$0] }) {
                rows.append((piece, cells))
            }
        }
        if var generator = rng {
            shuffle(&rows, using: &generator)
            rng = generator
        }
        let pieceColumn = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, freeCount + $0) })
        var cover = ExactCover(columns: freeCount + order.count,
                               rows: rows.map { row in row.cells.map { column[$0] } + [pieceColumn[row.piece] ?? 0] })
        let found = cover.solve(limit: counting.limit, keep: counting.keep, steps: counting.steps)
        let fillings = found.solutions.map { solution in
            Dictionary(uniqueKeysWithValues: solution.map { (rows[$0].piece, rows[$0].cells) })
        }
        return (found.count, fillings)
    }

    /// `fill` with built-in pieces.
    static func fill(_ board: Board, free: [Bool], pieces: [Int], counting: Counting,
                     using rng: inout SeededRandom?) -> (count: Int, fillings: [Filling]) {
        let table = Dictionary(uniqueKeysWithValues: pieces.map { ($0, board.placements[$0]) })
        return fill(board, free: free, pieces: table, counting: counting, using: &rng)
    }

    /// Fisher–Yates with our own generator: the standard library's shuffle
    /// may change between Swift versions, and every level would change with it.
    static func shuffle<Element>(_ items: inout [Element], using rng: inout SeededRandom) {
        guard items.count > 1 else { return }
        for index in stride(from: items.count - 1, to: 0, by: -1) {
            let other = Int(rng.next() % UInt64(index + 1))
            items.swapAt(index, other)
        }
    }
}

/// Knuth's Algorithm X on dancing links: which rows cover every column
/// exactly once. Columns are numbered from 0; node 0 is the root and
/// column `k`'s header is node `k + 1`.
nonisolated struct ExactCover {
    private var left: [Int] = []
    private var right: [Int] = []
    private var up: [Int] = []
    private var down: [Int] = []
    private var header: [Int] = []
    private var rowOf: [Int] = []
    private var size: [Int]

    init(columns: Int, rows: [[Int]]) {
        let headers = columns + 1
        size = [Int](repeating: 0, count: headers)
        for node in 0..<headers {
            left.append((node + headers - 1) % headers)
            right.append((node + 1) % headers)
            up.append(node)
            down.append(node)
            header.append(node)
            rowOf.append(-1)
        }
        for (row, cols) in rows.enumerated() {
            var first = -1
            for col in cols {
                let node = up.count
                let top = col + 1
                header.append(top)
                rowOf.append(row)
                up.append(up[top])
                down.append(top)
                down[up[top]] = node
                up[top] = node
                size[top] += 1
                if first < 0 {
                    first = node
                    left.append(node)
                    right.append(node)
                } else {
                    left.append(left[first])
                    right.append(first)
                    right[left[first]] = node
                    left[first] = node
                }
            }
        }
    }

    private var stepsLeft = Int.max

    /// Counts exact covers up to `limit`, keeping the first `keep` (as row
    /// numbers); stops early after `steps` rows tried.
    mutating func solve(limit: Int, keep: Int, steps: Int = .max) -> (count: Int, solutions: [[Int]]) {
        var partial: [Int] = []
        var count = 0
        var kept: [[Int]] = []
        stepsLeft = steps
        search(&partial, &count, &kept, limit: limit, keep: keep)
        return (count, kept)
    }

    private mutating func search(_ partial: inout [Int], _ count: inout Int, _ kept: inout [[Int]],
                                 limit: Int, keep: Int) {
        if right[0] == 0 {
            count += 1
            if kept.count < keep { kept.append(partial.map { rowOf[$0] }) }
            return
        }
        var best = right[0]
        var col = right[best]
        while col != 0 {
            if size[col] < size[best] { best = col }
            col = right[col]
        }
        guard size[best] > 0 else { return }
        cover(best)
        var row = down[best]
        while row != best, count < limit, stepsLeft > 0 {
            stepsLeft -= 1
            partial.append(row)
            var node = right[row]
            while node != row {
                cover(header[node])
                node = right[node]
            }
            search(&partial, &count, &kept, limit: limit, keep: keep)
            node = left[row]
            while node != row {
                uncover(header[node])
                node = left[node]
            }
            partial.removeLast()
            row = down[row]
        }
        uncover(best)
    }

    private mutating func cover(_ col: Int) {
        right[left[col]] = right[col]
        left[right[col]] = left[col]
        var row = down[col]
        while row != col {
            var node = right[row]
            while node != row {
                down[up[node]] = down[node]
                up[down[node]] = up[node]
                size[header[node]] -= 1
                node = right[node]
            }
            row = down[row]
        }
    }

    private mutating func uncover(_ col: Int) {
        var row = up[col]
        while row != col {
            var node = left[row]
            while node != row {
                size[header[node]] += 1
                down[up[node]] = node
                up[down[node]] = node
                node = left[node]
            }
            row = up[row]
        }
        right[left[col]] = col
        left[right[col]] = col
    }
}
