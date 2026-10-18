import SpriteKit

/// "Test Tube Sort" — Water Sort in a science classroom. Tap a tube to pick
/// it up, tap another to pour: the top run of one color flows over as far as
/// it fits, onto its own color or into an empty tube. A tube full of one
/// color is corked; cork every color to clear the level. No timer and no
/// losing: undo and restart are always at hand, and progress — the levels
/// cleared — is saved as the game's best.
final class LabScene: MiniGameScene {
    private enum T {
        static let rowGap: CGFloat = 56
        static let maxColumn: CGFloat = 58
        static let perRow = 7
        static let sideMargin: CGFloat = 16
        /// Tipping over to pour, and back; the flow takes `flowPerLayer` a layer.
        static let tip: Double = 0.18
        static let flowPerLayer: Double = 0.14
        static let buttonY: CGFloat = 76
        /// Button centers either side of the middle, thumb's reach apart.
        static let buttonOffset: CGFloat = 54
        static let buttonReach: CGFloat = 34
        static let clearDelay: TimeInterval = 1.4
    }

    private var level: Int
    private var session: LabRules.Session
    private var rack: [LabRules.Tube] { session.rack }
    private var tubes: [LabTubeNode] = []
    private var selected: Int?
    /// Between a cleared level and the next deal: taps wait.
    private var isClearing = false
    /// A pour is playing out; taps wait until it's done.
    private var isPouring = false

    private let levelLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let undoButton = LabStyle.button("arrow.uturn.backward")
    private let restartButton = LabStyle.button("arrow.counterclockwise")

    // Debug/automation hook: `simctl launch ... -lab.demo YES` plays the
    // solver's moves — without touch input, the only way to watch pours on
    // a simulator.
    private let isDemo = UserDefaults.standard.bool(forKey: "lab.demo")
    private var nextDemoStep: TimeInterval = 0
    /// One solution followed to the end: re-solving each step can ping-pong,
    /// as the solver's first move from B may lead straight back to A.
    private var demoPlan: [LabRules.Move] = []

