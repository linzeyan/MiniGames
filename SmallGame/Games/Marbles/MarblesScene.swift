import SceneKit
import SpriteKit

/// "Marble Pyramid" — glass marbles from the corner shop, glued into
/// strings. Fill the wooden tray, or stack them into a pyramid; both grow
/// after level 40.
/// Each level sets some strings down already; any way of filling the rest
/// clears it. No timer and no losing; each board has its own line of levels
/// and the record is the two lines' sum.
final class MarblesScene: MiniGameScene {
    enum T {
        static let buttonY: CGFloat = 76
        static let buttonGap: CGFloat = 72
        static let buttonReach: CGFloat = 34
        static let hudY: CGFloat = 80
        static let trayBottom: CGFloat = 114
        static let trayHeight: ClosedRange<CGFloat> = 160...204
        static let barHeight: CGFloat = 60
        static let boardTop: CGFloat = 112
        static let lift: CGFloat = 44
        static let dragStart: CGFloat = 10
        static let longPress: TimeInterval = 0.45
        static let clearDelay: TimeInterval = 2.2
        static let demoStep: TimeInterval = 0.8
        static let demoOrbit: Float = 0.3
    }

    typealias Rules = MarblesRules

    var save: MarblesSave
    var mode: Rules.Mode
    var sessions: [Rules.Mode: Rules.Session] = [:]
    var session: Rules.Session {
        get { sessions[mode] ?? Rules.Session(level: Rules.level(1, mode: mode)) }
        set { sessions[mode] = newValue }
    }

    /// How each loose piece lies in the flat tray: turned and flipped by the player.
    var shapes: [Int: Rules.Shape] = [:]
    var selected: Int?

    var flatBoard: MarblesFlatBoard?
    var pyramid: MarblesPyramidNode?
    var tray: MarblesTray?

    /// The pyramid's move being chosen: every placement of `selected` over
    /// the tapped spots, and which one is shown.
    var candidates: [[Int]] = []
    var choice = 0
    var anchor: Int?

    enum Grab {
        case tray(Int)
        case board(piece: Int, cell: Int)
    }

    var grab: Grab?
    var grabStart = CGPoint.zero
    var grabTime: TimeInterval = 0
    var didLongPress = false
    /// A piece in the air on the flat board: its ball `held` under the finger.
    struct Drag {
        let node: SKNode
        let piece: Int
        let shape: Rules.Shape
        let held: Int
    }

    var dragging: Drag?
    var isOrbiting = false
    var isClearing = false
    var spinLeft: Float = 0
    var lastUpdate: TimeInterval = 0

    let levelLabel = SKLabelNode(fontNamed: "AvenirNext-Bold")
    let modeTags = [Rules.Mode.flat, .pyramid].map { _ in SKNode() }
    let undoButton = MarblesStyle.button("arrow.uturn.backward")
    let hintButton = MarblesStyle.button("lightbulb")
    let restartButton = MarblesStyle.button("arrow.counterclockwise")
    let bar = SKNode()

    // Debug/automation hook: `simctl launch ... -marbles.demo YES` plays each
    // level's own filling — selecting, previewing and placing in the pyramid,
    // with the view slowly turning — the only way to watch it on a simulator.
    let isDemo = UserDefaults.standard.bool(forKey: "marbles.demo")
    var nextDemoStep: TimeInterval = 0

    override init(size: CGSize) {
        var save = SaveStore().load(MarblesSave.self, for: .marbles)
        // Debug/automation hooks: `-marbles.mode pyramid` opens that board,
        // `-marbles.level N` opens level N of it.
        let mode = UserDefaults.standard.string(forKey: "marbles.mode").flatMap(Rules.Mode.init) ?? save.lastMode
        save.mode = mode.rawValue
        self.save = save
        self.mode = mode
        super.init(size: size)
        let pinned = UserDefaults.standard.integer(forKey: "marbles.level")
        sessions[mode] = Rules.Session(level: Rules.level(pinned > 0 ? pinned : save.cleared(mode) + 1, mode: mode))
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = true
        backgroundColor = MarblesStyle.night
        addBackdrop("bg_marbles.jpg")
        let dusk = SKSpriteNode(color: UIColor(white: 0, alpha: 0.22), size: size)
        dusk.position = CGPoint(x: size.width / 2, y: size.height / 2)
        dusk.zPosition = -9
        addChild(dusk)
        addChild(MarblesStyle.pill(CGRect(x: 16, y: size.height - T.hudY - 18, width: 100, height: 36)))
        levelLabel.fontSize = 16
        levelLabel.fontColor = .white
        levelLabel.verticalAlignmentMode = .center
        levelLabel.position = CGPoint(x: 66, y: size.height - T.hudY)
        levelLabel.zPosition = 11
        addChild(levelLabel)
        for (index, tag) in modeTags.enumerated() {
            tag.position = CGPoint(x: 168 + CGFloat(index) * 92, y: size.height - T.hudY)
            addChild(tag)
        }
        for (index, button) in [undoButton, hintButton, restartButton].enumerated() {
            button.position = CGPoint(x: size.width / 2 + CGFloat(index - 1) * T.buttonGap, y: T.buttonY)
            addChild(button)
        }
        bar.zPosition = 12
        addChild(bar)
        layOut()
    }

