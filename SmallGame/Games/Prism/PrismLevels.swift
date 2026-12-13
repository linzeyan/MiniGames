import Foundation

/// Levels: the difficulty knobs and the seeded generator.
extension PrismRules {
    /// Levels 1–10 deal no tray: the player only turns what's on the board.
    static let tutorialLevels = 10
    static let filtersFrom = 11
    static let prismsFrom = 25
    static let splittersFrom = 50
    static let mixesFrom = 60
    /// From here every tray piece must go down and every optic be lit.
    static let strictFrom = 41
    /// Deals that must meet every knob exactly before any lightable deal will do.
    private static let strictAttempts = 200

    /// A deal and one way to light it, move by move from the deal.
    struct Level {
        let board: Board
        let solution: [Move]
    }

    // MARK: - Knobs

    static func trayPieces(level: Int) -> Int {
        level <= tutorialLevels ? 0 : Int(DifficultyCurve.value(at: level, from: 1.6, to: 7.99))
    }

    static func fixedPieces(level: Int) -> Int {
        if level <= 3 { return 1 }
        if level <= tutorialLevels { return 2 }
        return Int(DifficultyCurve.value(at: level, from: 1, to: 2.99))
    }

    static func lanterns(level: Int) -> Int {
        Int(DifficultyCurve.value(at: level, from: 1.5, to: 4.99))
    }

    static func mixedLanterns(level: Int) -> Int {
        guard level >= mixesFrom else { return 0 }
        return max(1, Int(Double(lanterns(level: level)) * DifficultyCurve.value(at: level, from: 0, to: 0.6)))
    }

    static func walls(level: Int) -> Int {
        level < strictFrom ? Int(DifficultyCurve.value(at: level, from: 1, to: 6.99))
            : Int(DifficultyCurve.value(at: level, from: 2, to: 12.99))
    }

    static func size(level: Int) -> (width: Int, height: Int) {
        (Int(DifficultyCurve.value(at: level, from: 6, to: 7.99)),
         Int(DifficultyCurve.value(at: level, from: 8, to: 10.99)))
    }

    static func kinds(level: Int) -> [Kind] {
        var kinds: [Kind] = [.mirror]
        if level >= filtersFrom { kinds += Light.primaries.map(Kind.filter) }
        if level >= prismsFrom { kinds.append(.prism) }
        if level >= splittersFrom { kinds.append(.splitter) }
        return kinds
    }

    // MARK: - Generation

    /// Level `level`, seeded by its number. Built forward: flashlights on the
    /// edge, pieces dropped where the light already goes, lanterns where it
    /// ends up; then the tray's pieces are lifted off, the fixed ones turned
    /// wrong, and walls put on squares the solution leaves dark. The way it
    /// was built is the solution, and it's replayed before the level is dealt.
    static func level(_ level: Int) -> Level {
        var rng = SeededRandom(seed: UInt64(level) &* 0x9E37_79B9_7F4A_7C15)
        var attempt = 0
        while true {
            if let dealt = deal(level: level, strict: attempt < strictAttempts, using: &rng), !lanternsLit(dealt.board),
               isSolved(replay(dealt.solution, on: dealt.board)) {
                return dealt
            }
            attempt += 1
        }
    }

    /// The board after `moves`, skipping any that aren't allowed.
    static func replay(_ moves: [Move], on board: Board) -> Board {
        moves.reduce(board) { apply($1, to: $0) ?? $0 }
    }

