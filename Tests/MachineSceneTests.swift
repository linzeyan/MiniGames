import SpriteKit
import Testing
@testable import SmallGame

/// The shelf as a player handles it: the same gestures the touch handlers
/// pass on, on a scene presented in a view, with level 1's known machine.
@MainActor
struct MachineSceneTests {
    private typealias Rules = MachineRules

    private func makeScene() -> (MachineScene, SKView) {
        let size = CGSize(width: 402, height: 874)
        let scene = MachineScene(size: size, level: 1)
        let view = SKView(frame: CGRect(origin: .zero, size: size))
        view.presentScene(scene)
        _ = scene.dismissIntro()
        scene.session = Rules.Session(level: Rules.fallback(1))
        scene.refresh()
        return (scene, view)
    }

    private func center(_ piece: Rules.Piece, in scene: MachineScene) -> CGPoint {
        guard let board = scene.board else { return .zero }
        return CGPoint(x: board.position.x + (CGFloat(piece.cell.x) + CGFloat(piece.size.x) / 2) * board.cell,
                       y: board.position.y + (CGFloat(piece.cell.y) + CGFloat(piece.size.y) / 2) * board.cell)
    }

    /// Lifts the part in the tray slot and lets go with it over `piece`'s place.
    private func drag(_ kind: Rules.Kind, onto piece: Rules.Piece, in scene: MachineScene) {
        guard let from = scene.tray?.center(of: kind) else { return }
        scene.began(at: from)
        scene.moved(to: CGPoint(x: from.x, y: from.y + 20))
        let grab = scene.touch?.grab ?? .zero
        let spot = center(piece, in: scene)
        scene.moved(to: CGPoint(x: spot.x - grab.x, y: spot.y - grab.y))
        scene.ended()
    }

    private func tap(_ point: CGPoint, in scene: MachineScene) {
        scene.began(at: point)
        scene.ended()
    }

    /// The whole loop a player goes through: carry the part up from the
    /// tray, press Start, and the ball reaching the beaker records the level.
    @Test func carryingThePartUpAndPressingStartClearsTheLevel() {
        let (scene, view) = makeScene()
        var recorded: Int?
        scene.onRecord = { recorded = $0 }
        let solution = scene.session.level.solution[0]
        drag(solution.kind, onto: solution, in: scene)
        #expect(scene.session.placed == [solution])
        #expect(scene.session.tray.isEmpty)
        tap(scene.goButton.position, in: scene)
        #expect(scene.isRunning)
        var time = 1.0
        while recorded == nil, time < 40 {
            scene.update(time)
            time += 1.0 / 60
        }
        #expect(recorded == 1)
        _ = view
    }

    /// A tap turns a part where it stands; carrying it off the shelf puts it
    /// back in the tray.
    @Test func aTapTurnsAPartAndDraggingItAwayTakesItBack() {
        let (scene, view) = makeScene()
        let piece = Rules.Piece(kind: .ramp, cell: Rules.Cell(x: 1, y: 4))
        let placed = scene.session.place(piece)
        #expect(placed)
        scene.refresh()
        tap(center(piece, in: scene), in: scene)
        #expect(scene.session.placed.first?.pose == 1)
        let turned = scene.session.placed[0]
        let from = center(turned, in: scene)
        scene.began(at: from)
        scene.moved(to: CGPoint(x: from.x, y: from.y - 30))
        scene.moved(to: CGPoint(x: scene.size.width / 2, y: (scene.tray?.rect.midY ?? 0) - 40))
        scene.ended()
        #expect(scene.session.placed.isEmpty)
        #expect(scene.session.tray == [.ramp])
        _ = view
    }

    /// Dragging isn't the only way: tap the part in the tray, then the spot.
    @Test func tappingTheTrayThenTheShelfSetsThePartDown() {
        let (scene, view) = makeScene()
        guard let slot = scene.tray?.center(of: .ramp), let board = scene.board else { return }
        tap(slot, in: scene)
        #expect(scene.selected == .ramp)
        let spot = CGPoint(x: board.position.x + 2.5 * board.cell, y: board.position.y + 4.5 * board.cell)
        tap(spot, in: scene)
        #expect(scene.session.placed.count == 1)
        #expect(scene.session.placed.first?.cells.contains(Rules.Cell(x: 2, y: 4)) == true)
        _ = view
    }

    /// Let go over a part that's already there and nothing is set down.
    @Test func aPartDroppedWhereItDoesNotFitStaysInTheTray() {
        let (scene, view) = makeScene()
        let fixedRamp = Rules.Piece(kind: .ramp, cell: Rules.Cell(x: 6, y: 7))
        drag(.ramp, onto: fixedRamp, in: scene)
        #expect(scene.session.placed.isEmpty)
        #expect(scene.session.tray == [.ramp])
        _ = view
    }
}