    /// GameHostView's restart (never reached: the puzzle has no game over)
    /// starts the level over.
    override func restart() {
        session.restart()
        refresh(animated: false)
    }

    var trayRect: CGRect {
        let height = min(max(size.height * 0.27, T.trayHeight.lowerBound), T.trayHeight.upperBound)
        return CGRect(x: 16, y: T.trayBottom, width: size.width - 32, height: height)
    }

    var barY: CGFloat { trayRect.maxY + T.barHeight / 2 }

    /// Builds the board for the current mode and level from scratch.
    func layOut() {
        flatBoard?.removeFromParent()
        pyramid?.removeFromParent()
        tray?.removeFromParent()
        flatBoard = nil
        pyramid = nil
        isClearing = false
        selected = nil
        clearPreview()
        let level = session.level
        shapes = Dictionary(uniqueKeysWithValues: level.loose.map { ($0, Rules.normalized(Rules.shapes[$0])) })
        let top = size.height - T.boardTop
        switch mode {
        case .flat:
            let bottom = trayRect.maxY + T.barHeight
            let room = CGSize(width: size.width, height: top - bottom)
            let board = MarblesFlatBoard(room: room, board: level.board)
            board.position = CGPoint(x: size.width / 2, y: bottom + room.height / 2)
            addChild(board)
            flatBoard = board
        case .pyramid:
            let bottom = trayRect.maxY + T.barHeight
            let node = MarblesPyramidNode(size: CGSize(width: size.width, height: top - bottom), board: level.board)
            node.position = CGPoint(x: size.width / 2, y: (top + bottom) / 2)
            addChild(node)
            pyramid = node
        }
        let tray = MarblesTray(rect: trayRect, loose: level.loose)
        tray.zPosition = 4
        addChild(tray)
        self.tray = tray
        levelLabel.text = String(localized: "marbles.level \(level.number)")
        drawModeTags()
        refresh(animated: false)
    }

    func drawModeTags() {
        for (tag, line) in zip(modeTags, [Rules.Mode.flat, .pyramid]) {
            tag.removeAllChildren()
            let text = line == .flat ? String(localized: "marbles.mode.flat")
                : String(localized: "marbles.mode.pyramid")
            tag.addChild(MarblesStyle.tag(text, width: 86, height: 36, active: line == mode))
        }
    }

    /// Lines everything up with the session; a full board clears the level.
    func refresh(animated: Bool) {
        flatBoard?.sync(session, hiding: dragging?.piece)
        pyramid?.sync(session, animated: animated)
        tray?.sync(showing: session.tray.filter { $0 != dragging?.piece }, shapes: shapes, selected: selected)
        undoButton.alpha = session.canUndo ? 1 : 0.35
        restartButton.alpha = session.canRestart ? 1 : 0.35
        hintButton.alpha = session.isSolved ? 0.35 : 1
        drawBar()
        if session.isSolved { clearLevel() }
    }

    // MARK: - Moves

    @discardableResult
    func place(_ piece: Int, on cells: [Int]) -> Bool {
        guard session.place(piece, on: cells) else { return false }
        AudioManager.shared.play("sfx_marbles_place")
        Haptics.impact(.light)
        selected = nil
        clearPreview()
        refresh(animated: true)
        return true
    }

    func takeBack(_ piece: Int) {
        guard session.remove(piece) else { return }
        AudioManager.shared.play("sfx_marbles_turn")
        Haptics.impact(.light)
        clearPreview()
        refresh(animated: true)
    }

    func undo() {
        guard session.canUndo else { return }
        session.undo()
        clearPreview()
        refresh(animated: false)
    }

    func restartLevel() {
        guard session.canRestart else { return }
        session.restart()
        clearPreview()
        refresh(animated: false)
    }

    func showHint() {
        guard let hint = session.hint else { return }
        AudioManager.shared.play("sfx_marbles_turn")
        let middle = CGPoint(x: size.width / 2, y: trayRect.maxY + (size.height - T.boardTop - trayRect.maxY) / 2)
        switch hint {
        case let .place(piece, cells):
            selected = piece
            refresh(animated: false)
            tray?.nudge(piece)
            if mode == .flat {
                shapes[piece] = cells.map { session.level.board.cells[$0] }
                refresh(animated: false)
                flatBoard?.showGhost(piece, cells: cells, pulse: true)
            } else {
                candidates = [cells]
                choice = 0
                anchor = cells.min()
                showChoice()
            }
        case .remove(let piece):
            addChild(MarblesStyle.banner(String(localized: "marbles.remove"), at: middle, duration: 1.4))
            let cells = session.placed[piece] ?? []
            pyramid?.flash(cells)
            let blink = SKAction.sequence([.fadeAlpha(to: 0.25, duration: 0.18), .fadeIn(withDuration: 0.18)])
            flatBoard?.node(of: piece)?.run(.repeat(blink, count: 2))
        }
    }

