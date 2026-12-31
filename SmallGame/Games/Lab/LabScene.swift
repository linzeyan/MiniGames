import SpriteKit

/// "Test Tube Sort" — Water Sort in a science classroom. Tap a tube to pick
/// it up, tap another to pour: the top run of one color flows over as far as
/// it fits, onto its own color or into an empty tube. A tube full of one
/// color is corked; cork every color to clear the level. No timer and no
/// losing: undo and restart are always at hand, and progress — the levels
/// cleared — is saved as the game's best.
final class LabScene: MiniGameScene {
    private enum T {
        static let hudY: CGFloat = 90
        /// Tipping over to pour, and back; the flow takes `flowPerLayer` a layer.
        static let tip: Double = 0.18
        static let flowPerLayer: Double = 0.14
        static let buttonY: CGFloat = 92
        /// From one button's center to the next.
        static let buttonOffset: CGFloat = 92
        static let buttonReach: CGFloat = 34
        static let clearDelay: TimeInterval = 1.4
    }

    private var level: Int
    private var session: LabRules.Session
    private var rack: [LabRules.Tube] { session.rack }
    private var tubes: [LabTubeNode] = []
    private var layout = LabLayout(count: 0, in: .zero)
    private var racks: [SKNode] = []
    private var selected: Int?
    /// Between a cleared level and the next deal: taps wait.
    private var isClearing = false
    /// A pour is playing out; taps wait until it's done.
    private var isPouring = false

    private let levelPlate = ChromePlate(icon: .flag, fill: LabStyle.plate, height: 44, fontSize: 22)
    private let undoButton = LabStyle.button(LabStyle.arrow(restart: false), caption: String(localized: "lab.undo"))
    private let hintButton = LabStyle.button(Chrome.glyphNode(.hint, size: 30), caption: String(localized: "lab.hint"))
    private let restartButton = LabStyle.button(LabStyle.arrow(restart: true),
                                                caption: String(localized: "lab.restart"))
    /// The dashes round the tube a hint says to pour into, until the next touch.
    private var aim: SKNode?
    private weak var banner: SKNode?

