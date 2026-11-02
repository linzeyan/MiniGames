import Foundation

extension FloodRules {
    /// The grid of tiles, plus the seeded RNG every refill, mark and shuffle
    /// draws from — so a seed and the moves played fix a whole run. Full
    /// between moves; cells are only empty mid-resolution.
    struct Board {
        let columns: Int
        let rows: Int
        /// Bottom row first, then left to right. Kept, not rebuilt per call:
        /// the bot and the numbers test walk it thousands of times a run.
        let cells: [Cell]
        private(set) var grid: [Tile?]
        var rng: SeededRandom
        /// Shuffles tried before giving up and dealing fresh tiles; only a
        /// board lopsided far past anything refills produce gets there.
        static let shuffleAttempts = 500

        /// A fresh 7×8 deal: no line made yet, at least one move, and the
        /// first floor's stairs already in sight.
        init(seed: UInt64) {
            columns = FloodRules.columns
            rows = FloodRules.rows
            cells = Self.cells(columns: columns, rows: rows)
            grid = []
            rng = SeededRandom(seed: seed)
            deal()
            markOpeningStairs()
        }

        /// A given layout, `tiles` listed bottom row first (tests).
        init(columns: Int, rows: Int, tiles: [Tile], seed: UInt64) {
            precondition(tiles.count == columns * rows, "layout must fill the board")
            self.columns = columns
            self.rows = rows
            cells = Self.cells(columns: columns, rows: rows)
            grid = tiles
            rng = SeededRandom(seed: seed)
        }

        subscript(cell: Cell) -> Tile? {
            get { grid[cell.row * columns + cell.column] }
            set { grid[cell.row * columns + cell.column] = newValue }
        }

        private static func cells(columns: Int, rows: Int) -> [Cell] {
            (0..<rows).flatMap { row in (0..<columns).map { Cell($0, row) } }
        }

        var isFull: Bool { !grid.contains(nil) }

        func contains(_ cell: Cell) -> Bool {
            (0..<columns).contains(cell.column) && (0..<rows).contains(cell.row)
        }

        mutating func exchange(_ swap: Swap) {
            (self[swap.from], self[swap.to]) = (self[swap.to], self[swap.from])
        }

        /// A new tile's mark, drawn from the board's own RNG.
        mutating func nextMark() -> Mark? {
            let roll = rng.unit()
            if roll < FloodRules.stairsChance { return .stairs }
            if roll < FloodRules.stairsChance + FloodRules.bucketChance { return .bucket }
            return nil
        }

        /// A refill: any kind, maybe a mark.
        mutating func nextTile() -> Tile {
            let kind = Int(rng.next() % UInt64(FloodRules.kinds))
            return .plain(kind, nextMark())
        }

        // MARK: - Matching

        private struct Run {
            let kind: Int
            let axis: Axis
            let cells: [Cell]
        }

        /// Every match on the board. Lines of one kind that share a tile form
        /// one match, and the match earns the best special its shape allows:
        /// five in a line, then a corner (L or T), then four in a line.
        func findMatches() -> [Match] {
            var groups: [(cells: Set<Cell>, runs: [Run])] = []
            for run in runs(along: .row) + runs(along: .column) {
                var merged = (cells: Set(run.cells), runs: [run])
                for index in groups.indices.reversed() where !groups[index].cells.isDisjoint(with: merged.cells) {
                    merged.cells.formUnion(groups[index].cells)
                    merged.runs += groups[index].runs
                    groups.remove(at: index)
                }
                groups.append(merged)
            }
            return groups
                .map { Match(kind: $0.runs[0].kind, cells: $0.cells, reward: Self.reward(for: $0.runs)) }
                .sorted { ($0.cells.min() ?? Cell(0, 0)) < ($1.cells.min() ?? Cell(0, 0)) }
        }

