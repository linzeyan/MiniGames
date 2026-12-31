import SpriteKit

/// "Cane Train" — Snake on a sugar mill's narrow-gauge line. The engine runs
/// a cell a beat across the cane field; swipe anywhere to turn, and keep the
/// finger down to chain turns — right-then-down in one stroke is a U-turn.
/// Each bundle of cane hitches on a car and quickens the beat; the bank
/// round the field or the train's own cars derail it. Every fifth bundle a
/// red bean popsicle turns up for a few seconds. Score is points.
final class TrainScene: MiniGameScene {
    private enum T {
        /// The field is the screen width less this a side, cut into whole
        /// cells; rows fill the height between the HUD band and the home
        /// indicator.
        static let sideMargin: CGFloat = 12
        static let hudHeight: CGFloat = 120
        static let bottomMargin: CGFloat = 48
        static let swipe: CGFloat = 18
        /// A popsicle's last seconds, blinking.
        static let popsicleBlink: Double = 2
        /// The wreck stays on screen this long before the results.
        static let endDelay: TimeInterval = 0.8
        /// Share of a beat a car takes to swing round a corner; the rest it
        /// runs straight.
        static let cornerShare: CGFloat = 0.6
    }

    private lazy var cell = floor((size.width - 2 * T.sideMargin) / CGFloat(TrainRules.columns))
    private lazy var rows = Int((size.height - T.hudHeight - T.bottomMargin) / cell)
    private lazy var origin = CGPoint(
        x: (size.width - CGFloat(TrainRules.columns) * cell) / 2,
        y: T.bottomMargin + (size.height - T.hudHeight - T.bottomMargin - CGFloat(rows) * cell) / 2)
    private lazy var board = newBoard()

    /// One node per cell of train, engine first, matching `board.train`.
    private var cars: [SKSpriteNode] = []
    /// Each car's cell and heading as this beat began; it glides to its
    /// board cell and swings to `angles` over the beat. The rules move a
    /// cell at a time, but on a 120 Hz screen a hop reads as a stutter.
    private var from: [TrainRules.Cell] = []
    private var fromAngles: [CGFloat] = []
    private var angles: [CGFloat] = []
    private var caneNode: SKSpriteNode?
    private var popsicleNode: SKSpriteNode?
    private let score = ChromePlate(icon: .star, fill: GameID.train.plateColor, height: 40, minWidth: 112)
    /// Track under the train: laid ahead of the engine as it rolls on, lifted
    /// behind the last car.
    private let track = SKNode()
    private var lastPuff: TimeInterval = 0
    private let calm = UIAccessibility.isReduceMotionEnabled

    /// Seconds into the current beat.
    private var beat: TimeInterval = 0
    private var lastUpdate: TimeInterval = 0
    private var gameEnded = false
    /// The whistle blows as the train sets off, on the first live frame.
    private var departed = false
    // Deferred to the first live frame so it doesn't fade away while the
    // instructions overlay is holding the scene.
    private var hintShown = false
    private var swipeTouch: UITouch?
    private var reader: SwipeReader?

