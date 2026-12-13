import Foundation

/// Pure rules for "Light the Lanterns": a flashlight's white beam bounced
/// off mirrors, split by half-mirrors and prisms and tinted by cellophane
/// until every lantern in the alley glows its own color. No timer and no
/// losing. Level `n` is the same board for every player — generated from its
/// number, with the way it was built replayed before it's dealt.
enum PrismRules {
    /// Additive light: a lantern lit by red and green glows yellow.
    struct Light: OptionSet, Hashable {
        let rawValue: UInt8
        static let red = Light(rawValue: 1)
        static let green = Light(rawValue: 2)
        static let blue = Light(rawValue: 4)
        static let white: Light = [.red, .green, .blue]
        static let primaries: [Light] = [.red, .green, .blue]

        var hues: Int { rawValue.nonzeroBitCount }
    }

    struct Cell: Hashable {
        var x: Int
        var y: Int
    }

    /// Headings 0–3: up, right, down, left. `y` grows up the board, as in SpriteKit.
    static let steps = [Cell(x: 0, y: 1), Cell(x: 1, y: 0), Cell(x: 0, y: -1), Cell(x: -1, y: 0)]

    enum Kind: Hashable {
        case wall
        /// Shines white toward its turn's heading.
        case source
        /// Glows when the light reaching it is exactly this color.
        case lantern(Light)
        /// Turn 0 is `/`, turn 1 is `\`; both faces reflect.
        case mirror
        /// A half-silvered mirror: half the beam goes on, half reflects.
        case splitter
        /// White entering its back face (heading == turn) fans out: red
        /// straight on, green to the left, blue to the right. Anything else
        /// passes straight through.
        case prism
        /// Cellophane: lets only its own color through.
        case filter(Light)

        var turns: Int {
            switch self {
            case .mirror, .splitter: 2
            case .prism, .source: 4
            default: 1
            }
        }

        var isRotatable: Bool { self == .mirror || self == .splitter || self == .prism }

        /// The pieces that work the light: mirrors, half-mirrors, prisms, cellophane.
        var isOptic: Bool {
            if case .filter = self { return true }
            return isRotatable
        }
    }

    struct Piece: Hashable {
        var kind: Kind
        var turn = 0
        /// Dealt on the board: turns, but never moves.
        var isFixed = false

        var isLantern: Bool {
            if case .lantern = kind { true } else { false }
        }
    }

    struct Board: Hashable {
        let width: Int
        let height: Int
        var cells: [Piece?]
        /// Pieces still to place; a placed piece leaves a hole, so the tray
        /// doesn't reshuffle under the player's thumb.
        var tray: [Piece?] = []
        /// Lit lanterns aren't enough: every tray piece must be down and
        /// every optic on the board in some beam.
        var mustUseAll = false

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

        subscript(cell: Cell) -> Piece? {
            get { cells[index(cell)] }
            set { cells[index(cell)] = newValue }
        }

        /// Every lantern's cell index and the color it wants.
        var lanterns: [(index: Int, target: Light)] {
            cells.indices.compactMap { index in
                if case .lantern(let target) = cells[index]?.kind { (index, target) } else { nil }
            }
        }
    }

    // MARK: - Light

    struct Segment: Hashable {
        /// In half-cells: a cell's center is (2x + 1, 2y + 1).
        let start: SIMD2<Int>
        let end: SIMD2<Int>
        let light: Light
    }

    struct Trace {
        var segments: [Segment] = []
        /// Light reaching each lantern, indexed like `Board.cells`.
        var received: [Light]
        /// Beams entering each cell, bit `heading * 4 + slot(light)`.
        var crossings: [UInt16]
        /// Pieces some beam reaches.
        var reached: [Bool]

        init(count: Int) {
            received = Array(repeating: [], count: count)
            crossings = Array(repeating: 0, count: count)
            reached = Array(repeating: false, count: count)
        }

