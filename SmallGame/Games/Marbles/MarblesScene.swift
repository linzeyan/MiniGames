import SceneKit
import SpriteKit

/// "Marble Pyramid" — glass marbles from the corner shop, glued into
/// strings. Fill the wooden tray, or stack them into a pyramid; more of the
/// strings are left to place after level 40.
/// Each level sets some strings down already; any way of filling the rest
/// clears it. No timer and no losing; flat, pyramid and triangle boards
/// each have their own line of levels for each way the marbles touch
/// (Settings: square or 60°), and the record is all the lines' sum.
final class MarblesScene: MiniGameScene {
    enum T {
        static let buttonY: CGFloat = 76
        static let buttonGap: CGFloat = 72
        static let buttonReach: CGFloat = 34
        static let hudY: CGFloat = 80
        static let tagX: CGFloat = 122
        static let tagPad: CGFloat = 8
        static let tagGap: CGFloat = 6
        static let tagFont: CGFloat = 16
        static let pauseClear: CGFloat = 66
        static let trayBottom: CGFloat = 114
        static let trayHeight: ClosedRange<CGFloat> = 180...280
        static let barHeight: CGFloat = 60
        static let boardTop: CGFloat = 112
        static let boardRoom: CGFloat = 300
        static let lift: CGFloat = 44
        static let dragStart: CGFloat = 10
        static let longPress: TimeInterval = 0.45
        static let clearDelay: TimeInterval = 2.2
        static let demoStep: TimeInterval = 0.8
        static let demoOrbit: Float = 0.3
    }

    typealias Rules = MarblesRules

    var save: MarblesSave
    let lattice = SettingsStore().marblesLattice
    var line: Rules.Line
    var sessions: [Rules.Line: Rules.Session] = [:]
    var session: Rules.Session {
        get { sessions[line] ?? Rules.Session(level: Rules.level(1, line: line, lattice: lattice)) }
        set { sessions[line] = newValue }
    }

    var isFlat: Bool { session.level.board.mode == .flat }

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
    let lineTags = Rules.Line.allCases.map { _ in SKNode() }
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
        // Debug/automation hooks: `-marbles.mode pyramid` opens that line,
        // `-marbles.level N` opens level N of it.
        let line = UserDefaults.standard.string(forKey: "marbles.mode").flatMap(Rules.Line.init) ?? save.lastLine
        save.mode = line.rawValue
        self.save = save
        self.line = line
        super.init(size: size)
        let pinned = UserDefaults.standard.integer(forKey: "marbles.level")
        let number = pinned > 0 ? pinned : save.cleared(line, lattice: lattice) + 1
        sessions[line] = Rules.Session(level: Rules.level(number, line: line, lattice: lattice))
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
        for tag in lineTags { addChild(tag) }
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

    /// The board keeps `T.boardRoom`; the tray takes the rest, within its bounds.
    static func trayRect(in size: CGSize) -> CGRect {
        let spare = size.height - T.boardTop - T.barHeight - T.trayBottom - T.boardRoom
        let height = min(max(spare, T.trayHeight.lowerBound), T.trayHeight.upperBound)
        return CGRect(x: 16, y: T.trayBottom, width: size.width - 32, height: height)
    }

    /// Between the bar over the tray and the HUD.
    static func boardRect(in size: CGSize) -> CGRect {
        let bottom = trayRect(in: size).maxY + T.barHeight
        return CGRect(x: 0, y: bottom, width: size.width, height: size.height - T.boardTop - bottom)
    }

    var trayRect: CGRect { Self.trayRect(in: size) }

    var barY: CGFloat { trayRect.maxY + T.barHeight / 2 }

    /// Builds the board for the current line and level from scratch.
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
        shapes = Dictionary(uniqueKeysWithValues: level.loose.map {
            ($0, Rules.normalized(Rules.shapes(lattice)[$0]))
        })
        let room = Self.boardRect(in: size)
        switch level.board.mode {
        case .flat:
            let board = MarblesFlatBoard(room: room.size, board: level.board)
            board.position = CGPoint(x: room.midX, y: room.midY)
            addChild(board)
            flatBoard = board
        case .pyramid:
            let node = MarblesPyramidNode(size: room.size, board: level.board)
            node.position = CGPoint(x: room.midX, y: room.midY)
            addChild(node)
            pyramid = node
        }
        let tray = MarblesTray(rect: trayRect, loose: level.loose, lattice: lattice)
        tray.zPosition = 4
        addChild(tray)
        self.tray = tray
        levelLabel.text = String(localized: "marbles.level \(level.number)")
        drawLineTags()
        refresh(animated: false)
    }

    func drawLineTags() {
        let texts = Rules.Line.allCases.map { shown in
            switch shown {
            case .flat: String(localized: "marbles.mode.flat")
            case .pyramid: String(localized: "marbles.mode.pyramid")
            case .triangle: String(localized: "marbles.mode.triangle")
            }
        }
        let widths = texts.map { MarblesStyle.textWidth($0, fontSize: T.tagFont) }
        let room = size.width - T.pauseClear - T.tagX - CGFloat(texts.count) * 2 * T.tagPad
            - CGFloat(texts.count - 1) * T.tagGap
        let scale = min(1, room / widths.reduce(0, +))
        var x = T.tagX
        for (index, (tag, shown)) in zip(lineTags, Rules.Line.allCases).enumerated() {
            let width = max(44, widths[index] * scale + 2 * T.tagPad)
            tag.removeAllChildren()
            tag.addChild(MarblesStyle.tag(texts[index], width: width, height: 36, fontSize: T.tagFont * scale,
                                          active: shown == line))
            tag.position = CGPoint(x: x + width / 2, y: size.height - T.hudY)
            x += width + T.tagGap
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
            if isFlat {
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

    func switchLine(to next: Rules.Line) {
        guard next != line, !isClearing else { return }
        endDrag()
        line = next
        save.mode = next.rawValue
        SaveStore().save(save, for: .marbles)
        if sessions[next] == nil {
            sessions[next] = Rules.Session(level: Rules.level(save.cleared(next, lattice: lattice) + 1, line: next,
                                                              lattice: lattice))
        }
        AudioManager.shared.play("sfx_marbles_turn")
        layOut()
    }

    private func clearLevel() {
        guard !isClearing else { return }
        isClearing = true
        let level = session.level.number
        save.clear(level, of: line, lattice: lattice)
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
        let next = Task.detached(priority: .userInitiated) { [line, lattice] in
            Rules.level(level + 1, line: line, lattice: lattice)
        }
        run(.sequence([.wait(forDuration: T.clearDelay), .run { [weak self] in
            Task { self?.open(await next.value) }
        }]))
    }

    private func open(_ level: Rules.Level) {
        session = Rules.Session(level: level)
        layOut()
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
        if !isFlat, candidates != [cells] {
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
