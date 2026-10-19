import Testing
@testable import SmallGame

// Lines are drawn into locals before asserting: `apply` is mutating, and
// calling it inside `#expect` hides the order things happened in.
struct BoxesRulesTests {
    private typealias Rules = BoxesRules
    private typealias Board = BoxesRules.Board

    /// The horizontal line from dot (x, y) to (x + 1, y).
    private static func h(_ x: Int, _ y: Int) -> Int { y * Rules.size + x }
    /// The vertical line from dot (x, y) to (x, y + 1).
    private static func v(_ x: Int, _ y: Int) -> Int { Rules.horizontalCount + y * (Rules.size + 1) + x }

    /// A page with every line drawn but `open`.
    private static func page(open: [Int], first: Rules.Player = .circle) -> Board {
        Board(first: first, drawn: (0..<Rules.lineCount).filter { !open.contains($0) })
    }

    // Endgame shapes, each walled off from the others by drawn lines.
    /// The bottom row, a chain of five from the left edge to the right.
    private static let bottomRow = (0...5).map { v($0, 0) }
    /// The top row, likewise.
    private static let topRow = (0...5).map { v($0, 4) }
    /// The right column, a chain of five from the bottom edge to the top.
    private static let rightColumn = (0...5).map { h(4, $0) }
    /// The bottom-left 2×2 square with its inner cross open: a loop of four.
    private static let cornerLoop = [v(1, 0), v(1, 1), h(0, 1), h(1, 1)]
    /// Three boxes along the top-left, out the left edge and the top.
    private static let topChain = [v(0, 4), v(1, 4), v(2, 4), h(2, 5)]
    /// Two boxes at the bottom left, out the left edge and the bottom.
    private static let bottomPair = [v(0, 0), v(1, 0), h(1, 0)]
    /// The top-right corner box alone, out the top and the right edge.
    private static let cornerBox = [h(4, 5), v(5, 4)]

    // MARK: - Rules

    /// Closing a box earns it and another line; a line that closes nothing
    /// passes the turn.
    @Test func closingABoxEarnsAnotherLine() {
        var board = Board(first: .circle, drawn: [Self.h(0, 0), Self.h(0, 1), Self.v(0, 0)])
        let close = board.apply(Self.v(1, 0))
        #expect(close.boxes == [0])
        #expect(close.next == .again)
        #expect(board.turn == .circle)
        #expect(board.owners[0] == .circle)
        let miss = board.apply(Self.h(3, 3))
        #expect(miss.boxes.isEmpty && miss.next == .passed)
        #expect(board.turn == .cross)
    }

    /// A line between two three-sided boxes closes both, and both count.
    @Test func oneLineCanCloseTwoBoxes() {
        var board = Board(first: .cross, drawn: [Self.h(0, 0), Self.h(0, 1), Self.v(0, 0),
                                                 Self.h(1, 0), Self.h(1, 1), Self.v(2, 0)])
        let outcome = board.apply(Self.v(1, 0))
        #expect(outcome.boxes == [0, 1])
        #expect(outcome.next == .again)
        #expect(board.score(.cross) == 2)
    }

    /// Sixty lines and the game is over, every one of the 25 boxes taken —
    /// an odd number, so there's always a winner.
    @Test func sixtyLinesEndTheGame() {
        var rng = SeededRandom(seed: 7)
        var board = Board()
        var last: Rules.Outcome?
        for _ in 0..<Rules.lineCount {
            #expect(!board.isOver)
            last = board.apply(BoxesAI.move(board, level: .easy, using: &rng))
        }
        #expect(board.isOver)
        #expect(last?.next == .over)
        #expect(board.score(.circle) + board.score(.cross) == Rules.boxCount)
        #expect(board.winner != nil)
    }

    /// A finger means the nearest open line within half a dot spacing of
    /// its midpoint; a drawn line is never picked, and a finger next to one
    /// doesn't reach past it to a farther line.
    @Test func aFingerPicksTheNearestOpenLine() {
        var board = Board()
        #expect(board.line(near: (x: 0.5, y: 0.1)) == Self.h(0, 0))
        #expect(board.line(near: (x: 4.9, y: 2.6)) == Self.v(5, 2))
        #expect(board.line(near: (x: -1, y: -1)) == nil)
        _ = board.apply(Self.h(0, 0))
        #expect(board.line(near: (x: 0.5, y: 0.05)) == nil)
        #expect(board.line(near: (x: 0.5, y: 0.45)) != Self.h(0, 0))
    }

