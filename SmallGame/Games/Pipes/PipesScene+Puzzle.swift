import SpriteKit

/// The puzzle: turn every pipe until every tap runs and nothing leaks.
extension PipesScene {
    func startPuzzle() {
        for (index, button) in [undoButton, hintButton, restartButton].enumerated() {
            button.position = CGPoint(x: size.width / 2 + CGFloat(index - 1) * T.buttonGap, y: T.buttonY)
            content.addChild(button)
        }
        tapStatus.position = CGPoint(x: size.width / 2, y: size.height - T.tapRowY)
        tapStatus.zPosition = 11
        content.addChild(tapStatus)
        layOutPuzzle()
    }

    func layOutPuzzle() {
        board?.removeFromParent()
        let puzzle = Rules.puzzle(level)
        let session = Rules.PuzzleSession(puzzle: puzzle)
        self.session = session
        let rect = CGRect(x: 0, y: T.puzzleBottom, width: size.width,
                          height: size.height - T.puzzleTop - T.puzzleBottom)
        let board = PipesBoardNode(width: puzzle.board.width, height: puzzle.board.height, in: rect)
        board.sync(session.board.cells, animated: false)
        content.addChild(board)
        self.board = board
        running = []
        isClearing = false
        showLevel(String(localized: "pipes.level \(level)"))
        refreshPuzzle(animated: false)
        if let tip = Self.tip(for: level) {
            content.addChild(PipesStyle.banner(tip, at: CGPoint(x: size.width / 2, y: board.frameRect.midY),
                                               duration: 3))
        }
    }

    /// The first level with a new piece says what it does.
    static func tip(for level: Int) -> String? {
        switch level {
        case Rules.locksFrom: String(localized: "pipes.tip.lock")
        case Rules.bridgesFrom: String(localized: "pipes.tip.bridge")
        case Rules.twinTanksFrom: String(localized: "pipes.tip.tanks")
        default: nil
        }
    }

    func refreshPuzzle(animated: Bool) {
        guard let session, let board else { return }
        board.sync(session.board.cells, animated: animated)
        let flow = session.flow
        board.paint(flow, animated: animated)
        let faucets = session.board.faucets
        let nowRunning = Set(faucets.filter { flow.water[$0.index * 2] == UInt8(1) << $0.tank }.map(\.index))
        for faucet in faucets {
            board.pipes[faucet.index]?.setRunning(nowRunning.contains(faucet.index))
        }
        let solved = Rules.isSolved(session.board, flow)
        if animated, !solved, !nowRunning.subtracting(running).isEmpty {
            AudioManager.shared.play("sfx_pipes_tap")
        }
        running = nowRunning
        drawTapStatus(faucets, running: nowRunning)
        undoButton.alpha = session.canUndo ? 1 : 0.35
        restartButton.alpha = session.canRestart ? 1 : 0.35
        hintButton.alpha = session.nextWrong == nil ? 0.35 : 1
        if solved { clearPuzzle() }
    }

    /// Running taps out of all, per tank with its mark when there are two.
    private func drawTapStatus(_ faucets: [(index: Int, tank: Int)], running: Set<Int>) {
        tapStatus.removeAllChildren()
        let tanks = Set(faucets.map(\.tank)).sorted()
        var pieces: [SKNode] = []
        for tank in tanks {
            let own = faucets.filter { $0.tank == tank }
            let group = SKNode()
            let icon: SKNode = tanks.count > 1 ? PipesStyle.mark(tank, radius: 6)
                : PipesStyle.sprite("pipes_faucet", side: 26)
            icon.position.x = 10
            group.addChild(icon)
            let count = PipesStyle.outlined("\(own.filter { running.contains($0.index) }.count)/\(own.count)",
                                            size: 19, digits: true)
            count.horizontalAlignmentMode = .left
            count.position.x = 24
            group.addChild(count)
            let widest = PipesStyle.outlined("\(own.count)/\(own.count)", size: 19, digits: true)
            group.userData = ["width": 30 + max(count.frame.width, widest.frame.width)]
            pieces.append(group)
        }
        let widths = pieces.map { ($0.userData?["width"] as? CGFloat) ?? 60 }
        let total = widths.reduce(0, +) + CGFloat(pieces.count - 1) * 12 + 24
        tapStatus.addChild(PipesStyle.pill(CGRect(x: -total / 2, y: -20, width: total, height: 40)))
        var x = -total / 2 + 12
        for (group, width) in zip(pieces, widths) {
            group.position.x = x
            group.zPosition = 11
            tapStatus.addChild(group)
            x += width + 12
        }
    }

    func touchPuzzle(at point: CGPoint) {
        guard !isClearing, var session, let board else { return }
        if isNear(point, undoButton) {
            PipesStyle.press(undoButton)
            guard session.canUndo else { return }
            session.undo()
            self.session = session
            AudioManager.shared.play("sfx_pipes_turn")
            refreshPuzzle(animated: true)
        } else if isNear(point, hintButton) {
            PipesStyle.press(hintButton)
            guard let cell = session.hint() else { return }
            self.session = session
            AudioManager.shared.play("sfx_pipes_turn")
            Haptics.impact(.medium)
            refreshPuzzle(animated: true)
            board.node(cell)?.run(.sequence([.scale(to: 1.15, duration: 0.1), .scale(to: 1, duration: 0.15)]))
        } else if isNear(point, restartButton) {
            PipesStyle.press(restartButton)
            guard session.canRestart else { return }
            session.restart()
            self.session = session
            AudioManager.shared.play("sfx_pipes_turn")
            refreshPuzzle(animated: true)
        } else if let cell = board.cell(at: point) {
            turn(cell)
        }
    }

    func turn(_ cell: Rules.Cell) {
        guard var session else { return }
        guard session.rotate(cell) else {
            board?.node(cell)?.shake()
            Haptics.impact(.rigid)
            return
        }
        self.session = session
        AudioManager.shared.play("sfx_pipes_turn")
        Haptics.impact(.light)
        refreshPuzzle(animated: true)
    }

    private func clearPuzzle() {
        guard !isClearing, let board else { return }
        isClearing = true
        save.clear(level)
        SaveStore().save(save, for: .pipes)
        onRecord?(save.puzzleCleared)
        AudioManager.shared.play("sfx_pipes_clear")
        Haptics.notify(.success)
        if !PipesStyle.reduceMotion {
            for (index, node) in board.pipes.enumerated() {
                guard let node, let session else { continue }
                let cell = session.board.cell(index)
                let wave = Double(cell.x + session.board.height - 1 - cell.y) * 0.03
                node.run(.sequence([.wait(forDuration: wave), .scale(to: 1.08, duration: 0.1),
                                    .scale(to: 1, duration: 0.14)]))
                node.splash(after: wave)
            }
        }
        content.addChild(PipesStyle.banner(String(localized: "pipes.cleared"),
                                           at: CGPoint(x: size.width / 2, y: board.frameRect.midY),
                                           duration: T.clearDelay - 0.5, done: true))
        run(.sequence([.wait(forDuration: T.clearDelay), .run { [weak self] in
            guard let self, mode == .puzzle else { return }
            level += 1
            layOutPuzzle()
        }]), withKey: "next")
    }

    func demoPuzzleStep() {
        guard !isClearing, let session, let index = session.nextWrong else { return }
        turn(session.board.cell(index))
    }
}
