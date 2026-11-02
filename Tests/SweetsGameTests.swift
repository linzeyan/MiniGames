import Testing
@testable import SmallGame

/// Dealing, refused swaps, the script against the board, refills, scoring,
/// shuffling, and the move budget. Board notation: SweetsFixtures.
struct SweetsGameTests {
    private typealias Rules = SweetsRules
    private typealias Cell = SweetsRules.Cell
    private typealias Swap = SweetsRules.Swap
    private typealias Fixture = SweetsFixtures

    // MARK: - Dealing and refusing

    /// A fresh board must not hand out free points, nor a dead end.
    @Test func openingBoardsHaveNoLineAndAMove() {
        for seed in 1...40 {
            let board = Rules.Board(seed: UInt64(seed))
            #expect(board.isFull)
            #expect(board.findMatches().isEmpty, "seed \(seed)")
            #expect(!board.validSwaps().isEmpty, "seed \(seed)")
            #expect(board.cells.allSatisfy { board[$0]?.isSpecial == false })
        }
        #expect(Rules.Board(seed: 1).grid != Rules.Board(seed: 2).grid)
    }

    /// A swap that lines nothing up — or isn't a neighbor, or leaves the
    /// board — swaps back in the scene and must cost nothing.
    @Test func aSwapThatLinesUpNothingIsRefusedForFree() {
        let board = Fixture.fourInARow
        var game = Rules.Game(board: board)
        let noLine = game.play(Swap(from: Cell(0, 0), to: Cell(1, 0)))
        let notNeighbors = game.play(Swap(from: Cell(0, 0), to: Cell(2, 0)))
        let offTheBoard = game.play(Swap(from: Cell(5, 0), to: Cell(6, 0)))
        #expect(noLine == nil)
        #expect(notNeighbors == nil)
        #expect(offTheBoard == nil)
        #expect(game.moves == Rules.startMoves)
        #expect(game.score == 0)
        #expect(game.board.grid == board.grid)
    }

    // MARK: - The script, refills and scoring

    /// The scene builds its picture only from the script, so replaying the
    /// script on the board as it was must give exactly the board the rules
    /// left — over many real moves, with every special and combo the hint
    /// finds. Between moves the board is always full, quiet and playable.
    @Test func theScriptRebuildsTheBoardItLeaves() throws {
        for seed in 1...16 {
            var game = Rules.Game(seed: UInt64(seed))
            for _ in 0..<80 where !game.isOver {
                let swap = try #require(game.board.hint())
                let before = game.board
                let score = game.score
                let result = game.play(swap)
                let steps = try #require(result)
                #expect(Fixture.replay(steps, from: before) == Fixture.contents(of: game.board), "seed \(seed)")
                #expect(game.score - score == steps.points)
                #expect(game.board.isFull)
                #expect(game.board.findMatches().isEmpty)
                #expect(!game.board.validSwaps().isEmpty)
            }
        }
    }

    /// Refills come from the board's seed: the same seed and moves replay
    /// the same game, cascade for cascade.
    @Test func theSameSeedAndMovesReplayTheSameGame() throws {
        for seed in [3, 17, 99] {
            var first = Rules.Game(seed: UInt64(seed))
            var second = Rules.Game(seed: UInt64(seed))
            for _ in 0..<12 {
                let swap = try #require(first.board.hint())
                let one = first.play(swap)
                let two = second.play(swap)
                #expect(one == two)
            }
            #expect(first.board.grid == second.board.grid)
            #expect(first.score == second.score)
        }
    }

    /// Each sweet scores 20 times its cascade: the gap the yellows leave
    /// pulls a red down into four, worth double as the second cascade.
    @Test func cascadesMultiplyTheirPoints() throws {
        #expect(Rules.Wave(cascade: 3, blasts: [], cleared: [Cell(0, 0), Cell(1, 0)]).points == 120)
        var board = Fixture.cascade
        let result = board.resolve(Fixture.cascadeSwap)
        let steps = try #require(result)
        let waves = Fixture.waves(steps)
        #expect(waves[0].points == 3 * 20)
        let second = try #require(waves.first { $0.cascade == 2 })
        #expect(second.cleared.count >= 4)
        #expect(second.points == second.cleared.count * 20 * 2)
        #expect(steps.points == waves.reduce(0) { $0 + $1.points })
    }

    // MARK: - Shuffling

    /// With nothing to swap, the same sweets are dealt again: counts kept,
    /// no line made for free, and a move to make.
    @Test func aBoardWithNoMoveIsShuffledIntoOneWithAMove() {
        var board = Fixture.layout(
            "r o y b p k",
            "b p k r o y",
            "r o y b p k",
            "b p k r o y",
            "r o y b p k",
            "b p k r o y")
        #expect(board.validSwaps().isEmpty)
        let counts = Fixture.counts(board.grid.compactMap { $0 })
        let dealt = board.shuffle()
        #expect(dealt.count == 36)
        #expect(Fixture.counts(dealt.map(\.sweet)) == counts)
        #expect(Fixture.counts(board.grid.compactMap { $0 }) == counts)
        #expect(board.findMatches().isEmpty)
        #expect(!board.validSwaps().isEmpty)
    }