    // MARK: - Turns and records

    /// ○ opens the first game against each opponent, then the two take turns.
    @Test func theFirstMoveAlternates() {
        var series = Rules.Series()
        #expect(series.first(against: .leader) == .circle)
        series.finish(against: .leader)
        #expect(series.first(against: .leader) == .cross)
        #expect(series.first(against: .tutor) == .circle)
        series.finish(against: .leader)
        #expect(series.first(against: .leader) == .circle)
    }

    /// The record is games won against the computer: a loss leaves it, and
    /// a two-player game never reports one, whoever wins.
    @Test func onlyWinsAgainstTheComputerCount() {
        #expect(Rules.record(after: .circle, against: .deskmate, wins: 4) == 5)
        #expect(Rules.record(after: .circle, against: .tutor, wins: 0) == 1)
        #expect(Rules.record(after: .cross, against: .leader, wins: 4) == nil)
        #expect(Rules.record(after: .circle, against: .friend, wins: 4) == nil)
        #expect(Rules.record(after: .cross, against: .friend, wins: 4) == nil)
    }

    /// The `-boxes.opponent N` argument and the saved pick are raw values,
    /// in card order.
    @Test func opponentNumbersFollowTheCards() {
        #expect(Rules.Opponent.allCases.map(\.rawValue) == [0, 1, 2, 3])
        #expect(Rules.Opponent.allCases.map(\.level) == [.easy, .normal, .hard, nil])
    }

    // MARK: - Opponents

    /// Positions from random play, each with the side to move.
    private static func randomPositions(games: Int) -> [Board] {
        var positions: [Board] = []
        for game in 1...games {
            var rng = SeededRandom(seed: UInt64(game))
            var board = Board()
            while !board.isOver {
                positions.append(board)
                _ = board.apply(BoxesAI.move(board, level: .easy, using: &rng))
            }
        }
        return positions
    }

    /// The deskmate hands out boxes, but never passes one up.
    @Test func deskmateAlwaysTakesABox() {
        var rng = SeededRandom(seed: 3)
        var checked = 0
        for var board in Self.randomPositions(games: 20) where !BoxesAI.captureLines(board.drawn).isEmpty {
            let outcome = board.apply(BoxesAI.move(board, level: .easy, using: &rng))
            #expect(!outcome.boxes.isEmpty)
            checked += 1
        }
        #expect(checked > 100)
    }

    /// While a safe line is left, the class leader never leaves a box on
    /// three sides for the other player.
    @Test func classLeaderNeverGivesABoxWhileSafeLinesLast() {
        var rng = SeededRandom(seed: 5)
        var checked = 0
        for var board in Self.randomPositions(games: 20)
        where BoxesAI.captureLines(board.drawn).isEmpty && !BoxesAI.safeLines(board.drawn).isEmpty {
            _ = board.apply(BoxesAI.move(board, level: .normal, using: &rng))
            #expect(BoxesAI.captureLines(board.drawn).isEmpty)
            checked += 1
        }
        #expect(checked > 100)
    }

    /// With no safe line left, the class leader gives away the shortest
    /// chain: here the pair, not the three or the five.
    @Test func classLeaderGivesAwayTheShortestChain() {
        let board = Self.page(open: Self.rightColumn + Self.topChain + Self.bottomPair)
        #expect(BoxesAI.safeLines(board.drawn).isEmpty)
        for seed in 1...20 {
            var rng = SeededRandom(seed: UInt64(seed))
            let line = BoxesAI.move(board, level: .normal, using: &rng)
            #expect(Self.bottomPair.contains(line))
            #expect(BoxesAI.takeAll(board.drawn | 1 << UInt64(line)).boxes == 2)
        }
    }

