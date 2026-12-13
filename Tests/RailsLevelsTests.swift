import Foundation
import Testing
@testable import SmallGame

struct RailsLevelsTests {
    private typealias Rules = RailsRules
    private typealias Cell = RailsRules.Cell

    nonisolated private static let sampled = Array(1...60) + Array(stride(from: 64, through: 500, by: 8)) + [700, 1000]

    /// The coaster as generated is a real one: blocks inside the grid, no two
    /// sharing a cell, none filling a cell another's car needs, no more of a
    /// kind, decoys included, than one box holds; the car rides it round past every station,
    /// every block once (the cross twice).
    @Test(arguments: sampled)
    func theWholeCoasterIsARealLoop(number: Int) {
        let level = Rules.level(number)
        let solid = level.loop.flatMap(\.solid)
        #expect(Set(solid).count == solid.count, "no two blocks share a cell")
        #expect(solid.allSatisfy(level.contains))
        let open = Set(level.loop.flatMap(\.open))
        #expect(open.isDisjoint(with: solid), "nothing fills a cell a car needs")
        #expect(open.allSatisfy { $0.y >= 0 }, "no track rides into the ground")
        for kind in Rules.Kind.allCases {
            let decoys = level.tray.filter { $0 == kind }.count - level.holes.filter { $0.kind == kind }.count
            #expect(level.loop.filter { $0.kind == kind }.count + decoys <= Rules.box[kind] ?? 0, "one box of \(kind)")
        }
        let run = Rules.run(level.loop, from: level.start, stations: level.stations.map(\.cell))
        #expect(run.outcome == .cleared)
        var seen = Set<Rules.Piece>()
        #expect(run.steps.map(\.piece).filter { seen.insert($0).inserted } == level.loop, "the loop in ride order")
        let crosses = level.loop.filter { $0.kind == .cross }.count
        #expect(run.steps.count == level.loop.count + crosses, "every block once, the cross twice")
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
            let spot = session.spot(for: hole)
            #expect(session.spots.contains(spot), "the hole is offered as a spot")
            #expect(session.options(hole.kind, at: spot).contains(hole), "the hole's block is one of the ways")
            let placed = session.place(hole)
            #expect(placed)
        }
        #expect(session.run.outcome == .cleared)
        let left = session.tray.values.reduce(0, +)
        #expect(left == level.tray.count - level.holes.count, "only decoys are left")
    }

    /// From level 50 every third coaster crosses itself once, on a cross the
    /// car rides both ways across; no other coaster has a cross.
    @Test(arguments: [50, 51, 52, 53, 54, 57, 60, 100, 120, 150, 300, 501, 927, 999])
    func crossingCoastersRideTheCrossBothWays(number: Int) {
        let level = Rules.level(number)
        let crosses = level.loop.filter { $0.kind == .cross }
        #expect(crosses.count == (number >= Rules.firstCrossing && number.isMultiple(of: 3) ? 1 : 0))
        guard let cross = crosses.first else { return }
        let run = Rules.run(level.loop, from: level.start, stations: [])
        #expect(Set(run.steps.filter { $0.piece == cross }.map { $0.entry / 2 }) == [0, 1])
    }

    @Test func theSameNumberIsTheSameLevel() {
        for number in [1, 2, 40, 41, 54, 250] {
            #expect(Rules.level(number) == Rules.level(number))
        }
    }

    /// Levels 6, 7 and 8 were once one coaster give or take a straight. Two
    /// coasters look alike when their blocks bar the straights match by kind
    /// and by the ways their track faces, wherever they sit: any three levels
    /// in a row look different.
    @Test func threeLevelsInARowNeverLookAlike() {
        let outlines = (1...62).map { number in
            Rules.level(number).loop.filter { $0.kind != .straight }
                .map { [$0.kind.rawValue] + Set($0.ends.map(\.normal.y)).sorted() }
                .sorted { $0.lexicographicallyPrecedes($1) }
        }
        for number in 1...60 {
            #expect(outlines[number - 1] != outlines[number], "levels \(number) and \(number + 1)")
            #expect(outlines[number - 1] != outlines[number + 1], "levels \(number) and \(number + 2)")
        }
    }

    /// Four blocks tall, some early levels showed one fixed camera nothing but
    /// the backs of blocks (level 5 none of its track): each level opens on a
    /// side where at least 30% of its track faces the camera, not behind a block.
    @Test func earlyLevelsOpenFacingTheirTrack() {
        for number in 1...29 {
            let level = Rules.level(number)
            let view = RailsBoardNode(size: CGSize(width: 402, height: 520), level: level).board.view
            let pitch = Double(view.pitch), yaw = Double(view.yaw)
            let eye = SIMD3<Double>(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))
            let solid = level.loop.flatMap(\.solid)
            let track = Rules.run(level.loop, from: level.start, stations: []).steps.flatMap { Rules.path(of: $0) }
            let seen = track.filter { sample in
                let origin = sample.position + sample.normal * 0.06
                return (sample.normal * eye).sum() > 0.05 && !solid.contains { cell in
                    let low = (0..<3).map { (Double(cell[$0]) - 0.5 - origin[$0]) / eye[$0] }
                    let high = (0..<3).map { (Double(cell[$0]) + 0.5 - origin[$0]) / eye[$0] }
                    let near = (0..<3).map { min(low[$0], high[$0]) }.max() ?? 0
                    let far = (0..<3).map { max(low[$0], high[$0]) }.min() ?? 0
                    return max(near, 0.0001) <= far
                }
            }
            #expect(Double(seen.count) >= 0.3 * Double(track.count), "level \(number): \(seen.count)/\(track.count)")
        }
    }

    /// The first 40 levels are gentle: at most three blocks to put back, no decoys.
    @Test func theFirstFortyAreGentle() {
        for number in 1...40 {
            let level = Rules.level(number)
            #expect((1...3).contains(level.holes.count), "level \(number)")
            #expect(level.tray.count == level.holes.count, "level \(number) has no decoys")
        }
    }

    /// Harder means more blocks out, more decoys and more kinds that can be
    /// out, never fewer; rooms and loops only grow, a crossing level's room
    /// being square and at least as wide as the plain levels around it.
    @Test func difficultyOnlyClimbs() {
        var last = Rules.tuning(level: 1)
        var plain = last
        for number in 2...500 {
            let tuning = Rules.tuning(level: number)
            #expect(tuning.removed >= last.removed && tuning.decoys >= last.decoys, "level \(number)")
            #expect(tuning.removable.count >= last.removable.count, "level \(number)")
            #expect(tuning.crossing == (number >= Rules.firstCrossing && number.isMultiple(of: 3)))
            #expect(tuning.size.x >= plain.size.x && tuning.size.y >= plain.size.y, "level \(number)")
            #expect(tuning.length.lowerBound >= plain.length.lowerBound, "level \(number)")
            if !tuning.crossing { plain = tuning }
            last = tuning
        }
        #expect(Rules.tuning(level: 400).removed == 8)
        #expect(Rules.tuning(level: 1).removed == 1)
    }

    /// Every coaster climbs and drops; later ones also run along a side
    /// face, and from level 30 on, never before, hang upside down.
    @Test(arguments: sampled)
    func coastersClimbRunSidewaysAndHangUpsideDown(number: Int) {
        let level = Rules.level(number)
        let kinds = Set(level.loop.map(\.kind))
        #expect(kinds.contains(.valley) && kinds.contains(.crest))
        if number >= 10 { #expect(level.loop.contains(where: Rules.ridesSideways)) }
        #expect(level.loop.contains { $0.ends.contains { $0.normal == Cell(0, -1, 0) } } == (number >= 30))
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
        if let other { #expect(session.options(other, at: session.spot(for: hole)).isEmpty, "not in the tray") }
        let first = session.place(hole)
        let again = session.place(hole)
        #expect(first)
        #expect(!again, "the cells are full now")
        #expect(session.isFixed(fixed.cell) && !session.isFixed(hole.cell))
        #expect(hole.solid.allSatisfy { session.placedPiece(at: $0) == hole }, "any of its cells picks it")
    }

    /// One fixed straight on the ground: what may go round it.
    @Test func placementKeepsEveryCarsRoom() throws {
        func straight(_ open: Cell) throws -> Int {
            try #require(Rules.poses[Rules.Kind.straight.rawValue].firstIndex { $0.open == [open] })
        }
        let flat = try straight(Rules.up), hanging = try straight(Rules.down), facingWest = try straight(Cell(-1, 0, 0))
        let fixed = Rules.Piece(kind: .straight, pose: flat, cell: .zero)
        let level = Rules.Level(number: 1, size: Cell(4, 3, 2), loop: [fixed], start: fixed.ends[0], stations: [],
                                holes: [], tray: [.straight, .straight, .valley])
        var session = Rules.Session(level: level)
        let piece = { (kind: Rules.Kind, pose: Int, cell: Cell) in Rules.Piece(kind: kind, pose: pose, cell: cell) }
        #expect(!session.fits(piece(.straight, flat, Cell(0, 1, 0))), "on the fixed block's track")
        #expect(!session.fits(piece(.straight, facingWest, Cell(1, 0, 0))), "its car would hit the fixed block")
        #expect(!session.fits(piece(.straight, hanging, Cell(2, 0, 0))), "its car would ride under the ground")
        #expect(!session.fits(piece(.straight, flat, Cell(4, 0, 0))), "outside the grid")
        #expect(!session.fits(piece(.valley, 0, Cell(0, 1, 0))), "on top of the fixed block")
        #expect(!session.fits(piece(.crest, 0, Cell(2, 0, 0))), "not in the tray")
        #expect(session.fits(piece(.straight, facingWest, Cell(2, 0, 0))))
        #expect(session.fits(piece(.straight, hanging, Cell(2, 1, 0))))
        #expect(session.fits(piece(.valley, 0, Cell(2, 1, 0))))
        session.place(piece(.straight, flat, Cell(2, 0, 0)))
        #expect(!session.fits(piece(.valley, 0, Cell(2, 1, 0))), "now it would cover that straight's track")
        #expect(!session.fits(piece(.straight, hanging, Cell(2, 1, 0))), "and now it would sit on its track")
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
        session.remove(at: first.solid[first.solid.count - 1])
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
        for number in [1, 12, 33, 54, 61, 150, 260, 420] {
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

    /// A block of the hole's kind set the wrong way, in the hole's cells, is
    /// the first thing to fix.
    @Test(arguments: [3, 5, 21, 30, 54, 150])
    func hintTakesBackAWrongBlock(number: Int) throws {
        let level = Rules.level(number)
        var session = Rules.Session(level: level)
        let hole = try #require(level.loop.first { level.holes.contains($0) })
        let shapes = Rules.poses[hole.kind.rawValue]
        let overlapping = shapes.indices.flatMap { pose in
            hole.solid.flatMap { cell in
                shapes[pose].solid.map { Rules.Piece(kind: hole.kind, pose: pose, cell: cell &- $0) }
            }
        }
        let wrong = try #require(overlapping.first { $0 != hole && session.fits($0) })
        session.place(wrong)
        #expect(session.hint == .remove(wrong.cell))
        session.remove(at: wrong.cell)
        #expect(session.hint == .place(hole))
    }

    /// Later levels add decoys to the tray.
    @Test func decoysArriveLater() {
        #expect((150...400).contains { Rules.level($0).tray.count > Rules.level($0).holes.count })
    }

    /// Generation is fast enough to make a level on the spot, crossing
    /// levels (the slowest kind) included.
    @Test func generationTime() {
        let clock = ContinuousClock()
        var slowest = Duration.zero
        for number in [1, 30, 51, 60, 120, 200, 300, 400, 777, 927] {
            let took = clock.measure { _ = Rules.level(number) }
            slowest = max(slowest, took)
        }
        #expect(slowest < .seconds(2))
    }
}
