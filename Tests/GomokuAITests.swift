import Foundation
import Testing
@testable import SmallGame

struct GomokuAITests {
    private typealias Rules = GomokuRules
    private typealias Board = GomokuRules.Board
    private typealias Level = GomokuAI.Level

    private static func p(_ x: Int, _ y: Int) -> Int { y * Rules.size + x }

    /// What the hard opponent gets in the ladder: a node count, not a
    /// clock, so a seeded game plays the same on a loaded machine. About a
    /// third of what it searches in its 0.38 s in a Debug build on a Mac
    /// simulator (3,300–3,800 nodes); a Release build searches far more.
    static let ladderBudget = GomokuAI.Budget(seconds: 60, nodes: 1200)

    // MARK: - Every opponent

    /// Whoever is to move takes a five when it has one, and otherwise
    /// blocks the other side's four — every level, many seeds.
    @Test func everyLevelTakesFiveAndBlocksFour() {
        // White has a closed four on row 7; black has a closed four on row 3.
        let take = Board(black: [3, 4, 5, 6].map { Self.p($0, 3) } + [Self.p(9, 9)],
                         white: [2, 3, 4, 5].map { Self.p($0, 7) } + [Self.p(2, 3), Self.p(10, 10)], turn: .black)
        let block = Board(black: [Self.p(1, 7), Self.p(9, 9), Self.p(4, 4)],
                          white: [2, 3, 4, 5].map { Self.p($0, 7) }, turn: .black)
        for level in [Level.easy, .normal, .hard] {
            for seed in 1...10 {
                var rng = SeededRandom(seed: UInt64(seed))
                #expect(GomokuAI.move(take, level: level, using: &rng) == Self.p(7, 3))
                #expect(GomokuAI.move(block, level: level, using: &rng) == Self.p(6, 7))
            }
        }
    }

    /// The kid next door blocks an open four too (one end of it: it's lost
    /// anyway), never ignores it.
    @Test func kidBlocksAnOpenFour() {
        let board = Board(black: [Self.p(9, 9), Self.p(10, 9), Self.p(2, 2)],
                          white: [3, 4, 5, 6].map { Self.p($0, 7) }, turn: .black)
        for seed in 1...20 {
            var rng = SeededRandom(seed: UInt64(seed))
            #expect([Self.p(2, 7), Self.p(7, 7)].contains(GomokuAI.move(board, level: .easy, using: &rng)))
        }
    }

    /// Open threes the other side has, straight and split, along rows,
    /// columns and diagonals, with a few stones of the mover's around.
    private static let openThrees: [Board] = [
        Board(black: [Self.p(3, 3), Self.p(11, 12)], white: [6, 7, 8].map { Self.p($0, 7) }, turn: .black),
        Board(black: [Self.p(3, 3), Self.p(10, 4)], white: [Self.p(7, 5), Self.p(7, 7), Self.p(7, 8)], turn: .black),
        Board(black: [Self.p(12, 2), Self.p(2, 12), Self.p(5, 9)],
              white: [5, 6, 7].map { Self.p($0, $0) }, turn: .black),
        Board(black: [Self.p(9, 3), Self.p(2, 2)], white: [Self.p(4, 10), Self.p(5, 9), Self.p(6, 8)], turn: .black)
    ]

    /// After the move, can the side that moved still be beaten by an open
    /// four next turn?
    private static func threatLeft(after move: Int, on board: Board) -> Bool {
        var after = board
        _ = after.place(move)
        let other = after.turn
        let position = GomokuAI.Position(after)
        return position.candidates.contains { position.score($0, other.rawValue) >= GomokuAI.openFourScore }
    }

