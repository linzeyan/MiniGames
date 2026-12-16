import SpriteKit
import UIKit

struct TouchState {
    enum Origin {
        case tray(MachineRules.Kind?)
        case placed(Int)
        case board(MachineRules.Cell)
    }

    var origin: Origin
    var start: CGPoint
    var scrollFrom: CGFloat
    var isScrolling = false
    var piece: MachineRules.Piece?
    var grab = CGPoint.zero
    var target: MachineRules.Piece?
    var fits = false
    var ghost: SKNode?

    var carried: MachineRules.Piece? {
        if case .placed = origin { return piece }
        return nil
    }
}

extension MachineScene {
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isDemo, let point = touches.first?.location(in: self) else { return }
        began(at: point)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let point = touches.first?.location(in: self) else { return }
        moved(to: point)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        ended()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touch?.ghost?.removeFromParent()
        touch = nil
        board?.outline(nil, fits: true)
        refresh()
    }

    func began(at point: CGPoint) {
        guard !isHeld, !isClearing, touch == nil, !isUnderPauseButton(point) else { return }
        if dismissIntro() { return }
        if pressGo(point) { return }
        if hypot(point.x - hintButton.position.x, point.y - hintButton.position.y) < 28 {
            press(hintButton)
            return showHint()
        }
        guard !isRunning, let tray, let board else { return }
        if tray.rect.insetBy(dx: 0, dy: -8).contains(point) {
            touch = TouchState(origin: .tray(tray.kind(at: point)), start: point, scrollFrom: tray.offset)
            return
        }
        let local = convert(point, to: board)
        guard board.contains(local: local) else { return }
        if let index = placedNear(local) {
            touch = TouchState(origin: .placed(index), start: point, scrollFrom: 0)
        } else {
            touch = TouchState(origin: .board(board.vec(local).cell), start: point, scrollFrom: 0)
        }
    }

    private func pressGo(_ point: CGPoint) -> Bool {
        let area = CGRect(x: goButton.position.x - T.goSize.width / 2 - 6,
                          y: goButton.position.y - T.goSize.height / 2 - 8,
                          width: T.goSize.width + 12, height: T.goSize.height + 16)
        guard area.contains(point) else { return false }
        press(goButton)
        if isRunning {
            AudioManager.shared.play("sfx_machine_turn")
            stopRun()
        } else {
            go()
        }
        return true
    }

    func press(_ node: SKNode) {
        node.run(.sequence([.scale(to: 0.96, duration: 0.06), .scale(to: 1, duration: 0.1)]))
    }

    /// The placed part under the finger, or within a quarter cell of it.
    private func placedNear(_ local: CGPoint) -> Int? {
        guard let board else { return nil }
        let reach = board.cell * 0.25
        for offset in [CGPoint.zero, CGPoint(x: reach, y: 0), CGPoint(x: -reach, y: 0), CGPoint(x: 0, y: reach),
                       CGPoint(x: 0, y: -reach)] {
            let spot = board.vec(CGPoint(x: local.x + offset.x, y: local.y + offset.y)).cell
            if let index = session.placedIndex(at: spot) { return index }
        }
        return nil
    }

    func moved(to point: CGPoint) {
        guard var state = touch, let tray else { return }
        let dx = point.x - state.start.x
        let dy = point.y - state.start.y
        if state.isScrolling {
            tray.scroll(to: state.scrollFrom - dx)
        } else if state.piece == nil {
            switch state.origin {
            case .tray(let kind):
                if let kind, dy > 10, dy > abs(dx) {
                    lift(&state, piece: Rules.Piece(kind: kind, cell: Rules.Cell(x: 0, y: 0)), at: point)
                } else if abs(dx) > 8 {
                    state.isScrolling = true
                }
            case .placed(let index):
                if hypot(dx, dy) > 8 { lift(&state, piece: session.placed[index], at: point) }
            case .board:
                break
            }
        }
        if state.piece != nil { carry(&state, to: point) }
        touch = state
    }

    private func lift(_ state: inout TouchState, piece: Rules.Piece, at point: CGPoint) {
        guard let board else { return }
        edited()
        state.piece = piece
        let size = CGSize(width: CGFloat(piece.size.x) * board.cell, height: CGFloat(piece.size.y) * board.cell)
        if case .placed = state.origin {
            let center = CGPoint(x: board.position.x + CGFloat(piece.cell.x) * board.cell + size.width / 2,
                                 y: board.position.y + CGFloat(piece.cell.y) * board.cell + size.height / 2)
            state.grab = CGPoint(x: center.x - point.x, y: center.y - point.y + 24)
        } else {
            state.grab = CGPoint(x: 0, y: T.lift + size.height / 2 - 20)
        }
        let ghost = makeGhost(piece)
        ghostLayer.addChild(ghost)
        state.ghost = ghost
        touch = state
        AudioManager.shared.play("sfx_machine_turn", volume: 0.5)
        Haptics.impact(.light)
        refresh()
    }

    func makeGhost(_ piece: Rules.Piece) -> SKNode {
        guard let board else { return SKNode() }
        let cell = board.cell
        let size = CGSize(width: CGFloat(piece.size.x) * cell, height: CGFloat(piece.size.y) * cell)
        let ghost = SKNode()
        let shadow = Style.shape(CGPath(ellipseIn: CGRect(x: -size.width / 2, y: -size.height / 2 - 12,
                                                          width: size.width, height: min(size.height, cell) * 0.5),
                                        transform: nil), fill: UIColor(white: 0, alpha: 0.22))
        ghost.addChild(shadow)
        let part = MachinePartNode(piece: piece.moved(to: Rules.Cell(x: 0, y: 0)), fixed: false, cell: cell)
        part.position = CGPoint(x: -size.width / 2, y: -size.height / 2)
        ghost.addChild(part)
        ghost.setScale(1.06)
        return ghost
    }

    private func carry(_ state: inout TouchState, to point: CGPoint) {
        guard let board, let piece = state.piece else { return }
        let center = CGPoint(x: point.x + state.grab.x, y: point.y + state.grab.y)
        state.ghost?.position = center
        let local = convert(center, to: board)
        let corner = Rules.Cell(x: Int((local.x / board.cell - CGFloat(piece.size.x) / 2).rounded()),
                                y: Int((local.y / board.cell - CGFloat(piece.size.y) / 2).rounded()))
        let onBoard = board.contains(local: local)
        let target = piece.moved(to: corner)
        if case .placed(let index) = state.origin {
            state.fits = onBoard && session.fits(target, ignoring: index)
        } else {
            state.fits = onBoard && session.fits(target)
        }
        state.target = onBoard ? target : nil
        board.outline(state.target, fits: state.fits)
    }

    func ended() {
        guard let state = touch else { return }
        touch = nil
        state.ghost?.removeFromParent()
        board?.outline(nil, fits: true)
        if state.piece != nil { return drop(state) }
        guard !state.isScrolling else { return }
        switch state.origin {
        case .tray(let kind):
            guard let kind else { return }
            selected = selected == kind ? nil : kind
            AudioManager.shared.play("sfx_machine_turn", volume: 0.5)
            refresh()
        case .placed(let index):
            turn(index)
        case .board(let cell):
            placeSelected(at: cell)
        }
    }

    private func drop(_ state: TouchState) {
        if let target = state.target, state.fits {
            if case .placed(let index) = state.origin {
                session.move(index, to: target.cell)
            } else {
                session.place(target)
            }
            AudioManager.shared.play("sfx_machine_place")
            Haptics.impact(.light)
        } else if case .placed(let index) = state.origin, state.target == nil {
            session.takeBack(index)
            AudioManager.shared.play("sfx_machine_turn")
        } else if state.target != nil {
            say(String(localized: "machine.nofit"), duration: 1)
        }
        refresh()
    }

    private func turn(_ index: Int) {
        edited()
        if session.turn(index) {
            AudioManager.shared.play("sfx_machine_turn")
            Haptics.impact(.light)
            refresh()
        } else if let node = board?.partNode(for: session.placed[index]) {
            node.run(.sequence([.moveBy(x: 3, y: 0, duration: 0.04), .moveBy(x: -6, y: 0, duration: 0.08),
                                .moveBy(x: 3, y: 0, duration: 0.04)]))
        }
    }

    /// With a tray part chosen, a tap on the shelf sets it there in the first way it fits.
    private func placeSelected(at cell: Rules.Cell) {
        guard let kind = selected else { return }
        edited()
        for pose in 0..<kind.poses {
            let size = kind.size(pose)
            for dy in 0..<size.y {
                for dx in 0..<size.x {
                    let piece = Rules.Piece(kind: kind, cell: Rules.Cell(x: cell.x - dx, y: cell.y - dy), pose: pose)
                    guard session.fits(piece) else { continue }
                    session.place(piece)
                    AudioManager.shared.play("sfx_machine_place")
                    Haptics.impact(.light)
                    return refresh()
                }
            }
        }
        say(String(localized: "machine.nofit"), duration: 1)
    }
}
