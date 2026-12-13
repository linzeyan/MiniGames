import Foundation

extension MarblesRules {
    /// A puzzle: some pieces already set in place (gray rims, can't move),
    /// the rest in the tray. Any filling clears it; `solution` is the one
    /// the generator found, for the demo and the tests.
    struct Level: Equatable, Sendable {
        let mode: Mode
        let number: Int
        let board: Board
        let fixed: Filling
        let loose: [Int]
        let solution: Filling
    }

    /// `rows` of `columns`, every other row nudged half a ball right: a
    /// rectangle of dimples on the triangular grid.
    static func flatBoard(rows: Int, columns: Int) -> Board {
        Board(mode: .flat, lattice: .triangular, cells: (0..<rows).flatMap { y in
            (0..<columns).map { column in Point.axial(column - y / 2, y) }
        })
    }

    /// The bottom `layers` of a pyramid `base` balls along each floor edge,
    /// bottom layer first (layer 0 is the floor).
    static func pyramidBoard(base: Int, layers: Int) -> Board {
        Board(mode: .pyramid, lattice: .triangular, cells: (0..<layers).flatMap { layer in
            let side = base - 1 - layer
            return (0...side).flatMap { c0 in (0...(side - c0)).map { c1 in Point(c0, c1, side - c0 - c1, layer) } }
        })
    }

    /// `columns` across, `rows` up: a rectangle of the square grid.
    static func squareFlatBoard(columns: Int, rows: Int) -> Board {
        Board(mode: .flat, lattice: .square, cells: (0..<rows).flatMap { y in
            (0..<columns).map { x in Point.square(x, y) }
        })
    }

    /// The bottom `layers` of a square-based pyramid `base` balls along each
    /// floor edge, bottom layer first.
    static func squarePyramidBoard(base: Int, layers: Int) -> Board {
        Board(mode: .pyramid, lattice: .square, cells: (0..<layers).flatMap { layer in
            (0..<(base - layer)).flatMap { y in (0..<(base - layer)).map { x in Point.square(x, y, layer: layer) } }
        })
    }

    /// Smallest first; the first of each is the 35-ball board of the first levels.
    static let flatBoards = [flatBoard(rows: 7, columns: 5), flatBoard(rows: 7, columns: 6),
                             flatBoard(rows: 8, columns: 6), flatBoard(rows: 9, columns: 6),
                             flatBoard(rows: 9, columns: 7)]
    static let pyramidBoards = [pyramidBoard(base: 5, layers: 5), pyramidBoard(base: 6, layers: 3),
                                pyramidBoard(base: 6, layers: 4), pyramidBoard(base: 6, layers: 6)]
    static let squareFlatBoards = [squareFlatBoard(columns: 6, rows: 5), squareFlatBoard(columns: 8, rows: 5),
                                   squareFlatBoard(columns: 9, rows: 5), squareFlatBoard(columns: 10, rows: 5),
                                   squareFlatBoard(columns: 11, rows: 5)]
    static let squarePyramidBoards = [squarePyramidBoard(base: 4, layers: 4), squarePyramidBoard(base: 5, layers: 2),
                                      squarePyramidBoard(base: 5, layers: 3), squarePyramidBoard(base: 5, layers: 5)]

    static func boards(_ mode: Mode, lattice: Lattice) -> [Board] {
        switch (lattice, mode) {
        case (.triangular, .flat): flatBoards
        case (.triangular, .pyramid): pyramidBoards
        case (.square, .flat): squareFlatBoards
        case (.square, .pyramid): squarePyramidBoards
        }
    }

    /// A stretch of levels on one board, with `pieces` strings drawn from
    /// the set (the first stage always uses `firstSet`).
    struct Stage: Sendable {
        let from: Int
        let board: Board
        let pieces: Int
    }

    static let flatStages = [Stage(from: 1, board: flatBoards[0], pieces: 7),
                             Stage(from: 41, board: flatBoards[1], pieces: 8),
                             Stage(from: 100, board: flatBoards[2], pieces: 9),
                             Stage(from: 160, board: flatBoards[3], pieces: 10),
                             Stage(from: 240, board: flatBoards[4], pieces: 12)]
    static let pyramidStages = [Stage(from: 1, board: pyramidBoards[0], pieces: 7),
                                Stage(from: 41, board: pyramidBoards[1], pieces: 9),
                                Stage(from: 120, board: pyramidBoards[2], pieces: 10),
                                Stage(from: 200, board: pyramidBoards[3], pieces: 11)]
    static let squareFlatStages = [Stage(from: 1, board: squareFlatBoards[0], pieces: 7),
                                   Stage(from: 41, board: squareFlatBoards[1], pieces: 9),
                                   Stage(from: 100, board: squareFlatBoards[2], pieces: 10),
                                   Stage(from: 160, board: squareFlatBoards[3], pieces: 11),
                                   Stage(from: 240, board: squareFlatBoards[4], pieces: 12)]
    static let squarePyramidStages = [Stage(from: 1, board: squarePyramidBoards[0], pieces: 7),
                                      Stage(from: 41, board: squarePyramidBoards[1], pieces: 9),
                                      Stage(from: 120, board: squarePyramidBoards[2], pieces: 11),
                                      Stage(from: 200, board: squarePyramidBoards[3], pieces: 12)]

