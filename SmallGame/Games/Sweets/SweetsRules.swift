import Foundation

/// Pure rules for "Sweet Swap", a match-3 after Candy Crush Saga: swap two
/// neighboring sweets to line up three or more of a kind. Longer lines and
/// corners leave special sweets behind, and specials swapped together combo.
///
/// The rules resolve a whole move up front — every clear, chain reaction,
/// drop, refill and cascade — into a script of `Step`s the scene only plays
/// back. The scene never looks for matches itself, so what's drawn can't
/// drift from the board, and the whole resolution is unit-testable.
///
/// Mode: endless against a move budget. Each score goal reached buys more
/// moves; the run ends when they're spent and the board has settled.
///
/// Moves are this game's levels on the shared `DifficultyCurve`: the move
/// about to be played is level `played + 1`.
enum SweetsRules {
    static let columns = 8
    static let rows = 8
    /// Every sweet kind there is: red, orange, yellow, blue, purple, pink.
    static let kinds = 6
    /// Was 20: with 4 kinds early the goals come fast anyway, but a first
    /// run shouldn't end before the player has seen one.
    static let startMoves = 30
    /// Goal `k` is `goalUnit × k(k+1)/2`: 2500, 7500, 15000… Each one asks
    /// for a bit more than the last, as specials pile up later in a run.
    static let goalUnit = 2500
    /// Per sweet cleared, times the cascade number (×1 for the move itself).
    static let pointsPerSweet = 20

    /// Kinds dealt and refilled at `level`: four through move 114, five
    /// from 115, all six from 250 — one of the curve's steps past 200.
    /// Fewer kinds line up on their own far more often, so early moves
    /// cascade and specials come easily.
    static func kinds(level: Int) -> Int {
        min(kinds, Int(DifficultyCurve.value(at: level, from: 4, to: 7)))
    }

    /// Moves each goal reached on move `level` buys: 15 early, down to the
    /// old 10 by move 400.
    static func bonusMoves(level: Int) -> Int {
        Int(DifficultyCurve.value(at: level, from: 15, to: 10).rounded())
    }

    /// Row 0 is the bottom: sweets fall toward it, as in the scene.
    struct Cell: Hashable, Comparable {
        let column: Int
        let row: Int

        init(_ column: Int, _ row: Int) {
            self.column = column
            self.row = row
        }

        /// Lowest row first, then leftmost: where a cascade's special lands.
        static func < (lhs: Cell, rhs: Cell) -> Bool {
            (lhs.row, lhs.column) < (rhs.row, rhs.column)
        }

        func isNeighbor(of other: Cell) -> Bool {
            abs(column - other.column) + abs(row - other.row) == 1
        }
    }

    /// A stripe clears the line it was made along: a horizontal four makes
    /// a `.row` stripe, which clears its row.
    enum Axis: Hashable {
        case row, column
    }

    enum Sweet: Hashable {
        case plain(Int)
        case striped(Int, Axis)
        case wrapped(Int)
        /// The color bomb has no kind of its own: it takes its partner's.
        case bomb

        var kind: Int? {
            switch self {
            case .plain(let kind), .striped(let kind, _), .wrapped(let kind): kind
            case .bomb: nil
            }
        }

        var isSpecial: Bool {
            if case .plain = self { return false }
            return true
        }
    }

    /// `from` holds the sweet the player moved; it ends up on `to`.
    struct Swap: Hashable {
        let from: Cell
        let to: Cell
    }

    /// One group of matched sweets — straight lines of one kind joined where
    /// they cross — and the special it leaves behind, if any.
    struct Match: Equatable {
        let kind: Int
        let cells: Set<Cell>
        let reward: Sweet?
    }

    /// What a special does when it goes off.
    enum Effect: Equatable {
        /// A stripe: its whole row or column.
        case line(Axis)
        /// Two stripes swapped together (width 1), or a stripe and a wrapped
        /// sweet (width 3): that many rows and columns through the origin.
        case cross(width: Int)
        /// A wrapped sweet (radius 1, 3×3), or two swapped together (5×5).
        case square(radius: Int)
        /// A color bomb: every sweet of one kind.
        case color(Int)
        /// Two color bombs: the whole board.
        case everything
    }

    struct Blast: Equatable {
        let origin: Cell
        let effect: Effect
    }

    /// Sweets cleared together. A cascade opens with its matches (no blasts);
    /// each later wave holds the specials the one before set off.
    struct Wave: Equatable {
        /// 1 for the move itself, then 2, 3… as refills match on their own.
        let cascade: Int
        let blasts: [Blast]
        let cleared: Set<Cell>

        var points: Int {
            cleared.count * SweetsRules.pointsPerSweet * cascade
        }
    }

    struct Placement: Equatable {
        let cell: Cell
        let sweet: Sweet
    }

    /// A sweet falling into place. New ones start above the board, at rows
    /// `rows`, `rows + 1`… of their column.
    struct Drop: Equatable {
        let sweet: Sweet
        let from: Cell
        let to: Cell
    }

    /// The resolution script, played back in order by the scene.
    enum Step: Equatable {
        case swap(Swap)
        /// A color bomb turns its partner's kind into stripes or wrapped
        /// sweets before setting them off.
        case transform([Placement])
        case clear(Wave)
        /// Specials earned by this cascade's matches, set on cleared cells.
        case create([Placement])
        /// Gravity, then refills from the top.
        case settle([Drop])
        /// Nothing could be swapped: the same sweets, dealt again.
        case shuffle([Placement])
    }

    // MARK: - Goals

    /// Score needed for goal `number` (1-based).
    static func goal(_ number: Int) -> Int {
        goalUnit * number * (number + 1) / 2
    }

    static func goalsReached(score: Int) -> Int {
        var reached = 0
        while score >= goal(reached + 1) {
            reached += 1
        }
        return reached
    }

    /// One run: the board, the score and the moves left.
    struct Game {
        private(set) var board: Board
        private(set) var score: Int
        private(set) var moves: Int
        /// Moves played so far.
        private(set) var played = 0
        /// Endless Sweets: a move costs nothing.
        var isEndless = false

        /// A fresh run; `level` above 1 opens as if that many moves in
        /// (the `-sweets.level` debug hook).
        init(seed: UInt64, level: Int = 1) {
            self.init(board: Board(seed: seed, kinds: SweetsRules.kinds(level: level)))
            played = max(0, level - 1)
        }

        init(board: Board, score: Int = 0, moves: Int = SweetsRules.startMoves) {
            self.board = board
            self.score = score
            self.moves = moves
        }

        var isOver: Bool { moves <= 0 }
        /// The move about to be played, as a level on the shared curve.
        var level: Int { played + 1 }

        /// Plays `swap` through to a settled board. Nil, and nothing spent,
        /// when the swap is refused or the run is over.
        mutating func play(_ swap: Swap) -> [Step]? {
            guard !isOver else { return nil }
            // Set before every move, refused or not: it only steers refills,
            // and this move's refills belong to this move's level.
            board.kinds = SweetsRules.kinds(level: level)
            guard let steps = board.resolve(swap) else { return nil }
            let before = SweetsRules.goalsReached(score: score)
            score += steps.points
            moves += SweetsRules.bonusMoves(level: level) * (SweetsRules.goalsReached(score: score) - before)
            moves -= isEndless ? 0 : 1
            played += 1
            return steps
        }
    }
}

extension [SweetsRules.Step] {
    var points: Int {
        reduce(0) { total, step in
            if case .clear(let wave) = step { return total + wave.points }
            return total
        }
    }
}
