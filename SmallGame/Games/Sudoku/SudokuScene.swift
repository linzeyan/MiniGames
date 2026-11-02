import SpriteKit

/// "Number Place" — sudoku as math-class homework: a printed worksheet
/// clipped to a board, clues in ink, answers in blue pencil, and the
/// teacher's red check when it's all right. Tap a square, tap a number. A
/// number that repeats in its row, column or box turns red; notes, erase,
/// undo and hints are always at hand. No timer and no losing; the levels
/// cleared are the record, and a level left half done is saved as it is.
final class SudokuScene: MiniGameScene {
    private enum T {
        static let pillWidth: CGFloat = 128
        static let pillHeight: CGFloat = 36
        static let hudInset: CGFloat = 16
        /// The board's cell is floor((width − 24) / 9): 41 pt on a 393 pt phone.
        static let boardMargin: CGFloat = 24
        /// The paper's edge past the grid, so the board keeps clear of the HUD.
        static let paperEdge: CGFloat = 14
        static let bottomMargin: CGFloat = 12
        static let keyLift: CGFloat = 8
        static let toolRadius: CGFloat = 25
        static let toolReach: CGFloat = 36
        static let toolSpacing: CGFloat = 82
        /// From the keys' top edge to the toolbar's centers, captions between.
        static let toolLift: CGFloat = 58
        static let demoInterval: TimeInterval = 0.3
        /// The demo leaves its deliberate clash on show this much longer.
        static let demoMistake: TimeInterval = 1.2
        static let demoAdvance: TimeInterval = 2.5
        /// The red check and the grade, before "tap to go on" shows.
        static let celebration: TimeInterval = 1.1
        /// One fill in this many is a deliberate clash in the demo.
        static let demoMistakeEvery = 9
        /// Blanks the demo pencils notes into before it fills anything.
        static let demoNoteCells = 3
    }

    private enum Tool: CaseIterable {
        case notes, erase, undo, hint

        var symbol: String {
            switch self {
            case .notes: "pencil"
            case .erase: "eraser"
            case .undo: "arrow.uturn.backward"
            case .hint: "lightbulb.fill"
            }
        }

        var caption: String {
            switch self {
            case .notes: String(localized: "sudoku.tool.notes")
            case .erase: String(localized: "sudoku.tool.erase")
            case .undo: String(localized: "sudoku.tool.undo")
            case .hint: String(localized: "sudoku.tool.hint")
            }
        }
    }

    private enum DemoStep {
        case note(cell: Int, digit: Int)
        case fill(cell: Int, digit: Int)
        case mistake(cell: Int, digit: Int)
        case undo
    }

    private var level: Int
    private var session: SudokuRules.Session
    private let saves = SaveStore()
    private var selected: Int?
    private var isNotesMode = false
    /// Solved: the red pen plays, then any tap deals the next level.
    private var isClearing = false
    private var awaitsNext = false
    private var board: SudokuBoardNode?
    private let keypad = SudokuKeypadNode()
    private var tools: [Tool: SKShapeNode] = [:]
    private let levelLabel = SKLabelNode(fontNamed: "Menlo-Bold")

    // Debug/automation hook: `simctl launch ... -sudoku.demo YES` pencils a
    // few notes, then fills the logic solver's order every 0.3 s, now and
    // then writing a clashing digit and undoing it — without touch input,
    // the only way to watch a level play out on a simulator.
    private let isDemo = UserDefaults.standard.bool(forKey: "sudoku.demo")
    private var nextDemoStep: TimeInterval = 0
    private var demoPlan: [DemoStep] = []

    /// Picks the saved level back up when it's the one being opened;
    /// otherwise deals `level` fresh.
    init(size: CGSize, level: Int) {
        self.level = level
        let saved = SaveStore().load(SudokuSave.self, for: .sudoku).session
        if let saved, saved.level == level, saved.isWellFormed {
            session = saved
        } else {
            session = SudokuRules.Session(level: level, puzzle: SudokuRules.puzzle(level: level))
        }
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The window's safe area: the HUD sits under the Dynamic Island on newer
    /// phones and at the very top on a home-button phone.
    private var insets: UIEdgeInsets {
        view?.window?.safeAreaInsets
            ?? (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow?.safeAreaInsets ?? .zero
    }

    private var hudY: CGFloat { size.height - max(insets.top, 12) - T.pillHeight / 2 }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.42, green: 0.3, blue: 0.2, alpha: 1)
        addBackdrop("bg_sudoku.jpg")
        let pill = SudokuStyle.pill(CGRect(x: T.hudInset, y: hudY - T.pillHeight / 2,
                                           width: T.pillWidth, height: T.pillHeight))
        levelLabel.fontSize = 17
        levelLabel.fontColor = .white
        levelLabel.verticalAlignmentMode = .center
        levelLabel.position = CGPoint(x: T.hudInset + T.pillWidth / 2, y: hudY)
        levelLabel.zPosition = 11
        addChild(pill)
        addChild(levelLabel)
        layOut()
        deal()
    }

