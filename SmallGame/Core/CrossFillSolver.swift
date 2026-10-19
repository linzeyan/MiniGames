extension CrossFillRules {
    /// Up to `limit` ways to fill `puzzle`'s blanks from its bank so that every
    /// slot reads an entry of `lexicon`, of any tier — the answer is one. The
    /// generator only needs to tell one from more, so it asks for two.
    static func solutions(of puzzle: Puzzle, in lexicon: Lexicon, limit: Int) -> [[Cell: Character]] {
        let cells = puzzle.cells
        var position: [Cell: Int] = [:]
        for (index, cell) in cells.enumerated() {
            position[cell] = index
        }
        let letters = cells.map { cell in
            puzzle.given.contains(cell) ? puzzle.answers[cell].flatMap { lexicon.codes[$0] } ?? -1 : -1
        }
        var stock = Array(repeating: 0, count: lexicon.characters.count)
        for character in puzzle.bank {
            if let code = lexicon.codes[character] {
                stock[code] += 1
            }
        }
        let slotCells = puzzle.slots.map { $0.cells.compactMap { position[$0] } }
        // Entries that fit each slot on their own — its givens, and the bank for
        // its blanks — so the search only weighs a handful per slot.
        var solver = Solver(slotCells: slotCells, candidates: [], letters: letters, stock: stock, limit: limit)
        solver.candidates = slotCells.map { slot in
            (lexicon.byLength[slot.count] ?? []).map { lexicon.coded[$0] }.filter { solver.fits($0, slot) }
        }
        solver.search()
        return solver.found.map { found in
            Dictionary(uniqueKeysWithValues: zip(cells, found.map { lexicon.characters[$0] }))
        }
    }

    /// Depth-first search over slots, the one with the fewest fitting entries
    /// first, drawing each blank's character from the bank.
    private struct Solver {
        let slotCells: [[Int]]
        var candidates: [[[Int]]]
        /// Character code per cell, -1 while blank.
        var letters: [Int]
        /// Tiles left in the bank, by character code.
        var stock: [Int]
        let limit: Int
        var filled: [Bool] = []
        var found: [[Int]] = []

        init(slotCells: [[Int]], candidates: [[[Int]]], letters: [Int], stock: [Int], limit: Int) {
            self.slotCells = slotCells
            self.candidates = candidates
            self.letters = letters
            self.stock = stock
            self.limit = limit
            filled = Array(repeating: false, count: slotCells.count)
        }

        /// `word` agrees with every character already in `slot`, and the bank
        /// holds enough of each character for the rest.
        func fits(_ word: [Int], _ slot: [Int]) -> Bool {
            for (offset, cell) in slot.enumerated() {
                let code = word[offset]
                if letters[cell] >= 0 {
                    if letters[cell] != code { return false }
                    continue
                }
                var needed = 1
                for earlier in 0..<offset where word[earlier] == code && letters[slot[earlier]] < 0 {
                    needed += 1
                }
                if stock[code] < needed { return false }
            }
            return true
        }

        mutating func search() {
            var next = -1
            var options: [[Int]] = []
            for slot in slotCells.indices where !filled[slot] {
                let fitting = candidates[slot].filter { fits($0, slotCells[slot]) }
                if fitting.isEmpty { return }
                if next < 0 || fitting.count < options.count {
                    next = slot
                    options = fitting
                }
            }
            guard next >= 0 else {
                found.append(letters)
                return
            }
            filled[next] = true
            for word in options {
                var written: [Int] = []
                for (offset, cell) in slotCells[next].enumerated() where letters[cell] < 0 {
                    letters[cell] = word[offset]
                    stock[word[offset]] -= 1
                    written.append(cell)
                }
                search()
                for cell in written {
                    stock[letters[cell]] += 1
                    letters[cell] = -1
                }
                if found.count >= limit { break }
            }
            filled[next] = false
        }
    }
}
