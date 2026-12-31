import SpriteKit

/// "Light the Lanterns" — a Mid-Autumn night in the alley. Flashlights shine
/// across the stone slabs; turn the mirrors and prisms already down, drag
/// more from the tray, until every lantern glows its own color. No timer and
/// no losing: undo and restart are always at hand, and progress — the levels
/// cleared — is saved as the game's best.
final class PrismScene: MiniGameScene {
    private enum T {
        static let buttonY: CGFloat = 76
        static let buttonOffset: CGFloat = 92
        static let buttonReach: CGFloat = 34
        static let hudTop: CGFloat = 116
        static let trayBottom: CGFloat = 120
        /// A dragged piece rides above the fingertip, where it can be seen.
        static let lift: CGFloat = 44
        static let dragStart: CGFloat = 10
        static let clearDelay: TimeInterval = 1.8
        static let demoStep: TimeInterval = 0.55
        static let needHold: TimeInterval = 2.6
    }

    private var level: Int
    private var dealt: PrismRules.Level
    private var session: PrismRules.Session
    private var board: PrismRules.Board { session.board }
    private var table: PrismBoardNode?
    private var lit: Set<Int> = []
    private var shortfall: PrismRules.Shortfall?
    private weak var needBanner: SKNode?

    private enum Grab {
        case tray(Int)
        case board(PrismRules.Cell)
    }

    private var grab: Grab?
    private var grabStart = CGPoint.zero
    private var dragging: PrismPieceNode?
    private var selectedSlot: Int?
    private var isClearing = false

    private let levelPlate = ChromePlate(fill: GameID.prism.plateColor)
    private let status = SKNode()
    private let undoButton = PrismStyle.button(.undo)
    private let hintButton = PrismStyle.button(.hint)
    private let restartButton = PrismStyle.button(.restart)

    // Debug/automation hook: `simctl launch ... -prism.demo YES` plays each
    // level's own solution — without touch input, the only way to watch the
    // alley light up on a simulator.
    private let isDemo = UserDefaults.standard.bool(forKey: "prism.demo")
    private var nextDemoStep: TimeInterval = 0
    private var demoIndex = 0

    init(size: CGSize, level: Int) {
        self.level = level
        dealt = Self.deal(level)
        session = PrismRules.Session(start: dealt.board)
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        backgroundColor = PrismStyle.night
        addBackdrop("bg_prism.jpg")
        let dusk = SKSpriteNode(color: UIColor(white: 0, alpha: 0.3), size: size)
        dusk.position = CGPoint(x: size.width / 2, y: size.height / 2)
        dusk.zPosition = -9
        addChild(dusk)
        levelPlate.position = CGPoint(x: 16, y: size.height - 80)
        levelPlate.zPosition = 11
        addChild(levelPlate)
        status.position = CGPoint(x: 152, y: size.height - 80)
        status.zPosition = 10
        addChild(status)
        undoButton.position = CGPoint(x: size.width / 2 - T.buttonOffset, y: T.buttonY)
        hintButton.position = CGPoint(x: size.width / 2, y: T.buttonY)
        restartButton.position = CGPoint(x: size.width / 2 + T.buttonOffset, y: T.buttonY)
        addChild(undoButton)
        addChild(hintButton)
        addChild(restartButton)
        layOut()
    }

    override var levelPlace: LevelPlace? { LevelPlace(line: LevelLine(game: .prism), level: level) }

    override func open(level: Int) {
        removeAction(forKey: "next")
        self.level = level
        dealt = Self.deal(level)
        session = PrismRules.Session(start: dealt.board)
        layOut()
    }

    /// GameHostView's restart (never reached: the puzzle has no game over)
    /// replays the level from scratch.
    override func restart() {
        session = PrismRules.Session(start: dealt.board)
        layOut()
    }

    private func layOut() {
        table?.removeFromParent()
        let table = PrismBoardNode(board: board, size: size, floor: T.trayBottom, ceiling: size.height - T.hudTop)
        addChild(table)
        self.table = table
        lit = []
        shortfall = nil
        needBanner?.removeFromParent()
        selectedSlot = nil
        isClearing = false
        demoIndex = 0
        levelPlate.text = String(localized: "prism.level \(level)")
        status.position.x = 16 + levelPlate.size.width + 8
        refresh(animated: false)
    }

