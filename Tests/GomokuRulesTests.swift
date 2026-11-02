import Foundation
import Testing
@testable import SmallGame

// Stones are placed into locals before asserting: `place` is mutating, and
// calling it inside `#expect` hides the order things happened in.
struct GomokuRulesTests {
    private typealias Rules = GomokuRules
    private typealias Board = GomokuRules.Board

    /// The point at column `x`, row `y`, from the bottom-left.
    private static func p(_ x: Int, _ y: Int) -> Int { y * Rules.size + x }

    private static func board(black: [Int], white: [Int] = [], turn: Rules.Stone = .black,
                              renju: Bool = true) -> Board {
        Board(renju: renju, black: black, white: white, turn: turn)
    }

    /// The same shape in white, white to move.
    private static func mirrored(_ black: [Int], _ white: [Int] = []) -> Board {
        Board(renju: true, black: white, white: black, turn: .white)
    }

    // MARK: - Winning

    /// Free rules: five in a row wins, along a row, a column or either
    /// diagonal, and six or more wins too.
    @Test func fiveOrMoreWinsUnderFreeRules() {
        let lines: [[Int]] = [(3...6).map { Self.p($0, 7) }, (3...6).map { Self.p(7, $0) },
                              (3...6).map { Self.p($0, $0) }, (3...6).map { Self.p($0, 14 - $0) }]
        let finishes = [Self.p(7, 7), Self.p(7, 7), Self.p(7, 7), Self.p(7, 7)]
        for (line, finish) in zip(lines, finishes) {
            var board = Self.board(black: line, renju: false)
            let outcome = board.place(finish)
            let row = (line + [finish]).sorted()
            #expect(outcome == .won(row) || outcome == .won(row.reversed()))
            #expect(board.isOver)
        }
        var six = Self.board(black: [2, 3, 4, 6, 7].map { Self.p($0, 7) }, renju: false)
        let overline = six.place(Self.p(5, 7))
        #expect(overline == .won((2...7).map { Self.p($0, 7) }))
    }

    /// Four in a row is not a win, and the turn passes.
    @Test func fourIsNotAWin() {
        var board = Self.board(black: [3, 4, 5].map { Self.p($0, 7) }, renju: false)
        let outcome = board.place(Self.p(6, 7))
        #expect(outcome == .placed)
        #expect(board.turn == .white)
    }

    /// A taken point does nothing.
    @Test func aTakenPointIsRefused() {
        var board = Board()
        _ = board.place(Self.p(7, 7))
        let again = board.place(Self.p(7, 7))
        #expect(again == .occupied)
        #expect(board.turn == .white)
        #expect(board.moves.count == 1)
    }

    /// Every point filled with no five is a draw.
    @Test func aFullBoardWithoutFiveIsADraw() {
        // Pairs of one color along each row, the pairs shifting by one
        // every row: no line ever holds more than two of a color in a row.
        let color = { (x: Int, y: Int) -> Rules.Stone in (x / 2 + y) % 2 == 0 ? .black : .white }
        let all = (0..<Rules.pointCount).map { ($0, color($0 % 15, $0 / 15)) }
        let black = all.filter { $0.1 == .black }.map(\.0)
        let white = all.filter { $0.1 == .white }.map(\.0)
        let last = black[black.count - 1]
        var board = Board(renju: false, black: black.filter { $0 != last }, white: white,
                          turn: .black)
        guard board.moves.count == Rules.pointCount - 1 else {
            Issue.record("setup has \(board.moves.count) stones")
            return
        }
        let outcome = board.place(last)
        #expect(outcome == .draw)
        #expect(board.isOver)
    }

    /// A finger means the nearest point within 0.6 spacings, if it's empty.
    @Test func aFingerPicksTheNearestEmptyPoint() {
        var board = Board()
        #expect(board.point(near: (x: 7.2, y: 6.9)) == Self.p(7, 7))
        #expect(board.point(near: (x: 0.4, y: 0.4)) == Self.p(0, 0))
        #expect(board.point(near: (x: 7.5, y: 7.5)) == nil)
        #expect(board.point(near: (x: -1, y: 3)) == nil)
        #expect(board.point(near: (x: 15.2, y: 3)) == nil)
        _ = board.place(Self.p(7, 7))
        #expect(board.point(near: (x: 7.1, y: 7)) == nil)
    }

