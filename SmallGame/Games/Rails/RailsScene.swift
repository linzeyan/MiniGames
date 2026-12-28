import SceneKit
import SpriteKit

/// "Coaster Builder" — a children's park coaster built from track blocks:
/// over the top, up the side, upside down underneath. Some blocks are
/// missing; set the ones in the tray back so the car goes round past every
/// station and home to the platform. No timer and no losing; the record is
/// levels cleared.
final class RailsScene: MiniGameScene {
    enum T {
        static let buttonY: CGFloat = 76
        static let buttonGap: CGFloat = 116
        static let buttonReach: CGFloat = 32
        static let hudY: CGFloat = 80
        static let trayBottom: CGFloat = 122
        static let trayHeight: CGFloat = 104
        static let barHeight: CGFloat = 60
        static let boardTop: CGFloat = 112
        static let goSize = CGSize(width: 148, height: 56)
        static let clearDelay: TimeInterval = 2.6
        static let demoStep: TimeInterval = 0.8
        static let demoOrbit: Float = 0.25
    }

    typealias Rules = RailsRules

    var level: Int
    var session: Rules.Session
    var selected: Rules.Kind?
    var boardNode: RailsBoardNode?

    /// The move being chosen: every way the selected kind joins the track in
    /// the tapped cell, and which one is shown.
    var candidates: [Rules.Piece] = []
    var choice = 0

    var isOrbiting = false
    var isClearing = false
    var spinLeft: Float = 0
    /// Where a hint is turning the view to, until it gets there or a finger takes over.
    var aimView: Board3D.View?
    var lastUpdate: TimeInterval = 0
    var passed: Set<Rules.Cell> = []
    var ride: Rules.Run?

    let levelLabel = ChromePlate(icon: .flag, fill: GameID.rails.plateColor, height: 40, fontSize: 18)
    let stationLabel = ChromePlate(icon: .star, fill: GameID.rails.plateColor, height: 40, fontSize: 18)
    let undoButton = Chrome.roundButton(.undo, fill: GameID.rails.plateColor)
    let restartButton = Chrome.roundButton(.restart, fill: GameID.rails.plateColor)
    let hintButton = Chrome.roundButton(.hint, fill: GameID.rails.plateColor, diameter: 44)
    let goButton = SKNode()
    let tray = SKNode()
    var ticketRects: [Rules.Kind: CGRect] = [:]
    let bar = SKNode()

    // Debug/automation hook: `simctl launch ... -rails.demo YES` puts each
    // missing block back — choosing it, previewing it, setting it down —
    // then sends the car round, with the view slowly turning.
    let isDemo = UserDefaults.standard.bool(forKey: "rails.demo")
    var nextDemoStep: TimeInterval = 0
    var demoTried = false
    // Debug/automation hook: `-rails.view yaw,pitch[,zoom]` (degrees; zoom
    // above 1 comes closer) sets every level's view and stops the demo turning it.
    let pinnedView = UserDefaults.standard.string(forKey: "rails.view")?.split(separator: ",").compactMap { Float($0) }

    init(size: CGSize, level: Int) {
        self.level = max(1, level)
        session = Rules.Session(level: Rules.level(max(1, level)))
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        view.isMultipleTouchEnabled = true
        backgroundColor = RailsStyle.sky
        addBackdrop("bg_rails.jpg")
        levelLabel.position = CGPoint(x: 16, y: size.height - T.hudY)
        levelLabel.zPosition = 11
        addChild(levelLabel)
        stationLabel.zPosition = 11
        addChild(stationLabel)
        undoButton.position = CGPoint(x: size.width / 2 - T.buttonGap, y: T.buttonY)
        restartButton.position = CGPoint(x: size.width / 2 + T.buttonGap, y: T.buttonY)
        goButton.position = CGPoint(x: size.width / 2, y: T.buttonY)
        [undoButton, restartButton, goButton, hintButton].forEach(addChild)
        tray.zPosition = 4
        addChild(tray)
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
        CGRect(x: 12, y: T.trayBottom, width: size.width - 24, height: T.trayHeight)
    }

    var barY: CGFloat { trayRect.maxY + T.barHeight / 2 }

    /// Builds the board for the current level from scratch.
    func layOut() {
        boardNode?.removeFromParent()
        isClearing = false
        selected = nil
        candidates = []
        let top = size.height - T.boardTop
        let bottom = trayRect.maxY + T.barHeight
        let node = RailsBoardNode(size: CGSize(width: size.width, height: top - bottom), level: session.level)
        node.position = CGPoint(x: size.width / 2, y: (top + bottom) / 2)
        node.onBlock = { [weak self] block in self?.carReached(block) }
        if let pin = pinnedView, pin.count >= 2 {
            node.board.setView(Board3D.View(yaw: pin[0] * .pi / 180, pitch: pin[1] * .pi / 180,
                                            distance: node.board.view.distance / max(pin.count > 2 ? pin[2] : 1, 0.1)))
        }
        addChild(node)
        boardNode = node
        node.park(session.level)
        levelLabel.text = "\(session.level.number)"
        layOutHUD()
        passed = []
        demoTried = false
        refresh(animated: false)
    }

