import SpriteKit

/// Touch: buttons and the move bar first, then the tray tickets, then the
/// board — one finger turns the view, two zoom, a tap picks a cell.
extension RailsScene {
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, !isClearing else { return }
        if isOrbiting, let boardNode {
            boardNode.board.touchesBegan(touches) { $0.location(in: boardNode) }
            return
        }
        guard let touch = touches.first else { return }
        let point = touch.location(in: self)
        guard !isUnderPauseButton(point) else { return }
        if pressButton(at: point) || pressBar(at: point) { return }
        if let kind = ticketRects.first(where: { $0.value.contains(point) })?.key {
            guard !isRiding else { return }
            selected = selected == kind ? nil : kind
            AudioManager.shared.play("sfx_rails_turn")
            Haptics.impact(.light)
            clearPreview()
            refresh(animated: false)
            return
        }
        if let boardNode, point.y > trayRect.maxY + T.barHeight / 2 + 22 {
            aimView = nil
            isOrbiting = true
            boardNode.board.touchesBegan(touches) { $0.location(in: boardNode) }
        }
    }

    private func pressButton(at point: CGPoint) -> Bool {
        let actions: [(SKNode, CGFloat, () -> Void)] = [(undoButton, T.buttonReach, undo),
                                                        (restartButton, T.buttonReach, restartLevel),
                                                        (hintButton, T.buttonReach, showHint)]
        for (button, reach, action) in actions
        where hypot(point.x - button.position.x, point.y - button.position.y) < reach {
            press(button)
            action()
            return true
        }
        let go = CGRect(x: goButton.position.x - T.goSize.width / 2 - 4,
                        y: goButton.position.y - T.goSize.height / 2 - 6,
                        width: T.goSize.width + 8, height: T.goSize.height + 12)
        guard go.contains(point) else { return false }
        press(goButton)
        self.go()
        return true
    }

    /// Pressed controls dip to 96% and spring back.
    private func press(_ node: SKNode) {
        node.run(.sequence([.scale(to: 0.96, duration: 0.06), .scale(to: 1, duration: 0.1)]))
    }

    private func pressBar(at point: CGPoint) -> Bool {
        let hit = bar.children.first { $0.calculateAccumulatedFrame().insetBy(dx: -4, dy: -6).contains(point) }
        guard let tag = hit else { return false }
        press(tag)
        switch tag.name {
        case "cancel":
            clearPreview()
        case "turn":
            guard candidates.count > 1 else { return true }
            choice = (choice + 1) % candidates.count
            AudioManager.shared.play("sfx_rails_turn")
            showChoice()
        default:
            if candidates.indices.contains(choice) { place(candidates[choice]) }
        }
        return true
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isOrbiting, let boardNode else { return }
        boardNode.board.touchesMoved(touches) { $0.location(in: boardNode) }
        boardNode.follow()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isOrbiting, let boardNode else { return }
        let tap = boardNode.board.touchesEnded(touches)
        if event?.allTouches?.allSatisfy({ $0.phase == .ended || $0.phase == .cancelled }) ?? true {
            isOrbiting = false
        }
        guard let tap, !isRiding else { return }
        let taken = session.placed.values.flatMap(\.solid)
        let choices = Set(session.spots.map(boardNode.index) + taken.map(boardNode.index))
        tapBoard(boardNode.board.cell(at: tap, among: choices).map(boardNode.cell))
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isOrbiting, let boardNode else { return }
        boardNode.board.touchesCancelled(touches)
        isOrbiting = false
    }

    /// A block the player set goes back to the tray; with a kind chosen, a
    /// spot shows the ways it joins the track there.
    private func tapBoard(_ cell: Rules.Cell?) {
        guard let cell else { return clearPreview() }
        aimView = nil
        if session.placedPiece(at: cell) != nil { return takeBack(cell) }
        let left = session.tray
        if selected == nil, left.count == 1 { selected = left.keys.first }
        guard let selected else {
            addChild(RailsHUD.banner(String(localized: "rails.pick"), at: CGPoint(x: size.width / 2, y: barY),
                                     duration: 1))
            return
        }
        let options = session.options(selected, at: cell)
        guard !options.isEmpty else {
            addChild(RailsHUD.banner(String(localized: "rails.nofit"), at: CGPoint(x: size.width / 2, y: barY),
                                     duration: 1))
            return clearPreview()
        }
        candidates = options
        choice = 0
        AudioManager.shared.play("sfx_rails_turn")
        refresh(animated: false)
        showChoice()
    }

    func open(_ made: Rules.Level) {
        level = made.number
        session = Rules.Session(level: made)
        layOut()
    }
}