    private static func deal(level: Int, strict: Bool, using rng: inout SeededRandom) -> Level? {
        let size = size(level: level)
        var board = Board(width: size.width, height: size.height)
        board.mustUseAll = level >= strictFrom
        let lanternGoal = lanterns(level: level)
        let mixGoal = mixedLanterns(level: level)
        let pieceGoal = fixedPieces(level: level) + trayPieces(level: level)
        let ends = lanternGoal + mixGoal
        let side = Int(rng.next() % 4)
        let sides = ends > 1 ? [side, (side + 1) % 4] : [side]
        for side in sides {
            placeSource(on: side, in: &board, using: &rng)
        }
        var plan = plan(pieces: pieceGoal, splits: ends - sides.count, mixes: mixGoal, kinds: kinds(level: level),
                        using: &rng)
        if plan.count > pieceGoal {
            guard !strict else { return nil }
            plan = Array(plan.prefix(pieceGoal))
        }
        for kind in plan {
            guard place(kind, in: &board, mixes: mixGoal, using: &rng) else { return nil }
        }
        placeLanterns(mixed: mixGoal, plain: lanternGoal - mixGoal, in: &board, using: &rng)
        dropUselessPieces(in: &board)
        let lanterns = board.lanterns
        let solution = board.cells.indices.filter { board.cells[$0].map { !$0.isFixed } ?? false }
        guard !lanterns.isEmpty, !solution.isEmpty else { return nil }
        if strict {
            guard lanterns.count == lanternGoal, lanterns.filter({ $0.target.hues == 2 }).count >= mixGoal,
                  solution.count == pieceGoal else { return nil }
        }
        return disguise(board, level: level, strict: strict, using: &rng)
    }

    /// Turns a lit board into the deal: the fixed pieces turned wrong, the
    /// rest lifted into the tray, walls on squares the solution leaves dark.
    private static func disguise(_ solved: Board, level: Int, strict: Bool, using rng: inout SeededRandom) -> Level? {
        var board = solved
        let solution = board.cells.indices.filter { board.cells[$0].map { !$0.isFixed } ?? false }
        let dark = trace(board).crossings
        let fixed = level <= tutorialLevels ? solution.count : min(fixedPieces(level: level), solution.count - 1)
        // Turnable pieces are the ones worth fixing: a fixed cellophane would be a free square.
        let order = shuffled(solution, using: &rng).sorted {
            (board.cells[$0]?.kind.isRotatable ?? false) && !(board.cells[$1]?.kind.isRotatable ?? false)
        }
        for index in order.prefix(fixed) {
            guard var piece = board.cells[index] else { continue }
            piece.isFixed = true
            if piece.kind.turns > 1 {
                piece.turn = (piece.turn + 1 + Int(rng.next() % UInt64(piece.kind.turns - 1))) % piece.kind.turns
            }
            board.cells[index] = piece
        }
        var tray: [(piece: Piece, home: Int)] = []
        for index in order.dropFirst(fixed) {
            guard let piece = board.cells[index] else { continue }
            tray.append((Piece(kind: piece.kind), index))
            board.cells[index] = nil
        }
        let open = board.cells.indices.filter { board.cells[$0] == nil && dark[$0] == 0 && !solution.contains($0) }
        let walls = board.mustUseAll
            ? blockShortcuts(walls(level: level), of: open, solved: solved, lifted: tray.map(\.home), using: &rng)
            : (cells: pick(walls(level: level), of: open, using: &rng), blocked: true)
        guard walls.blocked || !strict else { return nil }
        for index in walls.cells {
            board.cells[index] = Piece(kind: .wall, isFixed: true)
        }
        tray = shuffled(tray, using: &rng)
        board.tray = tray.map(\.piece)
        return Level(board: board, solution: solutionMoves(from: board, to: solved, homes: tray.map(\.home)))
    }

    /// The moves from `deal` to `solved`, each piece in the order the light
    /// reaches it — so a replay lights the alley up step by step.
    private static func solutionMoves(from deal: Board, to solved: Board, homes: [Int]) -> [Move] {
        var steps: [(index: Int, moves: [Move])] = []
        for (slot, home) in homes.enumerated() {
            guard let piece = solved.cells[home] else { continue }
            let cell = deal.cell(home)
            steps.append((home, [.place(slot: slot, at: cell)] + Array(repeating: .rotate(cell), count: piece.turn)))
        }
        for index in deal.cells.indices {
            guard let piece = deal.cells[index], piece.isFixed, piece.kind.isRotatable,
                  let target = solved.cells[index] else { continue }
            let spins = (target.turn - piece.turn + piece.kind.turns) % piece.kind.turns
            if spins > 0 { steps.append((index, Array(repeating: .rotate(deal.cell(index)), count: spins))) }
        }
        var board = deal
        var moves: [Move] = []
        while !steps.isEmpty {
            let lit = trace(board)
            let next = steps.firstIndex { lit.crossings[$0.index] != 0 || lit.reached[$0.index] } ?? 0
            moves += steps[next].moves
            board = replay(steps[next].moves, on: board)
            steps.remove(at: next)
        }
        return moves
    }

