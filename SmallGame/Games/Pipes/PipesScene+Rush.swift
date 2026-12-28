import SpriteKit

/// The rush: lay the queue's pipes before the gate opens, then keep ahead of the water.
extension PipesScene {
    func startRush() {
        runs += 1
        // Demo runs replay the same seeds, so screenshots are repeatable.
        let seed = isDemo ? UInt64(runs) : UInt64(Date().timeIntervalSince1970 * 1000)
        let pinned = UserDefaults.standard.integer(forKey: "pipes.level")
        rush = PipesRush.Run(seed: seed, firstRound: max(1, pinned))
        let meter = PipesMeter(digits: 5)
        meter.position = CGPoint(x: size.width - 96, y: hudY)
        meter.zPosition = 11
        content.addChild(meter)
        self.meter = meter
        let status = PipesRushStatus(width: size.width - 32)
        status.position = CGPoint(x: size.width / 2, y: size.height - T.statusTop)
        status.zPosition = 11
        content.addChild(status)
        self.status = status
        let queue = PipesQueueNode(width: size.width - 32)
        queue.position = CGPoint(x: size.width / 2, y: T.queueY)
        queue.zPosition = 11
        content.addChild(queue)
        queueNode = queue
        layOutRound()
    }

    func layOutRound() {
        guard let rush else { return }
        board?.removeFromParent()
        let bottom = T.queueY + 56
        let top = size.height - T.statusTop - 36
        let rect = CGRect(x: 0, y: bottom, width: size.width, height: top - bottom)
        let board = PipesBoardNode(width: PipesRush.width, height: PipesRush.height, in: rect)
        content.addChild(board)
        self.board = board
        for cell in rush.round.blocked {
            let index = cell.x * 7 + cell.y * 3
            let art = PipesStyle.sprite(index % 2 == 0 ? "pipes_ac" : "pipes_planter", side: board.side * 0.9)
            art.addContactShadow(width: board.side * 0.8, below: board.side * 0.34, alpha: 0.35)
            art.position = board.center(cell)
            art.zPosition = 3
            board.addChild(art)
        }
        head.removeFromParent()
        head.path = nil
        head.lineWidth = board.side * 0.15
        head.lineCap = .butt
        head.strokeColor = PipesStyle.water(1)
        board.addChild(head)
        roundDone = false
        shownFilled = 0
        showLevel(String(localized: "pipes.round \(rush.round.number)"))
        board.sync(displayCells(rush), animated: false)
        queueNode?.sync(rush.queue, advanced: false)
        meter?.set(rush.score)
        status?.show(rush)
        if rush.round.number == 1 || rush.round.number == 3 {
            let tip = rush.round.number == 1 ? String(localized: "pipes.tip.rush")
                : String(localized: "pipes.tip.blocked")
            content.addChild(PipesStyle.banner(tip, at: CGPoint(x: size.width / 2, y: board.frameRect.midY),
                                               duration: 2.6))
        }
    }

    /// The rush's pipes with the tank drawn in its cell.
    private func displayCells(_ rush: PipesRush.Run) -> [Rules.Pipe?] {
        var cells = rush.cells
        cells[PipesRush.Run.index(rush.round.tank)] = Rules.Pipe(shape: .end, turn: rush.round.outlet, role: .tank(0))
        return cells
    }

    func touchRush(at point: CGPoint) {
        guard var rush, !roundDone, let board else { return }
        if let valve = status?.valveFrame, valve.contains(point) {
            if let button = status?.valve { PipesStyle.press(button) }
            rush.openValve()
            self.rush = rush
            Haptics.impact(.medium)
            status?.show(rush)
            return
        }
        guard let cell = board.cell(at: point) else { return }
        place(at: cell)
    }

    func place(at cell: Rules.Cell) {
        guard var rush, let board else { return }
        let before = rush.score
        let result = rush.place(at: cell)
        self.rush = rush
        switch result {
        case .refused:
            board.node(cell)?.shake()
            Haptics.impact(.rigid)
            return
        case .replaced:
            content.addChild(PipesStyle.float("-\(before - rush.score)", at: board.center(cell),
                                              color: UIColor(red: 1, green: 0.45, blue: 0.4, alpha: 1)))
        case .placed:
            break
        }
        AudioManager.shared.play("sfx_pipes_place")
        Haptics.impact(.light)
        board.sync(displayCells(rush), animated: true)
        queueNode?.sync(rush.queue, advanced: true)
        meter?.set(rush.score)
    }