        /// All light crossing cell `index`.
        func passing(_ index: Int) -> Light {
            var light: Light = []
            for bit in 0..<16 where crossings[index] & 1 << bit != 0 {
                light.formUnion(PrismRules.light(slot: bit % 4))
            }
            return light
        }

        /// Headings of the beams of `light` crossing cell `index`.
        func headings(_ index: Int, of light: Light) -> [Int] {
            (0..<4).filter { crossings[index] & 1 << ($0 * 4 + slot(light)) != 0 }
        }
    }

    /// A beam's color as one of four slots: white, red, green, blue. Beams
    /// are only ever white or a single primary — colors mix in lanterns,
    /// never in the air.
    static func slot(_ light: Light) -> Int {
        light == .white ? 0 : light.rawValue.trailingZeroBitCount + 1
    }

    static func light(slot: Int) -> Light {
        slot == 0 ? .white : Light(rawValue: 1 << (slot - 1))
    }

    /// Where a mirror sends a beam: `/` swaps up with right and down with
    /// left, `\` swaps up with left and down with right.
    static func reflect(_ heading: Int, turn: Int) -> Int {
        turn == 0 ? heading ^ 1 : 3 - heading
    }

    /// The beams leaving `piece` when one heading `heading` enters it.
    static func exits(_ piece: Piece, heading: Int, light: Light) -> [(heading: Int, light: Light)] {
        switch piece.kind {
        case .wall, .source, .lantern: []
        case .mirror: [(reflect(heading, turn: piece.turn), light)]
        case .splitter: [(heading, light), (reflect(heading, turn: piece.turn), light)]
        case .prism:
            light == .white && heading == piece.turn
                ? [(heading, .red), ((heading + 3) % 4, .green), ((heading + 1) % 4, .blue)]
                : [(heading, light)]
        case .filter(let color):
            light.isDisjoint(with: color) ? [] : [(heading, light.intersection(color))]
        }
    }

    /// Follows every beam from every flashlight to where it stops: off the
    /// board, into a wall or a lantern, or around a loop back onto itself.
    static func trace(_ board: Board) -> Trace {
        var trace = Trace(count: board.cells.count)
        var beams: [(cell: Cell, heading: Int, light: Light)] = []
        for (index, piece) in board.cells.enumerated() where piece?.kind == .source {
            beams.append((board.cell(index), piece?.turn ?? 0, .white))
        }
        while let beam = beams.popLast() {
            follow(beam, on: board, into: &trace, queue: &beams)
        }
        return trace
    }

    private static func follow(_ beam: (cell: Cell, heading: Int, light: Light), on board: Board,
                               into trace: inout Trace, queue: inout [(cell: Cell, heading: Int, light: Light)]) {
        let step = steps[beam.heading]
        let start = center(beam.cell)
        let bit = UInt16(1) << (beam.heading * 4 + slot(beam.light))
        var cell = beam.cell
        func stop(at end: SIMD2<Int>) {
            trace.segments.append(Segment(start: start, end: end, light: beam.light))
        }
        while true {
            let next = Cell(x: cell.x + step.x, y: cell.y + step.y)
            guard board.contains(next) else { return stop(at: center(cell) &+ SIMD2(step.x, step.y)) }
            let index = board.index(next)
            guard trace.crossings[index] & bit == 0 else { return stop(at: center(next)) }
            trace.crossings[index] |= bit
            guard let piece = board.cells[index] else {
                cell = next
                continue
            }
            trace.reached[index] = true
            switch piece.kind {
            case .wall, .source:
                stop(at: center(cell) &+ SIMD2(step.x, step.y))
            case .lantern:
                stop(at: center(next))
                trace.received[index].formUnion(beam.light)
            default:
                stop(at: center(next))
                for exit in exits(piece, heading: beam.heading, light: beam.light) {
                    queue.append((next, exit.heading, exit.light))
                }
            }
            return
        }
    }

    static func center(_ cell: Cell) -> SIMD2<Int> {
        SIMD2(cell.x * 2 + 1, cell.y * 2 + 1)
    }