    /// A move that leaves no move ends its script with the shuffle, and the
    /// shuffle deals exactly the sweets the board settled with. Two bombs
    /// clear a small board, and some seeds refill it into a dead end.
    @Test func aMoveThatLeavesNoMoveEndsInAShuffle() throws {
        let start = Fixture.layout(
            "r o y b k",
            "b p @ @ y",
            "r o y b k",
            "b p k r o")
        var found: (steps: [Rules.Step], board: Rules.Board)?
        for seed in 1...400 where found == nil {
            var board = Rules.Board(columns: start.columns, rows: start.rows, sweets: start.grid.compactMap { $0 },
                                    seed: UInt64(seed))
            let result = board.resolve(Swap(from: Cell(2, 2), to: Cell(3, 2)))
            let steps = try #require(result)
            if case .shuffle = steps.last {
                found = (steps, board)
            }
        }
        let (steps, board) = try #require(found)
        guard case .shuffle(let dealt) = steps.last else { return }
        let settled = Fixture.replay(Array(steps.dropLast()), from: start)
        #expect(Fixture.counts(dealt.map(\.sweet)) == Fixture.counts(Array(settled.values)))
        #expect(board.findMatches().isEmpty)
        #expect(!board.validSwaps().isEmpty)
    }

    // MARK: - Moves and goals

    /// Goals at 2500 × k(k+1)/2, each worth the moves its level buys.
    @Test func goalsGrowAndEachBuysMoves() throws {
        #expect((1...4).map(Rules.goal) == [2500, 7500, 15000, 25000])
        #expect(Rules.goalsReached(score: 2499) == 0)
        #expect(Rules.goalsReached(score: 2500) == 1)
        #expect(Rules.goalsReached(score: 7499) == 1)
        #expect(Rules.goalsReached(score: 15000) == 3)
        var game = Rules.Game(board: Fixture.corner, score: 2450)
        let result = game.play(Fixture.cornerSwap)
        let steps = try #require(result)
        #expect(game.score == 2450 + steps.points)
        try #require(game.score < Rules.goal(2))
        #expect(game.moves == Rules.startMoves - 1 + Rules.bonusMoves(level: 1))
    }

    /// A move short of a goal costs one; at zero the run is over and no
    /// further swap is taken.
    @Test func theRunEndsWhenTheMovesAreSpent() throws {
        var game = Rules.Game(board: Fixture.corner, moves: 1)
        let played = game.play(Fixture.cornerSwap)
        _ = try #require(played)
        try #require(game.score < Rules.goal(1))
        #expect(game.moves == 0)
        #expect(game.isOver)
        let next = try #require(game.board.hint())
        let afterTheEnd = game.play(next)
        #expect(afterTheEnd == nil)
        #expect(game.moves == 0)
    }

    // MARK: - Difficulty

    /// Moves are levels on the shared curve. A run opens on four kinds and
    /// keeps them for the first forty moves and well past; the fifth comes
    /// in during the slow ramp, the sixth only in a step past move 200.
    /// Goals pay half again the old ten moves early on.
    @Test func kindsAndBonusMovesFollowTheSharedCurve() {
        #expect((1...114).allSatisfy { Rules.kinds(level: $0) == 4 })
        #expect((115...249).allSatisfy { Rules.kinds(level: $0) == 5 })
        #expect([250, 400, 10_000].allSatisfy { Rules.kinds(level: $0) == Rules.kinds })
        #expect(Rules.bonusMoves(level: 1) == 15)
        #expect(Rules.bonusMoves(level: 40) >= 14)
        #expect(Rules.bonusMoves(level: 400) == 10)
        #expect(Rules.startMoves > 20)
    }

    /// The board draws only the kinds its level allows: a fresh deal holds
    /// four, and refills bring in the fifth from the move that reaches it.
    @Test func dealsAndRefillsFollowTheLevel() throws {
        for seed in UInt64(1)...20 {
            let fresh = Rules.Board(seed: seed)
            #expect(fresh.cells.allSatisfy { (fresh[$0]?.kind ?? 0) < 4 }, "seed \(seed)")
        }
        // Move 114 is the last on four kinds.
        var game = Rules.Game(seed: 5, level: 114)
        var refills: [Set<Int>] = []
        for _ in 0..<12 where !game.isOver {
            let swap = try #require(game.board.hint())
            let result = game.play(swap)
            let steps = try #require(result)
            refills.append(Set(steps.flatMap { step -> [Int] in
                guard case .settle(let drops) = step else { return [] }
                return drops.filter { $0.from.row >= Rules.rows }.compactMap(\.sweet.kind)
            }))
        }
        #expect(refills[0].allSatisfy { $0 < 4 })
        #expect(refills.dropFirst().reduce(into: Set<Int>()) { $0.formUnion($1) }.contains(4))
    }

    /// The user's rule: someone who doesn't know how to play gets through
    /// forty moves. A player swapping at random among the valid swaps
    /// never runs out of moves before move 41 — on the old 20 moves and
    /// six kinds that player averaged 28.
    @Test func aRandomPlayerGetsPastMoveForty() throws {
        for seed in UInt64(1)...20 {
            var game = Rules.Game(seed: seed)
            var rng = SeededRandom(seed: seed &* 7919)
            while !game.isOver, game.played < 40 {
                let swaps = game.board.validSwaps()
                let result = game.play(swaps[Int(rng.next() % UInt64(swaps.count))])
                _ = try #require(result)
            }
            #expect(game.played == 40, "seed \(seed) ran out after \(game.played) moves")
            #expect(!game.isOver, "seed \(seed)")
        }
    }
}
