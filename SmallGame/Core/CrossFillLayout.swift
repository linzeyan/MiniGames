extension CrossFillRules {
    /// A board under construction: entries placed one at a time on a scratch
    /// grid, each crossing at least one already down. Only crossings share
    /// cells: an entry never runs on from another's end or lies alongside one,
    /// so every run of two or more cells is a placed entry — the board never
    /// spells an accidental word.
    struct Layout {
        /// Entries with a place to go weighed per step; the most crossings win.
        /// At most `Spec.scanLimit` are tried, so a full board gives up quickly.
        static let lookahead = 12

        private struct Placement {
            let entry: Int
            let column: Int
            let row: Int
            let axis: Axis
        }

        /// Room for the first entry plus a whole board either way of it.
        private let side: Int
        /// Character code per scratch cell, -1 when empty.
        private var grid: [Int]
        private var across: [Bool]
        private var down: [Bool]
        /// Scratch cells holding each code, where a new entry could cross.
        private var cellsByCode: [Int: [Int]] = [:]
        /// By code: on the board at all. Most of a big pool shares no
        /// character with the board, and ruling those out before the
        /// placement search keeps a debug build's whole-pool scan quick.
        private var isOnBoard: [Bool]
        private var placed: [Placement] = []
        private var longs = 0
        private(set) var crossings = 0
        private var minColumn = Int.max, maxColumn = Int.min, minRow = Int.max, maxRow = Int.min

        var count: Int { placed.count }
        private var area: Int { (maxColumn - minColumn + 1) * (maxRow - minRow + 1) }

        /// Starts from a random entry of `pool` and grows greedily, each step
        /// taking the placement with the most crossings among the next
        /// `lookahead` entries that fit.
        init(pool: [Int], spec: Spec, lexicon: Lexicon, rng: inout SeededRandom) {
            side = 3 * spec.maxSide
            grid = Array(repeating: -1, count: side * side)
            across = Array(repeating: false, count: side * side)
            down = across
            isOnBoard = Array(repeating: false, count: lexicon.characters.count)
            let offset = Int(rng.next() % UInt64(pool.count))
            var remaining = Array(pool[offset...] + pool[..<offset])
            let first = remaining.removeFirst()
            let axis: Axis = rng.next() % 2 == 0 ? .across : .down
            let length = lexicon.coded[first].count
            let start = (side - length) / 2
            place(Placement(entry: first, column: axis == .across ? start : side / 2,
                            row: axis == .across ? side / 2 : start, axis: axis), lexicon: lexicon, spec: spec)
            while placed.count < spec.entries {
                var best: (position: Int, placement: Placement, crossings: Int)?
                var fitting = 0
                for (position, entry) in remaining.prefix(spec.scanLimit).enumerated() {
                    guard lexicon.coded[entry].contains(where: { isOnBoard[$0] }) else { continue }
                    if longs >= spec.maxLong, Self.isLong(entry, lexicon: lexicon, spec: spec) { continue }
                    guard let option = bestPlacement(of: entry, lexicon: lexicon, spec: spec),
                          !echoes(entry, lexicon: lexicon, spec: spec) else { continue }
                    if option.crossings > best?.crossings ?? 0 {
                        best = (position, option.placement, option.crossings)
                    }
                    fitting += 1
                    if fitting == Self.lookahead { break }
                }
                guard let best else { break }
                remaining.remove(at: best.position)
                place(best.placement, lexicon: lexicon, spec: spec)
            }
        }

        static func isLong(_ entry: Int, lexicon: Lexicon, spec: Spec) -> Bool {
            spec.usualLength.map { lexicon.coded[entry].count != $0 } ?? false
        }

        /// Shares more than `Spec.maxShared` distinct characters with an entry
        /// already placed.
        private func echoes(_ entry: Int, lexicon: Lexicon, spec: Spec) -> Bool {
            guard let maxShared = spec.maxShared else { return false }
            let characters = Set(lexicon.coded[entry])
            return placed.contains { characters.intersection(lexicon.coded[$0.entry]).count > maxShared }
        }

        /// More entries first, then more crossings, then the smaller board.
        func isBetter(than other: Layout) -> Bool {
            (count, crossings, -area) > (other.count, other.crossings, -other.area)
        }

        /// The placed entries moved to the board's top-left corner, in reading order.
        func slots(_ lexicon: Lexicon) -> [Slot] {
            placed.map { placement in
                Slot(start: Cell(column: placement.column - minColumn, row: placement.row - minRow),
                     axis: placement.axis, answer: lexicon.entries[placement.entry].text)
            }
            .sorted { ($0.start, $0.axis == .across ? 0 : 1) < ($1.start, $1.axis == .across ? 0 : 1) }
        }

        private func bestPlacement(of entry: Int, lexicon: Lexicon,
                                   spec: Spec) -> (placement: Placement, crossings: Int)? {
            let word = lexicon.coded[entry]
            var best: (placement: Placement, crossings: Int)?
            for (offset, code) in word.enumerated() {
                for cell in cellsByCode[code] ?? [] where !(across[cell] && down[cell]) {
                    let axis: Axis = across[cell] ? .down : .across
                    let column = cell % side - (axis == .across ? offset : 0)
                    let row = cell / side - (axis == .down ? offset : 0)
                    if let crossings = crossings(word, column: column, row: row, axis: axis, spec: spec),
                       crossings > best?.crossings ?? 0 {
                        best = (Placement(entry: entry, column: column, row: row, axis: axis), crossings)
                    }
                }
            }
            return best
        }

        /// How many cells `word` would share placed at (`column`, `row`), or
        /// nil where it can't go: off the board, over a different character,
        /// along another entry, touching one end to end, or beside one.
        private func crossings(_ word: [Int], column: Int, row: Int, axis: Axis, spec: Spec) -> Int? {
            let (dx, dy) = axis == .across ? (1, 0) : (0, 1)
            let lastColumn = column + dx * (word.count - 1), lastRow = row + dy * (word.count - 1)
            guard max(maxColumn, lastColumn) - min(minColumn, column) < spec.maxSide,
                  max(maxRow, lastRow) - min(minRow, row) < spec.maxSide,
                  !isFilled(column - dx, row - dy), !isFilled(lastColumn + dx, lastRow + dy) else { return nil }
            var crossings = 0
            for (offset, code) in word.enumerated() {
                let x = column + dx * offset, y = row + dy * offset
                let cell = y * side + x
                if grid[cell] >= 0 {
                    guard grid[cell] == code, !(axis == .across ? across[cell] : down[cell]) else { return nil }
                    crossings += 1
                } else if isFilled(x + dy, y + dx) || isFilled(x - dy, y - dx) {
                    return nil
                }
            }
            return crossings
        }

        private func isFilled(_ x: Int, _ y: Int) -> Bool {
            x >= 0 && y >= 0 && x < side && y < side && grid[y * side + x] >= 0
        }

        private mutating func place(_ placement: Placement, lexicon: Lexicon, spec: Spec) {
            if Self.isLong(placement.entry, lexicon: lexicon, spec: spec) {
                longs += 1
            }
            let (dx, dy) = placement.axis == .across ? (1, 0) : (0, 1)
            for (offset, code) in lexicon.coded[placement.entry].enumerated() {
                let x = placement.column + dx * offset, y = placement.row + dy * offset
                let cell = y * side + x
                if grid[cell] >= 0 {
                    crossings += 1
                } else {
                    grid[cell] = code
                    cellsByCode[code, default: []].append(cell)
                    isOnBoard[code] = true
                }
                if placement.axis == .across {
                    across[cell] = true
                } else {
                    down[cell] = true
                }
                minColumn = min(minColumn, x)
                maxColumn = max(maxColumn, x)
                minRow = min(minRow, y)
                maxRow = max(maxRow, y)
            }
            placed.append(placement)
        }
    }
}