    static func stages(_ mode: Mode, lattice: Lattice) -> [Stage] {
        switch (lattice, mode) {
        case (.triangular, .flat): flatStages
        case (.triangular, .pyramid): pyramidStages
        case (.square, .flat): squareFlatStages
        case (.square, .pyramid): squarePyramidStages
        }
    }

    static func stage(level: Int, mode: Mode, lattice: Lattice) -> Stage {
        let stages = stages(mode, lattice: lattice)
        return stages.last { $0.from <= level } ?? stages[0]
    }

    /// Pieces left to place at `level`: 2 to start, 3 from level 35; past
    /// level 40 one more about every 40 levels, to 10 at level 400, but
    /// always at least two stay fixed. Never all of them: an empty board is
    /// the same puzzle every time.
    static func looseCount(level: Int, mode: Mode, lattice: Lattice) -> Int {
        guard level > DifficultyCurve.easyUntil else {
            return Int(DifficultyCurve.value(at: level, from: 2.5, to: 8.4))
        }
        let curve = Int(DifficultyCurve.value(at: level, from: 2.5, to: 10.4))
        return min(stage(level: level, mode: mode, lattice: lattice).pieces - 2, curve)
    }

    /// Level `number` of `mode`'s line: the same for everyone, seeded by
    /// the number. The stage's pieces (drawn at random past the first 60°
    /// stage, on every 90° one) fill the whole board at random, then all but
    /// `looseCount` of them stay where they are.
    static func level(_ number: Int, mode: Mode, lattice: Lattice) -> Level {
        let number = max(1, number)
        let stage = stage(level: number, mode: mode, lattice: lattice)
        var rng: SeededRandom? = SeededRandom(seed: UInt64(number) &* 0x9E37_79B9_7F4A_7C15
            ^ (mode == .flat ? 0x5DEE_CE66 : 0xB5AD_4ECE) ^ (lattice == .square ? 0x5A_0000_0000 : 0))
        let free = [Bool](repeating: true, count: stage.board.count)
        let drawing = stage.from > 1 || lattice == .square
        var pieces = firstSet
        var filling: Filling?
        while filling == nil {
            if drawing, var generator = rng {
                pieces = draw(stage.pieces, totaling: stage.board.count, from: shapes(lattice), using: &generator)
                rng = generator
            }
            let counting = drawing ? Counting(limit: 1, keep: 1, steps: drawSteps) : .first
            filling = fill(stage.board, free: free, pieces: pieces, counting: counting, using: &rng).fillings.first
        }
        guard let filling, var generator = rng else {
            preconditionFailure("the piece set always fills the \(mode) board")
        }
        var order = pieces
        shuffle(&order, using: &generator)
        let loose = Array(order.prefix(looseCount(level: number, mode: mode, lattice: lattice))).sorted()
        let fixed = filling.filter { !loose.contains($0.key) }
        return Level(mode: mode, number: number, board: stage.board, fixed: fixed, loose: loose,
                     solution: filling.filter { loose.contains($0.key) })
    }

    /// How long one drawn set gets to fill its board before another is drawn.
    static let drawSteps = 2000

    /// `count` different pieces whose balls add up to `total`: the first such
    /// set in a shuffled order of all pieces.
    static func draw(_ count: Int, totaling total: Int, from shapes: [Shape], using rng: inout SeededRandom) -> [Int] {
        var order = Array(shapes.indices)
        shuffle(&order, using: &rng)
        func pick(from start: Int, left: Int, balls: Int) -> [Int]? {
            if left == 0 { return balls == 0 ? [] : nil }
            guard start < order.count, balls > 0 else { return nil }
            for next in start..<order.count where shapes[order[next]].count <= balls {
                if let rest = pick(from: next + 1, left: left - 1, balls: balls - shapes[order[next]].count) {
                    return [order[next]] + rest
                }
            }
            return nil
        }
        guard let set = pick(from: 0, left: count, balls: total) else {
            preconditionFailure("no \(count) pieces make \(total) balls")
        }
        return set.sorted()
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
        var free = [Bool](repeating: true, count: level.board.count)
        for cells in level.fixed.values.map({ $0 }) + placed.values.map({ $0 }) {
            for cell in cells { free[cell] = false }
        }
        var rng: SeededRandom?
        return fill(level.board, free: free, pieces: pieces, counting: .first, using: &rng).fillings.first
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
            var owner = [Int?](repeating: nil, count: level.board.count)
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
            guard level.board.placements[piece].contains(sorted) else { return false }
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