    /// The pieces a deal is built from: enough prisms and half-mirrors to
    /// give every lantern a beam of its own (a mixed one takes two), enough
    /// color for the mixes, the rest mirrors and cellophane. Prisms, then
    /// cellophane, first: they need white light.
    private static func plan(pieces: Int, splits: Int, mixes: Int, kinds: [Kind],
                             using rng: inout SeededRandom) -> [Kind] {
        let canPrism = kinds.contains(.prism)
        let canSplit = kinds.contains(.splitter)
        var plan: [Kind] = []
        var splits = splits
        while splits > 0, canPrism || canSplit {
            let prism = canPrism && (!canSplit || splits >= 2 && rng.next() % 2 == 0)
            plan.append(prism ? .prism : .splitter)
            splits -= prism ? 2 : 1
        }
        let filters = Light.primaries.map(Kind.filter).filter(kinds.contains)
        if mixes > 0, !plan.contains(.prism), !filters.isEmpty {
            plan += pick(2, of: filters, using: &rng)
        }
        while plan.count < pieces {
            let filter = filters.isEmpty || rng.next() % 3 != 0 ? nil : filters[Int(rng.next() % UInt64(filters.count))]
            plan.append(filter ?? .mirror)
        }
        let colors = plan.filter { $0 != .mirror && $0 != .splitter }
        return colors.filter { $0 == .prism } + colors.filter { $0 != .prism }
            + shuffled(plan.filter { $0 == .mirror || $0 == .splitter }, using: &rng)
    }

    /// A flashlight on side `side` (0 top, 1 right, 2 bottom, 3 left), off
    /// the corners, shining across the board.
    private static func placeSource(on side: Int, in board: inout Board, using rng: inout SeededRandom) {
        let along = side % 2 == 0 ? board.width : board.height
        let offset = 1 + Int(rng.next() % UInt64(along - 2))
        let cell = switch side {
        case 0: Cell(x: offset, y: board.height - 1)
        case 1: Cell(x: board.width - 1, y: offset)
        case 2: Cell(x: offset, y: 0)
        default: Cell(x: 0, y: offset)
        }
        board[cell] = Piece(kind: .source, turn: (side + 2) % 4, isFixed: true)
    }

    /// Drops `kind` on the last run of some beam — never upstream of the
    /// pieces already down, which it would rob of their light — turned so it
    /// changes the light: a prism faces a white beam, cellophane sits on one
    /// (a mirror goes down instead when no white is left). Preferred: a spot
    /// that leaves every beam it sends out room to run; while the board is
    /// short of places for mixed lanterns, one that makes two colors cross.
    private static func place(_ kind: Kind, in board: inout Board, mixes: Int, using rng: inout SeededRandom) -> Bool {
        let lit = trace(board)
        let runs = lastRuns(on: board, lit)
        let needsWhite = kind != .mirror && kind != .splitter
        let open = needsWhite ? runs.filter { lit.crossings[$0.index] & 1 << ($0.heading * 4) != 0 } : runs
        guard !open.isEmpty else {
            return needsWhite && kind != .prism && place(.mirror, in: &board, mixes: mixes, using: &rng)
        }
        var roomy: [Board] = []
        var any: [Board] = []
        for (index, heading) in open {
            for turn in kind == .prism ? [heading] : Array(0..<kind.turns) {
                let piece = Piece(kind: kind, turn: turn)
                var next = board
                next.cells[index] = piece
                any.append(next)
                let cell = board.cell(index)
                if exits(piece, heading: heading, light: .white).allSatisfy({ exit in
                    let ahead = Cell(x: cell.x + steps[exit.heading].x, y: cell.y + steps[exit.heading].y)
                    return board.contains(ahead) && board[ahead] == nil
                }) {
                    roomy.append(next)
                }
            }
        }
        var choices = roomy.isEmpty ? any : roomy
        let crossings = mixCells(on: board, lit).count
        if !needsWhite, crossings < mixes {
            let crossing = choices.filter { mixCells(on: $0, trace($0)).count > crossings }
            if !crossing.isEmpty { choices = crossing }
        }
        board = choices[Int(rng.next() % UInt64(choices.count))]
        return true
    }