    /// Keys along the bottom for the thumb, the toolbar above them, the
    /// sheet centered in the rest.
    private func layOut() {
        let keysY = max(insets.bottom, T.bottomMargin) + T.keyLift + SudokuKeypadNode.keySize.height / 2
        keypad.position = CGPoint(x: size.width / 2, y: keysY)
        keypad.zPosition = 10
        addChild(keypad)
        let toolY = keysY + SudokuKeypadNode.keySize.height / 2 + T.toolLift
        // One dark band behind the toolbar: the pen, ruler and eraser in the
        // desk art sit right there and swallow the white captions.
        let bandWidth = 3 * T.toolSpacing + 2 * T.toolRadius + 28
        let band = SKShapeNode(rect: CGRect(x: size.width / 2 - bandWidth / 2, y: toolY - T.toolRadius - 26,
                                            width: bandWidth, height: 2 * T.toolRadius + 34), cornerRadius: 18)
        band.fillColor = UIColor(white: 0, alpha: 0.35)
        band.strokeColor = .clear
        band.zPosition = 9
        addChild(band)
        for (index, tool) in Tool.allCases.enumerated() {
            let button = SudokuStyle.button(tool.symbol, caption: tool.caption, radius: T.toolRadius)
            button.position = CGPoint(x: size.width / 2 + (CGFloat(index) - 1.5) * T.toolSpacing, y: toolY)
            addChild(button)
            tools[tool] = button
        }
        let side = floor((size.width - T.boardMargin) / 9)
        let top = hudY - T.pillHeight / 2 - T.paperEdge
        let bottom = toolY + T.toolRadius + T.paperEdge
        let board = SudokuBoardNode(side: side)
        board.position = CGPoint(x: size.width / 2, y: ((top + bottom) / 2).rounded())
        board.zPosition = 2
        addChild(board)
        self.board = board
    }

    /// GameHostView's restart (never reached: the puzzle has no game over)
    /// deals the level again from scratch.
    override func restart() {
        session = SudokuRules.Session(level: level, puzzle: SudokuRules.puzzle(level: level))
        deal()
    }

    /// Shows `session` from its first blank, with nothing left over from the last level.
    private func deal() {
        removeAction(forKey: "clear")
        children.filter { $0.name == "banner" }.forEach { $0.removeFromParent() }
        isClearing = false
        awaitsNext = false
        demoPlan = []
        board?.newSheet()
        selected = (0..<81).first { session.digit(at: $0) == 0 }
        levelLabel.text = String(localized: "sudoku.level \(level)")
        refresh()
    }

    private func refresh() {
        board?.draw(session, selected: isClearing ? nil : selected)
        keypad.draw(isNotesMode: isNotesMode, complete: Set((1...9).filter { session.count(of: $0) >= 9 }))
        tools[.notes]?.fillColor = isNotesMode ? SudokuStyle.pencil : UIColor(white: 0, alpha: 0.4)
        tools[.undo]?.alpha = session.canUndo ? 1 : 0.4
        // A solved sheet takes no tools; the "tap for the next" banner sits in their place.
        for button in tools.values {
            button.isHidden = isClearing
        }
    }

    // MARK: - Moves

    private func press(_ digit: Int) {
        keypad.flash(digit)
        guard let cell = selected else { return }
        if isNotesMode {
            guard session.toggleNote(digit, at: cell) else { return }
            AudioManager.shared.play("sfx_tile", volume: 0.35)
        } else {
            guard session.enter(digit, at: cell) else { return }
            wrote(cell)
        }
        changed()
    }

    /// A digit went in: pencil tap, or the thud of a clash.
    private func wrote(_ cell: Int) {
        board?.pulse(cell)
        if session.conflicts.contains(cell) {
            AudioManager.shared.play("sfx_wrong")
            Haptics.notify(.warning)
        } else {
            AudioManager.shared.play("sfx_digit")
            Haptics.impact(.light)
        }
    }