        private static func reward(for runs: [Run]) -> Special? {
            let longest = runs.max { $0.cells.count < $1.cells.count }
            guard let longest else { return nil }
            if longest.cells.count >= 5 { return .pump }
            if Set(runs.map(\.axis)).count > 1 { return .sandbag }
            if longest.cells.count == 4 { return .flashlight(longest.axis) }
            return nil
        }

        /// Straight lines of three or more of a kind along rows or columns.
        /// Index arithmetic over the kinds rather than `Cell` lookups: the
        /// bot asks this of every swap it weighs.
        private func runs(along axis: Axis) -> [Run] {
            let kinds = grid.map { $0?.kind }
            let (lines, length) = axis == .row ? (rows, columns) : (columns, rows)
            let (lineStride, stepStride) = axis == .row ? (columns, 1) : (1, columns)
            var runs: [Run] = []
            for line in 0..<lines {
                var start = 0
                while start < length {
                    let kind = kinds[line * lineStride + start * stepStride]
                    var end = start + 1
                    while end < length, kind != nil, kinds[line * lineStride + end * stepStride] == kind {
                        end += 1
                    }
                    if let kind, end - start >= 3 {
                        let cells = (start..<end).map { cells[line * lineStride + $0 * stepStride] }
                        runs.append(Run(kind: kind, axis: axis, cells: cells))
                    }
                    start = end
                }
            }
            return runs
        }

        // MARK: - Moves

        /// A swap the player may make: neighbors that line up three, or a
        /// pump with anything, or two specials (each goes off on its own).
        func isValid(_ swap: Swap) -> Bool {
            guard contains(swap.from), contains(swap.to), swap.from.isNeighbor(of: swap.to),
                  let moved = self[swap.from], let other = self[swap.to] else { return false }
            if moved.special == .pump || other.special == .pump || (moved.special != nil && other.special != nil) {
                return true
            }
            return lines(through: swap.to, kind: moved.kind, after: swap)
                || lines(through: swap.from, kind: other.kind, after: swap)
        }

        /// Whether `kind`, set on `cell` by `swap`, sits in a line of three.
        /// Reads the swapped board without building it: the demo and the
        /// numbers test ask this about every pair after every move.
        private func lines(through cell: Cell, kind: Int?, after swap: Swap) -> Bool {
            guard let kind else { return false }
            let kindAt = { (other: Cell) -> Int? in
                if other == swap.from { return self[swap.to]?.kind }
                if other == swap.to { return self[swap.from]?.kind }
                return self[other]?.kind
            }
            let reach = { (dx: Int, dy: Int) -> Int in
                var count = 0
                var next = Cell(cell.column + dx, cell.row + dy)
                while self.contains(next), kindAt(next) == kind {
                    count += 1
                    next = Cell(next.column + dx, next.row + dy)
                }
                return count
            }
            return reach(-1, 0) + reach(1, 0) >= 2 || reach(0, -1) + reach(0, 1) >= 2
        }

        /// Every valid swap, each pair once (rightward and upward).
        func validSwaps() -> [Swap] {
            var swaps: [Swap] = []
            for cell in cells {
                for swap in [Swap(from: cell, to: Cell(cell.column + 1, cell.row)),
                             Swap(from: cell, to: Cell(cell.column, cell.row + 1))] where isValid(swap) {
                    swaps.append(swap)
                }
            }
            return swaps
        }

        /// Whether any swap is valid; stops at the first.
        var hasMove: Bool {
            cells.contains { cell in
                isValid(Swap(from: cell, to: Cell(cell.column + 1, cell.row)))
                    || isValid(Swap(from: cell, to: Cell(cell.column, cell.row + 1)))
            }
        }

        // MARK: - Dealing

        /// Fills the board so nothing lines up yet, and redeals until there's
        /// a move to make. Dealt tiles carry marks like refills do, so the
        /// first floor has stairs in sight.
        private mutating func deal() {
            repeat {
                grid = Array(repeating: nil, count: columns * rows)
                for cell in cells {
                    self[cell] = .plain(allowedKind(at: cell), nextMark())
                }
            } while !hasMove
        }

