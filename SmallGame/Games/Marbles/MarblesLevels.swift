import Foundation

extension MarblesRules {
    /// A puzzle: some pieces already set in place (gray rims, can't move),
    /// the rest in the tray. Any filling clears it; `solution` is the one
    /// the generator found, for the demo and the tests.
    struct Level: Equatable, Sendable {
        let mode: Mode
        let number: Int
        let fixed: Filling
        let loose: [Int]
        let solution: Filling
    }

    /// Pieces left to place at `level`: 2 to start, 3 from level 35, then one
    /// more about every 55 levels to 6 from level 198. Never all 7: an empty
    /// board is the same puzzle every time.
    static func looseCount(level: Int) -> Int {
        min(6, Int(DifficultyCurve.value(at: level, from: 2.5, to: 8.4)))
    }

    /// Level `number` of `mode`'s line: the same for everyone, seeded by
    /// the number. A random filling of the whole board, then all but
    /// `looseCount` of its pieces stay where they are.
    static func level(_ number: Int, mode: Mode) -> Level {
        let number = max(1, number)
        var rng: SeededRandom? = SeededRandom(seed: UInt64(number) &* 0x9E37_79B9_7F4A_7C15
            ^ (mode == .flat ? 0x5DEE_CE66 : 0xB5AD_4ECE))
        let all = Array(0..<pieceCount)
        let full = fill(mode, free: [Bool](repeating: true, count: board(mode).count), pieces: all,
                        counting: .first, using: &rng)
        guard let filling = full.fillings.first, var generator = rng else {
            preconditionFailure("the piece set always fills the \(mode) board")
        }
        var order = all
        shuffle(&order, using: &generator)
        let loose = Array(order.prefix(looseCount(level: number))).sorted()
        let fixed = filling.filter { !loose.contains($0.key) }
        return Level(mode: mode, number: number, fixed: fixed, loose: loose,
                     solution: filling.filter { loose.contains($0.key) })
    }

    // MARK: - Hints

    enum Hint: Equatable, Sendable {
        /// This piece fits here on the way to a filling.
        case place(piece: Int, cells: [Int])
        /// Nothing fills the board as it stands; taking this piece out helps.
        case remove(piece: Int)
    }

    /// Solves from the board as it stands: one placement on the way to a
    /// filling (the piece covering the lowest empty cell), or, when the
    /// board can't be finished, a placed piece whose removal fixes that —
    /// the latest one when no single removal does.
    static func hint(for level: Level, placed: Filling) -> Hint? {
        let left = level.loose.filter { placed[$0] == nil }
        guard !left.isEmpty else { return nil }
        if let filling = finish(level, placed: placed, pieces: left) {
            let cell = filling.values.flatMap { $0 }.min() ?? 0
            guard let piece = filling.first(where: { $0.value.contains(cell) })?.key else { return nil }
            return .place(piece: piece, cells: filling[piece] ?? [])
        }
        let candidates = placed.keys.sorted()
        for piece in candidates {
            var fewer = placed
            fewer[piece] = nil
            if finish(level, placed: fewer, pieces: left + [piece]) != nil { return .remove(piece: piece) }
        }
        return candidates.last.map { .remove(piece: $0) }
    }

    private static func finish(_ level: Level, placed: Filling, pieces: [Int]) -> Filling? {
        var free = [Bool](repeating: true, count: board(level.mode).count)
        for cells in level.fixed.values.map({ $0 }) + placed.values.map({ $0 }) {
            for cell in cells { free[cell] = false }
        }
        var rng: SeededRandom?
        return fill(level.mode, free: free, pieces: pieces, counting: .first, using: &rng).fillings.first
    }

    // MARK: - Session

    /// A level in play: the pieces placed so far and every earlier state for
    /// undo. Restarts go on the history too, so a mistaken one is one undo away.
    struct Session: Sendable {
        let level: Level
        private(set) var placed: Filling = [:]
        private var history: [Filling] = []

        init(level: Level) {
            self.level = level
        }

        var canUndo: Bool { !history.isEmpty }
        var canRestart: Bool { !placed.isEmpty }
        var isSolved: Bool { level.loose.allSatisfy { placed[$0] != nil } }
        /// Loose pieces not on the board, in tray order.
        var tray: [Int] { level.loose.filter { placed[$0] == nil } }

        /// Which piece covers each cell, fixed ones included.
        var owner: [Int?] {
            var owner = [Int?](repeating: nil, count: board(level.mode).count)
            for (piece, cells) in level.fixed.merging(placed, uniquingKeysWith: { $1 }) {
                for cell in cells { owner[cell] = piece }
            }
            return owner
        }

        func isFixed(_ piece: Int) -> Bool { level.fixed[piece] != nil }

        /// Whether loose `piece` may lie on `cells`: a real placement of it,
        /// over cells that are empty or its own.
        func fits(_ piece: Int, on cells: [Int]) -> Bool {
            guard level.loose.contains(piece) else { return false }
            let sorted = cells.sorted()
            guard MarblesRules.placements(piece, in: level.mode).contains(sorted) else { return false }
            let owner = owner
            return sorted.allSatisfy { owner[$0] == nil || owner[$0] == piece }
        }

        /// Puts (or moves) a loose piece onto `cells`; a refused one leaves nothing to undo.
        mutating func place(_ piece: Int, on cells: [Int]) -> Bool {
            let sorted = cells.sorted()
            guard fits(piece, on: sorted), placed[piece] != sorted else { return false }
            history.append(placed)
            placed[piece] = sorted
            return true
        }

        /// Back to the tray.
        mutating func remove(_ piece: Int) -> Bool {
            guard placed[piece] != nil else { return false }
            history.append(placed)
            placed[piece] = nil
            return true
        }

        mutating func undo() {
            if let last = history.popLast() { placed = last }
        }

        mutating func restart() {
            guard canRestart else { return }
            history.append(placed)
            placed = [:]
        }

        var hint: Hint? { MarblesRules.hint(for: level, placed: placed) }
    }
}
