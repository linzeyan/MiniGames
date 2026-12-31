import SpriteKit

/// "Lunchbox Defense" — bugs march down five lanes toward the lunchbox. Tap a
/// card in the tray, then a lawn cell, to place a defender. Each lane's
/// slipper swats one leak; the next leak there ends the run. Score is bugs
/// squashed.
final class DefenseScene: MiniGameScene {
    enum T {
        static let gridBottom: CGFloat = 160
        /// Room above the board where bugs show up before they reach it.
        static let spawnZone: CGFloat = 200
        static let minRows = 4
        static let trayY: CGFloat = 76
        static let lunchWidth: CGFloat = 70
        static let cardHeight: CGFloat = 80
        static let cardGap: CGFloat = 12
        static let slipperY: CGFloat = 142
        /// Points per second the slipper sweeps up its lane.
        static let slipperSpeed: CGFloat = 900
        /// In cells per second / cells.
        static let marbleSpeed: CGFloat = 7
        static let hitReach: CGFloat = 0.35
        static let biteReach: CGFloat = 0.55
    }

    var board = DefenseRules.Board(rows: 0)
    var cellSize: CGFloat = 0
    var defenders: [DefenseRules.Cell: DefenderNode] = [:]
    var bugs: [BugNode] = []
    var marbles: [MarbleNode] = []
    private var cards: [CardNode] = []
    private var slippers: [Int: SKSpriteNode] = [:]
    private var selected: DefenseRules.Defender?
    private let coinPlate = ChromePlate(icon: .coin, fill: DefenseStyle.plate, minWidth: 96)
    private let scorePlate = ChromePlate(icon: .star, fill: DefenseStyle.plate, minWidth: 80)

