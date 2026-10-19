import Foundation

/// Pure rules for "Box Battle", after Dots and Boxes (Édouard Lucas, 1889) —
/// the game kids play on the back of a math exercise book. Players take
/// turns joining two neighboring dots; whoever draws a box's fourth side
/// writes their mark in it and must draw again. Five boxes a side: 25 to
/// share, so a game never ends level.
///
/// Lines are numbered: the horizontal ones first, row by row up from the
/// bottom-left dot, then the vertical ones. Boxes count the same way.
enum BoxesRules {
    /// Boxes along a side; dots are one more.
    static let size = 5
    static let boxCount = size * size
    static let horizontalCount = size * (size + 1)
    static let lineCount = 2 * horizontalCount
    /// How far from a line's midpoint a finger still means it, in dot spacings.
    static let reach = 0.5

    enum Player {
        /// The red pen; the player's side against the computer.
        case circle
        /// The blue pen.
        case cross

        var other: Player { self == .circle ? .cross : .circle }
    }

    // MARK: - Geometry

    /// The four lines around each box: bottom, top, left, right.
    static let boxLines: [[Int]] = (0..<boxCount).map { box in
        let (x, y) = (box % size, box / size)
        return [y * size + x, (y + 1) * size + x,
                horizontalCount + y * (size + 1) + x, horizontalCount + y * (size + 1) + x + 1]
    }

    /// The one or two boxes each line borders.
    static let lineBoxes: [[Int]] = (0..<lineCount).map { line in
        (0..<boxCount).filter { boxLines[$0].contains(line) }
    }

    /// A line's two dots, as (column, row) up from the bottom-left dot.
    static func ends(of line: Int) -> (start: (x: Int, y: Int), end: (x: Int, y: Int)) {
        if line < horizontalCount {
            let (x, y) = (line % size, line / size)
            return ((x, y), (x + 1, y))
        }
        let index = line - horizontalCount
        let (x, y) = (index % (size + 1), index / (size + 1))
        return ((x, y), (x, y + 1))
    }

    static func midpoint(of line: Int) -> (x: Double, y: Double) {
        let (start, end) = ends(of: line)
        return (Double(start.x + end.x) / 2, Double(start.y + end.y) / 2)
    }

    static func center(of box: Int) -> (x: Double, y: Double) {
        (Double(box % size) + 0.5, Double(box / size) + 0.5)
    }

    // MARK: - The game

    /// What one line did.
    struct Outcome: Equatable {
        let line: Int
        let player: Player
        /// Boxes it closed for `player`: none, one, or two.
        let boxes: [Int]
        let next: Next

        enum Next {
            /// Closed a box: the same player draws again.
            case again
            /// The turn passes.
            case passed
            /// The last line: the game is over.
            case over
        }
    }

    /// The page: who drew each line, who owns each box, and whose turn it is.
    struct Board {
        private(set) var lines: [Player?] = Array(repeating: nil, count: lineCount)
        private(set) var owners: [Player?] = Array(repeating: nil, count: boxCount)
        private(set) var turn: Player
        /// Drawn lines as bits, the AI's working form of `lines`.
        private(set) var drawn: UInt64 = 0

        init(first: Player = .circle) {
            turn = first
        }

        /// A game set up part way through: `drawn` already on the page, by
        /// no one in particular, and any boxes they close owned by no one.
        init(first: Player = .circle, drawn: [Int]) {
            self.init(first: first)
            for line in drawn {
                self.drawn |= 1 << line
            }
        }

        func isDrawn(_ line: Int) -> Bool {
            drawn & 1 << line != 0
        }

        /// Sides of `box` drawn so far.
        func sides(of box: Int) -> Int {
            boxLines[box].filter(isDrawn).count
        }

        var openLines: [Int] {
            (0..<lineCount).filter { !isDrawn($0) }
        }

        var isOver: Bool {
            drawn == BoxesAI.full
        }

        func score(_ player: Player) -> Int {
            owners.filter { $0 == player }.count
        }

        var winner: Player? {
            guard isOver else { return nil }
            return score(.circle) > score(.cross) ? .circle : .cross
        }

        /// Draws `line` for the player whose turn it is. Precondition: the
        /// line is still open.
        mutating func apply(_ line: Int) -> Outcome {
            precondition(!isDrawn(line), "line \(line) is already drawn")
            let player = turn
            lines[line] = player
            drawn |= 1 << line
            let closed = lineBoxes[line].filter { sides(of: $0) == 4 }
            for box in closed {
                owners[box] = player
            }
            let next: Outcome.Next
            if isOver {
                next = .over
            } else if closed.isEmpty {
                turn = player.other
                next = .passed
            } else {
                next = .again
            }
            return Outcome(line: line, player: player, boxes: closed, next: next)
        }

        /// The open line a finger at `point` means: the one whose midpoint is
        /// nearest, within `reach`. `point` is in dot spacings from the
        /// bottom-left dot.
        func line(near point: (x: Double, y: Double)) -> Int? {
            let distance = { (line: Int) -> Double in
                let middle = midpoint(of: line)
                return hypot(middle.x - point.x, middle.y - point.y)
            }
            guard let nearest = openLines.min(by: { distance($0) < distance($1) }),
                  distance(nearest) <= reach else { return nil }
            return nearest
        }
    }

    // MARK: - Opponents and records

    /// The four cards before a game. Raw values are the `-boxes.opponent`
    /// debug argument and the saved last pick.
    enum Opponent: Int, CaseIterable {
        case deskmate
        case leader
        case tutor
        /// Two players taking turns on one phone.
        case friend

        /// The computer's strength; nil when ✕ is a person.
        var level: BoxesAI.Level? {
            switch self {
            case .deskmate: .easy
            case .leader: .normal
            case .tutor: .hard
            case .friend: nil
            }
        }
    }

    /// Who opens each game of a sitting: ○ against each opponent the first
    /// time, then the two take turns.
    struct Series {
        private var played: [Opponent: Int] = [:]

        func first(against opponent: Opponent) -> Player {
            played[opponent, default: 0] % 2 == 0 ? .circle : .cross
        }

        mutating func finish(against opponent: Opponent) {
            played[opponent, default: 0] += 1
        }
    }

    /// The record after a game, `wins` so far: one more for beating the
    /// computer, nil otherwise — a loss, or any two-player game.
    static func record(after winner: Player, against opponent: Opponent, wins: Int) -> Int? {
        opponent.level != nil && winner == .circle ? wins + 1 : nil
    }
}