    var isRiding: Bool { boardNode?.isRiding ?? false }

    /// Lines everything up with the session.
    func refresh(animated: Bool) {
        let spots = isRiding ? [] : session.spots
        boardNode?.sync(session, spots: spots, animated: animated)
        if let selected, session.tray[selected] == nil { self.selected = nil }
        drawTray()
        undoButton.alpha = session.canUndo && !isRiding ? 1 : 0.35
        restartButton.alpha = session.canRestart && !isRiding ? 1 : 0.35
        hintButton.alpha = isRiding ? 0.35 : 1
        goButton.removeAllChildren()
        goButton.addChild(RailsHUD.goButton(width: T.goSize.width, height: T.goSize.height, enabled: !isRiding))
        drawStations()
        drawBar()
    }

    func drawStations() {
        let total = session.level.stations.count
        stationLabel.text = "\(passed.count)/\(total)"
        layOutHUD()
    }

    /// The level plate, the station plate and the hint bulb in a row.
    func layOutHUD() {
        stationLabel.position = CGPoint(x: levelLabel.position.x + levelLabel.size.width + 10, y: levelLabel.position.y)
        hintButton.position = CGPoint(x: stationLabel.position.x + stationLabel.size.width + 10 + 22,
                                      y: levelLabel.position.y)
    }

    /// One message at a time: a new banner replaces any still showing.
    func say(_ text: String, at position: CGPoint, duration: TimeInterval, fill: UIColor = GameID.rails.plateColor) {
        children.filter { $0.name == "banner" }.forEach { $0.removeFromParent() }
        let banner = Chrome.banner(text, fill: fill, at: position, duration: duration)
        banner.name = "banner"
        addChild(banner)
    }

    /// One ticket per kind still in the tray, in a row.
    func drawTray() {
        tray.removeAllChildren()
        ticketRects = [:]
        let left = session.tray
        let kinds = Rules.Kind.allCases.filter { left[$0] != nil }
        guard !kinds.isEmpty else {
            let label = Chrome.label(String(localized: "rails.trayEmpty"), font: Chrome.textFont(size: 16))
            let plate = Chrome.plateNode(size: CGSize(width: label.frame.width + 36, height: 40),
                                         fill: GameID.rails.plateColor)
            plate.position = CGPoint(x: trayRect.midX, y: trayRect.midY)
            label.zPosition = 1
            plate.addChild(label)
            tray.addChild(plate)
            return
        }
        let gap: CGFloat = 8
        let width = min(96, (trayRect.width - gap * CGFloat(kinds.count - 1)) / CGFloat(kinds.count))
        let total = width * CGFloat(kinds.count) + gap * CGFloat(kinds.count - 1)
        for (order, kind) in kinds.enumerated() {
            let rect = CGRect(x: trayRect.midX - total / 2 + CGFloat(order) * (width + gap), y: trayRect.minY,
                              width: width, height: trayRect.height)
            let ticket = RailsHUD.ticket(kind, count: left[kind] ?? 0, size: rect.size, selected: kind == selected)
            ticket.position = CGPoint(x: rect.midX, y: rect.midY + (kind == selected ? 4 : 0))
            tray.addChild(ticket)
            ticketRects[kind] = rect
        }
    }

    // MARK: - Moves

    func place(_ piece: Rules.Piece) {
        guard session.place(piece) else { return }
        AudioManager.shared.play("sfx_rails_place")
        Haptics.impact(.light)
        resetCar()
        clearPreview()
        refresh(animated: true)
    }

    func takeBack(_ cell: Rules.Cell) {
        guard session.remove(at: cell) else { return }
        AudioManager.shared.play("sfx_rails_turn")
        Haptics.impact(.light)
        resetCar()
        clearPreview()
        refresh(animated: true)
    }

    func undo() {
        guard session.canUndo, !isRiding else { return }
        session.undo()
        resetCar()
        clearPreview()
        refresh(animated: false)
    }

    func restartLevel() {
        guard session.canRestart, !isRiding else { return }
        session.restart()
        resetCar()
        clearPreview()
        refresh(animated: false)
    }

    /// The car back on the platform after a ride that didn't make it.
    func resetCar() {
        guard !passed.isEmpty || boardNode?.isRiding == true else { return }
        passed = []
        boardNode?.park(session.level)
    }

    /// Sends the car round the track as it stands.
    func go() {
        guard !isRiding, !isClearing, let boardNode else { return }
        clearPreview()
        selected = nil
        passed = []
        let run = session.run
        ride = run
        AudioManager.shared.play("sfx_rails_go")
        Haptics.impact(.medium)
        boardNode.start(run, calm: boardNode.board.isCalm) { [weak self] in self?.arrived(run) }
        refresh(animated: false)
    }