    /// Lines the pieces up with the session and draws its light; a lantern
    /// that just lit chimes, and a board all lit clears the level.
    private func refresh(animated: Bool) {
        guard let table else { return }
        table.sync(board, selected: selectedSlot, animated: animated)
        undoButton.alpha = session.canUndo ? 1 : 0.35
        restartButton.alpha = session.canRestart ? 1 : 0.35
        let trace = paint(board)
        let nowLit = Set(board.lanterns.filter { trace.received[$0.index] == $0.target }.map(\.index))
        let solved = PrismRules.isSolved(board, trace)
        if animated, !solved, !nowLit.subtracting(lit).isEmpty {
            AudioManager.shared.play("sfx_prism_lit")
            Haptics.impact(.medium)
        }
        lit = nowLit
        showNeeds(PrismRules.lanternsLit(board, trace) ? PrismRules.shortfall(board, trace) : nil)
        if solved { clearLevel() }
    }

    /// Lanterns lit but the level not cleared: say what's missing once,
    /// and keep ringing the pieces it's about.
    private func showNeeds(_ now: PrismRules.Shortfall?) {
        guard let table else { return }
        table.showNeeds(now, on: board)
        defer { shortfall = now }
        guard let now else {
            needBanner?.removeFromParent()
            return
        }
        switch (shortfall, now) {
        case (.trayLeft, .trayLeft), (.dark, .dark): return
        default: break
        }
        let text = now == .trayLeft ? String(localized: "prism.needs.tray") : String(localized: "prism.needs.light")
        say(text, at: table.middle)
        Haptics.notify(.warning)
    }

    @discardableResult
    private func paint(_ board: PrismRules.Board) -> PrismRules.Trace {
        let trace = table?.paint(board) ?? PrismRules.trace(board)
        status.removeAllChildren()
        status.addChild(PrismStyle.status(board.lanterns.map { ($0.target, trace.received[$0.index] == $0.target) }))
        return trace
    }

    // MARK: - Moves

    @discardableResult
    private func commit(_ move: PrismRules.Move) -> Bool {
        guard session.apply(move) else { return false }
        if case .rotate = move {
            AudioManager.shared.play("sfx_prism_turn")
        } else {
            AudioManager.shared.play("sfx_prism_place")
        }
        Haptics.impact(.light)
        if case .place = move { selectedSlot = nil }
        refresh(animated: true)
        return true
    }

    private func clearLevel() {
        guard !isClearing, let table else { return }
        isClearing = true
        onRecord?(markCleared())
        AudioManager.shared.play("sfx_prism_clear")
        table.celebrate(board)
        Haptics.notify(.success)
        addChild(PrismStyle.banner(String(localized: "prism.cleared"), at: table.middle, duration: T.clearDelay - 0.4))
        run(.sequence([.wait(forDuration: T.clearDelay), .run { [weak self] in
            guard let self else { return }
            open(level: upNext)
        }]), withKey: "next")
    }

    // Debug/automation hook: `-prism.spare YES` adds a mirror the solution
    // doesn't need and, in the demo, sets it down in the dark once the
    // lanterns are lit — the only way to see the "still missing" cues
    // without touch input.
    private static func deal(_ level: Int) -> PrismRules.Level {
        let dealt = PrismRules.level(level)
        guard UserDefaults.standard.bool(forKey: "prism.spare"), dealt.board.mustUseAll else { return dealt }
        var board = dealt.board
        board.tray.append(PrismRules.Piece(kind: .mirror))
        let solved = PrismRules.replay(dealt.solution, on: board)
        let lit = PrismRules.trace(solved).crossings
        guard let dark = solved.cells.indices.first(where: { solved.cells[$0] == nil && lit[$0] == 0 }) else {
            return dealt
        }
        let spare = PrismRules.Move.place(slot: board.tray.count - 1, at: board.cell(dark))
        return PrismRules.Level(board: board, solution: dealt.solution + [spare])
    }

    private func undo() {
        guard session.canUndo else { return }
        session.undo()
        selectedSlot = nil
        refresh(animated: true)
    }

    private func restartLevel() {
        guard session.canRestart else { return }
        session.restart()
        selectedSlot = nil
        refresh(animated: true)
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, !isClearing, dragging == nil, let table, let point = touches.first?.location(in: self),
              !isUnderPauseButton(point) else { return }
        grab = nil
        grabStart = point
        table.showHint(at: nil)
        if hypot(point.x - undoButton.position.x, point.y - undoButton.position.y) < T.buttonReach {
            press(undoButton)
            undo()
        } else if hypot(point.x - hintButton.position.x, point.y - hintButton.position.y) < T.buttonReach {
            press(hintButton)
            showHint()
        } else if hypot(point.x - restartButton.position.x, point.y - restartButton.position.y) < T.buttonReach {
            press(restartButton)
            restartLevel()
        } else if let slot = table.slot(at: point), board.tray[slot] != nil {
            grab = .tray(slot)
        } else if let cell = table.cell(at: point) {
            touchBoard(cell)
        } else if selectedSlot != nil {
            selectedSlot = nil
            refresh(animated: false)
        }
    }

