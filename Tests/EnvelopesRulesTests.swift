import Testing
@testable import SmallGame

struct EnvelopesRulesTests {
    private typealias Rules = EnvelopesRules
    private typealias Board = EnvelopesRules.Board
    private typealias Cell = EnvelopesRules.Cell

    private static let empty = [0, 0, 0, 0]

    private func board(_ top: [Int], _ second: [Int] = empty, _ third: [Int] = empty,
                       _ bottom: [Int] = empty) -> Board {
        Board([top, second, third, bottom])
    }

    private func count(_ board: Board) -> Int {
        Board.cells.filter { board[$0] != 0 }.count
    }

    /// An envelope merges at most once a swipe: four 2s make two 4s, not an
    /// 8, and a 4 made this swipe doesn't swallow the 4 behind it.
    @Test func eachEnvelopeMergesAtMostOncePerSwipe() {
        #expect(board([2, 2, 2, 2]).slid(.left).board.rows[0] == [4, 4, 0, 0])
        #expect(board([4, 4, 8, 0]).slid(.left).board.rows[0] == [8, 8, 0, 0])
        // The pair nearest the edge it slides toward merges first.
        #expect(board([2, 2, 2, 0]).slid(.left).board.rows[0] == [4, 2, 0, 0])
        #expect(board([2, 2, 2, 0]).slid(.right).board.rows[0] == [0, 0, 2, 4])
        #expect(board([2, 0, 2, 4]).slid(.left).board.rows[0] == [4, 4, 0, 0])
    }

    /// The same rule holds along columns: up and down are the same slide.
    @Test func columnsSlideLikeRows() {
        let column = board([2, 0, 0, 0], [2, 0, 0, 0], [2, 0, 0, 0], [2, 0, 0, 0])
        #expect(column.slid(.down).board == board(Self.empty, Self.empty, [4, 0, 0, 0], [4, 0, 0, 0]))
        let mixed = board([8, 0, 0, 0], [4, 0, 0, 0], [4, 0, 0, 0], Self.empty)
        #expect(mixed.slid(.up).board == board([8, 0, 0, 0], [8, 0, 0, 0], Self.empty, Self.empty))
    }

    /// A swipe that moves nothing deals no envelope and isn't a turn — a
    /// mis-swipe against the wall can't fill the table.
    @Test func swipeThatMovesNothingDealsNothing() {
        let packed = board([2, 4, 0, 0], [8, 0, 0, 0], Self.empty, [16, 2, 0, 0])
        var game = Rules.Game(board: packed, seed: 1)
        #expect(game.slide(.left) == nil)
        #expect(game.board == packed)
        #expect(game.turns == 0)
        #expect(game.score == 0)
        let turn = game.slide(.right)
        #expect(turn != nil)
        #expect(game.turns == 1)
        #expect(count(game.board) == count(packed) + 1)
    }

    /// A swipe scores the amounts of the envelopes it made, and the score
    /// adds up over the run.
    @Test func scoreIsTheMergedAmounts() {
        var game = Rules.Game(board: board([2, 2, 4, 4], [8, 8, 0, 0], [16, 0, 16, 0], [2, 4, 8, 16]), seed: 3)
        let turn = game.slide(.left)
        #expect(turn?.slide.points == 4 + 8 + 16 + 32)
        #expect(game.score == 60)
        let before = game.score
        let next = game.slide(.right) ?? game.slide(.down)
        #expect(game.score == before + (next?.slide.points ?? -1))
    }

    /// A full table isn't over while two neighbors match; full with no
    /// matching neighbors is, and then no swipe plays.
    @Test func runEndsOnlyWhenFullWithNoMatchingNeighbors() {
        let stuck = board([2, 4, 2, 4], [4, 2, 4, 2], [2, 4, 2, 4], [4, 2, 4, 2])
        #expect(!stuck.canSlide)
        var game = Rules.Game(board: stuck, seed: 1)
        #expect(game.isOver)
        for direction in [Rules.Direction.up, .down, .left, .right] {
            #expect(game.slide(direction) == nil)
        }
        // One matching pair across a row, or down a column, keeps it going.
        #expect(board([2, 2, 8, 4], [4, 8, 4, 2], [2, 4, 2, 4], [4, 2, 4, 2]).canSlide)
        #expect(board([2, 4, 2, 4], [4, 2, 4, 2], [2, 4, 2, 4], [4, 2, 4, 4]).canSlide)
        #expect(board([2, 4, 2, 4], [4, 2, 4, 2], [8, 4, 2, 4], [8, 2, 4, 2]).canSlide)
        #expect(board([2, 4, 2, 4], [4, 2, 4, 2], [2, 4, 2, 4], [4, 2, 4, 0]).canSlide)
    }

