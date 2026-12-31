import SpriteKit

/// "Pipe Fixer" — the water tank on an old apartment block's roof, and the
/// pipes that take its water to every flat's tap. Two jobs, picked on
/// entering: the puzzle (every pipe already down; turn them until every tap
/// runs and nothing leaks; endless levels, the menu's record is levels
/// cleared) and the rush (lay pipes from the queue before the gate opens and
/// keep ahead of the water; the best score is kept in `PipesSave`).
final class PipesScene: MiniGameScene {
    enum T {
        static let hudY: CGFloat = 80
        static let buttonY: CGFloat = 76
        static let buttonGap: CGFloat = 76
        static let buttonReach: CGFloat = 32
        static let puzzleBottom: CGFloat = 122
        static let puzzleTop: CGFloat = 162
        static let tapRowY: CGFloat = 132
        static let queueY: CGFloat = 88
        static let statusTop: CGFloat = 140
        static let clearDelay: TimeInterval = 2.2
        static let roundDelay: TimeInterval = 2.4
        static let demoTurn: TimeInterval = 0.28
        static let demoPlace: TimeInterval = 0.45
        static let demoPick: TimeInterval = 1.4
        static let demoRetry: TimeInterval = 3
    }

    typealias Rules = PipesRules

    var save: PipesSave
    var mode: Rules.Mode?
    var level: Int
    var session: Rules.PuzzleSession?
    var running: Set<Int> = []
    var isClearing = false
    var rush: PipesRush.Run?
    var runs = 0
    var retryArmed = false
    var shownFilled = 0
    var roundDone = false
    var lastUpdate: TimeInterval = 0

    let content = SKNode()
    var board: PipesBoardNode?
    var picker: PipesPicker?
    var panel: PipesPanel?
    var meter: PipesMeter?
    var status: PipesRushStatus?
    var queueNode: PipesQueueNode?
    let head = SKShapeNode()
    let tapStatus = SKNode()
    let levelPlate = ChromePlate(fill: PipesStyle.steel)
    let modeButton = PipesStyle.button(.swap)
    let undoButton = PipesStyle.button(.undo)
    let hintButton = PipesStyle.button(.hint)
    let restartButton = PipesStyle.button(.restart)

    // Debug/automation hook: `simctl launch ... -pipes.demo YES` plays by
    // itself — turns each puzzle to its solution, or lays the rush's pipes
    // with `PipesBot` — the only way to watch either on a simulator.
    let isDemo = UserDefaults.standard.bool(forKey: "pipes.demo")
    var nextDemoStep: TimeInterval = 0

    override init(size: CGSize) {
        var save = SaveStore().load(PipesSave.self, for: .pipes)
        save.puzzleCleared = max(save.puzzleCleared, ScoreStore().highScore(for: .pipes))
        self.save = save
        // Debug/automation hooks: `-pipes.mode puzzle|rush` skips the picker,
        // `-pipes.level N` opens puzzle level N or starts the rush at round N.
        let pinned = UserDefaults.standard.integer(forKey: "pipes.level")
        level = pinned > 0 ? pinned : LevelStore().log(for: LevelLine(game: .pipes)).current
        mode = UserDefaults.standard.string(forKey: "pipes.mode").flatMap(Rules.Mode.init)
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        backgroundColor = PipesStyle.tile
        addBackdrop("bg_pipes.jpg")
        let shade = SKSpriteNode(color: UIColor(white: 0, alpha: 0.18), size: size)
        shade.position = CGPoint(x: size.width / 2, y: size.height / 2)
        shade.zPosition = -9
        addChild(shade)
        addChild(content)
        enter(mode)
    }

    override var levelPlace: LevelPlace? {
        mode == .puzzle ? LevelPlace(line: LevelLine(game: .pipes), level: level) : nil
    }

    override func open(level: Int) {
        removeAction(forKey: "next")
        self.level = level
        layOutPuzzle()
    }

    /// GameHostView's restart (never reached: neither job has a game over
    /// of the host's kind) starts the current job over.
    override func restart() {
        enter(mode)
    }

    var hudY: CGFloat { size.height - T.hudY }

    /// Clears the roof and opens the picker (nil) or a job.
    func enter(_ next: Rules.Mode?) {
        content.removeAllChildren()
        content.removeAllActions()
        removeAction(forKey: "next")
        board = nil
        picker = nil
        panel = nil
        meter = nil
        status = nil
        queueNode = nil
        session = nil
        rush = nil
        isClearing = false
        roundDone = false
        mode = next
        nextDemoStep = 0
        guard let next else {
            let picker = PipesPicker(size: size, cleared: save.puzzleCleared, best: save.rushBest)
            content.addChild(picker)
            self.picker = picker
            return
        }
        save.mode = next.rawValue
        SaveStore().save(save, for: .pipes)
        modeButton.position = CGPoint(x: 44, y: hudY)
        content.addChild(modeButton)
        levelPlate.position = CGPoint(x: 80, y: hudY)
        levelPlate.zPosition = 11
        content.addChild(levelPlate)
        switch next {
        case .puzzle: startPuzzle()
        case .rush: startRush()
        }
    }

    /// The level or round plate grows with its text.
    func showLevel(_ text: String) {
        levelPlate.text = text
        if let meter {
            meter.position.x = levelPlate.position.x + levelPlate.size.width + 8 + meter.width
        }
    }

    func isNear(_ point: CGPoint, _ node: SKNode, reach: CGFloat = T.buttonReach) -> Bool {
        node.parent != nil && hypot(point.x - node.position.x, point.y - node.position.y) < reach
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, let point = touches.first?.location(in: self), !isUnderPauseButton(point) else { return }
        if let picker {
            guard let chosen = picker.mode(at: point) else { return }
            if let card = picker.node(for: chosen) { PipesStyle.press(card) }
            AudioManager.shared.play("sfx_pipes_place")
            Haptics.impact(.light)
            run(.sequence([.wait(forDuration: 0.12), .run { [weak self] in self?.enter(chosen) }]))
            return
        }
        if let panel {
            guard let (name, node) = panel.action(at: point) else { return }
            PipesStyle.press(node)
            Haptics.impact(.light)
            enter(name == "again" ? .rush : nil)
            return
        }
        if isNear(point, modeButton) {
            PipesStyle.press(modeButton)
            Haptics.impact(.light)
            enter(nil)
            return
        }
        switch mode {
        case .puzzle: touchPuzzle(at: point)
        case .rush: touchRush(at: point)
        case nil: break
        }
    }

    // MARK: - Frame

    override func update(_ currentTime: TimeInterval) {
        let elapsed = lastUpdate > 0 ? min(currentTime - lastUpdate, 0.1) : 0
        lastUpdate = currentTime
        guard !isHeld else { return }
        if mode == .rush { advanceRush(elapsed) }
        guard isDemo, currentTime >= nextDemoStep else { return }
        if picker != nil {
            if nextDemoStep == 0 {
                nextDemoStep = currentTime + T.demoPick
                return
            }
            enter(.puzzle)
            return
        }
        switch mode {
        case .puzzle:
            nextDemoStep = currentTime + T.demoTurn
            demoPuzzleStep()
        case .rush:
            nextDemoStep = currentTime + (panel == nil ? T.demoPlace : T.demoRetry)
            demoRushStep()
        case nil:
            break
        }
    }
}