    // Debug/automation hook: `simctl launch ... -lab.demo YES` plays the
    // solver's moves — without touch input, the only way to watch pours on
    // a simulator.
    private let isDemo = UserDefaults.standard.bool(forKey: "lab.demo")
    private var nextDemoStep: TimeInterval = 0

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
        levelPlate.position = CGPoint(x: 16, y: size.height - T.hudY)
        levelPlate.zPosition = 11
        addChild(levelPlate)
        undoButton.position = CGPoint(x: size.width / 2 - T.buttonOffset, y: T.buttonY)
        hintButton.position = CGPoint(x: size.width / 2, y: T.buttonY)
        restartButton.position = CGPoint(x: size.width / 2 + T.buttonOffset, y: T.buttonY)
        addChild(undoButton)
        addChild(hintButton)
        addChild(restartButton)
        layOut()
    }

    override var levelPlace: LevelPlace? { LevelPlace(line: LevelLine(game: .lab), level: level) }

    override func open(level: Int) {
        removeAction(forKey: "next")
        self.level = level
        session = LabRules.Session(level: level)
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
        takeAim(at: nil)
        tubes.forEach { $0.removeFromParent() }
        racks.forEach { $0.removeFromParent() }
        layout = LabLayout(count: rack.count, in: size)
        let scale = layout.scale
        tubes = rack.indices.map { _ in LabTubeNode(scale: scale) }
        for (index, tube) in tubes.enumerated() {
            tube.place(at: layout.slots[index])
            addChild(tube)
        }
        let rows = Dictionary(grouping: tubes.map(\.home), by: \.y)
        racks = rows.map { y, homes in
            let node = LabStyle.rack(xs: homes.map { $0.x - size.width / 2 }, scale: scale,
                                     tubeHeight: LabTubeNode.height * scale)
            node.position = CGPoint(x: size.width / 2, y: y)
            node.zPosition = -1
            addChild(node)
            return node
        }
        refresh()
        levelPlate.text = String(localized: "lab.level \(level)")
    }

    private func refresh() {
        for (index, tube) in tubes.enumerated() {
            tube.draw(rack[index])
        }
        undoButton.alpha = session.canUndo ? 1 : 0.5
        restartButton.alpha = session.canRestart ? 1 : 0.5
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
        let (stream, core) = makeStream(LabStyle.color(before[move.from][before[move.from].count - 1]),
                                        at: pose.mouth, scale: source.scale)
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
                core.yScale = stream.size.height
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

    /// The potion's stream: its color, with a glossy core down the middle.
    private func makeStream(_ color: UIColor, at mouth: CGPoint, scale: CGFloat) -> (SKSpriteNode, SKSpriteNode) {
        let stream = SKSpriteNode(color: color, size: CGSize(width: 6 * scale, height: 0))
        stream.anchorPoint = CGPoint(x: 0.5, y: 1)
        stream.position = mouth
        stream.zPosition = 4
        let core = SKSpriteNode(color: UIColor(white: 1, alpha: 0.45), size: CGSize(width: 1.6 * scale, height: 1))
        core.anchorPoint = CGPoint(x: 0.5, y: 1)
        core.position = CGPoint(x: -1.2 * scale, y: 0)
        core.yScale = 0
        stream.addChild(core)
        addChild(stream)
        return (stream, core)
    }

    private func poured(into target: Int) {
        isPouring = false
        refresh()
        if LabRules.isComplete(rack[target]) {
            let tube = tubes[target]
            addChild(LabStyle.sparkle(at: CGPoint(x: tube.home.x, y: tube.mouthY + 10 * tube.scale), count: 6,
                                      reach: 30 * tube.scale))
            AudioManager.shared.play("sfx_cork")
            Haptics.impact(.medium)
        }
        if LabRules.isSolved(rack) {
            clearLevel()
        } else if LabRules.isStuck(rack) {
            say(String(localized: "lab.stuck"))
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

    private func showHint() {
        switch session.hint() {
        case .pour(let move):
            select(nil)
            select(move.from)
            takeAim(at: move.to)
            say(String(localized: "lab.hint.pour"))
            Haptics.impact(.light)
        case .undo:
            select(nil)
            say(String(localized: "lab.hint.undo"))
            undoButton.run(.sequence([.scale(to: 1.1, duration: 0.15), .scale(to: 1, duration: 0.15)]))
        case nil:
            break
        }
    }

    private func takeAim(at index: Int?) {
        aim?.removeFromParent()
        aim = index.map { LabStyle.aim(scale: tubes[$0].scale, at: tubes[$0].home) }
        if let aim { addChild(aim) }
    }

    private func say(_ text: String) {
        banner?.removeFromParent()
        let next = Chrome.banner(text, fill: LabStyle.plate, at: bannerPoint, duration: 2.5)
        addChild(next)
        banner = next
    }

    private func clearLevel() {
        banner?.removeFromParent()
        isClearing = true
        onRecord?(markCleared())
        AudioManager.shared.play("sfx_frenzy")
        Haptics.notify(.success)
        addChild(Chrome.banner(String(localized: "lab.cleared"), fill: GameID.lab.plateAccent, at: bannerPoint,
                               duration: T.clearDelay))
        if !UIAccessibility.isReduceMotionEnabled {
            for (index, tube) in tubes.enumerated() {
                let delay = 0.05 * Double(index)
                tube.hop(after: delay)
                run(.sequence([.wait(forDuration: delay), .run { [weak self] in
                    self?.addChild(LabStyle.sparkle(at: CGPoint(x: tube.home.x, y: tube.mouthY + 16 * tube.scale),
                                                    count: 5, reach: 36 * tube.scale))
                }]))
            }
        }
        run(.sequence([.wait(forDuration: T.clearDelay), .run { [weak self] in
            guard let self else { return }
            open(level: upNext)
        }]), withKey: "next")
    }

    /// Above the rack, clear of every tube.
    private var bannerPoint: CGPoint {
        CGPoint(x: size.width / 2, y: (tubes.map(\.mouthY).max() ?? size.height / 2) + 64)
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, !isClearing, !isPouring, let point = touches.first?.location(in: self),
              !isUnderPauseButton(point) else { return }
        takeAim(at: nil)
        if hypot(point.x - undoButton.position.x, point.y - undoButton.position.y) < T.buttonReach {
            press(undoButton)
            undo()
        } else if hypot(point.x - hintButton.position.x, point.y - hintButton.position.y) < T.buttonReach {
            press(hintButton)
            showHint()
        } else if hypot(point.x - restartButton.position.x, point.y - restartButton.position.y) < T.buttonReach {
            press(restartButton)
            restartLevel()
        } else if let index = tubeIndex(at: point) {
            tap(index)
        } else {
            select(nil)
        }
    }

    private func press(_ button: SKNode) {
        button.run(.sequence([.scale(to: 0.96, duration: 0.06), .scale(to: 1, duration: 0.1)]), withKey: "press")
    }

    /// The tube under a finger: its whole column, from just below the glass
    /// to above a lifted tube — a fingertip on the cork still counts.
    private func tubeIndex(at point: CGPoint) -> Int? {
        tubes.indices.first { index in
            let home = tubes[index].home
            let scale = tubes[index].scale
            return CGRect(x: home.x - layout.column / 2, y: home.y - 12 * scale,
                          width: layout.column, height: (LabTubeNode.height + 50) * scale).contains(point)
        }
    }

    override func update(_ currentTime: TimeInterval) {
        guard isDemo, !isHeld, !isClearing, !isPouring, currentTime >= nextDemoStep else { return }
        nextDemoStep = currentTime + 0.4
        guard case .pour(let move) = session.hint() else { return }
        tap(selected == move.from ? move.to : move.from)
    }
}
