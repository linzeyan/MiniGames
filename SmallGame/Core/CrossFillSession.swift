extension CrossFillRules {
    /// An entry the moment its last cell filled: right locks it, wrong leaves
    /// its characters in place for the player to fix.
    struct Judgement: Equatable {
        let slot: Int
        let isCorrect: Bool
    }

    /// A tile put into a cell, after sending `returned` tiles back to the bank
    /// (a hint clears the cell it fills, or takes its tile from a wrong cell).
    struct Move: Equatable {
        var returned: [Int] = []
        let tile: Int
        let cell: Cell
        var judged: [Judgement] = []
    }

    enum Tap: Equatable {
        /// The cursor moved or turned.
        case selected
        /// A placed tile went back to the bank; its cell is selected.
        case returned(tile: Int)
        /// A correct, locked entry: the game says it or shows what it means.
        case locked(slot: Int)
    }

    /// A level in play: which tile sits in which cell, which entries are locked,
    /// and the cursor — a cell plus the axis a tile placed there moves along.
    struct Session {
        let puzzle: Puzzle
        /// Each bank tile's cell, or nil while it's in the bank.
        private(set) var tileCells: [Cell?]
        private(set) var tiles: [Cell: Int] = [:]
        private(set) var locked: Set<Int> = []
        /// Cells a hint filled: like givens, they stay put.
        private(set) var revealed: Set<Cell> = []
        private(set) var cursor: Cell?
        private(set) var axis: Axis = .across
        /// The demo's one deliberate mistake per level.
        private var hasErred = false

        init(puzzle: Puzzle) {
            self.puzzle = puzzle
            tileCells = Array(repeating: nil, count: puzzle.bank.count)
            locked = Set(puzzle.slots.indices.filter(isFull))
            advance(after: nil)
        }

        var isCleared: Bool { locked.count == puzzle.slots.count }

        func character(at cell: Cell) -> Character? {
            if puzzle.given.contains(cell) { return puzzle.answers[cell] }
            return tiles[cell].map { puzzle.bank[$0] }
        }

        func isLocked(_ cell: Cell) -> Bool {
            puzzle.slots(through: cell).contains(where: locked.contains)
        }

        /// Given, hinted or in a locked entry: its character can't be taken back.
        func isFixed(_ cell: Cell) -> Bool {
            puzzle.given.contains(cell) || revealed.contains(cell) || isLocked(cell)
        }

        /// Full but not locked: judged wrong, still showing the mistake.
        func isWrong(_ slot: Int) -> Bool {
            !locked.contains(slot) && isFull(slot)
        }

        /// The entry the cursor is in, along its axis.
        var currentSlot: Int? {
            cursor.flatMap { slot(through: $0, along: axis) }
        }

        // MARK: - Input

        /// A blank selects (a second tap on a crossing turns the cursor); a
        /// placed tile goes back to the bank; a locked entry is reported.
        mutating func tap(_ cell: Cell) -> Tap? {
            let through = puzzle.slots(through: cell)
            guard !through.isEmpty else { return nil }
            if let slot = slot(through: cell, along: axis).flatMap({ locked.contains($0) ? $0 : nil })
                ?? through.first(where: locked.contains) {
                return .locked(slot: slot)
            }
            if tiles[cell] != nil, !isFixed(cell) {
                let tile = take(cell)
                select(cell)
                return .returned(tile: tile)
            }
            if character(at: cell) == nil {
                if cursor == cell, through.count == 2 {
                    axis = axis.other
                } else {
                    select(cell)
                }
                return .selected
            }
            // A given or hinted character: select its entry's first blank.
            let slot = slot(through: cell, along: axis) ?? through[0]
            if let blank = puzzle.slots[slot].cells.first(where: { character(at: $0) == nil }) {
                cursor = blank
                axis = puzzle.slots[slot].axis
            }
            return .selected
        }

        /// Puts a bank tile in the cursor's cell, judges any entry that fills,
        /// and moves on: the entry's next blank, else the next entry with one.
        mutating func place(_ tile: Int) -> Move? {
            guard let cell = cursor, tileCells.indices.contains(tile), tileCells[tile] == nil,
                  character(at: cell) == nil else { return nil }
            return put(tile, at: cell, returned: [])
        }

        /// Fills the cursor's blank (else the first blank, else the first wrong
        /// cell) with its right character, from the bank or from a cell where
        /// that tile is wrong. Unlimited; a hinted cell stays put.
        mutating func hint() -> Move? {
            let open = puzzle.cells.filter { !isFixed($0) }
            let target = cursor.flatMap { character(at: $0) == nil ? $0 : nil }
                ?? open.first { character(at: $0) == nil }
                ?? open.first { character(at: $0) != puzzle.answers[$0] }
            guard let cell = target, let answer = puzzle.answers[cell] else { return nil }
            var returned: [Int] = []
            if tiles[cell] != nil {
                returned.append(take(cell))
            }
            var tile = tileCells.indices.first { tileCells[$0] == nil && puzzle.bank[$0] == answer }
            if tile == nil, let source = misplaced(answer) {
                let taken = take(source)
                returned.append(taken)
                tile = taken
            }
            guard let tile else { return nil }
            revealed.insert(cell)
            return put(tile, at: cell, returned: returned)
        }

        enum DemoAction: Equatable {
            case tap(Cell)
            case place(tile: Int)
            case hint
        }

        /// The demo's next step, played as a player would: clear a wrong entry's
        /// mistake first, otherwise put the cursor's right tile — except once a
        /// level, a wrong one that completes an entry, to show the red judgement.
        mutating func demoAction() -> DemoAction? {
            guard !isCleared else { return nil }
            for slot in puzzle.slots.indices where isWrong(slot) {
                if let cell = puzzle.slots[slot].cells.first(where: { !isFixed($0) && tiles[$0] != nil
                    && character(at: $0) != puzzle.answers[$0] }) {
                    return .tap(cell)
                }
            }
            guard let cell = cursor, let answer = puzzle.answers[cell] else { return .hint }
            let free = tileCells.indices.filter { tileCells[$0] == nil }
            if !hasErred, let slot = currentSlot,
               puzzle.slots[slot].cells.filter({ character(at: $0) == nil }).count == 1,
               let wrong = free.first(where: { puzzle.bank[$0] != answer }) {
                hasErred = true
                return .place(tile: wrong)
            }
            return free.first { puzzle.bank[$0] == answer }.map { .place(tile: $0) } ?? .hint
        }

        // MARK: - Internals

        private func isFull(_ slot: Int) -> Bool {
            puzzle.slots[slot].cells.allSatisfy { character(at: $0) != nil }
        }

        private func slot(through cell: Cell, along axis: Axis) -> Int? {
            puzzle.slots(through: cell).first { puzzle.slots[$0].axis == axis }
        }

        /// A cell holding `character` where it doesn't belong, not locked.
        private func misplaced(_ character: Character) -> Cell? {
            puzzle.cells.first { cell in
                !isFixed(cell) && tiles[cell].map { puzzle.bank[$0] } == character
                    && puzzle.answers[cell] != character
            }
        }

        /// Lifts a placed tile off `cell`, back into the bank.
        private mutating func take(_ cell: Cell) -> Int {
            guard let tile = tiles[cell] else { preconditionFailure("no tile at \(cell)") }
            tiles[cell] = nil
            tileCells[tile] = nil
            return tile
        }

        private mutating func select(_ cell: Cell) {
            cursor = cell
            if slot(through: cell, along: axis) == nil {
                axis = axis.other
            }
        }

        private mutating func put(_ tile: Int, at cell: Cell, returned: [Int]) -> Move {
            tiles[cell] = tile
            tileCells[tile] = cell
            var move = Move(returned: returned, tile: tile, cell: cell)
            for slot in puzzle.slots(through: cell) where !locked.contains(slot) && isFull(slot) {
                let isCorrect = puzzle.slots[slot].cells.allSatisfy { character(at: $0) == puzzle.answers[$0] }
                if isCorrect {
                    locked.insert(slot)
                }
                move.judged.append(Judgement(slot: slot, isCorrect: isCorrect))
            }
            advance(after: cell)
            return move
        }

        /// The cursor to the current entry's next blank after `cell`, else the
        /// first blank of the next entry that has one; nil when none is left.
        private mutating func advance(after cell: Cell?) {
            let current = cell.flatMap { slot(through: $0, along: axis) ?? puzzle.slots(through: $0).first }
            if let current, let cell {
                let cells = puzzle.slots[current].cells
                let from = (cells.firstIndex(of: cell) ?? 0) + 1
                if let blank = (cells[from...] + cells[..<from]).first(where: { character(at: $0) == nil }) {
                    cursor = blank
                    axis = puzzle.slots[current].axis
                    return
                }
            }
            let start = current.map { $0 + 1 } ?? 0
            let count = puzzle.slots.count
            for step in 0..<count {
                let slot = puzzle.slots[(start + step) % count]
                if let blank = slot.cells.first(where: { character(at: $0) == nil }) {
                    cursor = blank
                    axis = slot.axis
                    return
                }
            }
            cursor = nil
        }
    }
}