    // Debug/automation hook: `simctl launch ... -train.demo YES` lets the
    // autopilot drive — a simulator has no swipes, and a train left alone
    // derails within seconds.
    private let isDemo = UserDefaults.standard.bool(forKey: "train.demo")

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.36, green: 0.27, blue: 0.2, alpha: 1)
        setUp()
    }

    override func restart() {
        removeAllActions()
        removeAllChildren()
        board = newBoard()
        cars = []
        caneNode = nil
        popsicleNode = nil
        beat = 0
        lastUpdate = 0
        gameEnded = false
        departed = false
        hintShown = true // returning player, no need to re-show
        swipeTouch = nil
        reader = nil
        setUp()
    }

    // `-train.canes 200` opens that many bundles in: the late beat, and with
    // the demo, the long train it drags.
    private func newBoard() -> TrainRules.Board {
        TrainRules.Board(rows: rows, seed: UInt64.random(in: 1...UInt64.max),
                         canes: max(0, UserDefaults.standard.integer(forKey: "train.canes")))
    }

    private func setUp() {
        let wide = CGSize(width: size.width * 1.12, height: size.width * 1.12 * 2224 / 1024)
        addBackdrop("bg_train.jpg", in: CGRect(x: (size.width - wide.width) / 2, y: size.height - wide.height,
                                               width: wide.width, height: wide.height))
        addChild(TrainStyle.field(columns: TrainRules.columns, rows: rows, cell: cell, origin: origin))
        score.position = CGPoint(x: 16, y: size.height - 80)
        score.zPosition = 11
        addChild(score)
        track.removeAllChildren()
        track.zPosition = 0.5
        addChild(track)
        cars = board.train.indices.map { $0 == 0 ? TrainStyle.makeEngine(cell: cell) : TrainStyle.makeCar(cell: cell) }
        for car in cars {
            addChild(car)
        }
        from = board.train
        angles = Array(repeating: 0, count: board.train.count)
        fromAngles = angles
        placeCane()
        layTrack(board.train)
        draw(progress: 0)
        score.text = "\(board.score)"
    }

    override func update(_ currentTime: TimeInterval) {
        guard !gameEnded else { return }
        if isHeld {
            lastUpdate = currentTime
            return
        }
        if !departed {
            departed = true
            AudioManager.shared.play("sfx_whistle")
            if !hintShown {
                hintShown = true
                // In the top band, clear of the yard: the first bundle must
                // not sit under the words.
                addChild(TrainStyle.banner(String(localized: "hint.train"),
                                           at: CGPoint(x: size.width / 2, y: size.height - 126), duration: 3))
            }
        }
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 1.0 / 30.0)
        lastUpdate = currentTime
        guard dt > 0 else { return }
        board.advance(by: dt)
        beat += dt
        while beat >= board.interval, !gameEnded {
            beat -= board.interval
            if isDemo, board.turns.isEmpty, let direction = TrainRules.autopilot(board) {
                board.turn(direction)
            }
            advanceTrain()
        }
        guard !gameEnded else { return }
        draw(progress: CGFloat(beat / board.interval))
        showPopsicle()
    }

    // MARK: - The beat

    private func advanceTrain() {
        let before = board.train
        board.isGhost = isSecretOn
        let events = board.step()
        guard !events.contains(.derailed) else {
            derail()
            return
        }
        let train = board.train
        // A new car starts where it's put: under the last car's old spot,
        // facing the way that car did.
        from = train.indices.map { $0 < before.count ? before[$0] : train[$0] }
        let previous = angles
        fromAngles = train.indices.map { previous[min($0, previous.count - 1)] }
        angles = train.indices.map { index in
            from[index] == train[index] ? fromAngles[index] : Self.angle(from: from[index], to: train[index])
        }
        while cars.count < train.count {
            let car = TrainStyle.makeCar(cell: cell)
            car.position = point(train[cars.count])
            car.zRotation = angles[cars.count]
            car.setScale(0.4)
            car.run(.scale(to: 1, duration: 0.2))
            addChild(car)
            cars.append(car)
        }
        layTrack([train[0]] + before)
        puff()
        for event in events {
            show(event)
        }
        score.text = "\(board.score)"
    }

    /// One length of track per cell from the engine's new cell back to the
    /// last car's old one, each piece joining its neighbors in the chain.
    private func layTrack(_ cells: [TrainRules.Cell]) {
        let chain = cells.enumerated().filter { $0.offset == 0 || $0.element != cells[$0.offset - 1] }.map(\.element)
        let pieces = track.children
        for (index, here) in chain.enumerated() {
            var joins: TrainStyle.Joins = []
            for neighbor in [index > 0 ? chain[index - 1] : nil, index + 1 < chain.count ? chain[index + 1] : nil] {
                guard let neighbor else { continue }
                switch (neighbor.x - here.x, neighbor.y - here.y) {
                case (0, 1): joins.insert(.up)
                case (0, -1): joins.insert(.down)
                case (1, 0): joins.insert(.right)
                case (-1, 0): joins.insert(.left)
                default: break
                }
            }
            let (texture, turn) = TrainStyle.track(joins, cell: cell)
            let piece = index < pieces.count ? (pieces[index] as? SKSpriteNode ?? SKSpriteNode())
                                             : SKSpriteNode()
            if piece.parent == nil { track.addChild(piece) }
            piece.texture = texture
            piece.size = CGSize(width: cell, height: cell)
            piece.zRotation = turn
            piece.position = point(here)
        }
        for extra in pieces.dropFirst(chain.count) {
            extra.removeFromParent()
        }
    }

    /// Steam from the chimney, at most a few puffs a second however fast the beat.
    private func puff() {
        guard !calm, let engine = cars.first, lastUpdate - lastPuff > 0.22 else { return }
        lastPuff = lastUpdate
        let ahead = cell * 0.4
        let spot = CGPoint(x: engine.position.x - sin(engine.zRotation) * ahead,
                           y: engine.position.y + cos(engine.zRotation) * ahead)
        addChild(TrainStyle.puff(at: spot, size: cell * 0.8))
    }

    private func show(_ event: TrainRules.Event) {
        switch event {
        case .collected:
            Haptics.impact(.light)
            AudioManager.shared.play("sfx_catch")
            // Scooped up as the engine rolls over it, not snatched a cell ahead.
            caneNode?.removeAllActions()
            caneNode?.run(.sequence([.group([.scale(to: 0.3, duration: board.interval),
                                             .fadeOut(withDuration: board.interval)]),
                                     .removeFromParent()]))
            placeCane()
        case .popsicleAppeared:
            AudioManager.shared.play("sfx_whistle")
            if let popsicle = board.popsicle {
                let node = TrainStyle.makePopsicle(cell: cell, at: point(popsicle.cell))
                addChild(node)
                popsicleNode = node
            }
        case .popsicleEaten:
            Haptics.impact(.medium)
            AudioManager.shared.play("sfx_frenzy")
            if let node = popsicleNode {
                addChild(TrainStyle.floatingText("+\(TrainRules.popsicleScore)", at: node.position))
                node.run(.sequence([.group([.scale(to: 1.5, duration: 0.2), .fadeOut(withDuration: 0.2)]),
                                    .removeFromParent()]))
            }
            popsicleNode = nil
        case .filled:
            draw(progress: 1)
            finish(String(localized: "train.full"))
            Haptics.notify(.success)
            AudioManager.shared.play("sfx_frenzy")
        case .moved, .derailed:
            break
        }
    }

    private func placeCane() {
        guard let cane = board.cane else { return }
        let node = TrainStyle.makeCane(cell: cell, at: point(cane))
        addChild(node)
        caneNode = node
    }

    /// Melts a popsicle the board let go of; blinks one about to.
    private func showPopsicle() {
        guard let node = popsicleNode else { return }
        guard let popsicle = board.popsicle else {
            popsicleNode = nil
            node.run(.sequence([.group([.scale(to: 0.2, duration: 0.2), .fadeOut(withDuration: 0.2)]),
                                .removeFromParent()]))
            return
        }
        node.alpha = popsicle.timeLeft < T.popsicleBlink && Int(popsicle.timeLeft * 8) % 2 == 0 ? 0.25 : 1
    }

    /// Each car partway from its cell at the beat's start to its cell now,
    /// swinging round a corner over the first part of the beat.
    private func draw(progress: CGFloat) {
        let swing = Self.ease(min(1, progress / T.cornerShare))
        for (index, car) in cars.enumerated() {
            let start = point(from[index])
            let end = point(board.train[index])
            car.position = CGPoint(x: start.x + (end.x - start.x) * progress,
                                   y: start.y + (end.y - start.y) * progress)
            let turn = (angles[index] - fromAngles[index]).remainder(dividingBy: 2 * .pi)
            car.zRotation = fromAngles[index] + turn * swing
            car.alpha = isSecretOn ? 0.55 : 1
        }
    }

    private func point(_ cell: TrainRules.Cell) -> CGPoint {
        CGPoint(x: origin.x + (CGFloat(cell.x) + 0.5) * self.cell, y: origin.y + (CGFloat(cell.y) + 0.5) * self.cell)
    }

    /// Sprites face up at zero; SpriteKit turns counterclockwise.
    private static func angle(from start: TrainRules.Cell, to end: TrainRules.Cell) -> CGFloat {
        atan2(CGFloat(start.x - end.x), CGFloat(end.y - start.y))
    }

    private static func ease(_ step: CGFloat) -> CGFloat {
        step * step * (3 - 2 * step)
    }

    // MARK: - The end

    /// Off the rails: the cars jackknife out to either side with a hop, the
    /// engine lurches on into whatever stopped it in a cloud of dust and
    /// steam. Reduce Motion keeps the jackknife and drops the hop and dust.
    private func derail() {
        draw(progress: 1)
        Haptics.notify(.error)
        AudioManager.shared.play("sfx_hurt")
        for (index, car) in cars.enumerated() {
            let angle = car.zRotation
            let side: CGFloat = index % 2 == 0 ? 1 : -1
            let push = index == 0 ? 0 : cell * CGFloat.random(in: 0.5...0.9)
            let lurch = index == 0 ? cell * 0.35 : 0
            let jolt = SKAction.group([
                .moveBy(x: cos(angle) * side * push - sin(angle) * lurch,
                        y: sin(angle) * side * push + cos(angle) * lurch, duration: 0.3),
                .rotate(byAngle: side * (index == 0 ? 0.3 : CGFloat.random(in: 0.4...0.9)), duration: 0.3)
            ])
            jolt.timingMode = .easeOut
            car.run(jolt)
            guard !calm else { continue }
            let hop = SKAction.sequence([.scale(to: 1.25, duration: 0.12), .scale(to: 1, duration: 0.16),
                                         .scale(to: 1.08, duration: 0.08), .scale(to: 1, duration: 0.08)])
            car.run(.sequence([.wait(forDuration: Double(min(index, 20)) * 0.015), hop]))
        }
        if !calm, let engine = cars.first {
            for index in 0..<6 {
                let angle = CGFloat(index) / 6 * 2 * .pi
                let spot = CGPoint(x: engine.position.x + cos(angle) * cell * 0.5,
                                   y: engine.position.y + sin(angle) * cell * 0.5)
                addChild(TrainStyle.puff(at: spot, size: cell * 1.2, dust: true))
            }
            for index in 0..<3 {
                let steam = TrainStyle.puff(at: engine.position, size: cell, dust: false)
                steam.run(.moveBy(x: 0, y: CGFloat(index) * 8, duration: 0.3))
                addChild(steam)
            }
        }
        finish(String(localized: "train.derailed"))
    }

    /// The run is over: say why, and hand the score up once it has sunk in.
    private func finish(_ reason: String) {
        gameEnded = true
        swipeTouch = nil
        addChild(TrainStyle.banner(reason, at: CGPoint(x: size.width / 2, y: size.height * 0.62),
                                   duration: T.endDelay))
        run(.sequence([.wait(forDuration: T.endDelay), .run { [weak self] in
            guard let self else { return }
            AudioManager.shared.play("sfx_gameover")
            onGameOver?(board.score)
        }]))
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard swipeTouch == nil, !gameEnded, let touch = touches.first else { return }
        let point = touch.location(in: self)
        guard !isUnderPauseButton(point) else { return }
        swipeTouch = touch
        reader = SwipeReader(anchor: point, threshold: T.swipe)
    }

    /// Every threshold of travel is a swipe, so one unbroken stroke can
    /// queue a turn and then the next.
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let swipeTouch, touches.contains(swipeTouch), !gameEnded,
              let direction = reader?.update(to: swipeTouch.location(in: self)) else { return }
        board.turn(direction)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let swipeTouch, touches.contains(swipeTouch) else { return }
        self.swipeTouch = nil
        reader = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }
}
