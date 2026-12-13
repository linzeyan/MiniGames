import Foundation
import Testing
@testable import SmallGame

struct RailsLevelsTests {
    private typealias Rules = RailsRules
    private typealias Cell = RailsRules.Cell

    nonisolated private static let sampled = Array(1...60) + Array(stride(from: 64, through: 500, by: 8)) + [700, 1000]

    /// The coaster as generated is a real one: blocks inside the grid, one
    /// per cell, none sitting where another's car needs room, and the car
    /// rides it round once past every station.
    @Test(arguments: sampled)
    func theWholeCoasterIsARealLoop(number: Int) {
        let level = Rules.level(number)
        let cells = level.loop.map(\.cell) + level.supports
        #expect(Set(cells).count == cells.count, "one block per cell")
        #expect(cells.allSatisfy(level.contains))
        let open = Set(level.loop.flatMap(\.open))
        #expect(open.isDisjoint(with: cells), "nothing blocks the car")
        #expect(open.allSatisfy { $0.y >= 0 }, "no track rides into the ground")
        let run = Rules.run(level.loop, from: level.start, stations: level.stations.map(\.cell))
        #expect(run.outcome == .cleared)
        #expect(run.steps.map(\.piece) == level.loop)
        #expect(Set(level.stations.map(\.cell)).isSubset(of: Set(level.loop.map(\.cell))))
        #expect(level.stations.first?.kind == .platform && level.stations.first?.cell == level.loop.first?.cell)
    }

    /// Taking blocks out breaks the ride; putting the same blocks back in
    /// the tray's place clears the level. Stations are never taken out.
    @Test(arguments: sampled)
    func puttingTheTakenBlocksBackClearsIt(number: Int) {
        let level = Rules.level(number)
        var session = Rules.Session(level: level)
        #expect(session.run.outcome == .derailed)
        #expect(!level.holes.contains { hole in level.stations.contains { $0.cell == hole.cell } })
        for hole in level.loop where level.holes.contains(hole) {
            #expect(session.spots.contains(hole.cell), "the hole is offered as a spot")
            #expect(session.options(hole.kind, at: hole.cell).contains(hole), "the hole's block is one of the ways")
            let placed = session.place(hole)
            #expect(placed)
        }
        #expect(session.run.outcome == .cleared)
        let left = session.tray.values.reduce(0, +)
        #expect(left == level.tray.count - level.holes.count, "only decoys are left")
    }

    @Test func theSameNumberIsTheSameLevel() {
        for number in [1, 2, 40, 41, 250] {
            #expect(Rules.level(number) == Rules.level(number))
        }
        #expect(Rules.level(7) != Rules.level(8))
    }

    /// The first 40 levels are gentle: at most three blocks to put back, no decoys.
    @Test func theFirstFortyAreGentle() {
        for number in 1...40 {
            let level = Rules.level(number)
            #expect((1...3).contains(level.holes.count), "level \(number)")
            #expect(level.tray.count == level.holes.count, "level \(number) has no decoys")
        }
    }

    /// Harder means more blocks out and more decoys, never fewer.
    @Test func difficultyOnlyClimbs() {
        var last = Rules.tuning(level: 1)
        for number in 2...500 {
            let tuning = Rules.tuning(level: number)
            #expect(tuning.removed >= last.removed && tuning.decoys >= last.decoys)
            #expect(tuning.size.x >= last.size.x && tuning.size.y >= last.size.y)
            #expect(tuning.removable.count >= last.removable.count)
            last = tuning
        }
        #expect(Rules.tuning(level: 400).removed == 8)
        #expect(Rules.tuning(level: 1).removed == 1)
    }

    /// Every coaster climbs and drops; later ones also run along a side
    /// face and hang upside down.
    @Test(arguments: sampled)
    func coastersClimbRunSidewaysAndHangUpsideDown(number: Int) {
        let level = Rules.level(number)
        let kinds = Set(level.loop.map(\.kind))
        #expect(kinds.contains(.valley) && kinds.contains(.crest))
        if number >= 10 { #expect(level.loop.contains(where: Rules.ridesSideways)) }
        if number >= 30 {
            #expect(level.loop.contains { $0.ends.contains { $0.normal == Cell(0, -1, 0) } })
        }
    }

    // MARK: - Session

    @Test func blocksGoOnlyWhereThereIsRoom() throws {
        let level = Rules.level(5)
        var session = Rules.Session(level: level)
        let hole = try #require(level.holes.first)
        let fixed = try #require(level.fixed.last)
        #expect(!session.fits(Rules.Piece(kind: hole.kind, pose: hole.pose, cell: fixed.cell)), "taken")
        #expect(!session.fits(Rules.Piece(kind: hole.kind, pose: 0, cell: Cell(-1, 0, 0))), "outside")
        let other = Rules.Kind.allCases.first { !level.tray.contains($0) }
        if let other { #expect(session.options(other, at: hole.cell).isEmpty, "not in the tray") }
        let first = session.place(hole)
        let again = session.place(hole)
        #expect(first)
        #expect(!again, "the cell is full now")
        #expect(session.isFixed(fixed.cell) && !session.isFixed(hole.cell))
    }

    /// Undo steps back one move at a time; a restart can be undone too.
    @Test func undoAndRestart() throws {
        let level = Rules.level(45)
        var session = Rules.Session(level: level)
        let first = try #require(level.holes.first)
        let second = try #require(level.holes.dropFirst().first)
        session.place(first)
        session.place(second)
        session.restart()
        #expect(session.placed.isEmpty && session.canUndo)
        session.undo()
        #expect(session.placed.count == 2)
        session.remove(at: first.cell)
        #expect(session.placed.count == 1)
        session.undo()
        session.undo()
        #expect(session.placed == [first.cell: first])
        let removed = session.remove(at: second.cell)
        #expect(!removed, "nothing to take back there")
    }

    /// Taking every hint from an empty board always ends in a clear ride,
    /// so the light bulb can never lead a stuck player astray.
    @Test func hintsFinishTheLevel() {
        for number in [1, 12, 33, 61, 150, 260, 420] {
            var session = Rules.Session(level: Rules.level(number))
            var steps = 0
            while let hint = session.hint, steps < 20 {
                guard case .place(let piece) = hint else { break }
                session.place(piece)
                steps += 1
            }
            #expect(session.hint == nil, "level \(number)")
            #expect(session.run.outcome == .cleared, "level \(number)")
        }
    }

    /// A block set the wrong way in a hole's cell is the first thing to fix.
    @Test func hintTakesBackAWrongBlock() throws {
        let level = Rules.level(5)
        var session = Rules.Session(level: level)
        let hole = try #require(level.loop.first { level.holes.contains($0) })
        let wrong = try #require(session.options(hole.kind, at: hole.cell).first { $0 != hole })
        session.place(wrong)
        #expect(session.hint == .remove(hole.cell))
        session.remove(at: hole.cell)
        #expect(session.hint == .place(hole))
    }

    /// Later levels add decoys to the tray.
    @Test func decoysArriveLater() {
        #expect((150...400).contains { Rules.level($0).tray.count > Rules.level($0).holes.count })
    }

    /// Generation is fast enough to make a level on the spot.
    @Test func generationTime() {
        let clock = ContinuousClock()
        var slowest = Duration.zero
        for number in [1, 30, 60, 120, 200, 300, 400, 777] {
            let took = clock.measure { _ = Rules.level(number) }
            slowest = max(slowest, took)
        }
        #expect(slowest < .seconds(2))
    }
}
