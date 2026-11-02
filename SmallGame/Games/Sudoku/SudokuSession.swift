import Foundation

nonisolated extension SudokuRules {
    /// A level in play: the puzzle itself (clues and answer, never just the
    /// level number — a changed generator would deal a different grid under
    /// the saved moves), the digits and notes written in, and every step for
    /// undo. Saved whole as the game's `SudokuSave`.
    nonisolated struct Session: Codable, Equatable {
        /// One cell as it was before a step changed it.
        nonisolated struct Change: Codable, Equatable {
            let cell: Int
            let entry: Int
            let notes: Int

            init(cell: Int, entry: Int, notes: Int) {
                self.cell = cell
                self.entry = entry
                self.notes = notes
            }

            // Saved as `[cell, entry, notes]`: a long game keeps thousands
            // of these, and keyed objects would triple the save against
            // iCloud's budget.
            init(from decoder: Decoder) throws {
                var container = try decoder.unkeyedContainer()
                cell = try container.decode(Int.self)
                entry = try container.decode(Int.self)
                notes = try container.decode(Int.self)
            }

            func encode(to encoder: Encoder) throws {
                var container = encoder.unkeyedContainer()
                try container.encode(cell)
                try container.encode(entry)
                try container.encode(notes)
            }
        }

        let level: Int
        /// 81 digits, 0 for a blank to fill.
        let givens: [Int]
        let solution: [Int]
        /// The player's digits, 0 where none; always 0 on a given.
        private(set) var entries: [Int]
        /// Pencil marks: bit `d − 1` for digit `d`.
        private(set) var notes: [Int]
        /// Each step is the cells it changed, as they were: a digit written
        /// in also clears its notes and the same note from its row, column
        /// and box, and one undo puts all of it back.
        private(set) var history: [[Change]] = []

        init(level: Int, puzzle: Puzzle) {
            self.level = level
            givens = puzzle.givens
            solution = puzzle.solution
            entries = Array(repeating: 0, count: 81)
            notes = Array(repeating: 0, count: 81)
        }

        /// Sound enough to play: an edited or truncated save could otherwise
        /// index out of range on every launch.
        var isWellFormed: Bool {
            [givens, solution, entries, notes].allSatisfy { $0.count == 81 }
                && SudokuRules.isValidSolution(solution)
                && (0..<81).allSatisfy { givens[$0] == 0 || (givens[$0] == solution[$0] && entries[$0] == 0) }
                && entries.allSatisfy((0...9).contains) && notes.allSatisfy((0...0x1FF).contains)
                && history.joined().allSatisfy { (0..<81).contains($0.cell) }
        }

        /// The digit showing in `cell`, given or written; 0 when blank.
        func digit(at cell: Int) -> Int { givens[cell] != 0 ? givens[cell] : entries[cell] }

        var grid: [Int] { (0..<81).map(digit) }

        func isGiven(_ cell: Int) -> Bool { givens[cell] != 0 }

        var canUndo: Bool { !history.isEmpty }

        var conflicts: Set<Int> { SudokuRules.conflicts(in: grid) }

        var isSolved: Bool { (0..<81).allSatisfy { digit(at: $0) == solution[$0] } }

        /// How many times `digit` shows on the board, right or wrong: at nine
        /// its key goes pale.
        func count(of digit: Int) -> Int { (0..<81).filter { self.digit(at: $0) == digit }.count }

        /// Writes `digit` in, clearing the cell's notes and that note from its
        /// row, column and box. False on a given, or when it's already there.
        @discardableResult
        mutating func enter(_ digit: Int, at cell: Int) -> Bool {
            guard !isGiven(cell), entries[cell] != digit else { return false }
            let bit = SudokuRules.bit(digit)
            let cleared = SudokuRules.peers[cell].filter { notes[$0] & bit != 0 }
            record([cell] + cleared)
            entries[cell] = digit
            notes[cell] = 0
            for peer in cleared {
                notes[peer] &= ~bit
            }
            return true
        }

        /// Pencils `digit` in or out of a blank's notes.
        @discardableResult
        mutating func toggleNote(_ digit: Int, at cell: Int) -> Bool {
            guard !isGiven(cell), entries[cell] == 0 else { return false }
            record([cell])
            notes[cell] ^= SudokuRules.bit(digit)
            return true
        }

        /// Clears a cell's digit and notes; false when there's nothing to clear.
        @discardableResult
        mutating func erase(at cell: Int) -> Bool {
            guard !isGiven(cell), entries[cell] != 0 || notes[cell] != 0 else { return false }
            record([cell])
            entries[cell] = 0
            notes[cell] = 0
            return true
        }

        /// The cell a hint fills: `preferred` if it's blank or wrong,
        /// otherwise the first such cell in reading order.
        func hintCell(preferring preferred: Int?) -> Int? {
            let open = { (cell: Int) in !self.isGiven(cell) && self.entries[cell] != self.solution[cell] }
            if let preferred, open(preferred) { return preferred }
            return (0..<81).first(where: open)
        }

        /// Writes the answer into `cell`, as an undoable step like any other.
        @discardableResult
        mutating func hint(at cell: Int) -> Bool {
            enter(solution[cell], at: cell)
        }

        /// Takes back the last step; returns the cell it was about.
        @discardableResult
        mutating func undo() -> Int? {
            guard let step = history.popLast() else { return nil }
            for change in step.reversed() {
                entries[change.cell] = change.entry
                notes[change.cell] = change.notes
            }
            return step.first?.cell
        }

        private mutating func record(_ cells: [Int]) {
            history.append(cells.map { Change(cell: $0, entry: entries[$0], notes: notes[$0]) })
        }
    }
}

/// Number Place's save: the level in progress, cleared once it's solved.
/// The levels cleared live in `ScoreStore` as the game's record.
nonisolated struct SudokuSave: GameSave, Equatable {
    static let schema = 1
    static var initial: SudokuSave { SudokuSave(session: nil) }

    var session: SudokuRules.Session?
}