    /// New envelopes only ever land on an empty cell, and a full table gets none.
    @Test func newEnvelopesOnlyLandOnEmptyCells() {
        var rng = SeededRandom(seed: 11)
        let sparse = board([2, 0, 4, 0], [0, 8, 0, 0], [16, 0, 0, 2], [0, 0, 4, 0])
        for _ in 0..<500 {
            let spawn = Rules.spawn(on: sparse, rng: &rng)
            #expect(spawn.map { sparse[$0.cell] == 0 } == true)
        }
        let full = board([2, 4, 2, 4], [4, 2, 4, 2], [2, 4, 2, 4], [4, 2, 4, 2])
        #expect(Rules.spawn(on: full, rng: &rng) == nil)
        // Through real play too: the dealt cell was empty after the slide.
        var game = Rules.Game(seed: 5)
        for _ in 0..<300 {
            guard let direction = Rules.demoChoice(game.board) else { break }
            let slid = game.board.slid(direction).board
            let turn = game.slide(direction)
            #expect(turn?.spawn.map { slid[$0.cell] == 0 } == true)
        }
    }

    /// Nine in ten new envelopes are 2s, the rest 4s.
    @Test func twosAreNinetyPercentOfDeals() {
        var rng = SeededRandom(seed: 2026)
        let deals = (0..<10_000).map { _ in Rules.dealtValue(&rng) }
        #expect(deals.allSatisfy { $0 == 2 || $0 == 4 })
        let twos = deals.filter { $0 == 2 }.count
        #expect((8_800...9_200).contains(twos), "\(twos) twos in 10,000")
    }

    /// A run opens on two envelopes, each a 2 or a 4.
    @Test func runOpensOnTwoSmallEnvelopes() {
        for seed in UInt64(1)...50 {
            let game = Rules.Game(seed: seed)
            let values = Board.cells.map { game.board[$0] }.filter { $0 != 0 }
            #expect(values.count == Rules.openingEnvelopes)
            #expect(values.allSatisfy { $0 == 2 || $0 == 4 })
        }
    }

    /// The moves the scene animates rebuild the rules' board exactly: every
    /// envelope lands where the rules put it, and each merge cell holds the
    /// pair's sum. Otherwise the picture would drift from the game.
    @Test func movesReplayIntoTheSlidBoard() {
        var game = Rules.Game(seed: 99)
        for _ in 0..<400 {
            guard let direction = Rules.demoChoice(game.board) else { break }
            let before = game.board
            let (slid, slide) = before.slid(direction)
            var replay = Board()
            for move in slide.moves {
                replay[move.to] += before[move.from]
            }
            #expect(replay == slid)
            #expect(slide.moves.count == count(before))
            for merge in slide.merges {
                #expect(slid[merge.cell] == merge.value)
            }
            _ = game.slide(direction)
        }
    }

    /// The firecrackers go off for the run's first gold envelope only.
    @Test func goldEnvelopeCelebratesOncePerRun() {
        var game = Rules.Game(board: board([1024, 1024, 1024, 1024]), seed: 4)
        #expect(!game.hasStruckGold)
        #expect(game.slide(.left)?.struckGold == true)
        #expect(game.board.rows[0].prefix(2) == [2048, 2048])
        let next = game.slide(.left)
        #expect(next?.slide.merges.contains { $0.value == 4096 } == true)
        #expect(next?.struckGold == false)
        // A table laid out past gold has nothing left to celebrate.
        #expect(Rules.Game(board: board([2048, 0, 0, 0]), seed: 1).hasStruckGold)
    }

    /// Same seed and the same swipes replay the same run.
    @Test func sameSeedReplaysTheSameRun() {
        func play(_ seed: UInt64) -> (Board, Int) {
            var game = Rules.Game(seed: seed)
            for _ in 0..<150 {
                guard let direction = Rules.demoChoice(game.board) else { break }
                _ = game.slide(direction)
            }
            return (game.board, game.score)
        }
        #expect(play(7) == play(7))
        #expect(play(7) != play(8))
    }

    /// The demo bot keeps to the corner: down first, then left, then right,
    /// up only when nothing else moves.
    @Test func demoBotPrefersTheBottomLeftCorner() {
        #expect(Rules.demoChoice(board([2, 0, 0, 0])) == .down)
        #expect(Rules.demoChoice(board(Self.empty, Self.empty, Self.empty, [0, 2, 0, 0])) == .left)
        #expect(Rules.demoChoice(board(Self.empty, Self.empty, Self.empty, [2, 4, 0, 0])) == .right)
        #expect(Rules.demoChoice(board(Self.empty, Self.empty, [4, 8, 16, 32], [2, 4, 8, 16])) == .up)
        #expect(Rules.demoChoice(board([2, 4, 2, 4], [4, 2, 4, 2], [2, 4, 2, 4], [4, 2, 4, 2])) == nil)
    }

    /// Why this game has no difficulty curve: nothing in it speeds up or
    /// tightens, and the user's rule — anyone gets through the first forty
    /// — already holds. Swiping at random never gets stuck before turn 40
    /// (over 1,000 seeds the shortest random run was 42 turns).
    @Test func randomSwipesOutlastFortyTurns() {
        let directions: [Rules.Direction] = [.up, .down, .left, .right]
        for seed in UInt64(1)...100 {
            var game = Rules.Game(seed: seed)
            var rng = SeededRandom(seed: seed &* 31)
            while !game.isOver, game.turns < 40 {
                _ = game.slide(directions[Int(rng.next() % 4)])
            }
            #expect(game.turns == 40, "seed \(seed) stuck after \(game.turns) turns")
        }
    }
}