    /// Fixed pieces answer at once; a placed piece waits to see whether the
    /// finger drags it away or lets go (a tap turns it).
    private func touchBoard(_ cell: PrismRules.Cell) {
        guard let piece = board[cell] else {
            if let selectedSlot { commit(.place(slot: selectedSlot, at: cell)) }
            return
        }
        if !piece.isFixed {
            grab = .board(cell)
        } else if !commit(.rotate(cell)) {
            table?.pieces[board.index(cell)]?.shake()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let grab, let table, let point = touches.first?.location(in: self) else { return }
        if dragging == nil {
            guard hypot(point.x - grabStart.x, point.y - grabStart.y) > T.dragStart else { return }
            startDrag(grab)
        }
        guard let dragging else { return }
        dragging.position = CGPoint(x: point.x, y: point.y + T.lift)
        let target = table.cell(at: dragging.position)
        table.showHover(target.flatMap { board[$0] == nil ? $0 : nil })
        let move = move(for: grab, onto: target)
        paint(move.flatMap { PrismRules.apply($0, to: board) } ?? lifted(grab))
    }

    private func startDrag(_ grab: Grab) {
        guard let table else { return }
        let source = switch grab {
        case .tray(let slot): table.trayPieces[slot]
        case .board(let cell): table.pieces[board.index(cell)]
        }
        guard let source else { return }
        let node = PrismPieceNode(piece: source.piece, side: table.cell)
        node.setTurn(source.turn, animated: false)
        node.zPosition = 30
        node.setScale(1.1)
        node.alpha = 0.92
        addChild(node)
        dragging = node
        selectedSlot = nil
        table.sync(board, selected: nil, animated: false)
        source.alpha = 0.25
        Haptics.impact(.light)
    }

    /// The board with the dragged piece in the air: off the board, if it came from there.
    private func lifted(_ grab: Grab) -> PrismRules.Board {
        guard case .board(let cell) = grab else { return board }
        return PrismRules.apply(.takeBack(cell), to: board) ?? board
    }

    /// What letting go over `target` does: lands on an empty square, or —
    /// off the board — goes back to the tray.
    private func move(for grab: Grab, onto target: PrismRules.Cell?) -> PrismRules.Move? {
        switch grab {
        case .tray(let slot):
            guard let target, board[target] == nil else { return nil }
            return .place(slot: slot, at: target)
        case .board(let cell):
            guard let target else { return .takeBack(cell) }
            return target == cell || board[target] != nil ? nil : .move(from: cell, to: target)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        defer { grab = nil }
        guard let grab else { return }
        guard let dragging else {
            switch grab {
            case .tray(let slot):
                selectedSlot = selectedSlot == slot ? nil : slot
                refresh(animated: false)
            case .board(let cell):
                commit(.rotate(cell))
            }
            return
        }
        let target = table?.cell(at: dragging.position)
        endDrag()
        if let move = move(for: grab, onto: target), commit(move) { return }
        refresh(animated: false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        grab = nil
        endDrag()
        refresh(animated: false)
    }

    private func endDrag() {
        dragging?.removeFromParent()
        dragging = nil
        table?.showHover(nil)
    }

    override func update(_ currentTime: TimeInterval) {
        guard isDemo, !isHeld, !isClearing, dragging == nil, currentTime >= nextDemoStep else { return }
        guard demoIndex < dealt.solution.count else { return }
        commit(dealt.solution[demoIndex])
        nextDemoStep = currentTime + (shortfall == nil ? T.demoStep : T.needHold)
        demoIndex += 1
    }
}

private extension PrismScene {
    func showHint() {
        guard let table, let hint = PrismRules.hint(for: dealt, on: board) else { return }
        let (cell, text) = switch hint {
        case let .place(_, cell): (cell, String(localized: "prism.hint.place"))
        case let .turn(cell): (cell, String(localized: "prism.hint.turn"))
        case let .takeBack(cell): (cell, String(localized: "prism.hint.back"))
        }
        selectedSlot = if case let .place(slot, _) = hint { slot } else { nil }
        refresh(animated: false)
        table.showHint(at: cell)
        // On the half of the board the ring isn't on.
        let away: CGFloat = table.point(cell).y > table.middle.y ? -1.5 : 1.5
        say(text, at: CGPoint(x: table.middle.x, y: table.middle.y + away * table.cell))
        Haptics.impact(.light)
    }

    func say(_ text: String, at point: CGPoint) {
        needBanner?.removeFromParent()
        let banner = PrismStyle.banner(text, at: point, duration: T.needHold)
        addChild(banner)
        needBanner = banner
    }

    func press(_ button: SKNode) {
        button.run(.sequence([.scale(to: 0.96, duration: 0.06), .scale(to: 1, duration: 0.1)]))
    }
}