    /// Game clock: stops while the scene is held, so recharge and spawn
    /// timers don't run out behind the pause menu.
    var elapsed = DefenseRules.start(level: UserDefaults.standard.integer(forKey: "defense.level"))
    private var lastUpdate: TimeInterval = 0
    private var nextSpawn = DefenseRules.firstBugDelay
    private var nextAllowance = DefenseRules.allowanceInterval
    private var wave = 1
    private var squashed = 0
    private var gameEnded = false
    // Deferred to the first live frame so it doesn't fade away while the
    // instructions overlay is holding the scene.
    private var hintShown = false
    private var rng = SeededRandom(seed: UInt64.random(in: 1...UInt64.max))

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.45, green: 0.7, blue: 0.35, alpha: 1)
        nextAllowance = elapsed + DefenseRules.allowanceInterval
        setUp()
    }

    override func restart() {
        removeAllChildren()
        defenders = [:]
        bugs = []
        marbles = []
        cards = []
        slippers = [:]
        selected = nil
        elapsed = 0
        lastUpdate = 0
        nextSpawn = DefenseRules.firstBugDelay
        nextAllowance = DefenseRules.allowanceInterval
        wave = 1
        squashed = 0
        gameEnded = false
        hintShown = true // returning player, no need to re-show
        isPaused = false
        setUp()
    }

    private func setUp() {
        addBackdrop("bg_defense.jpg")
        cellSize = size.width / CGFloat(DefenseRules.lanes)
        // Tall phones get more rows; every phone keeps a strip up top where
        // bugs are seen coming before they reach the board.
        let rows = max(T.minRows, Int((size.height - T.gridBottom - T.spawnZone) / cellSize))
        board = DefenseRules.Board(rows: rows)
        addChild(DefenseStyle.board(cell: cellSize, rows: rows, bottom: T.gridBottom))
        addChild(DefenseStyle.tray(width: size.width, height: T.slipperY - 18))
        setUpHedge()
        for lane in 0..<DefenseRules.lanes {
            let slipper = SKSpriteNode(texture: DefenseStyle.slipper, size: CGSize(width: 44, height: 44))
            slipper.position = CGPoint(x: laneX(lane), y: T.slipperY)
            slipper.zPosition = 6
            addChild(slipper)
            slippers[lane] = slipper
        }
        // The lunchbox the bugs are after sits at the tray's left end, the
        // four cards share the rest.
        let lunchAspect = DefenseStyle.lunchbox.size().height / max(1, DefenseStyle.lunchbox.size().width)
        let lunch = SKSpriteNode(texture: DefenseStyle.lunchbox,
                                 size: CGSize(width: T.lunchWidth, height: T.lunchWidth * lunchAspect))
        lunch.position = CGPoint(x: T.cardGap + T.lunchWidth / 2 - 4, y: T.trayY)
        lunch.zPosition = 9
        addChild(lunch)
        let kinds = DefenseRules.Defender.allCases
        let left = T.cardGap + T.lunchWidth
        let cardWidth = (size.width - left - T.cardGap * CGFloat(kinds.count + 1)) / CGFloat(kinds.count)
        for (index, kind) in kinds.enumerated() {
            let card = DefenseStyle.makeCard(for: kind, size: CGSize(width: cardWidth, height: T.cardHeight))
            card.baseY = T.trayY
            card.position = CGPoint(x: left + T.cardGap + cardWidth / 2 + CGFloat(index) * (cardWidth + T.cardGap),
                                    y: T.trayY)
            addChild(card)
            cards.append(card)
        }
        setUpHUD()
        updateHUD()
    }

    private func setUpHUD() {
        coinPlate.position = CGPoint(x: 14, y: pauseRowY)
        scorePlate.position = CGPoint(x: 14 + 104, y: pauseRowY)
        for plate in [coinPlate, scorePlate] {
            plate.zPosition = 100
            addChild(plate)
        }
    }

    /// The hedge across the top of the lawn, behind the HUD: the bugs walk
    /// out from under it instead of through the status bar and the HUD.
    private func setUpHedge() {
        let aspect = DefenseStyle.hedge.size().height / max(1, DefenseStyle.hedge.size().width)
        let width = size.width + 40
        let hedge = SKSpriteNode(texture: DefenseStyle.hedge, size: CGSize(width: width, height: width * aspect))
        let bottom = pauseRowY - 36
        hedge.anchorPoint = CGPoint(x: 0.5, y: 0)
        hedge.position = CGPoint(x: size.width / 2, y: bottom)
        hedge.zPosition = 8
        addChild(hedge)
        let shade = Chrome.shadow(width: size.width * 1.4, height: 26, alpha: 0.3)
        shade.position = CGPoint(x: size.width / 2, y: bottom + 4)
        shade.zPosition = 2
        addChild(shade)
        let tuck = hedge.size.height * 0.3
        let gap = size.height - (bottom + hedge.size.height - tuck)
        if gap > 0 {
            let leaves = SKTexture(rect: CGRect(x: 0, y: 0.3, width: 1, height: 0.7), in: DefenseStyle.hedge)
            let height = max(gap, hedge.size.height * 0.7)
            let back = SKSpriteNode(texture: leaves, size: CGSize(width: width, height: height))
            back.anchorPoint = CGPoint(x: 0.5, y: 1)
            back.yScale = -1
            back.xScale = -1
            back.position = CGPoint(x: size.width / 2, y: bottom + hedge.size.height - tuck)
            back.zPosition = 7.9
            addChild(back)
        }
    }

    private func laneX(_ lane: Int) -> CGFloat {
        cellSize * (CGFloat(lane) + 0.5)
    }

    func center(of cell: DefenseRules.Cell) -> CGPoint {
        CGPoint(x: laneX(cell.lane), y: T.gridBottom + cellSize * (CGFloat(cell.row) + 0.5))
    }

    /// The board cell under a touch; the board itself rejects off-grid ones.
    private func boardCell(at point: CGPoint) -> DefenseRules.Cell? {
        guard point.y >= T.gridBottom else { return nil }
        return DefenseRules.Cell(lane: Int(point.x / cellSize), row: Int((point.y - T.gridBottom) / cellSize))
    }

    private func showBanner(_ text: String, duration: TimeInterval) {
        addChild(Chrome.banner(text, fill: DefenseStyle.plate, at: CGPoint(x: size.width / 2, y: size.height * 0.62),
                               duration: duration))
    }

    override func update(_ currentTime: TimeInterval) {
        guard !gameEnded else { return }
        if isHeld {
            lastUpdate = currentTime
            return
        }
        if !hintShown {
            hintShown = true
            addChild(PlateHint.make(String(localized: "hint.defense"), fill: DefenseStyle.plate,
                                    width: size.width - 40, at: CGPoint(x: size.width / 2, y: size.height * 0.55),
                                    duration: 3.0))
        }
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 1.0 / 30.0)
        lastUpdate = currentTime
        guard dt > 0 else { return }
        elapsed += dt

        if elapsed >= nextAllowance {
            nextAllowance += DefenseRules.allowanceInterval
            earn(DefenseRules.allowance, at: CGPoint(x: 60, y: pauseRowY - 40))
        }
        spawnBugs()
        moveBugs(dt: dt)
        runDefenders()
        moveMarbles(dt: dt)
        updateHUD()
    }

    func earn(_ amount: Int, at position: CGPoint) {
        let pay = DefenseRules.pay(amount, doubled: isSecretOn)
        board.earn(pay)
        addChild(DefenseStyle.floatingText("+\(pay)", at: position))
    }

    // MARK: - Bugs

    private func spawnBugs() {
        let current = DefenseRules.wave(elapsed: elapsed)
        if current > wave {
            wave = current
            showBanner(String(localized: "defense.wave \(wave)"), duration: 2.0)
            AudioManager.shared.play("sfx_frenzy")
            for queue in 0..<DefenseRules.burstSize(elapsed: elapsed) {
                spawnBug(queue: queue)
            }
        }
        guard elapsed >= nextSpawn else { return }
        nextSpawn = elapsed + DefenseRules.spawnInterval(elapsed: elapsed)
        spawnBug(queue: 0)
    }

    /// `queue` stacks a burst above the screen so its bugs file in one after
    /// another instead of landing on top of each other.
    private func spawnBug(queue: Int) {
        let kind = DefenseRules.bug(roll: rng.unit(), elapsed: elapsed)
        let bug = DefenseStyle.makeBug(kind, cell: cellSize)
        bug.lane = Int(rng.next() % UInt64(DefenseRules.lanes))
        bug.hp = kind.hp * DefenseRules.hpScale(elapsed: elapsed)
        bug.position = CGPoint(x: laneX(bug.lane), y: size.height + cellSize * (0.5 + 0.7 * CGFloat(queue)))
        addChild(bug)
        bugs.append(bug)
    }

    private func moveBugs(dt: TimeInterval) {
        for bug in bugs where bug.hp > 0 {
            let meal = defender(chewedBy: bug)
            // A waddle and a stepping mirror while walking and a faster chomp
            // while eating keep the static sprites from reading as stuck.
            bug.zRotation = meal == nil ? sin(elapsed * 9 + Double(bug.lane)) * 0.06 : sin(elapsed * 24) * 0.18
            bug.zPosition = 3 + (1 - bug.position.y / size.height)
            if meal == nil, !UIAccessibility.isReduceMotionEnabled {
                let stride = Int(elapsed / (bug.kind == .beetle ? 0.22 : 0.14) + Double(bug.lane))
                bug.xScale = stride.isMultiple(of: 2) ? 1 : -1
            }
            if let meal {
                meal.hp -= bug.kind.bite * dt
                if meal.hp <= 0 { remove(meal) }
                continue
            }
            bug.position.y -= CGFloat(bug.kind.speed) * cellSize * dt
            if bug.position.y < T.gridBottom {
                breach(by: bug)
            }
        }
        bugs.removeAll { $0.hp <= 0 }
    }

    private func defender(chewedBy bug: BugNode) -> DefenderNode? {
        defenders.values.first {
            $0.cell.lane == bug.lane && bug.position.y > $0.position.y
                && bug.position.y - $0.position.y < cellSize * T.biteReach
        }
    }

    /// A bug got past the board: the lane's slipper sweeps up it once,
    /// squashing everything in the lane; with no slipper left, lunch is lost.
    private func breach(by bug: BugNode) {
        guard board.breach(lane: bug.lane) else { return endGame() }
        let sweep = (size.height - T.slipperY) / T.slipperSpeed
        slippers.removeValue(forKey: bug.lane)?.run(.sequence([
            .group([.moveTo(y: size.height + 40, duration: sweep), .rotate(byAngle: .pi * 4, duration: sweep)]),
            .removeFromParent()
        ]))
        Haptics.impact(.heavy)
        AudioManager.shared.play("sfx_spring")
        for victim in bugs where victim.hp > 0 && victim.lane == bug.lane && victim.position.y < size.height {
            // Each bug goes when the slipper reaches it.
            squash(victim, after: (victim.position.y - T.slipperY) / T.slipperSpeed)
        }
    }

    func hurt(_ bug: BugNode, by damage: Double) {
        bug.hp -= damage
        addChild(BitBurst.make(at: CGPoint(x: bug.position.x, y: bug.position.y - bug.size.height * 0.3),
                               colors: [.white, UIColor(red: 0.6, green: 0.85, blue: 1, alpha: 1)],
                               count: 5, size: 6, reach: 16, duration: 0.25))
        if bug.hp <= 0 {
            squash(bug)
        } else {
            bug.run(.sequence([.colorize(with: .red, colorBlendFactor: 0.6, duration: 0.05),
                               .colorize(withColorBlendFactor: 0, duration: 0.15)]))
        }
    }

    /// Dead to gameplay at once; the flattening plays after `delay`.
    private func squash(_ bug: BugNode, after delay: TimeInterval = 0) {
        bug.hp = 0
        squashed += 1
        Haptics.impact(.light)
        AudioManager.shared.play("sfx_catch")
        let splat = SKAction.run { [weak self, weak bug] in
            guard let self, let bug else { return }
            addChild(BitBurst.make(at: bug.position, colors: [UIColor(red: 0.45, green: 0.3, blue: 0.15, alpha: 1),
                                                              UIColor(red: 0.95, green: 0.85, blue: 0.5, alpha: 1)],
                                   count: 7, size: bug.size.width * 0.16, reach: bug.size.width * 0.6, duration: 0.35))
            bug.zPosition = 1.5
        }
        bug.run(.sequence([.wait(forDuration: delay), splat,
                           .group([.scaleY(to: 0.25, duration: 0.12), .colorize(with: .black, colorBlendFactor: 0.35,
                                                                               duration: 0.12)]),
                           .wait(forDuration: 0.6), .fadeOut(withDuration: 0.3),
                           .removeFromParent()]))
    }

    // MARK: - HUD and input

    private func updateHUD() {
        coinPlate.text = "\(board.coins)"
        scorePlate.text = "\(squashed)"
        scorePlate.position.x = coinPlate.position.x + coinPlate.size.width + 8
        for card in cards {
            card.show(selected: card.kind == selected,
                      affordable: board.coins >= card.kind.cost,
                      recharge: board.rechargeLeft(card.kind, now: elapsed))
        }
    }

    override var overNote: String? {
        wave > 1 ? String(localized: "defense.held \(wave - 1)") : nil
    }

    private func endGame() {
        guard !gameEnded else { return }
        gameEnded = true
        Haptics.notify(.error)
        AudioManager.shared.play("sfx_gameover")
        onGameOver?(squashed)
    }

    /// Tap a card to pick it up (again to put it back), then a cell to place
    /// it. A card that can't be played yet refuses the pick right away,
    /// rather than failing later on the lawn.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !gameEnded, !isHeld, let point = touches.first?.location(in: self),
              !isUnderPauseButton(point) else { return }
        if let card = cards.first(where: { $0.contains(point) }) {
            if card.kind == selected {
                selected = nil
            } else if board.coins >= card.kind.cost, board.rechargeLeft(card.kind, now: elapsed) == 0 {
                selected = card.kind
                Haptics.impact(.light)
            } else {
                Haptics.notify(.warning)
            }
        } else if let kind = selected, let cell = boardCell(at: point) {
            guard board.place(kind, at: cell, now: elapsed) else {
                Haptics.notify(.warning)
                return
            }
            place(kind, at: cell)
            selected = nil
        }
        updateHUD()
    }
}
