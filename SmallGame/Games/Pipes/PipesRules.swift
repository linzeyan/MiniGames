import Foundation

/// Pure rules for "Pipe Fixer": the rooftop water tank and the pipes that
/// carry its water to every flat's tap. Shared by both modes: pipe shapes and
/// their openings, turning, and where water goes. The puzzle (turn every pipe
/// until every tap runs and nothing leaks) is here too; the timed rush is in
/// `PipesRush`.
nonisolated enum PipesRules {
    struct Cell: Hashable {
        var x: Int
        var y: Int
    }

    /// Directions 0–3: up, right, down, left. `y` grows up the board, as in SpriteKit.
    static let steps = [Cell(x: 0, y: 1), Cell(x: 1, y: 0), Cell(x: 0, y: -1), Cell(x: -1, y: 0)]

    static func opposite(_ dir: Int) -> Int { (dir + 2) % 4 }

    static func bit(_ dir: Int) -> Int { 1 << dir }

    /// A set of openings turned clockwise by `turn` quarter turns.
    static func rotated(_ mask: Int, by turn: Int) -> Int {
        let turn = (turn % 4 + 4) % 4
        return (mask << turn | mask >> (4 - turn)) & 15
    }

    enum Mode: String, CaseIterable {
        case puzzle
        case rush
    }

    enum Shape: String, CaseIterable, Hashable {
        /// One opening: a tap at the end of a line.
        case end
        case straight
        case elbow
        case tee
        /// Four openings, all joined.
        case cross
        /// Two pipes crossing without meeting: left–right over up–down.
        case bridge

        /// Openings at turn 0.
        var base: Int {
            switch self {
            case .end: 0b0001
            case .straight: 0b0101
            case .elbow: 0b0011
            case .tee: 0b0111
            case .cross, .bridge: 0b1111
            }
        }

        /// Orientations that look different.
        var turns: Int {
            switch self {
            case .end, .elbow, .tee: 4
            case .straight: 2
            case .cross, .bridge: 1
            }
        }

        /// The joined shape whose openings, turned, are `mask`, and that turn.
        static func fitting(_ mask: Int) -> (shape: Shape, turn: Int) {
            for shape in [Shape.end, .straight, .elbow, .tee, .cross] {
                for turn in 0..<shape.turns where PipesRules.rotated(shape.base, by: turn) == mask {
                    return (shape, turn)
                }
            }
            return (.cross, 0)
        }
    }

    enum Role: Hashable {
        case pipe
        /// A water tank, by number: the water's color.
        case tank(Int)
        /// A flat's tap, wanting water from that tank.
        case faucet(Int)
    }

    struct Pipe: Hashable {
        var shape: Shape
        var turn = 0
        var role = Role.pipe
        var isLocked = false

        var mask: Int { PipesRules.rotated(shape.base, by: turn) }

        var isTank: Bool {
            if case .tank = role { true } else { false }
        }

        /// Tanks and locked pipes stay put; crosses and bridges look the same every way.
        var canTurn: Bool { !isLocked && !isTank && shape.turns > 1 }

        /// A bridge carries water in two channels, 0 left–right and 1
        /// up–down; everything else in one.
        func channel(_ dir: Int) -> Int {
            shape == .bridge && dir % 2 == 0 ? 1 : 0
        }

        func openings(channel: Int) -> Int {
            guard shape == .bridge else { return mask }
            return channel == 0 ? 0b1010 : 0b0101
        }

        /// Where water entering through side `from` comes out, if it can enter there.
        func exit(from: Int) -> Int? {
            guard mask & PipesRules.bit(from) != 0 else { return nil }
            switch shape {
            case .straight, .bridge: return PipesRules.opposite(from)
            case .elbow: return (mask & ~PipesRules.bit(from)).trailingZeroBitCount
            default: return nil
            }
        }
    }

    struct Board: Hashable {
        let width: Int
        let height: Int
        var cells: [Pipe?]

        init(width: Int, height: Int) {
            self.width = width
            self.height = height
            cells = Array(repeating: nil, count: width * height)
        }

        func contains(_ cell: Cell) -> Bool {
            (0..<width).contains(cell.x) && (0..<height).contains(cell.y)
        }

        func index(_ cell: Cell) -> Int { cell.y * width + cell.x }

        func cell(_ index: Int) -> Cell { Cell(x: index % width, y: index / width) }

        func neighbor(_ cell: Cell, _ dir: Int) -> Cell? {
            let next = Cell(x: cell.x + steps[dir].x, y: cell.y + steps[dir].y)
            return contains(next) ? next : nil
        }

        subscript(cell: Cell) -> Pipe? {
            get { cells[index(cell)] }
            set { cells[index(cell)] = newValue }
        }

        var tanks: [(index: Int, tank: Int)] {
            cells.indices.compactMap { index in
                if case .tank(let tank) = cells[index]?.role { (index, tank) } else { nil }
            }
        }

        var faucets: [(index: Int, tank: Int)] {
            cells.indices.compactMap { index in
                if case .faucet(let tank) = cells[index]?.role { (index, tank) } else { nil }
            }
        }
    }

    // MARK: - Water

    /// Water leaving `cell` through side `dir` with nothing to take it.
    struct Leak: Hashable {
        let cell: Cell
        let dir: Int
    }

    struct Flow {
        /// The tanks whose water fills each channel, a bit per tank, at `cell * 2 + channel`.
        var water: [UInt8]
        /// Pipes from the tank to each channel, for the fill animation.
        var depth: [Int]
        var leaks: Set<Leak> = []

        init(count: Int) {
            water = Array(repeating: 0, count: count * 2)
            depth = Array(repeating: .max, count: count * 2)
        }

        func isWet(_ index: Int) -> Bool { water[index * 2] != 0 || water[index * 2 + 1] != 0 }

        /// Water from both tanks met here.
        var mixed: [Int] {
            water.indices.filter { water[$0].nonzeroBitCount > 1 }.map { $0 / 2 }
        }
    }

    /// Every tank's water, followed pipe to pipe through openings that meet;
    /// an opening facing the edge or a pipe without the matching opening leaks.
    static func flow(_ board: Board) -> Flow {
        var flow = Flow(count: board.cells.count)
        for (start, tank) in board.tanks {
            let tag = UInt8(1) << tank
            var queue = [(index: start, channel: 0)]
            flow.water[start * 2] |= tag
            flow.depth[start * 2] = 0
            var head = 0
            while head < queue.count {
                let (index, channel) = queue[head]
                head += 1
                guard let pipe = board.cells[index] else { continue }
                let cell = board.cell(index)
                let openings = pipe.openings(channel: channel)
                for dir in 0..<4 where openings & bit(dir) != 0 {
                    let back = opposite(dir)
                    guard let next = board.neighbor(cell, dir), let other = board[next],
                          other.mask & bit(back) != 0 else {
                        flow.leaks.insert(Leak(cell: cell, dir: dir))
                        continue
                    }
                    let slot = board.index(next) * 2 + other.channel(back)
                    flow.depth[slot] = min(flow.depth[slot], flow.depth[index * 2 + channel] + 1)
                    guard flow.water[slot] & tag == 0 else { continue }
                    flow.water[slot] |= tag
                    queue.append((board.index(next), other.channel(back)))
                }
            }
        }
        return flow
    }

    /// Every tap runs with its own tank's water, no water leaks and no two
    /// tanks' water meets.
    static func isSolved(_ board: Board, _ flow: Flow) -> Bool {
        let faucets = board.faucets
        return !faucets.isEmpty && flow.leaks.isEmpty && flow.mixed.isEmpty
            && faucets.allSatisfy { flow.water[$0.index * 2] == UInt8(1) << $0.tank }
    }

    static func isSolved(_ board: Board) -> Bool {
        isSolved(board, flow(board))
    }

    // MARK: - Puzzle

    /// A dealt puzzle: the board turned out of place, and the openings every
    /// cell has in the way it was built.
    struct Puzzle {
        let number: Int
        let board: Board
        let solution: [Int]
        /// Cells nearest the tanks first, along the built pipes: the order
        /// the hint and the demo fix them in.
        let order: [Int]
    }

    /// A puzzle in play. Every turn goes on the history for undo; a hint
    /// turns one cell right and locks it, and stays through undo and restart.
    struct PuzzleSession {
        let puzzle: Puzzle
        private(set) var board: Board
        private var history: [Board] = []
        private(set) var hinted: Set<Int> = []

        init(puzzle: Puzzle) {
            self.puzzle = puzzle
            board = puzzle.board
        }

        var canUndo: Bool { !history.isEmpty }
        var canRestart: Bool { board != withHints(puzzle.board) }
        var flow: Flow { PipesRules.flow(board) }
        var isSolved: Bool { PipesRules.isSolved(board) }

        func isRight(_ index: Int) -> Bool {
            board.cells[index]?.mask == puzzle.solution[index]
        }

        /// The cell the hint would fix: the first one out of place, nearest the tanks.
        var nextWrong: Int? {
            puzzle.order.first { !isRight($0) && board.cells[$0]?.canTurn == true }
        }

        mutating func rotate(_ cell: Cell) -> Bool {
            guard board.contains(cell), var pipe = board[cell], pipe.canTurn else { return false }
            history.append(board)
            pipe.turn = (pipe.turn + 1) % pipe.shape.turns
            board[cell] = pipe
            return true
        }

        mutating func undo() {
            guard let last = history.popLast() else { return }
            board = withHints(last)
        }

        mutating func restart() {
            guard canRestart else { return }
            history.append(board)
            board = withHints(puzzle.board)
        }

        /// Turns the first wrong cell right and locks it.
        mutating func hint() -> Cell? {
            guard let index = nextWrong else { return nil }
            hinted.insert(index)
            board = withHints(board)
            return board.cell(index)
        }

        private func withHints(_ board: Board) -> Board {
            var board = board
            for index in hinted {
                guard var pipe = board.cells[index] else { continue }
                pipe.turn = Shape.fitting(puzzle.solution[index]).turn
                pipe.isLocked = true
                board.cells[index] = pipe
            }
            return board
        }
    }
}