    func switchMode(to line: Rules.Mode) {
        guard line != mode, !isClearing else { return }
        endDrag()
        mode = line
        save.mode = line.rawValue
        SaveStore().save(save, for: .marbles)
        if sessions[line] == nil {
            sessions[line] = Rules.Session(level: Rules.level(save.cleared(line) + 1, mode: line))
        }
        AudioManager.shared.play("sfx_marbles_turn")
        layOut()
    }

    private func clearLevel() {
        guard !isClearing else { return }
        isClearing = true
        let level = session.level.number
        save.clear(level, of: mode)
        SaveStore().save(save, for: .marbles)
        onRecord?(save.record)
        AudioManager.shared.play("sfx_marbles_clear")
        Haptics.notify(.success)
        selected = nil
        clearPreview()
        flatBoard?.celebrate()
        if let board = pyramid?.board, !board.isCalm { spinLeft = 2 * .pi }
        let middle = CGPoint(x: size.width / 2, y: trayRect.midY)
        addChild(MarblesStyle.banner(String(localized: "marbles.cleared"), at: middle, duration: T.clearDelay - 0.5))
        run(.sequence([.wait(forDuration: T.clearDelay), .run { [weak self] in
            guard let self else { return }
            sessions[mode] = Rules.Session(level: Rules.level(level + 1, mode: mode))
            layOut()
        }]))
    }

    // MARK: - Frame

    override func update(_ currentTime: TimeInterval) {
        let elapsed = lastUpdate > 0 ? min(currentTime - lastUpdate, 0.1) : 0
        lastUpdate = currentTime
        if let board = pyramid?.board {
            if spinLeft > 0 {
                let step = min(spinLeft, Float(elapsed) * 4)
                spinLeft -= step
                var view = board.view
                view.yaw += step
                board.setView(view)
            } else if isDemo, !isHeld {
                var view = board.view
                view.yaw += Float(elapsed) * T.demoOrbit
                board.setView(view)
            }
            board.update(elapsed: elapsed)
            pyramid?.follow()
        }
        checkLongPress(at: currentTime)
        guard isDemo, !isHeld, !isClearing, dragging == nil, currentTime >= nextDemoStep else { return }
        nextDemoStep = currentTime + T.demoStep
        demoStep()
    }

    private func demoStep() {
        guard let piece = session.level.loose.first(where: { session.placed[$0] == nil }),
              let cells = session.level.solution[piece] else { return }
        if mode == .pyramid, candidates != [cells] {
            selected = piece
            candidates = [cells]
            choice = 0
            anchor = cells.min()
            refresh(animated: false)
            showChoice()
            return
        }
        place(piece, on: cells)
    }
}

/// The pyramid's move being chosen, and the bar under it.
extension MarblesScene {
    func clearPreview() {
        candidates = []
        choice = 0
        anchor = nil
        pyramid?.preview(nil, cells: [], anchor: nil)
        flatBoard?.showGhost(nil)
        drawBar()
    }

    func showChoice() {
        guard let selected, candidates.indices.contains(choice) else { return clearPreview() }
        pyramid?.preview(selected, cells: candidates[choice], anchor: anchor)
        drawBar()
    }

    /// Flat: turn and flip for the chosen tray piece. Pyramid: cancel, next
    /// and place while a move is shown.
    func drawBar() {
        bar.removeAllChildren()
        if mode == .flat {
            let items = [(String(localized: "marbles.turn"), "turn"), (String(localized: "marbles.flip"), "flip")]
            for (index, (text, name)) in items.enumerated() {
                let tag = MarblesStyle.tag(text, width: 120, active: selected != nil)
                tag.name = name
                tag.position = CGPoint(x: size.width / 2 + (CGFloat(index) - 0.5) * 132, y: barY)
                bar.addChild(tag)
            }
            return
        }
        guard !candidates.isEmpty else { return }
        let next = String(localized: "marbles.next \(choice + 1) \(candidates.count)")
        let items: [(text: String, width: CGFloat, name: String)] = [
            (String(localized: "marbles.cancel"), 84, "cancel"),
            (next, 132, "next"),
            (String(localized: "marbles.place"), 100, "place")
        ]
        var x = size.width / 2 - (84 + 132 + 100 + 20) / 2
        for (text, width, name) in items {
            let tag = MarblesStyle.tag(text, width: width, active: name != "next" || candidates.count > 1)
            tag.name = name
            tag.position = CGPoint(x: x + width / 2, y: barY)
            bar.addChild(tag)
            x += width + 10
        }
    }
}