    // MARK: - Renju's restrictions

    /// Two open threes at once: forbidden for black, nothing happens and
    /// it's still black's move. Free rules allow it; so does renju for white.
    @Test func doubleThreeIsForbiddenForBlackOnly() {
        let black = [Self.p(5, 7), Self.p(6, 7), Self.p(7, 5), Self.p(7, 6)]
        var renju = Self.board(black: black)
        #expect(renju.isForbidden(Self.p(7, 7)))
        let refused = renju.place(Self.p(7, 7))
        #expect(refused == .forbidden)
        #expect(renju.turn == .black && renju.stone(at: Self.p(7, 7)) == nil)
        #expect(renju.forbiddenPoints.contains(Self.p(7, 7)))
        var free = Self.board(black: black, renju: false)
        let played = free.place(Self.p(7, 7))
        #expect(played == .placed)
        var white = Self.mirrored(black)
        #expect(!white.isForbidden(Self.p(7, 7)))
        let whitePlayed = white.place(Self.p(7, 7))
        #expect(whitePlayed == .placed)
    }

    /// Diagonal threes count the same as straight ones; split threes
    /// (X.XX) are threes too.
    @Test func splitAndDiagonalThreesCount() {
        let diagonal = [Self.p(5, 5), Self.p(6, 6), Self.p(5, 9), Self.p(6, 8)]
        #expect(Self.board(black: diagonal).isForbidden(Self.p(7, 7)))
        let split = [Self.p(4, 7), Self.p(6, 7), Self.p(7, 4), Self.p(7, 5)]
        #expect(Self.board(black: split).isForbidden(Self.p(7, 7)))
    }

    /// A three with a white stone (or the edge) at one end can't become an
    /// open four: it's no three, and two of them are allowed.
    @Test func blockedThreesAreNotThrees() {
        let black = [Self.p(5, 7), Self.p(6, 7), Self.p(7, 5), Self.p(7, 6)]
        #expect(!Self.board(black: black, white: [Self.p(4, 7)]).isForbidden(Self.p(7, 7)))
        let edge = [Self.p(0, 7), Self.p(1, 7), Self.p(2, 5), Self.p(2, 6)]
        #expect(!Self.board(black: edge).isForbidden(Self.p(2, 7)))
    }

    /// Two fours, in two lines or in one (X.XXX.X): forbidden for black.
    @Test func doubleFourIsForbidden() {
        let cross = [4, 5, 6].map { Self.p($0, 7) } + [4, 5, 6].map { Self.p(7, $0) }
        #expect(Self.board(black: cross, white: [Self.p(3, 7), Self.p(7, 3)]).isForbidden(Self.p(7, 7)))
        let oneLine = [4, 6, 8, 10].map { Self.p($0, 7) }
        var board = Self.board(black: oneLine)
        #expect(board.isForbidden(Self.p(7, 7)))
        let refused = board.place(Self.p(7, 7))
        #expect(refused == .forbidden)
        #expect(!Self.mirrored(oneLine).isForbidden(Self.p(7, 7)))
        #expect(!Self.board(black: oneLine, renju: false).isForbidden(Self.p(7, 7)))
    }

    /// Six or more in a row: forbidden for black and no win; white's six
    /// wins.
    @Test func overlineIsForbiddenForBlackAndWinsForWhite() {
        let black = [2, 3, 4, 6, 7].map { Self.p($0, 7) }
        var board = Self.board(black: black)
        let refused = board.place(Self.p(5, 7))
        #expect(refused == .forbidden)
        var white = Self.mirrored(black)
        let won = white.place(Self.p(5, 7))
        #expect(won == .won((2...7).map { Self.p($0, 7) }))
    }

