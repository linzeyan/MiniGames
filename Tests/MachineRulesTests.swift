import Foundation
import SwiftUI
import Testing
@testable import SmallGame

/// Chain Reaction. Nonisolated so the level sweeps run side by side.
nonisolated struct MachineRulesTests {
    private typealias Rules = MachineRules
    private typealias Piece = MachineRules.Piece
    private typealias Cell = MachineRules.Cell

    private static let sampled = Array(1...100) + Array(stride(from: 150, through: 1000, by: 50))

    private func piece(_ kind: Rules.Kind, _ x: Int, _ y: Int, pose: Int = 0, partner: Cell? = nil) -> Piece {
        Piece(kind: kind, cell: Cell(x: x, y: y), pose: pose, partner: partner)
    }

    /// The followed ball's samples once it is below `height`.
    private func below(_ height: Double, in world: Rules.World, ball: Int = 0) -> Rules.Sample? {
        world.paths[ball].first { $0.position.y < height }
    }

    // MARK: - Levels

    /// The two promises every level makes: the machine as built drops a
    /// ball in the beaker (also with the first ball a hair to either side,
    /// so it doesn't work only by a rounding error), and the same machine
    /// with the tray parts missing doesn't — so there is something to do.
    @Test(arguments: sampled)
    func everyLevelWorksWholeAndFailsWithoutTheTray(number: Int) {
        let level = Rules.level(number)
        for nudge in [0, -LevelBuilder.nudge, LevelBuilder.nudge] {
            #expect(Rules.run(level.whole, nudge: nudge).outcome == .caught, "level \(number) nudge \(nudge)")
        }
        #expect(Rules.run(level.fixed).outcome != .caught, "level \(number) without the tray")
        #expect(!level.solution.isEmpty)
    }

    /// The board is a real one: every part on it, no two sharing a cell,
    /// one hopper and one beaker; the tray holds exactly the taken parts'
    /// kinds plus decoys, and only kinds that can sit in a tray.
    @Test(arguments: sampled)
    func everyLevelIsALegalBoard(number: Int) {
        let level = Rules.level(number)
        let cells = level.whole.flatMap(\.cells)
        #expect(Set(cells).count == cells.count, "no two parts share a cell")
        #expect(level.whole.allSatisfy { $0.isInside })
        #expect(level.whole.filter { $0.kind == .hopper }.count == 1)
        #expect(level.whole.filter { $0.kind == .beaker }.count == 1)
        #expect(level.solution.allSatisfy { $0.kind.isTrayKind })
        var tray = level.tray
        for piece in level.solution {
            let index = tray.firstIndex(of: piece.kind)
            #expect(index != nil, "the tray has a \(piece.kind)")
            if let index { tray.remove(at: index) }
        }
        #expect(tray.count == Rules.tuning(level: number).decoys)
    }

    @Test func theSameNumberIsTheSameLevel() {
        for number in [1, 37, 412] {
            let first = Rules.level(number)
            let again = Rules.level(number)
            #expect(first.fixed == again.fixed && first.solution == again.solution && first.tray == again.tray)
        }
        #expect(Rules.level(5).whole != Rules.level(6).whole)
    }

    /// A part's first level has it in the machine — in the tray when it can
    /// be — and says so, so the one-line introduction has something to show.
    @Test func eachPartArrivesOnItsOwnLevel() {
        for unlock in Rules.unlocks {
            let level = Rules.level(unlock.level)
            #expect(level.introduces == unlock.kind)
            #expect(level.whole.contains { $0.kind == unlock.kind }, "\(unlock.kind) on level \(unlock.level)")
            if unlock.kind.isTrayKind { #expect(level.tray.contains(unlock.kind)) }
            if unlock.level > 1 {
                #expect(!Rules.tuning(level: unlock.level - 1).kinds.contains(unlock.kind), "not before")
            }
        }
    }

    /// Levels 1–40 are for anyone: one part to place, no decoys, nothing
    /// that hasn't been introduced.
    @Test func theFirstFortyAreGentle() {
        for number in 1...40 {
            let level = Rules.level(number)
            #expect(level.solution.count == 1, "level \(number)")
            #expect(level.tray.count == 1)
            let known = Set(Rules.tuning(level: number).kinds + [.hopper, .beaker, .block])
            #expect(level.whole.allSatisfy { known.contains($0.kind) })
        }
    }

    @Test func difficultyOnlyClimbs() {
        var previous = Rules.tuning(level: 1)
        for number in 2...1000 {
            let tuning = Rules.tuning(level: number)
            #expect(tuning.chain >= previous.chain && tuning.removed >= previous.removed, "level \(number)")
            #expect(tuning.decoys >= previous.decoys && tuning.kinds.count >= previous.kinds.count)
            previous = tuning
        }
        #expect(Rules.tuning(level: 1000).removed == 6)
    }

    /// The light bulb, taken every time, builds the whole machine.
    @Test(arguments: [1, 12, 48, 120, 300, 700])
    func hintsFinishTheLevel(number: Int) {
        var session = Rules.Session(level: Rules.level(number))
        var steps = 0
        while let hint = session.hint, steps < 12 {
            #expect(hint.blocking == nil)
            let placed = session.place(hint.piece)
            #expect(placed)
            steps += 1
        }
        #expect(session.tray.count == Rules.tuning(level: number).decoys)
        var world = session.world()
        world.finish()
        #expect(world.outcome == .caught)
    }

    /// A part the player set where a missing part goes — here the right
    /// ramp facing the wrong way — is named as in the way, so the hint can
    /// say to move or turn it instead of pointing at a taken spot.
    @Test func aHintPointsAtThePartInTheWay() {
        let level = Rules.fallback(1)
        let target = level.solution[0]
        var session = Rules.Session(level: level)
        var wrong = target
        wrong.pose = 1
        let placed = session.place(wrong)
        #expect(placed)
        #expect(session.hint == Rules.Hint(piece: target, blocking: 0))
        let turned = session.turn(0)
        #expect(turned)
        #expect(session.hint == Rules.Hint(piece: target, blocking: 0))
        let turnedTwice = session.turn(0) && session.turn(0)
        #expect(turnedTwice && session.placed[0] == target)
        #expect(session.hint == nil)
    }

    /// The tray only lends what it has, parts never overlap, a part turns
    /// only into a way of facing that fits, and taking it back returns it.
    @Test func placingFollowsTheTray() {
        let level = Rules.fallback(1)
        var session = Rules.Session(level: level)
        let spring = session.place(piece(.spring, 0, 0))
        #expect(!spring, "not in the tray")
        let onFixed = session.place(piece(.ramp, 6, 7))
        #expect(!onFixed, "on a fixed ramp")
        let halfOff = session.place(piece(.ramp, 8, 3))
        #expect(!halfOff, "half off the board")
        let placed = session.place(piece(.ramp, 0, 10))
        #expect(placed)
        #expect(session.tray.isEmpty)
        let second = session.place(piece(.ramp, 0, 5))
        #expect(!second, "the tray is empty")
        let moved = session.move(0, to: Cell(x: 0, y: 12))
        #expect(moved)
        let turned = session.turn(0)
        #expect(turned, "ramps stand up: two cells tall still fits")
        #expect(session.placed[0].body == [Cell(x: 0, y: 12), Cell(x: 0, y: 13)])
        let ontoHopper = session.move(0, to: Cell(x: 3, y: 12))
        #expect(!ontoHopper, "the hopper is there")
        session.takeBack(0)
        #expect(session.tray == [.ramp] && session.placed.isEmpty)
    }

    /// The fallback is level 1's machine and keeps both promises.
    @Test func theFallbackWorks() {
        let fallback = Rules.fallback(7)
        #expect(Rules.run(fallback.whole).outcome == .caught)
        #expect(Rules.run(fallback.fixed).outcome != .caught)
    }

    /// Generation runs when a level opens. Debug, on the simulator, the
    /// heaviest levels measured with the probe must still come back in a few seconds.
    @Test func generationTime() {
        var slowest = 0.0
        for number in [68, 92, 400, 550, 700] {
            let start = Date()
            _ = Rules.level(number)
            slowest = max(slowest, Date().timeIntervalSince(start))
        }
        #expect(slowest < 4)
    }

    // MARK: - The same layout, the same run

    /// The world is the same whatever order the parts went down in, and a
    /// run is the same every time: a layout that worked once always works.
    @Test(arguments: [3, 77, 250])
    func theSameLayoutRunsTheSameWay(number: Int) {
        let level = Rules.level(number)
        let first = Rules.run(level.whole)
        let again = Rules.run(level.whole)
        let reversed = Rules.run(level.whole.reversed())
        for other in [again, reversed] {
            #expect(other.time == first.time && other.outcome == first.outcome)
            #expect(zip(other.balls, first.balls).allSatisfy { $0.position == $1.position })
        }
    }
}

/// The record is levels cleared, under `highscore.machine`, read as "N cleared"
/// on the menu. A shipped player's record must keep that meaning for good.
struct MachineRecordTests {
    @Test func theRecordIsLevelsClearedForGood() {
        let suite = "MachineRecordTests"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defaults.set(12, forKey: "highscore.machine")
        let store = ScoreStore(defaults: defaults, cloud: nil)
        #expect(store.highScore(for: .machine) == 12)
        #expect(store.submit(11, for: .machine) == false)
        #expect(String(describing: GameID.machine.recordLine(12))
            == String(describing: LocalizedStringKey("menu.cleared \(12)")))
        defaults.removePersistentDomain(forName: suite)
    }
}
