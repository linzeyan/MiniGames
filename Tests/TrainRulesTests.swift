import Testing
@testable import SmallGame

// Swipes and steps are read into locals before asserting: both are
// mutating, and calling them inside `#expect` hides the order they ran in.
struct TrainRulesTests {
    private typealias Rules = TrainRules
    private typealias Cell = TrainRules.Cell
    private typealias Board = TrainRules.Board

    /// A square of track on a roomy field: the engine at (1,1) heading
    /// right, its cars curled down and back under it, the last at (1,0) —
    /// right below the engine's next cell.
    private static let curl = [Cell(x: 1, y: 1), Cell(x: 0, y: 1), Cell(x: 0, y: 0), Cell(x: 1, y: 0)]

    /// Swiping back the way the train came would run it into its own cars;
    /// that swipe is dropped instead, so one slip never ends a run. A swipe
    /// the way it's already heading is dropped too, and spends no buffer.
    @Test func reversingIsIgnored() {
        var board = Board(rows: 20, seed: 1)
        let back = board.turn(.down)
        let same = board.turn(.up)
        #expect(!back && !same)
        #expect(board.turns.isEmpty)
        let events = board.step()
        #expect(events.contains(.moved))
        #expect(board.heading == .up)

        // Measured against the queued turn, not the heading: right then left
        // is a reversal even though left is a fine turn from up.
        let right = board.turn(.right)
        let left = board.turn(.left)
        #expect(right && !left)
    }

    /// A U-turn flicked inside one beat: both swipes are kept and play out
    /// on consecutive beats. The buffer holds two; a third is dropped.
    @Test func twoSwipesInOneBeatBothTakeEffect() {
        var board = Board(rows: 20, seed: 1)
        let head = board.train[0]
        let first = board.turn(.right)
        let second = board.turn(.down)
        let third = board.turn(.left)
        #expect(first && second && !third)
        _ = board.step()
        #expect(board.train[0] == Cell(x: head.x + 1, y: head.y))
        _ = board.step()
        #expect(board.train[0] == Cell(x: head.x + 1, y: head.y - 1))
        #expect(board.heading == .down)
        #expect(!board.isOver)
    }

    /// The last car pulls out of its cell on the same beat the engine pulls
    /// in, so chasing your own tail round a loop is safe.
    @Test func followingTheTailIsSafe() {
        var board = Board(columns: 6, rows: 6, train: Self.curl, heading: .right, cane: Cell(x: 5, y: 5))
        board.turn(.down)
        let events = board.step()
        #expect(events == [.moved])
        #expect(board.train == [Cell(x: 1, y: 0), Cell(x: 1, y: 1), Cell(x: 0, y: 1), Cell(x: 0, y: 0)])
    }

    /// Except on the beat a new car hitches on: the last car holds still to
    /// make room for it, so its cell is still taken.
    @Test func theTailBlocksOnTheBeatTheTrainGrows() {
        let train = [Cell(x: 0, y: 1), Cell(x: 0, y: 0), Cell(x: 1, y: 0), Cell(x: 2, y: 0)]
        var board = Board(columns: 6, rows: 6, train: train, heading: .up, cane: Cell(x: 1, y: 1))
        board.turn(.right)
        let collect = board.step()
        #expect(collect.contains(.collected))
        #expect(board.train == Self.curl)
        board.turn(.down)
        let crash = board.step()
        #expect(crash == [.derailed])
        #expect(board.isOver)
    }

    /// A bundle scores at once and adds a car on the next beat, where the
    /// last car was: the train grows from the back.
    @Test func caneAddsACar() {
        var board = Board(columns: 6, rows: 6, train: [Cell(x: 2, y: 2), Cell(x: 2, y: 1), Cell(x: 2, y: 0)],
                          heading: .up, cane: Cell(x: 2, y: 3))
        let collect = board.step()
        #expect(collect == [.moved, .collected])
        #expect(board.score == Rules.caneScore)
        #expect(board.canes == 1)
        #expect(board.train.count == 3)
        _ = board.step()
        #expect(board.train == [Cell(x: 2, y: 4), Cell(x: 2, y: 3), Cell(x: 2, y: 2), Cell(x: 2, y: 1)])
    }

    /// Cane is always somewhere the engine can reach it: never under a car
    /// or the popsicle, however long the train gets on however small a field.
    @Test(arguments: zip([6, 13], [6, 24]))
    func caneNeverLandsOnTheTrain(columns: Int, rows: Int) {
        for seed in UInt64(1)...20 {
            var board = Board(columns: columns, rows: rows, seed: seed)
            for _ in 0..<3000 where !board.isOver {
                if let direction = Rules.autopilot(board) {
                    board.turn(direction)
                }
                _ = board.step()
                guard let cane = board.cane else { break }
                #expect(!board.train.contains(cane), "seed \(seed)")
                #expect(cane != board.popsicle?.cell, "seed \(seed)")
                #expect(Set(board.train).count == board.train.count, "seed \(seed)")
            }
        }
    }

    /// The field's bank derails the train, and so does any car of its own
    /// that isn't pulling away this beat. Nothing moves after.
    @Test func wallsAndCarsDerail() {
        var wall = Board(columns: 6, rows: 6, train: [Cell(x: 3, y: 5), Cell(x: 3, y: 4), Cell(x: 3, y: 3)],
                         heading: .up, cane: Cell(x: 0, y: 0))
        let atWall = wall.step()
        #expect(atWall == [.derailed])
        #expect(wall.isOver)
        let afterwards = wall.step()
        let lateTurn = wall.turn(.left)
        #expect(afterwards.isEmpty)
        #expect(!lateTurn)

        var side = Board(columns: 6, rows: 6, train: [Cell(x: 0, y: 2), Cell(x: 1, y: 2), Cell(x: 2, y: 2)],
                         heading: .left, cane: Cell(x: 5, y: 5))
        let atSide = side.step()
        #expect(atSide == [.derailed])

        // The car below the engine is the second, not the last: it stays put.
        let train = Self.curl + [Cell(x: 2, y: 0)]
        var body = Board(columns: 6, rows: 6, train: train, heading: .right, cane: Cell(x: 5, y: 5))
        body.turn(.down)
        let intoCar = body.step()
        #expect(intoCar == [.derailed])
        #expect(body.train == train)
    }

