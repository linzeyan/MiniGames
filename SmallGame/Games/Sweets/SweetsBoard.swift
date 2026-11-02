import Foundation

extension SweetsRules {
    /// The grid of sweets, plus the seeded RNG every refill and shuffle draws
    /// from — so a seed and the moves played fix a whole game. Full between
    /// moves; cells are only empty mid-resolution.
    struct Board {
        let columns: Int
        let rows: Int
        private(set) var grid: [Sweet?]
        var rng: SeededRandom
        /// Deals and refills draw kinds `0..<kinds`. The game raises it as
        /// the run goes on; sweets already on the board stay what they are.
        var kinds: Int
        /// Shuffles tried before giving up and dealing fresh sweets; only a
        /// board lopsided far past anything refills produce gets there.
        static let shuffleAttempts = 500

        /// A fresh 8×8 deal: no line made yet, at least one move.
        init(seed: UInt64, kinds: Int = SweetsRules.kinds(level: 1)) {
            columns = SweetsRules.columns
            rows = SweetsRules.rows
            grid = []
            rng = SeededRandom(seed: seed)
            self.kinds = kinds
            deal()
        }

        /// A given layout, `sweets` listed bottom row first (tests).
        init(columns: Int, rows: Int, sweets: [Sweet], seed: UInt64, kinds: Int = SweetsRules.kinds) {
            precondition(sweets.count == columns * rows, "layout must fill the board")
            self.columns = columns
            self.rows = rows
            grid = sweets
            rng = SeededRandom(seed: seed)
            self.kinds = kinds
        }

        subscript(cell: Cell) -> Sweet? {
            get { grid[cell.row * columns + cell.column] }
            set { grid[cell.row * columns + cell.column] = newValue }
        }

        var cells: [Cell] {
            (0..<rows).flatMap { row in (0..<columns).map { Cell($0, row) } }
        }

        var isFull: Bool { !grid.contains(nil) }

        func contains(_ cell: Cell) -> Bool {
            (0..<columns).contains(cell.column) && (0..<rows).contains(cell.row)
        }

        mutating func exchange(_ swap: Swap) {
            (self[swap.from], self[swap.to]) = (self[swap.to], self[swap.from])
        }

        /// A refill's kind, drawn from the board's own RNG.
        mutating func nextKind() -> Int {
            Int(rng.next() % UInt64(kinds))
        }

        // MARK: - Matching

        private struct Run {
            let kind: Int
            let axis: Axis
            let cells: [Cell]
        }

        /// Every match on the board. Lines of one kind that share a sweet
        /// form one match, so a sweet counts toward one match only, and the
        /// match earns the best special its shape allows: five in a line,
        /// then a corner (L or T), then four in a line.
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

        private static func reward(for runs: [Run]) -> Sweet? {
            let longest = runs.map(\.cells.count).max() ?? 0
            if longest >= 5 { return .bomb }
            if Set(runs.map(\.axis)).count > 1 { return .wrapped(runs[0].kind) }
            if longest == 4 { return .striped(runs[0].kind, runs[0].axis) }
            return nil
        }

        /// Straight lines of three or more of a kind along rows or columns.
        private func runs(along axis: Axis) -> [Run] {
            let (lines, length) = axis == .row ? (rows, columns) : (columns, rows)
            let cell = { (line: Int, step: Int) in axis == .row ? Cell(step, line) : Cell(line, step) }
            var runs: [Run] = []
            for line in 0..<lines {
                var start = 0
                while start < length {
                    let kind = self[cell(line, start)]?.kind
                    var end = start + 1
                    while end < length, kind != nil, self[cell(line, end)]?.kind == kind {
                        end += 1
                    }
                    if let kind, end - start >= 3 {
                        runs.append(Run(kind: kind, axis: axis, cells: (start..<end).map { cell(line, $0) }))
                    }
                    start = end
                }
            }
            return runs
        }

        /// Whether `cell` sits in a line of three or more of its kind.
        func hasLine(through cell: Cell) -> Bool {
            guard let kind = self[cell]?.kind else { return false }
            let reach = { (dx: Int, dy: Int) -> Int in
                var count = 0
                var next = Cell(cell.column + dx, cell.row + dy)
                while self.contains(next), self[next]?.kind == kind {
                    count += 1
                    next = Cell(next.column + dx, next.row + dy)
                }
                return count
            }
            return reach(-1, 0) + reach(1, 0) >= 2 || reach(0, -1) + reach(0, 1) >= 2
        }

        // MARK: - Moves

        /// A swap the player may make: neighbors that line up three, or a
        /// color bomb with anything, or two specials (they combo).
        func isValid(_ swap: Swap) -> Bool {
            guard contains(swap.from), contains(swap.to), swap.from.isNeighbor(of: swap.to),
                  let moved = self[swap.from], let other = self[swap.to] else { return false }
            if moved == .bomb || other == .bomb || (moved.isSpecial && other.isSpecial) {
                return true
            }
            var swapped = self
            swapped.exchange(swap)
            return swapped.hasLine(through: swap.from) || swapped.hasLine(through: swap.to)
        }

        /// Every valid swap, each pair once (rightward and upward).
        func validSwaps() -> [Swap] {
            cells.flatMap { cell in
                [Cell(cell.column + 1, cell.row), Cell(cell.column, cell.row + 1)]
                    .map { Swap(from: cell, to: $0) }
                    .filter(isValid)
            }
        }

        /// The swap the idle hint shows and the demo plays: the biggest
        /// immediate payoff — bombs, then special combos, then the largest
        /// match, ties to the lowest on the board.
        func hint() -> Swap? {
            var best: (swap: Swap, value: Int)?
            for swap in validSwaps() {
                let value = payoff(swap)
                if value > best?.value ?? 0 {
                    best = (swap, value)
                }
            }
            return best?.swap
        }

        private func payoff(_ swap: Swap) -> Int {
            guard let moved = self[swap.from], let other = self[swap.to] else { return 0 }
            if moved == .bomb || other == .bomb {
                return moved == other ? 300 : 200
            }
            if moved.isSpecial && other.isSpecial {
                return 150
            }
            var swapped = self
            swapped.exchange(swap)
            return swapped.findMatches()
                .filter { $0.cells.contains(swap.from) || $0.cells.contains(swap.to) }
                .reduce(0) { $0 + $1.cells.count + ($1.reward == nil ? 0 : 5) }
        }

        // MARK: - Dealing

        /// Fills the board so nothing lines up yet, and redeals until there's
        /// a move to make.
        private mutating func deal() {
            repeat {
                grid = Array(repeating: nil, count: columns * rows)
                for cell in cells {
                    let banned = bannedKinds(at: cell)
                    let allowed = (0..<kinds).filter { !banned.contains($0) }
                    self[cell] = .plain(allowed[Int(rng.next() % UInt64(allowed.count))])
                }
            } while validSwaps().isEmpty
        }

        /// Kinds that would complete a line with the two sweets to the left
        /// or the two below — the cells already filled, dealing bottom-up.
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

        /// Deals the same sweets again — each kind's count unchanged, specials
        /// kept — with no line made and at least one move.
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
            return cells.compactMap { cell in self[cell].map { Placement(cell: cell, sweet: $0) } }
        }

        /// One attempt: walks the cells taking the first sweet from a shuffled
        /// bag that doesn't complete a line. False if it paints itself into a
        /// corner, or ends with no move.
        private mutating func reshuffle(_ bag: [Sweet]) -> Bool {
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
            return !validSwaps().isEmpty
        }
    }
}