    /// Mixed lanterns where beams of different colors cross; plain ones on
    /// the last run of a beam. Each wants whatever light reaches it.
    private static func placeLanterns(mixed: Int, plain: Int, in board: inout Board, using rng: inout SeededRandom) {
        for wantsMix in Array(repeating: true, count: mixed) + Array(repeating: false, count: plain) {
            let lit = trace(board)
            let single = lastRuns(on: board, lit).map(\.index).filter { index in
                (0..<4).filter { lit.crossings[index] & 0xF << ($0 * 4) != 0 }.count == 1
            }
            let candidates = wantsMix ? mixCells(on: board, lit) : single
            guard !candidates.isEmpty else { continue }
            let index = candidates[Int(rng.next() % UInt64(candidates.count))]
            board.cells[index] = Piece(kind: .lantern(.white), isFixed: true)
        }
        let lit = trace(board)
        for (index, _) in board.lanterns {
            let light = lit.received[index]
            board.cells[index] = light.isEmpty ? nil : Piece(kind: .lantern(light), isFixed: true)
        }
    }

    /// Empty cells where beams of two or more colors, and no white, cross,
    /// every one of them on its last run.
    private static func mixCells(on board: Board, _ lit: Trace) -> [Int] {
        let runs = lastRuns(on: board, lit)
        return Set(runs.map(\.index)).sorted().filter { index in
            lit.crossings[index] & 0x1111 == 0
                && Light.primaries.filter { !lit.headings(index, of: $0).isEmpty }.count > 1
                && (0..<4).allSatisfy { heading in
                    lit.crossings[index] & 0xF << (heading * 4) == 0 || runs.contains { $0 == (index, heading) }
                }
        }
    }

    /// Empty cells a beam crosses on its way off the board or into a wall,
    /// with nothing left to turn or stop it: cells and headings, in board order.
    private static func lastRuns(on board: Board, _ lit: Trace) -> [(index: Int, heading: Int)] {
        board.cells.indices.flatMap { index in
            (0..<4).compactMap { heading -> (index: Int, heading: Int)? in
                guard board.cells[index] == nil, lit.crossings[index] & 0xF << (heading * 4) != 0 else { return nil }
                guard let end = runEnd(from: index, heading: heading, on: board) else { return (index, heading) }
                let kind = board.cells[end]?.kind
                return kind == .wall || kind == .source ? (index, heading) : nil
            }
        }
    }

    /// The first piece straight ahead of cell `index`; nil at the board's edge.
    private static func runEnd(from index: Int, heading: Int, on board: Board) -> Int? {
        var cell = board.cell(index)
        while true {
            cell = Cell(x: cell.x + steps[heading].x, y: cell.y + steps[heading].y)
            guard board.contains(cell) else { return nil }
            if board[cell] != nil { return board.index(cell) }
        }
    }

    /// Takes away any piece the lanterns don't need: lifting it changes no
    /// lantern's light.
    private static func dropUselessPieces(in board: inout Board) {
        var changed = true
        while changed {
            changed = false
            let lanterns = board.lanterns
            let received = trace(board).received
            for index in board.cells.indices where board.cells[index].map({ !$0.isFixed }) ?? false {
                var without = board
                without.cells[index] = nil
                let after = trace(without).received
                if lanterns.allSatisfy({ after[$0.index] == received[$0.index] }) {
                    board = without
                    changed = true
                    break
                }
            }
        }
    }

    static func pick<T>(_ count: Int, of items: [T], using rng: inout SeededRandom) -> [T] {
        Array(shuffled(items, using: &rng).prefix(count))
    }

    /// Fisher–Yates on our own RNG: the standard library's shuffle may change
    /// between Swift versions, and with it every level.
    static func shuffled<T>(_ items: [T], using rng: inout SeededRandom) -> [T] {
        var items = items
        for index in stride(from: items.count - 1, to: 0, by: -1) {
            items.swapAt(index, Int(rng.next() % UInt64(index + 1)))
        }
        return items
    }
}