    /// A popsicle pays big but adds no car, and melts if left too long.
    @Test func popsicleScoresWithoutACarAndMelts() {
        var board = Board(columns: 6, rows: 6, train: [Cell(x: 2, y: 2), Cell(x: 2, y: 1), Cell(x: 2, y: 0)],
                          heading: .up, cane: Cell(x: 5, y: 5), popsicle: Cell(x: 2, y: 3))
        let eat = board.step()
        #expect(eat == [.moved, .popsicleEaten])
        #expect(board.score == Rules.popsicleScore)
        #expect(board.popsicle == nil)
        _ = board.step()
        #expect(board.train.count == 3)

        var melting = Board(columns: 6, rows: 6, train: [Cell(x: 2, y: 2), Cell(x: 2, y: 1), Cell(x: 2, y: 0)],
                            heading: .up, cane: Cell(x: 5, y: 5), popsicle: Cell(x: 0, y: 5))
        melting.advance(by: Rules.popsicleLife - 0.1)
        #expect(melting.popsicle != nil)
        melting.advance(by: 0.2)
        #expect(melting.popsicle == nil)
    }

    /// A popsicle shows up with every fifth bundle, never in between.
    @Test func popsicleComesEveryFifthBundle() throws {
        var board = Board(rows: 24, seed: 7)
        var appearedAt: [Int] = []
        for _ in 0..<3000 where !board.isOver && board.canes < 20 {
            if let direction = Rules.autopilot(board) {
                board.turn(direction)
            }
            if board.step().contains(.popsicleAppeared) {
                appearedAt.append(board.canes)
            }
        }
        try #require(board.canes >= Rules.popsicleEvery)
        #expect(appearedAt.first == Rules.popsicleEvery)
        #expect(appearedAt.allSatisfy { $0 % Rules.popsicleEvery == 0 })
    }

    /// Bundles are levels on the shared curve. Through the first forty the
    /// train runs slower than the old opening beat (0.18 s), so a first-time
    /// player has time to steer; it quickens gently to bundle 200, then in
    /// steps every 25, and never stalls or runs backward.
    @Test func beatFollowsTheSharedCurve() {
        #expect(abs(Rules.stepInterval(canes: 0) - 0.22) < 1e-9)
        #expect((0..<40).allSatisfy { Rules.stepInterval(canes: $0) > 0.2 })
        for canes in 1...1000 {
            #expect(Rules.stepInterval(canes: canes) <= Rules.stepInterval(canes: canes - 1))
        }
        #expect(Rules.stepInterval(canes: 199) < Rules.stepInterval(canes: 160))
        // Bundle 201 is level 202: flat through the step, a jump into the next.
        #expect(Rules.stepInterval(canes: 200) == Rules.stepInterval(canes: 223))
        #expect(Rules.stepInterval(canes: 224) < Rules.stepInterval(canes: 223))
        // Where a field fills, about the old ceiling.
        #expect(abs(Rules.stepInterval(canes: 299) - 0.084) < 0.002)
        #expect(Rules.stepInterval(canes: 10_000) >= 0.05)
    }

    /// The debug opening a few hundred bundles in: that beat and score at
    /// once, and the cars hitch on one a beat from the start.
    @Test func aRunCanOpenBundlesIn() {
        var board = Board(rows: 24, seed: 3, canes: 4)
        #expect(board.interval == Rules.stepInterval(canes: 4))
        #expect(board.score == 4 * Rules.caneScore)
        for _ in 0..<4 {
            board.turn(Rules.autopilot(board) ?? board.heading)
            _ = board.step()
        }
        #expect(!board.isOver)
        #expect(board.train.count >= Rules.startLength + 4)
    }

    /// When the train covers the field there's nowhere left for cane: the
    /// run ends there, every point kept. A 3×2 field, one cell short.
    @Test func aFullFieldEndsTheRun() {
        let train = [Cell(x: 1, y: 1), Cell(x: 0, y: 1), Cell(x: 0, y: 0), Cell(x: 1, y: 0), Cell(x: 2, y: 0)]
        var board = Board(columns: 3, rows: 2, train: train, heading: .right, cane: Cell(x: 2, y: 1))
        let first = board.step()
        #expect(first == [.moved, .collected])
        // The only free cell is the one the last car just left.
        #expect(board.cane == Cell(x: 2, y: 0))
        board.turn(.down)
        let last = board.step()
        #expect(last == [.moved, .collected, .filled])
        #expect(board.isOver)
        #expect(board.train.count == 6)
        #expect(board.score == 2 * Rules.caneScore)
    }

    /// A run starts with the engine and two cars low in the middle,
    /// heading up the long way, with cane already out.
    @Test func runStartsLowAndCentered() {
        let board = Board(rows: 24, seed: 3)
        #expect(board.train == [Cell(x: 6, y: 3), Cell(x: 6, y: 2), Cell(x: 6, y: 1)])
        #expect(board.heading == .up)
        #expect(board.cane.map { !board.train.contains($0) } == true)
    }
}