    private func use(_ tool: Tool) {
        switch tool {
        case .notes:
            isNotesMode.toggle()
            AudioManager.shared.play("sfx_tile", volume: 0.35)
            refresh()
            return
        case .erase:
            guard let cell = selected, session.erase(at: cell) else { return }
            AudioManager.shared.play("sfx_tile", volume: 0.35)
        case .undo:
            guard let cell = session.undo() else { return }
            selected = cell
            AudioManager.shared.play("sfx_tile", volume: 0.35)
        case .hint:
            guard let cell = session.hintCell(preferring: selected) else { return }
            selected = cell
            session.hint(at: cell)
            wrote(cell)
        }
        changed()
    }

    /// After every move: redraw, then either the clear or a save, so a level
    /// left at any point — even by the app being killed — picks up there.
    private func changed() {
        refresh()
        if session.isSolved {
            clearLevel()
        } else {
            saves.save(SudokuSave(session: session), for: .sudoku)
        }
    }

    private func clearLevel() {
        isClearing = true
        saves.clear(for: .sudoku)
        onRecord?(level)
        refresh()
        AudioManager.shared.play("sfx_frenzy")
        Haptics.notify(.success)
        board?.celebrate()
        var steps: [SKAction] = [.wait(forDuration: T.celebration), .run { [weak self] in
            guard let self else { return }
            awaitsNext = true
            addChild(SudokuStyle.banner(String(localized: "sudoku.cleared"), at: bannerPoint))
        }]
        if isDemo {
            steps += [.wait(forDuration: T.demoAdvance), .run { [weak self] in self?.nextLevel() }]
        }
        run(.sequence(steps), withKey: "clear")
    }

    private func nextLevel() {
        level += 1
        session = SudokuRules.Session(level: level, puzzle: SudokuRules.puzzle(level: level))
        deal()
    }

    /// Over the toolbar, idle once the level is solved: the checked sheet
    /// stays in view.
    private var bannerPoint: CGPoint {
        CGPoint(x: size.width / 2, y: tools[.notes]?.position.y ?? size.height / 2)
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, let point = touches.first?.location(in: self), !isUnderPauseButton(point) else { return }
        if awaitsNext {
            nextLevel()
            return
        }
        guard !isClearing else { return }
        if let board, let cell = board.cell(at: convert(point, to: board)) {
            selected = cell
            refresh()
        } else if let digit = keypad.digit(at: convert(point, to: keypad)) {
            press(digit)
        } else if let tool = Tool.allCases.first(where: { tool in
            tools[tool].map { hypot(point.x - $0.position.x, point.y - $0.position.y) < T.toolReach } ?? false
        }) {
            use(tool)
        }
    }

    // MARK: - Demo

    override func update(_ currentTime: TimeInterval) {
        guard isDemo, !isHeld, !isClearing, currentTime >= nextDemoStep else { return }
        nextDemoStep = currentTime + T.demoInterval
        if demoPlan.isEmpty {
            demoPlan = makeDemoPlan()
        }
        guard !demoPlan.isEmpty else { return }
        switch demoPlan.removeFirst() {
        case let .note(cell, digit):
            isNotesMode = true
            selected = cell
            press(digit)
        case let .fill(cell, digit):
            isNotesMode = false
            selected = cell
            press(digit)
        case let .mistake(cell, digit):
            isNotesMode = false
            selected = cell
            press(digit)
            nextDemoStep += T.demoMistake
        case .undo:
            use(.undo)
        }
    }

    /// Notes in the last few blanks the solver reaches (so they stay on show
    /// while their row, column and box fill in and clear them), then every
    /// blank in solving order; every ninth fill is first a digit that clashes
    /// with a clue in its row, then an undo.
    private func makeDemoPlan() -> [DemoStep] {
        let order = SudokuRules.logicOrder(session.givens).filter { session.digit(at: $0) != session.solution[$0] }
        var plan: [DemoStep] = []
        let grid = session.grid
        for cell in order.suffix(T.demoNoteCells) where session.entries[cell] == 0 {
            let mask = SudokuRules.candidates(of: cell, in: grid) & ~session.notes[cell]
            plan += (1...9).filter { mask & SudokuRules.bit($0) != 0 }.map { .note(cell: cell, digit: $0) }
        }
        for (index, cell) in order.enumerated() {
            let answer = session.solution[cell]
            let row = SudokuRules.row(cell)
            if index % T.demoMistakeEvery == T.demoMistakeEvery / 2,
               let clash = (0..<9).map({ session.givens[row * 9 + $0] }).first(where: { $0 != 0 && $0 != answer }) {
                plan += [.mistake(cell: cell, digit: clash), .undo]
            }
            plan.append(.fill(cell: cell, digit: answer))
        }
        return plan
    }
}
