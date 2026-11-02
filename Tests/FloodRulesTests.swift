import Foundation
import Testing
@testable import SmallGame

/// Typhoon Escape: which special each shape earns, that a mark counts
/// however its tile goes, the water and the climb, the shuffle, and the
/// numbers test that keeps the floor curve where the plan put it. Board
/// notation: FloodFixtures.
struct FloodRulesTests {
    private typealias Rules = FloodRules
    private typealias Cell = FloodRules.Cell
    private typealias Swap = FloodRules.Swap
    private typealias Placement = FloodRules.Placement
    private typealias Step = FloodRules.Step
    private typealias Wave = FloodRules.Wave
    private typealias Fixture = FloodFixtures

    // MARK: - Moves

    /// A swap that lines nothing up is undone and costs nothing: no water,
    /// no move, the same board.
    @Test func swapThatLinesNothingUpIsRefusedAndCostsNothing() {
        var game = Rules.Game(board: Fixture.fourInARow)
        let before = game.board.grid
        #expect(game.play(Swap(from: Cell(0, 0), to: Cell(1, 0))) == nil)
        #expect(game.water == 0)
        #expect(game.moves == 0)
        #expect(game.board.grid == before)
    }

    /// Four in a row makes a flashlight that lights its row, on the cell the
    /// player moved a tile into — whichever of the pair they dragged.
    @Test func fourInARowMakesARowFlashlightWhereTheMoveLanded() throws {
        for swap in [Swap(from: Cell(2, 1), to: Cell(2, 2)), Swap(from: Cell(2, 2), to: Cell(2, 1))] {
            var board = Fixture.fourInARow
            let stepsResult = board.resolve(swap)
            let steps = try #require(stepsResult)
            #expect(Fixture.waves(steps).first?.cleared == [Cell(0, 2), Cell(1, 2), Cell(2, 2), Cell(3, 2)])
            let flashlight = Rules.Tile.special(.flashlight(.row), kind: 0)
            #expect(Fixture.created(steps).first == Placement(cell: Cell(2, 2), tile: flashlight))
        }
    }

    /// The flashlight follows the line that made it: a column of four lights
    /// its column.
    @Test func fourInAColumnMakesAColumnFlashlight() throws {
        var board = Fixture.layout(
            "n r c u n",
            "u s n r u",
            "c s u n r",
            "r u s c n",
            "n s c u c")
        let stepsResult = board.resolve(Swap(from: Cell(2, 1), to: Cell(1, 1)))
        let steps = try #require(stepsResult)
        #expect(Fixture.waves(steps).first?.cleared == [Cell(1, 0), Cell(1, 1), Cell(1, 2), Cell(1, 3)])
        let flashlight = Rules.Tile.special(.flashlight(.column), kind: 0)
        #expect(Fixture.created(steps).first == Placement(cell: Cell(1, 1), tile: flashlight))
    }

    /// Five in a line is one pump — never a flashlight plus a leftover — and
    /// the pump has no kind of its own.
    @Test func fiveInARowMakesOnePump() throws {
        var board = Fixture.layout(
            "n r c u n r",
            "u c n r u c",
            "s s u s s n",
            "c n s c u r",
            "r u c n c u")
        let stepsResult = board.resolve(Swap(from: Cell(2, 1), to: Cell(2, 2)))
        let steps = try #require(stepsResult)
        #expect(Fixture.waves(steps).first?.cleared.count == 5)
        let pump = Rules.Tile(kind: nil, special: .pump, mark: nil)
        #expect(Fixture.created(steps) == [Placement(cell: Cell(2, 2), tile: pump)])
    }

    /// Lines of one kind meeting at a corner are one match, and it leaves a
    /// sandbag: an L, and a T.
    @Test func anLAndATEachMakeASandbag() throws {
        var corner = Fixture.layout(
            "n r c u n",
            "u s n r u",
            "c s u n r",
            "r u s s c",
            "n s c u c")
        let lStepsResult = corner.resolve(Swap(from: Cell(1, 0), to: Cell(1, 1)))
        let lSteps = try #require(lStepsResult)
        #expect(Fixture.waves(lSteps).first?.cleared == [Cell(1, 1), Cell(2, 1), Cell(3, 1), Cell(1, 2), Cell(1, 3)])
        #expect(Fixture.created(lSteps).first == Placement(cell: Cell(1, 1), tile: .special(.sandbag, kind: 0)))

        var tee = Fixture.layout(
            "n r c u n",
            "u c s r u",
            "c n s n r",
            "r s u s c",
            "n u s c u")
        let tStepsResult = tee.resolve(Swap(from: Cell(2, 0), to: Cell(2, 1)))
        let tSteps = try #require(tStepsResult)
        #expect(Fixture.waves(tSteps).first?.cleared == [Cell(1, 1), Cell(2, 1), Cell(3, 1), Cell(2, 2), Cell(2, 3)])
        #expect(Fixture.created(tSteps).first == Placement(cell: Cell(2, 1), tile: .special(.sandbag, kind: 0)))
    }