    /// The grocer always answers an open three: after its move the other
    /// side has no open four to make.
    @Test func grocerAlwaysBlocksAnOpenThree() {
        for (index, board) in Self.openThrees.enumerated() {
            let position = GomokuAI.Position(board)
            #expect(position.candidates.contains { position.score($0, 2) >= GomokuAI.openFourScore },
                    "setup \(index) has no open three")
            for seed in 1...10 {
                var rng = SeededRandom(seed: UInt64(seed))
                let move = GomokuAI.move(board, level: .normal, using: &rng)
                #expect(!Self.threatLeft(after: move, on: board), "setup \(index) seed \(seed) played \(move)")
            }
        }
    }

    /// …unless it has a faster win: its own four-three beats blocking.
    @Test func grocerPlaysAFourThreeBeforeBlocking() {
        // Black: a closed three on row 2 and two on column 10; (10, 2)
        // makes a four and an open three. White: an open three on row 9.
        let board = Board(black: [7, 8, 9].map { Self.p($0, 2) } + [Self.p(10, 3), Self.p(10, 4)],
                          white: [6, 7, 8].map { Self.p($0, 9) } + [Self.p(6, 2)], turn: .black)
        var rng = SeededRandom(seed: 1)
        let move = GomokuAI.move(board, level: .normal, using: &rng)
        #expect(move == Self.p(10, 2))
    }

    // MARK: - Grandpa

    /// A win by fours: black's four on row 5 forces white's block, after
    /// which (7, 7) makes two fours. Neither the four-three nor the double
    /// four is there to start with.
    private static let vcf = Board(
        black: [2, 3, 4].map { Self.p($0, 5) } + [Self.p(6, 6), Self.p(8, 8)] + [8, 9, 10].map { Self.p(7, $0) },
        white: [Self.p(1, 5), Self.p(4, 4), Self.p(10, 10), Self.p(7, 11), Self.p(12, 1), Self.p(13, 2)],
        turn: .black)

    @Test func grandpaFindsAWinByFours() {
        let position = GomokuAI.Position(Self.vcf)
        #expect(!position.candidates.contains { position.score($0, 1) >= GomokuAI.fourThree },
                "the setup should need the run of fours")
        #expect(GomokuAI.Searcher(position, budget: .standard).winByFours(limit: 10_000) != nil)
        // Played out against the grocer, every black move a four, black
        // wins within three more moves.
        var board = Self.vcf
        var rng = SeededRandom(seed: 1)
        var blackMoves = 0
        while !board.isOver, blackMoves < 4 {
            let isBlack = board.turn == .black
            let move = GomokuAI.move(board, level: isBlack ? .hard : .normal, using: &rng)
            if isBlack {
                blackMoves += 1
                #expect(GomokuAI.Position(board).makesFour(Rules.Grid.cell(move), 1), "black move \(move) is no four")
            }
            let outcome = board.place(move)
            if case .won = outcome { #expect(isBlack) }
        }
        #expect(board.isOver && board.turn == .black)
    }

    /// Under renju the same run of fours ends on a double four, which
    /// black may not play: grandpa doesn't count it as a win.
    @Test func grandpaKnowsRenjuSpoilsTheWin() {
        let board = Board(renju: true, black: Self.vcf.moves.filter { Self.vcf.stone(at: $0) == .black },
                          white: Self.vcf.moves.filter { Self.vcf.stone(at: $0) == .white }, turn: .black)
        #expect(GomokuAI.Searcher(GomokuAI.Position(board), budget: .standard).winByFours(limit: 10_000) == nil)
    }

    /// Positions from seeded games between the grocer and itself, a few
    /// stones in to nearly full of tactics.
    private static func midgames() -> [Board] {
        var boards: [Board] = []
        for seed in 1...4 {
            var rng = SeededRandom(seed: UInt64(seed))
            var board = Board()
            while !board.isOver, board.moves.count < 40 {
                if board.moves.count % 8 == 7 { boards.append(board) }
                _ = board.place(GomokuAI.move(board, level: board.moves.count < 2 ? .easy : .normal, using: &rng))
            }
        }
        return boards
    }

    /// Grandpa answers inside his 0.4 s, whatever the position: the search
    /// checks the clock as it goes and plays its last finished depth.
    @Test func grandpaAnswersInTime() {
        var slowest = 0.0
        for board in Self.midgames() where !board.isOver {
            var rng = SeededRandom(seed: 9)
            let start = DispatchTime.now().uptimeNanoseconds
            _ = GomokuAI.move(board, level: .hard, using: &rng)
            slowest = max(slowest, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9)
        }
        print("grandpa slowest move: \(slowest) s")
        #expect(slowest < 0.4, "slowest move \(slowest) s")
    }

    /// Under renju every computer, as black, keeps clear of forbidden
    /// points: a whole seeded game never has a move refused.
    @Test func computersNeverPlayAForbiddenPoint() {
        for (seed, level) in [(1, Level.easy), (2, .normal), (3, .normal), (4, .hard)] {
            var rng = SeededRandom(seed: UInt64(seed))
            var board = Board(renju: true)
            while !board.isOver {
                let budget = Self.ladderBudget
                let move = GomokuAI.move(board, level: board.turn == .black ? level : .normal, using: &rng,
                                         budget: budget)
                let outcome = board.place(move)
                #expect(outcome != .forbidden && outcome != .occupied, "seed \(seed) move \(move)")
                if outcome == .forbidden || outcome == .occupied { break }
            }
        }
    }

    // MARK: - The ladder

    /// Plays `strong` against `weak` from an empty board; true when
    /// `strong` wins.
    private static func strongWins(_ strong: Level, against weak: Level, seed: UInt64, strongBlack: Bool) -> Bool {
        var rng = SeededRandom(seed: seed)
        var board = Board()
        let strongColor: Rules.Stone = strongBlack ? .black : .white
        while true {
            let isStrong = board.turn == strongColor
            let move = GomokuAI.move(board, level: isStrong ? strong : weak, using: &rng, budget: Self.ladderBudget)
            switch board.place(move) {
            case .won: return isStrong
            case .draw: return false
            default: continue
            }
        }
    }

    /// The three opponents really are a ladder: over seeded games, taking
    /// turns at black, each beats the one below at least 80% of the time.
    /// Grandpa plays 60 games, not 200: at about 1.4 s a game in a Debug
    /// build, 200 would add five minutes to every test run. Measured over
    /// 200 (2026-11-03): 188, 94 as black and 94 as white; over these 60: 57.
    @Test(arguments: [(GomokuAI.Level.normal, GomokuAI.Level.easy, 200), (.hard, .normal, 60)])
    func eachOpponentBeatsTheOneBelow(_ strong: GomokuAI.Level, _ weak: GomokuAI.Level, _ games: Int) {
        let start = DispatchTime.now().uptimeNanoseconds
        let wins = (1...games).filter {
            Self.strongWins(strong, against: weak, seed: UInt64($0), strongBlack: $0.isMultiple(of: 2))
        }.count
        let seconds = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e9
        print("ladder \(strong) vs \(weak): \(wins)/\(games) in \(seconds) s")
        #expect(wins * 5 >= games * 4, "\(strong) beat \(weak) \(wins) times in \(games)")
    }
}