    /// Every lantern glows its own color — and there's at least one.
    static func lanternsLit(_ board: Board, _ trace: Trace) -> Bool {
        let lanterns = board.lanterns
        return !lanterns.isEmpty && lanterns.allSatisfy { trace.received[$0.index] == $0.target }
    }

    static func lanternsLit(_ board: Board) -> Bool {
        lanternsLit(board, trace(board))
    }

    /// What a `mustUseAll` board still lacks once its lanterns glow.
    enum Shortfall: Hashable {
        case trayLeft
        /// Optics no beam reaches, by cell index.
        case dark([Int])
    }

    static func shortfall(_ board: Board, _ trace: Trace) -> Shortfall? {
        guard board.mustUseAll else { return nil }
        if board.tray.contains(where: { $0 != nil }) { return .trayLeft }
        let dark = darkOptics(board, trace)
        return dark.isEmpty ? nil : .dark(dark)
    }

    /// Optics on the board that no beam reaches.
    static func darkOptics(_ board: Board, _ trace: Trace) -> [Int] {
        board.cells.indices.filter { board.cells[$0]?.kind.isOptic == true && !trace.reached[$0] }
    }

    /// Every lantern glows its own color; on a `mustUseAll` board the tray
    /// is empty and every optic is in the light as well.
    static func isSolved(_ board: Board, _ trace: Trace) -> Bool {
        lanternsLit(board, trace) && shortfall(board, trace) == nil
    }

    static func isSolved(_ board: Board) -> Bool {
        isSolved(board, trace(board))
    }

    // MARK: - Moves

    enum Move: Hashable {
        case place(slot: Int, at: Cell)
        case rotate(Cell)
        case move(from: Cell, to: Cell)
        case takeBack(Cell)
    }

    /// The board after `move`, or nil when it isn't allowed: placing needs an
    /// empty square, only placed pieces move or go back to the tray, and
    /// walls, flashlights, lanterns and cellophane don't turn.
    static func apply(_ move: Move, to board: Board) -> Board? {
        var board = board
        switch move {
        case let .place(slot, cell):
            guard board.tray.indices.contains(slot), let piece = board.tray[slot],
                  board.contains(cell), board[cell] == nil else { return nil }
            board[cell] = piece
            board.tray[slot] = nil
        case .rotate(let cell):
            guard board.contains(cell), var piece = board[cell], piece.kind.isRotatable else { return nil }
            piece.turn = (piece.turn + 1) % piece.kind.turns
            board[cell] = piece
        case let .move(from, to):
            guard from != to, board.contains(from), board.contains(to), let piece = board[from],
                  !piece.isFixed, board[to] == nil else { return nil }
            board[to] = piece
            board[from] = nil
        case .takeBack(let cell):
            guard board.contains(cell), let piece = board[cell], !piece.isFixed,
                  let slot = board.tray.firstIndex(where: { $0 == nil }) else { return nil }
            board.tray[slot] = piece
            board[cell] = nil
        }
        return board
    }

    /// A level in play: the deal it started from, the board now, and every
    /// board before it for undo. Restarts go on the history too, so a
    /// mistaken restart is one undo away.
    struct Session {
        let start: Board
        private(set) var board: Board
        private var history: [Board] = []

        init(start: Board) {
            self.start = start
            board = start
        }

        init(level: Int) {
            self.init(start: PrismRules.level(level).board)
        }

        var canUndo: Bool { !history.isEmpty }
        var canRestart: Bool { board != start }

        /// Applies the move if it's allowed; a refused one leaves nothing to undo.
        mutating func apply(_ move: Move) -> Bool {
            guard let next = PrismRules.apply(move, to: board) else { return false }
            history.append(board)
            board = next
            return true
        }

        mutating func undo() {
            if let last = history.popLast() {
                board = last
            }
        }

        mutating func restart() {
            guard canRestart else { return }
            history.append(board)
            board = start
        }
    }
}