    /// Swapped together, two specials each go off where they landed — a row
    /// and a 3×3, not some bigger combo.
    @Test func twoSwappedSpecialsEachGoOffOnTheirOwn() throws {
        var board = Fixture.layout(
            "n r c u n",
            "u c n r u",
            "c n u- s* r",
            "r u c n c",
            "n s r u s")
        let stepsResult = board.resolve(Swap(from: Cell(2, 2), to: Cell(3, 2)))
        let steps = try #require(stepsResult)
        let first = try #require(Fixture.waves(steps).first)
        #expect(first.blasts == [Rules.Blast(origin: Cell(3, 2), effect: .line(.row)),
                                 Rules.Blast(origin: Cell(2, 2), effect: .square)])
        let row = (0..<5).map { Cell($0, 2) }
        let square = (1...3).flatMap { column in (1...3).map { Cell(column, $0) } }
        #expect(first.cleared == Set(row + square))
    }

    /// A pump swapped with anything pumps away every tile of its partner's
    /// kind, the partner too.
    @Test func swappedPumpClearsItsPartnersKind() throws {
        var board = Fixture.layout(
            "n r c u n",
            "u c n r u",
            "c n @ u r",
            "r u c n c",
            "n s r u s")
        let stepsResult = board.resolve(Swap(from: Cell(2, 2), to: Cell(3, 2)))
        let steps = try #require(stepsResult)
        let first = try #require(Fixture.waves(steps).first)
        #expect(first.blasts == [Rules.Blast(origin: Cell(3, 2), effect: .kind(1))])
        let umbrellas = [Cell(3, 4), Cell(0, 3), Cell(4, 3), Cell(2, 2), Cell(1, 1), Cell(3, 0)]
        #expect(first.cleared == Set(umbrellas + [Cell(3, 2)]))
    }

    // MARK: - Marks

    /// A marked tile in a plain match hands over its mark, and the game
    /// counts it toward the floor.
    @Test func markInAMatchIsCollected() throws {
        var game = Rules.Game(board: Fixture.layout(
            "n r c u n r",
            "u c n r u c",
            "s^ s u s r n",
            "c n s c u r",
            "r u c n c u"))
        let stepsResult = game.play(Swap(from: Cell(2, 1), to: Cell(2, 2)))
        let steps = try #require(stepsResult)
        #expect(Fixture.waves(steps).first?.stairs == [Cell(0, 2)])
        #expect(Fixture.tallies(steps).first?.stairsHeld == 1)
        #expect(game.stairs >= 1)
    }

    /// A mark the match never touched still counts when a special the match
    /// set off reaches it.
    @Test func markCaughtInABlastIsCollected() throws {
        var board = Fixture.layout(
            "n r^ c u n",
            "u c n r u",
            "c n u n r",
            "c s| r s u",
            "r u s c n")
        let stepsResult = board.resolve(Swap(from: Cell(2, 0), to: Cell(2, 1)))
        let steps = try #require(stepsResult)
        let waves = Fixture.waves(steps)
        #expect(waves.first?.stairs.isEmpty == true)
        #expect(waves.dropFirst().first?.blasts == [Rules.Blast(origin: Cell(1, 1), effect: .line(.column))])
        #expect(waves.dropFirst().first?.stairs == [Cell(1, 4)])
    }

    /// A mark that falls into a cascade's match counts like any other, and a
    /// bucket bails 3 cells of water out.
    @Test func markInACascadeIsCollected() throws {
        var game = Rules.Game(board: Fixture.layout(
            "n r c u n",
            "u c n r u",
            "r n c n r",
            "c u u+ r c",
            "s s u s n"), water: 4)
        let stepsResult = game.play(Swap(from: Cell(3, 0), to: Cell(2, 0)))
        let steps = try #require(stepsResult)
        let cascade = try #require(Fixture.waves(steps).first { $0.cascade == 2 })
        #expect(cascade.buckets == [Cell(2, 0)])
        let tally = try #require(Fixture.tallies(steps).first)
        #expect(tally.water == 4 + Rules.rise(floor: 1) - Rules.bucketDrop)
    }

    // MARK: - Water and floors

    /// Floors are levels on the shared curve. The first forty stay gentler
    /// than the old first floor (a whole cell a move, three stairs); the
    /// water only passes the old ceiling past floor 300, and stairs past
    /// 200 change in steps, not floor by floor.
    @Test func waterAndStairsFollowTheSharedCurve() {
        #expect(abs(Rules.rise(floor: 1) - 0.4) < 1e-9)
        #expect((1...40).allSatisfy { Rules.rise(floor: $0) <= 0.6 + 1e-9 && Rules.stairsNeeded(floor: $0) == 2 })
        #expect(abs(Rules.rise(floor: 200) - 1.6) < 1e-9)
        #expect(abs(Rules.rise(floor: 400) - 2.4) < 1e-9)
        #expect((2...400).allSatisfy { Rules.rise(floor: $0) >= Rules.rise(floor: $0 - 1) })
        let stairs = [1, 61, 62, 167, 168, 200, 324, 325, 400, 1000].map { Rules.stairsNeeded(floor: $0) }
        #expect(stairs == [2, 2, 3, 3, 4, 4, 4, 5, 5, 5])
        #expect(Rules.rise(floor: 201) == Rules.rise(floor: 224))
        #expect(Rules.rise(floor: 225) > Rules.rise(floor: 224))
    }

    /// Enough stairs climb a floor at the end of the move: the water falls 8
    /// cells — but never back below where the run opened, so it stays in
    /// sight instead of banking floors of safety downstairs.
    @Test func climbingDropsTheWaterEightCellsDownToTheStart() throws {
        let high = try climb(from: 6)
        #expect(high.climb.floor == 2)
        #expect(high.climb.water == high.before - Rules.climbDrop)
        #expect(high.floor >= 2)

        let low = try climb(from: 0)
        #expect(low.before - Rules.climbDrop < Rules.startWater)
        #expect(low.climb.water == Rules.startWater)
    }

    private func climb(from water: Double) throws -> (climb: Rules.Climb, before: Double, floor: Int) {
        var game = Rules.Game(board: Fixture.layout(
            "n r c u n r",
            "u c n r u c",
            "s^ s^ u s^ r n",
            "c n s c u r",
            "r u c n c u"), water: water)
        let stepsResult = game.play(Swap(from: Cell(2, 1), to: Cell(2, 2)))
        let steps = try #require(stepsResult)
        let found = steps.enumerated().compactMap { offset, step -> (Int, Rules.Climb)? in
            if case .climb(let climb) = step { (offset, climb) } else { nil }
        }.first
        let (index, climb) = try #require(found, "three stairs on floor 1 didn't climb")
        let before = steps[..<index].reduce(0.0) { water, step in
            switch step {
            case .rise(let level): level
            case .collect(let tally): tally.water
            default: water
            }
        }
        return (climb, before, game.floor)
    }

    /// The climb scrolls the board a row down: the bottom row goes under,
    /// everything else keeps its place one row lower, and the new top row
    /// lines nothing up.
    @Test func climbShiftsTheBoardDownARow() {
        for seed in UInt64(1)...50 {
            var board = Rules.Board(seed: seed)
            let before = board
            let shift = board.climb()
            #expect(shift.lost.map(\.cell) == (0..<Rules.columns).map { Cell($0, 0) })
            #expect(shift.row.map(\.cell) == (0..<Rules.columns).map { Cell($0, Rules.rows - 1) })
            for cell in before.cells where cell.row > 0 {
                #expect(board[Cell(cell.column, cell.row - 1)] == before[cell])
            }
            #expect(board.findMatches().isEmpty)
        }
    }

    /// Water at 8 reaches the kid: the run is over and takes no more moves.
    @Test func waterAtEightEndsTheRun() throws {
        #expect(!Rules.Game(board: Fixture.fourInARow, water: 7.99).isOver)
        var drowned = Rules.Game(board: Fixture.fourInARow, water: 8)
        #expect(drowned.isOver)
        #expect(drowned.play(Swap(from: Cell(2, 1), to: Cell(2, 2))) == nil)

        var game = Rules.Game(board: Fixture.fourInARow, water: 7.75)
        let stepsResult = game.play(Swap(from: Cell(2, 1), to: Cell(2, 2)))
        let steps = try #require(stepsResult)
        #expect(steps.contains(.rise(7.75 + Rules.rise(floor: 1))))
        #expect(7.75 + Rules.rise(floor: 1) >= Rules.floodLine)
        #expect(game.isOver == (game.water >= Rules.floodLine))
    }

    // MARK: - Shuffling

    /// A board with no move is dealt again from the same tiles — specials
    /// and marks kept — with no line made and a move to make.
    @Test func shuffleAlwaysLeavesAMove() {
        let stuck = Fixture.layout(
            "n^ r s u c+",
            "u c n r s",
            "r s u c n",
            "c n r s u",
            "s u c n r-")
        #expect(stuck.validSwaps().isEmpty)
        for seed in UInt64(1)...100 {
            var board = Rules.Board(columns: 5, rows: 5, tiles: stuck.grid.compactMap { $0 }, seed: seed)
            let placements = board.shuffle()
            #expect(!board.validSwaps().isEmpty)
            #expect(board.findMatches().isEmpty)
            let dealt = placements.map(\.tile).sorted(by: Fixture.order)
            #expect(dealt == stuck.grid.compactMap { $0 }.sorted(by: Fixture.order))
        }
    }

    // MARK: - Runs

    /// A fresh run opens with the first floor's stairs on the board and the
    /// water still under it: floor 1 is where the stairs are learned, not
    /// where runs drown.
    @Test func freshRunOpensWithItsStairsInSightAndTheWaterBelow() {
        for seed in UInt64(1)...50 {
            let game = Rules.Game(seed: seed)
            let stairs = game.board.cells.filter { game.board[$0]?.mark == .stairs }
            #expect(stairs.count >= Rules.stairsNeeded(floor: 1))
            #expect(game.water < 0)
            #expect(game.board.findMatches().isEmpty)
            #expect(!game.board.validSwaps().isEmpty)
        }
    }

    @Test func sameSeedReplaysTheSameRun() {
        var first = Rules.Game(seed: 42)
        var second = Rules.Game(seed: 42)
        for _ in 0..<40 {
            guard let swap = first.board.bestSwap() else { break }
            #expect(first.play(swap) == second.play(swap))
        }
        #expect(first.board.grid == second.board.grid)
        #expect(first.water == second.water)
    }

    /// The bot takes a mark over a bigger clear: the stairs are the way out.
    @Test func demoBotPrefersMarksOverBiggerClears() throws {
        var board = Fixture.layout(
            "n r c u^ u r",
            "u c n r c u",
            "s s u s r n",
            "c n s c u r",
            "r u c n c u")
        let swap = try #require(board.bestSwap())
        let stepsResult = board.resolve(swap)
        let steps = try #require(stepsResult)
        #expect(Fixture.waves(steps).first?.stairs == [Cell(3, 4)])
    }

    /// The user's rule: anyone clears the first forty floors. The greedy bot
    /// — one move deep, never peeking at refills — climbs past floor 40 on
    /// every one of 100 seeded runs. Also every move leaves a move to make.
    @Test func greedyBotClimbsPastFloorFortyEveryRun() {
        let clock = ContinuousClock()
        let start = clock.now
        var stuck: [UInt64] = []
        var moves = 0
        for seed in UInt64(1)...100 {
            let game = botRun(Rules.Game(seed: seed), seed: seed, until: 41)
            if game.floor < 41 {
                stuck.append(seed)
            }
            moves += game.moves
        }
        print("flood numbers: past floor 40 in \(100 - stuck.count)/100, \(moves / 100) moves a run, "
              + "elapsed \(clock.now - start)")
        #expect(stuck.isEmpty, "drowned before floor 41: seeds \(stuck)")
    }

    /// And past 200 the curve has closed in: starting on floor 200 the same
    /// bot drowns within a few dozen floors, every run — the house isn't a
    /// free ride once the steps begin.
    @Test func pastFloorTwoHundredTheWaterCatchesTheBot() {
        var climbed: [Int] = []
        for seed in UInt64(1)...100 {
            let opening = Rules.Game(board: Rules.Board(seed: seed), floor: 200, water: Rules.startWater)
            let game = botRun(opening, seed: seed, until: 260)
            #expect(game.isOver, "seed \(seed) reached floor \(game.floor)")
            climbed.append(game.floor - 200)
        }
        let mean = Double(climbed.reduce(0, +)) / Double(climbed.count)
        #expect(mean < 15, "mean floors climbed from 200: \(mean)")
    }

    private func botRun(_ opening: Rules.Game, seed: UInt64, until floor: Int) -> Rules.Game {
        var game = opening
        while !game.isOver, game.floor < floor {
            guard let swap = game.board.bestSwap(), game.play(swap) != nil else {
                Issue.record("seed \(seed): no move on floor \(game.floor)")
                break
            }
        }
        return game
    }
}
