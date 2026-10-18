import Testing
@testable import SmallGame

struct LabRulesTests {
    private typealias Rules = LabRules
    private typealias Move = LabRules.Move

    /// A pour takes the whole top run of one color, but only as much as the
    /// target has room for; the rest stays behind.
    @Test func pourMovesTheTopRunAsFarAsThereIsRoom() {
        #expect(Rules.pourAmount(from: [0, 1, 1], to: [1]) == 2)
        #expect(Rules.pourAmount(from: [0, 1, 1], to: [1, 1, 1]) == 1)
        #expect(Rules.pourAmount(from: [0, 1, 1], to: []) == 2)
        let rack = Rules.pour([[0, 1, 1], [2, 2, 1]], Move(from: 0, to: 1))
        #expect(rack == [[0, 1], [2, 2, 1, 1]])
    }

    /// Potion only lands on its own color or in an empty tube, never in a
    /// full one, and never back into the tube it came from. A finished tube
    /// is corked: nothing pours out of it.
    @Test func pourIsRefusedOntoAnotherColorOrAFullTube() {
        #expect(Rules.pourAmount(from: [0, 1], to: [2]) == 0)
        #expect(Rules.pourAmount(from: [1], to: [1, 1, 1, 1]) == 0)
        #expect(Rules.pourAmount(from: [], to: []) == 0)
        #expect(Rules.pourAmount(from: [3, 3, 3, 3], to: []) == 0)
        #expect(Rules.pour([[0, 1], [2]], Move(from: 0, to: 1)) == nil)
        #expect(Rules.pour([[0, 1], [1]], Move(from: 0, to: 0)) == nil)
    }

    @Test func solvedMeansEveryTubeEmptyOrFullOfOneColor() {
        #expect(Rules.isSolved([[0, 0, 0, 0], [], [1, 1, 1, 1]]))
        #expect(!Rules.isSolved([[0, 0, 0], [0], [1, 1, 1, 1]]))
        #expect(!Rules.isSolved([[0, 0, 0, 1], [1, 1, 1, 0], []]))
    }

    /// With nothing left to pour, the player is told to undo instead of
    /// hunting for a move that isn't there.
    @Test func stuckWhenNoPourMakesProgress() {
        #expect(Rules.isStuck([[0, 1, 0, 1], [1, 0, 1, 0], [2, 2, 2]]))
        #expect(!Rules.isStuck([[0, 1, 0, 1], [1, 0, 1, 0], [2, 2, 2], []]))
        #expect(!Rules.isStuck([[0, 0, 0, 0], []]))
    }

    /// Pours that only trade places aren't moves — a one-color tube into an
    /// empty one — or the solver would loop on them and a dead end would
    /// never read as stuck. Empty tubes are alike, so only the first is
    /// offered.
    @Test func pointlessPoursAreNotMoves() {
        #expect(Rules.moves([[2, 2], []]).isEmpty)
        #expect(Rules.moves([[0, 0, 0, 0], [1], []]) == [])
        #expect(Rules.moves([[0, 1], [], []]) == [Move(from: 0, to: 1)])
    }

    /// Every dealt level has each of its colors exactly once per layer slot,
    /// the two spare tubes empty, nothing finished for free, and a solution
    /// that replays pour by pour. Twelve colors arrive at level 41; the
    /// later samples guard the top of the curve.
    @Test func everyLevelIsAFairSolvableRack() {
        for level in Array(1...60) + [100, 150, 200] {
            let rack = Rules.rack(level: level)
            let colors = Rules.colors(level: level)
            #expect(rack.count == colors + Rules.spareTubes)
            let spares = rack.suffix(Rules.spareTubes).flatMap { $0 }
            #expect(spares.isEmpty)
            let counts = Dictionary(rack.flatMap { $0 }.map { ($0, 1) }, uniquingKeysWith: +)
            #expect(counts.count == colors)
            #expect(Set(counts.values) == [Rules.capacity])
            let finished = rack.filter(Rules.isComplete)
            #expect(finished.isEmpty)
            var replay = rack
            for move in Rules.solve(rack) ?? [] {
                guard let next = Rules.pour(replay, move) else { break }
                replay = next
            }
            #expect(Rules.isSolved(replay), "level \(level)")
        }
    }

    /// A level is the same rack on every device and every replay.
    @Test func levelsAreFixedByTheirNumber() {
        #expect(Rules.rack(level: 7) == Rules.rack(level: 7))
        #expect(Rules.rack(level: 7) != Rules.rack(level: 8))
    }

    /// Two colors to learn the pour, then harder racks, topping out at what
    /// two rows of seven tubes can show.
    @Test func colorsRiseToTheRackLimit() {
        #expect(Rules.colors(level: 1) == 2)
        for level in 2...300 {
            #expect(Rules.colors(level: level) >= Rules.colors(level: level - 1))
        }
        #expect(Rules.colors(level: 300) == Rules.maxColors)
        #expect(Rules.maxColors + Rules.spareTubes <= 14)
    }

    /// Undo walks back pour by pour to the deal; a refused pour leaves
    /// nothing behind to undo.
    @Test func undoWalksBackToTheDeal() {
        var session = Rules.Session(start: [[0, 1], [0], []])
        let refused = session.pour(Move(from: 0, to: 1))
        #expect(!refused)
        #expect(!session.canUndo)
        let first = session.pour(Move(from: 0, to: 2))
        let second = session.pour(Move(from: 1, to: 0))
        #expect(first && second)
        session.undo()
        #expect(session.rack == [[0], [0], [1]])
        session.undo()
        #expect(session.rack == session.start)
        #expect(!session.canUndo)
    }

    /// A restart is itself undoable, so a mis-tap on it costs nothing; on a
    /// fresh deal it does nothing at all.
    @Test func restartCanBeUndone() {
        var session = Rules.Session(start: [[0, 1], [0], []])
        session.restart()
        #expect(!session.canUndo)
        let poured = session.pour(Move(from: 0, to: 2))
        #expect(poured)
        let played = session.rack
        session.restart()
        #expect(session.rack == session.start)
        #expect(!session.canRestart)
        session.undo()
        #expect(session.rack == played)
    }

    @Test func solverGivesUpOnAnUnsolvableRack() {
        #expect(Rules.solve([[0, 1, 0, 1], [1, 0, 1, 0]]) == nil)
        #expect(Rules.solve([[0, 0, 0, 0], [1, 1, 1, 1], []]) == [])
    }
}