    /// The endgame margins for the player who must open, both sides playing
    /// on perfectly: a chain is taken whole; of two long chains, the first
    /// is taken all but two, kept back to force the opening of the second;
    /// a loop costs four to hand back, so it's taken whole; open the loop
    /// before the chain; and give the single box before the pair.
    @Test func chainAndLoopValues() {
        let value = { (open: [Int]) -> Int in
            var memo: [UInt64: Int] = [:]
            return BoxesAI.value(Self.page(open: open).drawn, memo: &memo)
        }
        #expect(value(Self.bottomRow) == -5)
        #expect(value(Self.bottomRow + Self.topRow) == -6)
        #expect(value(Self.cornerLoop) == -4)
        #expect(value(Self.cornerLoop + Self.topChain) == -1)
        #expect(value(Self.bottomPair + Self.cornerBox) == 1)
    }

    /// Facing a loop and a chain, the math ace opens the loop: handing it
    /// back would cost four, so it's taken whole, and the taker must open
    /// the chain.
    @Test func mathAceOpensTheLoopFirst() {
        let board = Self.page(open: Self.cornerLoop + Self.topChain)
        var rng = SeededRandom(seed: 1)
        let line = BoxesAI.move(board, level: .hard, using: &rng)
        #expect(Self.cornerLoop.contains(line))
    }

    /// Two chains of five left and ✕ opens one: the math ace takes three,
    /// hands the last two back as a domino, and so ✕ must open the other
    /// chain too — eight boxes to two, where taking all five would have
    /// split them five each.
    @Test func mathAceKeepsControlWithTwoLongChainsLeft() {
        var board = Self.page(open: Self.bottomRow + Self.topRow, first: .cross)
        _ = board.apply(Self.v(0, 0))
        var rng = SeededRandom(seed: 1)
        var last: Int?
        while board.turn == .circle {
            let line = BoxesAI.move(board, level: .hard, using: &rng)
            _ = board.apply(line)
            last = line
        }
        #expect(board.score(.circle) == 3)
        #expect(last == Self.v(5, 0))
        #expect(BoxesAI.captureLines(board.drawn) == [Self.v(4, 0)])
        while !board.isOver {
            _ = board.apply(BoxesAI.move(board, level: board.turn == .circle ? .hard : .normal, using: &rng))
        }
        #expect(board.score(.circle) == 8)
        #expect(board.score(.cross) == 2)
    }

    /// Control is only kept when it pays: with a single box left after the
    /// chain, handing two back to win one is a loss, so the chain is taken
    /// whole.
    @Test func mathAceTakesItAllWhenControlIsNotWorthIt() {
        var board = Self.page(open: Self.bottomRow + Self.cornerBox, first: .cross)
        _ = board.apply(Self.v(0, 0))
        var rng = SeededRandom(seed: 1)
        while !board.isOver {
            _ = board.apply(BoxesAI.move(board, level: board.turn == .circle ? .hard : .normal, using: &rng))
        }
        #expect(board.score(.circle) == 5)
        #expect(board.score(.cross) == 1)
    }

    /// Plays `strong` (○) against `weak` (✕) from an empty page; true when
    /// ○ wins.
    private static func strongWins(_ strong: BoxesAI.Level, against weak: BoxesAI.Level, seed: UInt64,
                                   strongFirst: Bool) -> Bool {
        var rng = SeededRandom(seed: seed)
        var board = Board(first: strongFirst ? .circle : .cross)
        while !board.isOver {
            _ = board.apply(BoxesAI.move(board, level: board.turn == .circle ? strong : weak, using: &rng))
        }
        return board.winner == .circle
    }

    /// The three opponents really are a ladder: over 200 seeded games,
    /// taking turns to open, each beats the one below it at least 80% of
    /// the time. Measured: 197/200 and 192/200.
    @Test func eachOpponentBeatsTheOneBelow() {
        for (strong, weak) in [(BoxesAI.Level.normal, BoxesAI.Level.easy), (.hard, .normal)] {
            let wins = (1...200).filter {
                Self.strongWins(strong, against: weak, seed: UInt64($0), strongFirst: $0.isMultiple(of: 2))
            }.count
            #expect(wins >= 160, "\(strong) beat \(weak) \(wins) times in 200")
        }
    }
}
