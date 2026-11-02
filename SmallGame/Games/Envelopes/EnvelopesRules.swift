/// Pure rules for "Lucky Doubles": a 4×4 table of red envelopes. A swipe
/// slides every envelope as far as it goes; two of the same amount that meet
/// become one envelope of double the amount, and each envelope joins at most
/// one such merge per swipe. Every swipe that moves anything deals a new
/// envelope, 2 nine times in ten, 4 otherwise, onto a random empty cell. The
/// run ends when no swipe would move anything.
enum EnvelopesRules {
    typealias Direction = SwipeReader.Direction

    static let side = 4
    /// The gold envelope: the first one in a run sets off the firecrackers.
    static let goldValue = 2048
    static let openingEnvelopes = 2
    /// Share of dealt envelopes that are 2s; the rest are 4s.
    static let twoShare = 0.9

    /// Row 0 is the bottom row, as in a SpriteKit scene.
    struct Cell: Hashable {
        let column: Int
        let row: Int

        init(_ column: Int, _ row: Int) {
            self.column = column
            self.row = row
        }
    }

    /// The amounts on the table; 0 is an empty cell.
    struct Board: Equatable {
        private var values: [Int]

        init() {
            values = Array(repeating: 0, count: side * side)
        }

        /// Rows as they read on screen, top row first, 0 for empty — the
        /// layout tests write boards in.
        init(_ rows: [[Int]]) {
            precondition(rows.count == side && rows.allSatisfy { $0.count == side }, "a board is 4×4")
            values = rows.reversed().flatMap { $0 }
        }

        var rows: [[Int]] {
            (0..<side).reversed().map { row in Array(values[row * side..<(row + 1) * side]) }
        }

        subscript(cell: Cell) -> Int {
            get { values[cell.row * side + cell.column] }
            set { values[cell.row * side + cell.column] = newValue }
        }

        static var cells: [Cell] {
            (0..<side).flatMap { row in (0..<side).map { Cell($0, row) } }
        }

        var emptyCells: [Cell] {
            Self.cells.filter { self[$0] == 0 }
        }

        /// Some swipe still moves something: a cell is free, or two
        /// neighbors hold the same amount.
        var canSlide: Bool {
            Self.cells.contains { cell in
                let value = self[cell]
                if value == 0 { return true }
                let right = Cell(cell.column + 1, cell.row)
                let above = Cell(cell.column, cell.row + 1)
                return (right.column < side && self[right] == value) || (above.row < side && self[above] == value)
            }
        }

        /// Each line the envelopes slide along, ordered from the edge they
        /// slide toward.
        static func lines(toward direction: Direction) -> [[Cell]] {
            let ahead = Array(0..<side)
            let back = Array(ahead.reversed())
            return ahead.map { line in
                switch direction {
                case .left: ahead.map { Cell($0, line) }
                case .right: back.map { Cell($0, line) }
                case .down: ahead.map { Cell(line, $0) }
                case .up: back.map { Cell(line, $0) }
                }
            }
        }

        /// Slides every envelope toward `direction`. Envelopes nearest the
        /// edge settle first, so `2 2 2 2` slid left is `4 4`, never `8`:
        /// an envelope that just merged takes no second one this swipe.
        func slid(_ direction: Direction) -> (board: Board, slide: Slide) {
            var board = Board()
            var moves: [Move] = []
            var merges: [Merge] = []
            for line in Self.lines(toward: direction) {
                var next = 0
                var lastCanMerge = false
                for from in line where self[from] != 0 {
                    let value = self[from]
                    if lastCanMerge, board[line[next - 1]] == value {
                        let to = line[next - 1]
                        board[to] = value * 2
                        merges.append(Merge(cell: to, value: value * 2))
                        moves.append(Move(from: from, to: to))
                        lastCanMerge = false
                    } else {
                        let to = line[next]
                        board[to] = value
                        moves.append(Move(from: from, to: to))
                        next += 1
                        lastCanMerge = true
                    }
                }
            }
            return (board, Slide(moves: moves, merges: merges))
        }
    }

    /// An envelope's trip in a swipe; `from == to` for one that stayed put.
    struct Move: Equatable {
        let from: Cell
        let to: Cell
    }

    /// Two envelopes that met at `cell` and became one of `value`.
    struct Merge: Equatable {
        let cell: Cell
        let value: Int
    }

    struct Slide: Equatable {
        let moves: [Move]
        let merges: [Merge]

        /// What the swipe scores: the amounts of the envelopes it made.
        var points: Int { merges.reduce(0) { $0 + $1.value } }
    }

    struct Spawn: Equatable {
        let cell: Cell
        let value: Int
    }

    /// One swipe that moved something, for the scene to animate.
    struct Turn {
        let slide: Slide
        let spawn: Spawn?
        /// This swipe made the run's first gold envelope.
        let struckGold: Bool
    }

    /// A 2 or a 4 for the next envelope.
    static func dealtValue(_ rng: inout SeededRandom) -> Int {
        rng.unit() < twoShare ? 2 : 4
    }

    /// A new envelope on a random empty cell; nil when the table is full.
    static func spawn(on board: Board, rng: inout SeededRandom) -> Spawn? {
        let empty = board.emptyCells
        guard !empty.isEmpty else { return nil }
        let cell = empty[Int(rng.next() % UInt64(empty.count))]
        return Spawn(cell: cell, value: dealtValue(&rng))
    }

    /// A run: the table, its score and its dealer. Seeded, so the same seed
    /// and the same swipes replay the same run.
    struct Game {
        private(set) var board: Board
        private(set) var score = 0
        /// Swipes that moved something; one that moved nothing isn't a turn.
        private(set) var turns = 0
        private(set) var hasStruckGold = false
        private var rng: SeededRandom

        init(seed: UInt64) {
            rng = SeededRandom(seed: seed)
            board = Board()
            for _ in 0..<openingEnvelopes {
                if let spawn = EnvelopesRules.spawn(on: board, rng: &rng) {
                    board[spawn.cell] = spawn.value
                }
            }
        }

        /// A run that starts from a laid-out table (tests, the showcase).
        init(board: Board, seed: UInt64) {
            rng = SeededRandom(seed: seed)
            self.board = board
            hasStruckGold = Board.cells.contains { board[$0] >= goldValue }
        }

        var isOver: Bool { !board.canSlide }

        /// Plays a swipe. nil when it moves nothing: no new envelope, no turn.
        mutating func slide(_ direction: Direction) -> Turn? {
            let (slid, slide) = board.slid(direction)
            guard slid != board else { return nil }
            board = slid
            score += slide.points
            turns += 1
            let struckGold = !hasStruckGold && slide.merges.contains { $0.value >= goldValue }
            hasStruckGold = hasStruckGold || struckGold
            let spawn = EnvelopesRules.spawn(on: board, rng: &rng)
            if let spawn {
                board[spawn.cell] = spawn.value
            }
            return Turn(slide: slide, spawn: spawn, struckGold: struckGold)
        }
    }

    /// The demo bot's corner strategy: down, then left, then right, and up
    /// only when nothing else moves — the big envelopes pile into the
    /// bottom-left corner.
    static let demoPreference: [Direction] = [.down, .left, .right, .up]

    static func demoChoice(_ board: Board) -> Direction? {
        demoPreference.first { board.slid($0).board != board }
    }
}
