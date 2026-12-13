import SceneKit
import SpriteKit

/// The light bulb: the next missing block, shown in place with the view turned to it.
extension RailsScene {
    /// Shows the next missing block in place, turning the view to face it.
    func showHint() {
        guard !isRiding, !isClearing, let boardNode else { return }
        AudioManager.shared.play("sfx_rails_turn")
        let middle = CGPoint(x: size.width / 2, y: size.height - T.boardTop - 40)
        switch session.hint {
        case .place(let piece):
            selected = piece.kind
            candidates = [piece]
            choice = 0
            refresh(animated: false)
            showChoice()
            face(piece)
        case .remove(let cell):
            clearPreview()
            addChild(RailsHUD.banner(String(localized: "rails.hint.remove"), at: middle, duration: 1.6))
            if let piece = session.placedPiece(at: cell) { face(piece) }
            let blink = SCNAction.sequence([.fadeOpacity(to: 0.2, duration: 0.18), .fadeOpacity(to: 1, duration: 0.18)])
            boardNode.board.content(at: boardNode.index(cell))?.runAction(.repeat(blink, count: 3))
        case nil:
            addChild(RailsHUD.banner(String(localized: "rails.hint.go"), at: middle, duration: 1.6))
            goButton.run(.sequence([.scale(to: 1.08, duration: 0.15), .scale(to: 1, duration: 0.15)]))
        }
    }

    /// Turns the view toward the side the middle of `piece`'s track faces:
    /// under it for upside-down track, round the board for track on a side.
    func face(_ piece: Rules.Piece) {
        guard let board = boardNode?.board else { return }
        let middle = Rules.path(of: Rules.Step(piece: piece, entry: 0), steps: 2)[1]
        let offset = SIMD3<Float>(middle.position) - board.center
        let side = SIMD2(Float(middle.normal.x), Float(middle.normal.z))
        let across = simd_length(side) > 0.3 ? side : SIMD2(offset.x, offset.z)
        var target = board.view
        if simd_length(across) > 0.1 { target.yaw = atan2(across.x, across.y) }
        let up = middle.normal.y
        target.pitch = up < -0.5 ? -0.35 : up > 0.5 ? max(target.pitch, 0.6) : 0.25
        if board.isCalm {
            board.setView(target)
        } else {
            aimView = target
        }
    }
}
