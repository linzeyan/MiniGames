import Foundation

/// Pure rules for "Five in a Row": gomoku on a 15×15 board, black first,
/// five in a row wins. Renju's restrictions are a house rule, off by
/// default: with them on, black may not make a double three, a double four
/// or six and more in a row, and only exactly five wins for black. Making
/// five comes before every restriction. White is never restricted.
///
/// Board points are numbered `y * 15 + x` from the bottom-left. The grid
/// underneath pads the board with four cells of wall on every side, so a
/// line can be read four cells either way from any point without bounds
/// checks — the computer reads millions of them.
nonisolated enum GomokuRules {
    static let size = 15
    static let pointCount = size * size
    /// How far from a point a finger still means it, in point spacings.
    static let reach = 0.6

    enum Stone: UInt8 {
        case black = 1
        case white = 2

        var other: Stone { self == .black ? .white : .black }
    }

    // MARK: - The grid

    struct Grid {
        static let stride = size + 8
        static let empty: UInt8 = 0
        static let wall: UInt8 = 3
        /// Steps between neighboring cells along a row, a column and the two
        /// diagonals.
        static let steps = [1, stride, stride + 1, stride - 1]
        /// The board's points as grid cells, in point order.
        static let cells: [Int] = (0..<pointCount).map(cell)

        var cells: [UInt8]

        init() {
            cells = Array(repeating: Self.wall, count: Self.stride * Self.stride)
            for cell in Self.cells {
                cells[cell] = Self.empty
            }
        }

        static func cell(_ point: Int) -> Int {
            (point / size + 4) * stride + point % size + 4
        }

        static func point(_ cell: Int) -> Int {
            (cell / stride - 4) * size + cell % stride - 4
        }

        /// The row of `color` through `cell` along `step`, `cell` counted
        /// whatever is on it: its first and last cells and its length.
        func run(_ cell: Int, _ step: Int, _ color: UInt8) -> (start: Int, end: Int, length: Int) {
            var start = cell
            while cells[start - step] == color { start -= step }
            var end = cell
            while cells[end + step] == color { end += step }
            return (start, end, (end - start) / step + 1)
        }

        /// The row `color` just made through `cell` that wins: five or more,
        /// or exactly five when `exact` (renju's black). Its cells, in order.
        func winningRow(at cell: Int, _ color: UInt8, exact: Bool) -> [Int]? {
            for step in Self.steps {
                let row = run(cell, step, color)
                if exact ? row.length == 5 : row.length >= 5 {
                    return Array(Swift.stride(from: row.start, through: row.end, by: step))
                }
            }
            return nil
        }

        // MARK: Renju's restrictions (black only)

        /// Whether black may not play `cell`. Five first: a move that makes
        /// exactly five is never forbidden, whatever else it makes. Then six
        /// or more; then two fours (two in one line count, as in
        /// `X.XXX.X`), or two real open threes — a three counts only if it
        /// can become an open four by a move that isn't itself forbidden,
        /// which is why this recurses.
        mutating func isForbidden(_ cell: Int, depth: Int = 0) -> Bool {
            guard cells[cell] == Self.empty else { return false }
            cells[cell] = Stone.black.rawValue
            defer { cells[cell] = Self.empty }
            var isOverline = false
            for step in Self.steps {
                let length = run(cell, step, Stone.black.rawValue).length
                if length == 5 { return false }
                if length > 5 { isOverline = true }
            }
            if isOverline { return true }
            var fours = 0
            var threes = 0
            for step in Self.steps {
                let made = fourCount(cell, step)
                if made > 0 {
                    fours += made
                } else if depth < 6, isOpenThree(cell, step, depth: depth) {
                    threes += 1
                }
            }
            return fours >= 2 || threes >= 2
        }

        /// The empty cells along `step` where black, with `stone` already
        /// down, would make exactly five through `stone`: as offsets from it.
        private mutating func fivePoints(_ stone: Int, _ step: Int) -> [Int] {
            var offsets: [Int] = []
            for offset in -4...4 where offset != 0 {
                let cell = stone + offset * step
                guard cells[cell] == Self.empty else { continue }
                cells[cell] = Stone.black.rawValue
                let row = run(cell, step, Stone.black.rawValue)
                cells[cell] = Self.empty
                if row.length == 5, row.start <= stone, stone <= row.end {
                    offsets.append(offset)
                }
            }
            return offsets
        }

        /// Fours black's `stone` makes along `step`. An open four's two
        /// ends are one four; two ends further apart are two.
        private mutating func fourCount(_ stone: Int, _ step: Int) -> Int {
            let points = fivePoints(stone, step)
            if points.count == 2, abs(points[0] - points[1]) == 5 { return 1 }
            return points.count
        }

        /// Whether black's `stone` makes a real open three along `step`: one
        /// more black stone there makes an open four through `stone`, and
        /// that move isn't forbidden.
        private mutating func isOpenThree(_ stone: Int, _ step: Int, depth: Int) -> Bool {
            for offset in -4...4 where offset != 0 {
                let cell = stone + offset * step
                guard cells[cell] == Self.empty else { continue }
                cells[cell] = Stone.black.rawValue
                let ends = fivePoints(cell, step)
                cells[cell] = Self.empty
                guard ends.count == 2, abs(ends[0] - ends[1]) == 5 else { continue }
                // The open four lies between its two ends; it must hold `stone`.
                let low = min(ends[0], ends[1]) + offset
                let high = max(ends[0], ends[1]) + offset
                guard low < 0, high > 0 else { continue }
                if !isForbidden(cell, depth: depth + 1) { return true }
            }
            return false
        }
    }

    // MARK: - The game

    enum Outcome: Equatable {
        case placed
        /// The winning row's points, in order along it.
        case won([Int])
        /// The last point filled with no five.
        case draw
        /// Renju's black may not play there: nothing happens.
        case forbidden
        case occupied
    }

    struct Board {
        private(set) var grid = Grid()
        private(set) var turn = Stone.black
        let renju: Bool
        /// Points played, in order.
        private(set) var moves: [Int] = []
        private(set) var isOver = false

        init(renju: Bool = false) {
            self.renju = renju
        }

        /// A position set up part way through, for tests and the AI's
        /// fixtures: the stones down, `turn` to play.
        init(renju: Bool = false, black: [Int], white: [Int], turn: Stone) {
            self.init(renju: renju)
            for point in black {
                grid.cells[Grid.cell(point)] = Stone.black.rawValue
            }
            for point in white {
                grid.cells[Grid.cell(point)] = Stone.white.rawValue
            }
            moves = black + white
            self.turn = turn
        }

        func stone(at point: Int) -> Stone? {
            Stone(rawValue: grid.cells[Grid.cell(point)])
        }

        /// Whether the side to move may not play `point` (renju's black).
        func isForbidden(_ point: Int) -> Bool {
            guard renju, turn == .black else { return false }
            var copy = grid
            return copy.isForbidden(Grid.cell(point))
        }

        /// Every point the side to move may not play, for the ✕ marks. Only
        /// points with a black stone within four along a line can be.
        var forbiddenPoints: [Int] {
            guard renju, turn == .black, !isOver else { return [] }
            var copy = grid
            return (0..<pointCount).filter { point in
                let cell = Grid.cell(point)
                guard copy.cells[cell] == Grid.empty,
                      Grid.steps.contains(where: { step in
                          (1...4).contains { copy.cells[cell + $0 * step] == 1 || copy.cells[cell - $0 * step] == 1 }
                      }) else { return false }
                return copy.isForbidden(cell)
            }
        }

        /// Puts the side to move's stone on `point`, unless it's taken or
        /// forbidden; then the turn passes, or the game ends.
        mutating func place(_ point: Int) -> Outcome {
            let cell = Grid.cell(point)
            guard !isOver, grid.cells[cell] == Grid.empty else { return .occupied }
            if isForbidden(point) { return .forbidden }
            let color = turn
            grid.cells[cell] = color.rawValue
            moves.append(point)
            if let row = grid.winningRow(at: cell, color.rawValue, exact: renju && color == .black) {
                isOver = true
                return .won(row.map(Grid.point))
            }
            if moves.count == pointCount {
                isOver = true
                return .draw
            }
            turn = color.other
            return .placed
        }

        /// The empty point a finger at `point` means: the nearest, within
        /// `reach`. `point` is in point spacings from the bottom-left point.
        func point(near point: (x: Double, y: Double)) -> Int? {
            let x = Int(point.x.rounded())
            let y = Int(point.y.rounded())
            guard (0..<size).contains(x), (0..<size).contains(y),
                  hypot(Double(x) - point.x, Double(y) - point.y) <= reach else { return nil }
            let nearest = y * size + x
            return stone(at: nearest) == nil ? nearest : nil
        }
    }

    // MARK: - Opponents and records

    /// The four cards before a game. Raw values are the `-gomoku.opponent`
    /// debug argument and the saved last pick.
    enum Opponent: Int, CaseIterable {
        case kid
        case grocer
        case grandpa
        /// Two players taking turns on one phone.
        case friend

        /// The computer's strength; nil when both sides are people.
        var level: GomokuAI.Level? {
            switch self {
            case .kid: .easy
            case .grocer: .normal
            case .grandpa: .hard
            case .friend: nil
            }
        }
    }

    /// Which color the player takes in each game of a sitting: black
    /// against each opponent the first time, then the two take turns.
    struct Series {
        private var played: [Opponent: Int] = [:]

        func player(against opponent: Opponent) -> Stone {
            played[opponent, default: 0] % 2 == 0 ? .black : .white
        }

        mutating func finish(against opponent: Opponent) {
            played[opponent, default: 0] += 1
        }
    }

    /// The record after a game, `wins` so far: one more for beating the
    /// computer, nil otherwise — a loss, a draw, or any two-player game.
    static func record(after winner: Stone?, player: Stone, against opponent: Opponent, wins: Int) -> Int? {
        opponent.level != nil && winner == player ? wins + 1 : nil
    }
}
