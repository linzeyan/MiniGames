import Foundation

/// Puzzle levels: the difficulty knobs and the seeded generator.
nonisolated extension PipesRules {
    static let locksFrom = 41
    static let bridgesFrom = 61
    static let twinTanksFrom = 91

    // MARK: - Knobs

    static func size(level: Int) -> (width: Int, height: Int) {
        (Int(DifficultyCurve.value(at: level, from: 4, to: 8.99)),
         Int(DifficultyCurve.value(at: level, from: 5, to: 11.99)))
    }

    static func locks(level: Int) -> Int {
        level < locksFrom ? 0 : Int(DifficultyCurve.value(at: level, from: 1, to: 4.99))
    }

    static func bridges(level: Int) -> Int {
        level < bridgesFrom ? 0 : Int(DifficultyCurve.value(at: level, from: 1, to: 3.99))
    }

    /// Two tanks on every other level from `twinTanksFrom`.
    static func tanks(level: Int) -> Int {
        level >= twinTanksFrom && level % 2 == 1 ? 2 : 1
    }

    // MARK: - Generation

    /// Level `number`, seeded by its number: a tree of pipes grown from the
    /// tank (or a forest from two) over every cell, a tap on every branch
    /// end, then every pipe turned at random.
    static func puzzle(_ number: Int) -> Puzzle {
        let (width, height) = size(level: number)
        var rng = SeededRandom(seed: mix(UInt64(max(1, number))))
        var attempt = 0
        while true {
            let bridges = attempt < 200 ? bridges(level: number) : 0
            let tanks = attempt < 400 ? tanks(level: number) : 1
            if let grown = grow(width: width, height: height, tanks: tanks, bridges: bridges, using: &rng) {
                return deal(number, grown, locks: locks(level: number), using: &rng)
            }
            attempt += 1
        }
    }

    /// SplitMix64: neighboring level numbers make unrelated seeds.
    static func mix(_ value: UInt64) -> UInt64 {
        var mixed = value &+ 0x9E37_79B9_7F4A_7C15
        mixed = (mixed ^ mixed >> 30) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ mixed >> 27) &* 0x94D0_49BB_1331_11EB
        return mixed ^ mixed >> 31
    }

    private struct Grown {
        var board: Board
        /// Openings per cell.
        var links: [Int]
        /// The tank feeding each channel, at `cell * 2 + channel`.
        var owner: [Int]
        var tanks: [Int]
        var bridges: Set<Int>
    }

    private static func pick(_ count: Int, using rng: inout SeededRandom) -> Int {
        Int(rng.next() % UInt64(count))
    }

    /// Randomized Prim over the cells; a bridge's channel is two links at
    /// once, through to the cell beyond, and is taken as soon as it opens up
    /// so the cells on both sides can't both be reached another way first.
    private static func grow(width: Int, height: Int, tanks count: Int, bridges wanted: Int,
                             using rng: inout SeededRandom) -> Grown? {
        let board = Board(width: width, height: height)
        let total = width * height
        let tanks = placeTanks(count, on: board, using: &rng)
        let bridges = placeBridges(wanted, on: board, avoiding: tanks, using: &rng)
        var grown = Grown(board: board, links: Array(repeating: 0, count: total),
                          owner: Array(repeating: -1, count: total * 2), tanks: tanks, bridges: bridges)
        var frontier: [(from: Int, dir: Int)] = []
        func visit(_ index: Int, _ tank: Int) {
            grown.owner[index * 2] = tank
            for dir in 0..<4 where board.neighbor(board.cell(index), dir) != nil {
                frontier.append((index, dir))
            }
        }
        for (tank, index) in tanks.enumerated() {
            visit(index, tank)
        }
        while !frontier.isEmpty {
            let opening = bridges.isEmpty ? [] : frontier.indices.filter { opensBridge(frontier[$0], grown) }
            let chosen = opening.isEmpty ? pick(frontier.count, using: &rng)
                : opening[pick(opening.count, using: &rng)]
            let (from, dir) = frontier.remove(at: chosen)
            let tank = grown.owner[from * 2]
            guard let to = board.neighbor(board.cell(from), dir).map(board.index) else { continue }
            let back = opposite(dir)
            if bridges.contains(to) {
                guard opensBridge((from, dir), grown),
                      let beyond = board.neighbor(board.cell(to), dir) else { continue }
                let far = board.index(beyond)
                grown.owner[to * 2 + (dir % 2 == 0 ? 1 : 0)] = tank
                grown.links[from] |= bit(dir)
                grown.links[to] |= bit(dir) | bit(back)
                grown.links[far] |= bit(back)
                visit(far, tank)
            } else if grown.owner[to * 2] < 0 {
                grown.links[from] |= bit(dir)
                grown.links[to] |= bit(back)
                visit(to, tank)
            }
        }
        return isWhole(grown) ? grown : nil
    }

    /// Whether this link enters a bridge whose channel and far side are still free.
    private static func opensBridge(_ link: (from: Int, dir: Int), _ grown: Grown) -> Bool {
        let board = grown.board
        guard let to = board.neighbor(board.cell(link.from), link.dir).map(board.index), grown.bridges.contains(to),
              grown.owner[to * 2 + (link.dir % 2 == 0 ? 1 : 0)] < 0,
              let beyond = board.neighbor(board.cell(to), link.dir).map(board.index) else { return false }
        return !grown.bridges.contains(beyond) && grown.owner[beyond * 2] < 0
    }

    /// Every cell reached, both of each bridge's channels used, and every
    /// tank feeding at least two taps and a fair share of the roof.
    private static func isWhole(_ grown: Grown) -> Bool {
        let total = grown.links.count
        for index in 0..<total where grown.owner[index * 2] < 0 { return false }
        for index in grown.bridges where grown.owner[index * 2 + 1] < 0 { return false }
        guard grown.tanks.count > 1 else { return true }
        for tank in grown.tanks.indices {
            let cells = (0..<total).filter { grown.owner[$0 * 2] == tank }
            let taps = cells.filter { !grown.tanks.contains($0) && grown.links[$0].nonzeroBitCount == 1 }
            if cells.count * 4 < total || taps.count < 2 { return false }
        }
        return true
    }

    /// One tank anywhere; two in opposite halves of the roof.
    private static func placeTanks(_ count: Int, on board: Board, using rng: inout SeededRandom) -> [Int] {
        if count == 1 {
            return [pick(board.cells.count, using: &rng)]
        }
        let half = board.height / 2
        let low = Cell(x: pick(board.width, using: &rng), y: pick(half, using: &rng))
        let high = Cell(x: pick(board.width, using: &rng), y: board.height - 1 - pick(half, using: &rng))
        return [board.index(high), board.index(low)]
    }

    /// Bridges off the edge, away from the tanks and not touching, so
    /// each channel has a free cell on both sides when it's reached.
    private static func placeBridges(_ count: Int, on board: Board, avoiding tanks: [Int],
                                     using rng: inout SeededRandom) -> Set<Int> {
        guard board.width >= 3, board.height >= 3 else { return [] }
        var bridges: Set<Int> = []
        for _ in 0..<200 where bridges.count < count {
            let cell = Cell(x: 1 + pick(board.width - 2, using: &rng), y: 1 + pick(board.height - 2, using: &rng))
            let clear = tanks.allSatisfy { abs(board.cell($0).x - cell.x) + abs(board.cell($0).y - cell.y) > 1 }
                && bridges.allSatisfy { max(abs(board.cell($0).x - cell.x), abs(board.cell($0).y - cell.y)) >= 2 }
            if clear { bridges.insert(board.index(cell)) }
        }
        return bridges
    }

    /// Pipes from the grown links, some locked the right way, the rest
    /// turned at random until the board isn't solved.
    private static func deal(_ number: Int, _ grown: Grown, locks: Int, using rng: inout SeededRandom) -> Puzzle {
        var board = grown.board
        for index in board.cells.indices {
            if grown.bridges.contains(index) {
                board.cells[index] = Pipe(shape: .bridge)
                continue
            }
            let fit = Shape.fitting(grown.links[index])
            var pipe = Pipe(shape: fit.shape, turn: fit.turn)
            if let tank = grown.tanks.firstIndex(of: index) {
                pipe.role = .tank(tank)
            } else if fit.shape == .end {
                pipe.role = .faucet(grown.owner[index * 2])
            }
            board.cells[index] = pipe
        }
        var lockable = board.cells.indices.filter {
            board.cells[$0]?.role == .pipe && [.straight, .elbow, .tee].contains(board.cells[$0]?.shape)
        }
        for _ in 0..<min(locks, lockable.count) {
            board.cells[lockable.remove(at: pick(lockable.count, using: &rng))]?.isLocked = true
        }
        for index in board.cells.indices {
            guard var pipe = board.cells[index], pipe.canTurn else { continue }
            pipe.turn = pick(pipe.shape.turns, using: &rng)
            board.cells[index] = pipe
        }
        while isSolved(board) {
            let turnable = board.cells.indices.filter { board.cells[$0]?.canTurn == true }
            guard let index = turnable.isEmpty ? nil : turnable[pick(turnable.count, using: &rng)],
                  var pipe = board.cells[index] else { break }
            pipe.turn = (pipe.turn + 1) % pipe.shape.turns
            board.cells[index] = pipe
        }
        return Puzzle(number: number, board: board, solution: grown.links, order: order(grown))
    }

    /// Cells in the order water reaches them along the built pipes.
    private static func order(_ grown: Grown) -> [Int] {
        let board = grown.board
        var seen = Set(grown.tanks)
        var queue = grown.tanks
        var head = 0
        while head < queue.count {
            let index = queue[head]
            head += 1
            for dir in 0..<4 where grown.links[index] & bit(dir) != 0 {
                guard let next = board.neighbor(board.cell(index), dir).map(board.index),
                      seen.insert(next).inserted else { continue }
                queue.append(next)
            }
        }
        return queue
    }
}