    init(size: CGSize, level: Int) {
        self.level = level
        session = LabRules.Session(level: level)
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.12, green: 0.2, blue: 0.2, alpha: 1)
        addBackdrop("bg_lab.jpg")
        let pill = LabStyle.pill(CGRect(x: 16, y: size.height - 98, width: 128, height: 36))
        levelLabel.fontSize = 17
        levelLabel.fontColor = .white
        levelLabel.verticalAlignmentMode = .center
        levelLabel.position = CGPoint(x: 80, y: size.height - 80)
        levelLabel.zPosition = 11
        addChild(pill)
        addChild(levelLabel)
        undoButton.position = CGPoint(x: size.width / 2 - T.buttonOffset, y: T.buttonY)
        restartButton.position = CGPoint(x: size.width / 2 + T.buttonOffset, y: T.buttonY)
        addChild(undoButton)
        addChild(restartButton)
        layOut()
    }

    /// GameHostView's restart (never reached: the puzzle has no game over)
    /// replays the level from scratch.
    override func restart() {
        session = LabRules.Session(level: level)
        layOut()
    }

    /// Stands up a tube for each in the session's rack.
    private func layOut() {
        selected = nil
        isClearing = false
        demoPlan = []
        tubes.forEach { $0.removeFromParent() }
        tubes = rack.indices.map { _ in LabTubeNode() }
        for (index, tube) in tubes.enumerated() {
            tube.place(at: slot(index))
            addChild(tube)
        }
        refresh()
        levelLabel.text = String(localized: "lab.level \(level)")
    }

    private func refresh() {
        for (index, tube) in tubes.enumerated() {
            tube.draw(rack[index])
        }
        undoButton.alpha = session.canUndo ? 1 : 0.35
        restartButton.alpha = session.canRestart ? 1 : 0.35
    }

    /// Where tube `index` stands (the bottom of its round end): one row of up
    /// to seven, otherwise two, the odd tube on top.
    private func slot(_ index: Int) -> CGPoint {
        let count = rack.count
        let topCount = count <= T.perRow ? count : (count + 1) / 2
        let isTop = index < topCount
        let inRow = isTop ? topCount : count - topCount
        let column = CGFloat(isTop ? index : index - topCount) - CGFloat(inRow - 1) / 2
        let x = size.width / 2 + column * columnWidth
        let middle = size.height * 0.47
        let y = count <= T.perRow ? middle - LabTubeNode.height / 2
            : isTop ? middle + T.rowGap / 2 : middle - T.rowGap / 2 - LabTubeNode.height
        return CGPoint(x: x, y: y)
    }

    private var columnWidth: CGFloat {
        min(T.maxColumn, (size.width - 2 * T.sideMargin) / CGFloat(T.perRow))
    }

    // MARK: - Pouring

    private func tap(_ index: Int) {
        let tube = rack[index]
        guard let from = selected else {
            if tube.isEmpty || LabRules.isComplete(tube) {
                tubes[index].shake()
            } else {
                select(index)
            }
            return
        }
        guard from != index else {
            select(nil)
            return
        }
        let move = LabRules.Move(from: from, to: index)
        let before = rack
        guard session.pour(move) else {
            tubes[index].shake()
            select(nil)
            return
        }
        // The pouring tube flies from where it's lifted; no settling back first.
        selected = nil
        tubes[from].removeAction(forKey: "lift")
        pour(move, from: before)
    }

    /// Plays out a pour already made in `rack`: the tube tips over the
    /// target, the potion flows across in a stream, and the tube returns.
    private func pour(_ move: LabRules.Move, from before: [LabRules.Tube]) {
        let source = tubes[move.from]
        let target = tubes[move.to]
        let amount = before[move.from].count - rack[move.from].count
        let filled = CGFloat(before[move.to].count)
        let pose = source.pourPose(into: target, within: size.width)
        let lifted = source.position
        let flow = T.flowPerLayer * Double(amount)
        let stream = SKSpriteNode(color: LabStyle.color(before[move.from][before[move.from].count - 1]),
                                  size: CGSize(width: 6, height: 0))
        stream.anchorPoint = CGPoint(x: 0.5, y: 1)
        stream.position = pose.mouth
        stream.zPosition = 4
        addChild(stream)
        source.zPosition = 5
        isPouring = true
        Haptics.impact(.light)
        AudioManager.shared.play("sfx_pour")
        let play = SKAction.customAction(withDuration: T.tip * 2 + flow) { [rack] _, elapsed in
            let time = Double(elapsed)
            if time < T.tip {
                let step = Self.ease(time / T.tip)
                source.position = Self.mix(lifted, pose.position, step)
                source.zRotation = pose.angle * step
                source.draw(before[move.from])
            } else if time < T.tip + flow {
                let step = CGFloat((time - T.tip) / flow)
                source.position = pose.position
                source.zRotation = pose.angle
                source.draw(before[move.from], top: amount, fraction: 1 - step)
                target.draw(rack[move.to], top: amount, fraction: step)
                stream.size.height = pose.mouth.y - target.surface(layers: filled + CGFloat(amount) * step)
            } else {
                stream.isHidden = true
                let step = Self.ease((time - T.tip - flow) / T.tip)
                source.position = Self.mix(pose.position, source.home, step)
                source.zRotation = pose.angle * (1 - step)
                source.draw(rack[move.from])
                target.draw(rack[move.to])
            }
        }
        run(.sequence([play, .run { [weak self] in
            stream.removeFromParent()
            source.zPosition = 0
            self?.poured(into: move.to)
        }]))
    }

    private func poured(into target: Int) {
        isPouring = false
        refresh()
        if LabRules.isComplete(rack[target]) {
            AudioManager.shared.play("sfx_cork")
            Haptics.impact(.medium)
        }
        if LabRules.isSolved(rack) {
            clearLevel()
        } else if LabRules.isStuck(rack) {
            addChild(LabStyle.banner(String(localized: "lab.stuck"), at: bannerPoint, duration: 2.5))
        }
    }

    private static func ease(_ step: Double) -> CGFloat {
        let step = CGFloat(min(max(step, 0), 1))
        return step * step * (3 - 2 * step)
    }

    private static func mix(_ start: CGPoint, _ end: CGPoint, _ step: CGFloat) -> CGPoint {
        CGPoint(x: start.x + (end.x - start.x) * step, y: start.y + (end.y - start.y) * step)
    }

    private func select(_ index: Int?) {
        if let selected {
            tubes[selected].lift(false)
        }
        selected = index
        if let index {
            tubes[index].lift(true)
        }
    }

    private func undo() {
        guard session.canUndo else { return }
        session.undo()
        select(nil)
        refresh()
    }

    private func restartLevel() {
        guard session.canRestart else { return }
        session.restart()
        select(nil)
        refresh()
    }

    private func clearLevel() {
        isClearing = true
        onRecord?(level)
        AudioManager.shared.play("sfx_frenzy")
        Haptics.notify(.success)
        addChild(LabStyle.banner(String(localized: "lab.cleared"), at: bannerPoint, duration: T.clearDelay))
        run(.sequence([.wait(forDuration: T.clearDelay), .run { [weak self] in
            guard let self else { return }
            level += 1
            session = LabRules.Session(level: level)
            layOut()
        }]))
    }

    /// Above the rack, clear of every tube.
    private var bannerPoint: CGPoint {
        CGPoint(x: size.width / 2, y: size.height * 0.47 + T.rowGap / 2 + LabTubeNode.height + 56)
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, !isClearing, !isPouring, let point = touches.first?.location(in: self),
              !isUnderPauseButton(point) else { return }
        if hypot(point.x - undoButton.position.x, point.y - undoButton.position.y) < T.buttonReach {
            undo()
        } else if hypot(point.x - restartButton.position.x, point.y - restartButton.position.y) < T.buttonReach {
            restartLevel()
        } else if let index = tubeIndex(at: point) {
            tap(index)
        } else {
            select(nil)
        }
    }

    /// The tube under a finger: its whole column, from just below the glass
    /// to above a lifted tube — a fingertip on the cork still counts.
    private func tubeIndex(at point: CGPoint) -> Int? {
        tubes.indices.first { index in
            let home = tubes[index].home
            return CGRect(x: home.x - columnWidth / 2, y: home.y - 12,
                          width: columnWidth, height: LabTubeNode.height + 50).contains(point)
        }
    }

    override func update(_ currentTime: TimeInterval) {
        guard isDemo, !isHeld, !isClearing, !isPouring, currentTime >= nextDemoStep else { return }
        nextDemoStep = currentTime + 0.4
        if demoPlan.isEmpty {
            demoPlan = LabRules.solve(rack) ?? []
        }
        guard let move = demoPlan.first else { return }
        if selected == move.from {
            demoPlan.removeFirst()
            tap(move.to)
        } else {
            tap(move.from)
        }
    }
}