    func carReached(_ block: Int) {
        guard let run = ride, run.steps.indices.contains(block) else { return }
        let cell = run.steps[block].piece.cell
        guard session.level.stations.contains(where: { $0.cell == cell }), passed.insert(cell).inserted else { return }
        Haptics.impact(.light)
        drawStations()
    }

    private func arrived(_ run: Rules.Run) {
        for step in run.steps where session.level.stations.contains(where: { $0.cell == step.piece.cell }) {
            passed.insert(step.piece.cell)
        }
        refresh(animated: false)
        let middle = CGPoint(x: size.width / 2, y: size.height - T.boardTop - 40)
        switch run.outcome {
        case .cleared:
            clearLevel()
        case .derailed, .looped:
            AudioManager.shared.play("sfx_rails_derail")
            Haptics.notify(.error)
            say(String(localized: "rails.derailed"), at: middle, duration: 1.8, fill: RailsStyle.awning)
        case .missed(let cells):
            AudioManager.shared.play("sfx_rails_derail")
            say(String(localized: "rails.missed \(cells.count)"), at: middle, duration: 1.8, fill: RailsStyle.awning)
        }
    }

    private func clearLevel() {
        guard !isClearing else { return }
        isClearing = true
        onRecord?(level)
        AudioManager.shared.play("sfx_rails_clear")
        Haptics.notify(.success)
        if let board = boardNode?.board, !board.isCalm {
            spinLeft = 2 * .pi
            addChild(RailsHUD.confetti(in: size))
        }
        say(String(localized: "rails.cleared"), at: CGPoint(x: size.width / 2, y: size.height - T.boardTop - 40),
            duration: T.clearDelay - 0.5, fill: RailsStyle.mint)
        let next = Task.detached(priority: .userInitiated) { [level] in Rules.level(level + 1) }
        run(.sequence([.wait(forDuration: T.clearDelay), .run { [weak self] in
            Task { self?.open(await next.value) }
        }]))
    }

    // MARK: - Frame

    override func update(_ currentTime: TimeInterval) {
        let elapsed = lastUpdate > 0 ? min(currentTime - lastUpdate, 0.1) : 0
        lastUpdate = currentTime
        guard let boardNode else { return }
        let board = boardNode.board
        if spinLeft > 0 {
            let step = min(spinLeft, Float(elapsed) * 3)
            spinLeft -= step
            var view = board.view
            view.yaw += step
            board.setView(view)
        } else if let target = aimView {
            var view = board.view
            let turn = remainder(target.yaw - view.yaw, 2 * .pi)
            let rate = min(1, Float(elapsed) * 6)
            view.yaw += turn * rate
            view.pitch += (target.pitch - view.pitch) * rate
            board.setView(view)
            if abs(turn) < 0.01, abs(target.pitch - view.pitch) < 0.01 { aimView = nil }
        } else if isDemo, !isHeld, pinnedView == nil {
            var view = board.view
            view.yaw += Float(elapsed) * T.demoOrbit
            board.setView(view)
        }
        board.update(elapsed: elapsed)
        if !isHeld { boardNode.update(elapsed: elapsed) }
        boardNode.follow()
        guard isDemo, !isHeld, !isClearing, !isRiding, currentTime >= nextDemoStep else { return }
        nextDemoStep = currentTime + T.demoStep
        demoStep()
    }

    /// The demo first sends the car off the broken track, then mends it.
    private func demoStep() {
        let level = session.level
        if !demoTried {
            demoTried = true
            return go()
        }
        guard let hole = level.loop.first(where: { level.holes.contains($0) && session.placed[$0.cell] == nil }) else {
            if passed.isEmpty { go() }
            return
        }
        if candidates != [hole] {
            selected = hole.kind
            candidates = [hole]
            choice = 0
            refresh(animated: false)
            showChoice()
            return
        }
        place(hole)
    }
}

/// The move being chosen, and the bar above the tray.
extension RailsScene {
    func clearPreview() {
        candidates = []
        choice = 0
        boardNode?.preview(nil)
        drawBar()
    }

    func showChoice() {
        guard candidates.indices.contains(choice) else { return clearPreview() }
        let piece = candidates[choice]
        boardNode?.preview(piece, at: session.spot(for: piece))
        drawBar()
    }

    /// Cancel, turn and place while a move is shown.
    func drawBar() {
        bar.removeAllChildren()
        guard !candidates.isEmpty else { return }
        let turn = String(localized: "rails.turn \(choice + 1) \(candidates.count)")
        let items: [(text: String, width: CGFloat, name: String)] = [
            (String(localized: "rails.cancel"), 84, "cancel"),
            (turn, 132, "turn"),
            (String(localized: "rails.place"), 100, "place")
        ]
        var x = size.width / 2 - (84 + 132 + 100 + 20) / 2
        for (text, width, name) in items {
            let tag = RailsHUD.tag(text, width: width, active: name != "turn" || candidates.count > 1,
                                   primary: name == "place")
            tag.name = name
            tag.position = CGPoint(x: x + width / 2, y: barY)
            bar.addChild(tag)
            x += width + 10
        }
    }
}
