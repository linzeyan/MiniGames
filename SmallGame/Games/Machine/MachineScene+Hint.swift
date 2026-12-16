import SpriteKit
import UIKit

extension MachineScene {
    func showHint() {
        guard !isRunning, !isClearing, let board else { return }
        edited()
        AudioManager.shared.play("sfx_machine_turn", volume: 0.6)
        guard let hint = session.hint else {
            say(String(localized: "machine.hint.start"))
            goButton.run(.sequence([.scale(to: 1.06, duration: 0.15), .scale(to: 1, duration: 0.15)]))
            return
        }
        if let blocking = hint.blocking, let node = board.partNode(for: session.placed[blocking]) {
            say(String(localized: "machine.hint.move"))
            node.run(.repeat(.sequence([.fadeAlpha(to: 0.25, duration: 0.18), .fadeAlpha(to: 1, duration: 0.18)]),
                             count: 3))
            return
        }
        board.outline(hint.piece, fits: true)
        let ghost = MachinePartNode(piece: hint.piece, fixed: false, cell: board.cell)
        ghost.position = board.point(hint.piece.cell.origin)
        ghost.alpha = 0.5
        board.markLayer.addChild(ghost)
        tray?.reveal(hint.piece.kind)
        tray?.pulse(hint.piece.kind)
        say(String(localized: "machine.hint.place"))
    }

    func demoStep() {
        if world != nil { stopRun() }
        guard let hint = session.hint else { return go() }
        if let blocking = hint.blocking {
            session.takeBack(blocking)
            return refresh()
        }
        demoCarry(hint.piece)
    }

    /// Carries `piece` from its tray slot to its place, the way a finger would.
    private func demoCarry(_ piece: Rules.Piece) {
        guard let board, let tray else { return }
        tray.reveal(piece.kind)
        guard let from = tray.center(of: piece.kind) else {
            session.place(piece)
            return refresh()
        }
        isDemoCarrying = true
        let ghost = makeGhost(piece)
        ghost.position = from
        ghostLayer.addChild(ghost)
        let to = CGPoint(x: board.position.x + (CGFloat(piece.cell.x) + CGFloat(piece.size.x) / 2) * board.cell,
                         y: board.position.y + (CGFloat(piece.cell.y) + CGFloat(piece.size.y) / 2) * board.cell)
        let carry = SKAction.move(to: to, duration: 1.1)
        carry.timingMode = .easeInEaseOut
        let mark = SKAction.run { [weak self] in self?.board?.outline(piece, fits: true) }
        let set = SKAction.run { [weak self] in
            guard let self else { return }
            isDemoCarrying = false
            session.place(piece)
            self.board?.outline(nil, fits: true)
            AudioManager.shared.play("sfx_machine_place")
            refresh()
        }
        ghost.run(.sequence([.wait(forDuration: 0.3), .group([carry, .sequence([.wait(forDuration: 0.5), mark])]),
                             .wait(forDuration: 0.25), set, .removeFromParent()]))
    }
}
