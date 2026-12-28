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
        /// Button centers either side of the middle, thumb's reach apart.
        static let buttonOffset: CGFloat = 54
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
    private let undoButton = LabStyle.button(restart: false, caption: String(localized: "lab.undo"))
    private let restartButton = LabStyle.button(restart: true, caption: String(localized: "lab.restart"))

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
        levelPlate.position = CGPoint(x: 16, y: size.height - T.hudY)
        levelPlate.zPosition = 11
        addChild(levelPlate)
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
            addChild(Chrome.banner(String(localized: "lab.stuck"), fill: LabStyle.plate, at: bannerPoint,
                                   duration: 2.5))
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
            level += 1
            session = LabRules.Session(level: level)
            layOut()
        }]))
    }

    /// Above the rack, clear of every tube.
    private var bannerPoint: CGPoint {
        CGPoint(x: size.width / 2, y: (tubes.map(\.mouthY).max() ?? size.height / 2) + 64)
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, !isClearing, !isPouring, let point = touches.first?.location(in: self),
              !isUnderPauseButton(point) else { return }
        if hypot(point.x - undoButton.position.x, point.y - undoButton.position.y) < T.buttonReach {
            press(undoButton)
            undo()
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

/// Where the tubes stand: one row of up to seven, otherwise two, the odd
/// tube on top. The widest row's tubes share the safe width (at least four
/// columns, so a short rack doesn't spread past a comfortable reach) and
/// grow with their column up to `maxScale`, as far as two rows still fit
/// between the HUD and the buttons.
struct LabLayout {
    static let rowGap: CGFloat = 64
    static let perRow = 7
    static let sideMargin: CGFloat = 16
    /// The widest a tube grows (64 × 224 pt), with a short rack of four.
    static let maxScale: CGFloat = 1.6
    /// A tube's share of its column.
    static let tubeShare: CGFloat = 0.74
    /// The rack's plank under the tube bottoms, at scale 1.
    static let rackBase: CGFloat = 24
    /// The height a row takes, rack feet to cork, at scale 1.
    static let rowSpan: CGFloat = 180
    /// Room kept clear under the rows for the undo and restart buttons, and
    /// over them for the HUD.
    static let buttonClearance: CGFloat = 125
    static let hudClearance: CGFloat = 115
    /// A row's reach at scale 1: down from a slot to the rack's feet, and up
    /// from a slot to the cork's top.
    static let reachBelow: CGFloat = 30
    static let reachAbove: CGFloat = LabTubeNode.height + 12

    let scale: CGFloat
    let column: CGFloat
    /// Each tube's home: the bottom of its round end.
    let slots: [CGPoint]

    init(count: Int, in size: CGSize) {
        let topCount = count <= Self.perRow ? count : (count + 1) / 2
        let rows: CGFloat = count <= Self.perRow ? 1 : 2
        column = (size.width - 2 * Self.sideMargin) / CGFloat(max(4, topCount))
        let half = size.height / 2 - Self.rowGap / 2
        let byHeight = rows == 1 ? Self.maxScale
            : min((half - Self.buttonClearance) / (LabTubeNode.height + Self.reachBelow),
                  (half - Self.hudClearance) / (Self.rackBase + Self.reachAbove))
        let scale = min(Self.maxScale, byHeight, column * Self.tubeShare / LabTubeNode.width)
        self.scale = scale
        let middle = size.height / 2
        let tall = LabTubeNode.height * scale
        let base = Self.rackBase * scale
        slots = (0..<count).map { [column] index in
            let isTop = index < topCount
            let inRow = isTop ? topCount : count - topCount
            let place = CGFloat(isTop ? index : index - topCount) - CGFloat(inRow - 1) / 2
            let y = rows == 1 ? middle - Self.rowSpan / 2 * scale
                : isTop ? middle + Self.rowGap / 2 + base : middle - Self.rowGap / 2 - tall
            return CGPoint(x: size.width / 2 + place * column, y: y)
        }
    }
}