        /// Tops the deal up to the stairs floor 1 asks for. At the marks'
        /// own rate one bot run in seven drowned on floor 1 before a third
        /// stair ever fell; this way the first floor teaches the stairs.
        private mutating func markOpeningStairs() {
            let needed = FloodRules.stairsNeeded(floor: 1)
            var unmarked = cells.filter { self[$0]?.mark == nil }
            var missing = needed - cells.filter { self[$0]?.mark == .stairs }.count
            while missing > 0, !unmarked.isEmpty {
                let cell = unmarked.remove(at: Int(rng.next() % UInt64(unmarked.count)))
                if let kind = self[cell]?.kind {
                    self[cell] = .plain(kind, .stairs)
                }
                missing -= 1
            }
        }

        /// A kind for `cell` that completes no line with the two tiles to its
        /// left or the two below — the cells already filled, dealing bottom-up.
        private mutating func allowedKind(at cell: Cell) -> Int {
            let banned = bannedKinds(at: cell)
            let allowed = (0..<FloodRules.kinds).filter { !banned.contains($0) }
            return allowed[Int(rng.next() % UInt64(allowed.count))]
        }

        private func bannedKinds(at cell: Cell) -> Set<Int> {
            var banned: Set<Int> = []
            for (dx, dy) in [(-1, 0), (0, -1)] {
                let near = Cell(cell.column + dx, cell.row + dy)
                let far = Cell(cell.column + 2 * dx, cell.row + 2 * dy)
                if contains(far), let kind = self[near]?.kind, self[far]?.kind == kind {
                    banned.insert(kind)
                }
            }
            return banned
        }

        /// Deals the same tiles again — each kind's count, every special and
        /// mark kept — with no line made and at least one move.
        mutating func shuffle() -> [Placement] {
            let bag = grid.compactMap { $0 }
            var attempts = 1
            while !reshuffle(bag) {
                attempts += 1
                if attempts > Self.shuffleAttempts {
                    deal()
                    break
                }
            }
            return cells.compactMap { cell in self[cell].map { Placement(cell: cell, tile: $0) } }
        }

        /// One attempt: walks the cells taking the first tile from a shuffled
        /// bag that doesn't complete a line. False if it paints itself into a
        /// corner, or ends with no move.
        private mutating func reshuffle(_ bag: [Tile]) -> Bool {
            var pool = bag
            for index in stride(from: pool.count - 1, to: 0, by: -1) {
                pool.swapAt(index, Int(rng.next() % UInt64(index + 1)))
            }
            grid = Array(repeating: nil, count: columns * rows)
            for cell in cells {
                let banned = bannedKinds(at: cell)
                guard let pick = pool.firstIndex(where: { $0.kind.map { !banned.contains($0) } ?? true }) else {
                    return false
                }
                self[cell] = pool.remove(at: pick)
            }
            return hasMove
        }

        // MARK: - Climbing

        /// A floor up: every tile moves down one row, the bottom row is lost
        /// to the water, and a new top row is dealt that lines nothing up —
        /// the rest of the board already doesn't, and moving it all together
        /// can't change that.
        mutating func climb() -> (lost: [Placement], row: [Placement]) {
            let lost = (0..<columns).compactMap { column in
                self[Cell(column, 0)].map { Placement(cell: Cell(column, 0), tile: $0) }
            }
            for row in 1..<rows {
                for column in 0..<columns {
                    self[Cell(column, row - 1)] = self[Cell(column, row)]
                }
            }
            var dealt: [Placement] = []
            for column in 0..<columns {
                let cell = Cell(column, rows - 1)
                let tile = Tile.plain(allowedKind(at: cell), nextMark())
                self[cell] = tile
                dealt.append(Placement(cell: cell, tile: tile))
            }
            return (lost, dealt)
        }
    }
}