    /// Exactly five comes first: it wins even when the same stone also
    /// makes two fours, two threes or six in another line.
    @Test func fiveBeatsEveryRestriction() {
        let row = [3, 4, 5, 6].map { Self.p($0, 7) }
        let withDoubleFour = row + [4, 5, 6].map { Self.p(7, $0) } + [4, 5, 6].map { Self.p($0, $0) }
        var board = Self.board(black: withDoubleFour)
        let five = board.place(Self.p(7, 7))
        #expect(five == .won((3...7).map { Self.p($0, 7) }))
        let withOverline = row + [5, 6, 8, 9, 10].map { Self.p(7, $0) }
        var other = Self.board(black: withOverline)
        let alsoFive = other.place(Self.p(7, 7))
        #expect(alsoFive == .won((3...7).map { Self.p($0, 7) }))
        let withDoubleThree = row + [Self.p(7, 5), Self.p(7, 6), Self.p(5, 5), Self.p(6, 6)]
        var third = Self.board(black: withDoubleThree)
        let stillFive = third.place(Self.p(7, 7))
        #expect(stillFive == .won((3...7).map { Self.p($0, 7) }))
    }

    /// A four and a three together (four-three) is black's way to win
    /// under renju: allowed.
    @Test func fourThreeIsAllowed() {
        let black = [4, 5, 6].map { Self.p($0, 7) } + [Self.p(7, 5), Self.p(7, 6)]
        #expect(!Self.board(black: black, white: [Self.p(3, 7)]).isForbidden(Self.p(7, 7)))
    }

    /// A three whose only open-four point is itself forbidden is a false
    /// three: with it and one real three, the move is allowed. Take away
    /// the stones that make that point forbidden, and the same move is a
    /// double three again.
    @Test func falseThreeDoesNotCount() {
        // Row 7: white, gap, X X [move] gap — the only open four comes from
        // (8, 7). Column 7: X X [move], a real three.
        let threes = [Self.p(5, 7), Self.p(6, 7), Self.p(7, 5), Self.p(7, 6)]
        // Column 8 and an anti-diagonal: (8, 7) would be two fours and more.
        let helpers = [Self.p(8, 4), Self.p(8, 5), Self.p(8, 6), Self.p(9, 6), Self.p(10, 5), Self.p(11, 4)]
        let white = [Self.p(3, 7)]
        #expect(!Self.board(black: threes + helpers, white: white).isForbidden(Self.p(7, 7)))
        #expect(Self.board(black: threes, white: white).isForbidden(Self.p(7, 7)))
    }

    /// With renju off, every shape above can be played.
    @Test func freeRulesForbidNothing() {
        let shapes: [[Int]] = [[Self.p(5, 7), Self.p(6, 7), Self.p(7, 5), Self.p(7, 6)],
                               [4, 6, 8, 10].map { Self.p($0, 7) },
                               [2, 3, 4, 6, 7].map { Self.p($0, 7) }]
        for black in shapes {
            let board = Self.board(black: black, renju: false)
            #expect(!board.isForbidden(Self.p(7, 7)) && !board.isForbidden(Self.p(5, 7)))
            #expect(board.forbiddenPoints.isEmpty)
        }
    }

    // MARK: - Turns and records

    /// The player takes black against each opponent the first time, then
    /// the colors swap every game.
    @Test func theFirstMoveAlternates() {
        var series = Rules.Series()
        #expect(series.player(against: .grocer) == .black)
        series.finish(against: .grocer)
        #expect(series.player(against: .grocer) == .white)
        #expect(series.player(against: .grandpa) == .black)
        series.finish(against: .grocer)
        #expect(series.player(against: .grocer) == .black)
    }

    /// Only a win against the computer counts: a loss, a draw, or any
    /// two-player game never reports a record.
    @Test func onlyWinsAgainstTheComputerCount() {
        #expect(Rules.record(after: .black, player: .black, against: .kid, wins: 4) == 5)
        #expect(Rules.record(after: .white, player: .white, against: .grandpa, wins: 0) == 1)
        #expect(Rules.record(after: .white, player: .black, against: .grocer, wins: 4) == nil)
        #expect(Rules.record(after: nil, player: .black, against: .grocer, wins: 4) == nil)
        #expect(Rules.record(after: .black, player: .black, against: .friend, wins: 4) == nil)
    }

    /// The `-gomoku.opponent N` argument and the saved pick are raw
    /// values, in card order.
    @Test func opponentNumbersFollowTheCards() {
        #expect(Rules.Opponent.allCases.map(\.rawValue) == [0, 1, 2, 3])
        #expect(Rules.Opponent.allCases.map(\.level) == [.easy, .normal, .hard, nil])
    }
}