    func advanceRush(_ elapsed: TimeInterval) {
        guard var rush, !roundDone, panel == nil, let board else { return }
        let events = rush.advance(elapsed)
        self.rush = rush
        for event in events {
            switch event {
            case .opened:
                AudioManager.shared.play("sfx_pipes_valve")
                board.pipes[PipesRush.Run.index(rush.round.tank)]?.setWater([1, 0], delay: 0, animated: true)
            case .filled(let cell, let count):
                let channels = rush.flowed[PipesRush.Run.index(cell)]
                board.node(cell)?.setWater([channels & 1 == 0 ? 0 : 1, channels & 2 == 0 ? 0 : 1], delay: 0,
                                           animated: false)
                if count == rush.round.target {
                    AudioManager.shared.play("sfx_pipes_tap")
                    Haptics.notify(.success)
                } else {
                    AudioManager.shared.play("sfx_pipes_fill", volume: 0.6)
                }
            case .crossed(let cell):
                content.addChild(PipesStyle.float("+\(PipesRush.crossPoints)", at: board.center(cell),
                                                  color: PipesStyle.brass))
            case .leaked(let cell, let dir):
                board.showLeaks([Rules.Leak(cell: cell, dir: dir)])
                AudioManager.shared.play("sfx_pipes_leak")
                Haptics.notify(rush.isCleared ? .success : .error)
            }
        }
        drawHead(rush, on: board)
        meter?.set(rush.score)
        status?.show(rush)
        if rush.isOver { endRound(rush) }
    }

    private func drawHead(_ rush: PipesRush.Run, on board: PipesBoardNode) {
        guard let water = rush.water, let pipe = rush[water.cell], let exit = pipe.exit(from: water.from) else {
            head.path = nil
            return
        }
        head.path = PipesStyle.waterPath(from: water.from, to: exit, progress: CGFloat(water.progress),
                                         side: board.side)
        head.position = board.center(water.cell)
        head.zPosition = pipe.shape == .bridge && pipe.channel(water.from) == 1 ? 6.5 : 3.5
    }

    private func endRound(_ rush: PipesRush.Run) {
        roundDone = true
        head.path = nil
        guard rush.isCleared else {
            run(.sequence([.wait(forDuration: 1.2), .run { [weak self] in self?.showRushOver() }]), withKey: "next")
            return
        }
        AudioManager.shared.play("sfx_pipes_clear")
        let middle = CGPoint(x: size.width / 2, y: board?.frameRect.midY ?? size.height / 2)
        content.addChild(PipesStyle.banner(String(localized: "pipes.round.done \(rush.round.number)"), at: middle,
                                           duration: T.roundDelay - 0.6, done: true))
        run(.sequence([.wait(forDuration: T.roundDelay), .run { [weak self] in
            guard let self, var next = self.rush else { return }
            next.nextRound()
            self.rush = next
            layOutRound()
        }]), withKey: "next")
    }

    private func showRushOver() {
        guard let rush else { return }
        let isBest = save.submitRush(rush.score)
        SaveStore().save(save, for: .pipes)
        if isBest { Haptics.notify(.success) }
        var lines: [(String, UIColor)] = [
            (String(localized: "pipes.over.flowed \(rush.filled) \(rush.round.target)"),
             PipesStyle.paper.withAlphaComponent(0.85)),
            (String(localized: "pipes.over.score \(rush.score)"), PipesStyle.paper)
        ]
        lines.append(isBest ? (String(localized: "pipes.over.new_best"), PipesStyle.brass)
                     : (String(localized: "pipes.best \(save.rushBest)"), PipesStyle.brass))
        let panel = PipesPanel(size: size, title: String(localized: "pipes.over"), lines: lines,
                               actions: [("again", String(localized: "pipes.again")),
                                         ("modes", String(localized: "pipes.modes"))])
        content.addChild(panel)
        self.panel = panel
        retryArmed = false
    }

    func demoRushStep() {
        if panel != nil {
            if retryArmed { enter(.rush) } else { retryArmed = true }
            return
        }
        guard var rush, !roundDone else { return }
        switch PipesBot.move(rush) {
        case .place(let cell): place(at: cell)
        case .openValve:
            rush.openValve()
            self.rush = rush
            status?.show(rush)
        case .wait: break
        }
    }
}
