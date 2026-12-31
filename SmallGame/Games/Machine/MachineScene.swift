import SpriteKit
import UIKit

/// "Chain Reaction": a shelf in the science room. Set the parts from the
/// tray on the pegboard, press Start, and the balls set each other off all
/// the way to the beaker. No timer and no losing; the record is levels cleared.
final class MachineScene: MiniGameScene {
    enum T {
        static let goY: CGFloat = 76
        static let goSize = CGSize(width: 176, height: 56)
        static let trayBottom: CGFloat = 116
        static let trayHeight: CGFloat = 88
        static let hudY: CGFloat = 80
        static let boardTop: CGFloat = 116
        static let lift: CGFloat = 56
        static let clearDelay: TimeInterval = 2.4
        static let introTime: TimeInterval = 6
        static let demoStep: TimeInterval = 0.7
    }

    typealias Rules = MachineRules
    typealias Style = MachineStyle

    var level: Int
    var session: Rules.Session
    var board: MachineBoardNode?
    var tray: MachineTrayNode?
    var selected: Rules.Kind?
    var world: Rules.World?
    var isRunning = false
    var isClearing = false
    var clock = 0.0
    var lastUpdate: TimeInterval = 0
    var lastBump = 0.0
    var paths: [[CGPoint]] = []
    var touch: TouchState?
    var nextLevel: Rules.Level?
    var waitingForNext = false
    var making: Task<Void, Never>?

    let levelLabel = MachineHUD.levelPlate()
    let hintButton = MachineHUD.hintButton()
    let goButton = SKNode()
    let ghostLayer = SKNode()

    // Debug/automation hook: `-machine.demo YES` sets each missing part
    // where it goes, carried over from the tray, then presses Start.
    let isDemo = UserDefaults.standard.bool(forKey: "machine.demo")
    var nextDemoStep: TimeInterval = 0
    var isDemoCarrying = false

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
        backgroundColor = Style.desk
        addBackdrop("bg_machine.jpg")
        levelLabel.position = CGPoint(x: 16, y: size.height - T.hudY)
        addChild(levelLabel)
        hintButton.position = CGPoint(x: 166, y: size.height - T.hudY)
        addChild(hintButton)
        goButton.position = CGPoint(x: size.width / 2, y: T.goY)
        addChild(goButton)
        let tray = MachineTrayNode(rect: CGRect(x: 12, y: T.trayBottom, width: size.width - 24,
                                                height: T.trayHeight))
        addChild(tray)
        self.tray = tray
        ghostLayer.zPosition = 20
        addChild(ghostLayer)
        layOut()
    }

    override var levelPlace: LevelPlace? { LevelPlace(line: LevelLine(game: .machine), level: level) }

    override func open(level: Int) {
        removeAction(forKey: "next")
        making?.cancel()
        nextLevel = nil
        waitingForNext = false
        self.level = level
        session = Rules.Session(level: Rules.level(level))
        layOut()
    }

    override func restart() {
        guard !isClearing else { return }
        session = Rules.Session(level: session.level)
        stopRun()
        refresh()
    }

    var boardArea: CGRect {
        let bottom = T.trayBottom + T.trayHeight + 18
        return CGRect(x: 0, y: bottom, width: size.width, height: size.height - T.boardTop - bottom)
    }

    func layOut() {
        board?.removeFromParent()
        let area = boardArea
        let cell = floor(min((area.width - 40) / CGFloat(Rules.columns), area.height / CGFloat(Rules.rows)))
        let node = MachineBoardNode(cell: cell)
        node.position = CGPoint(x: ((area.width - node.gridSize.width) / 2).rounded(),
                                y: (area.minY + (area.height - node.gridSize.height) / 2).rounded())
        addChild(node)
        board = node
        isClearing = false
        selected = nil
        paths = []
        stopRun()
        levelLabel.text = String(localized: "machine.level \(level)")
        hintButton.position.x = 16 + levelLabel.size.width + 12 + 23
        refresh()
        nextDemoStep = 0
        if let kind = session.level.introduces { showIntro(kind) }
    }

    func refresh() {
        board?.show(session, hiding: touch?.carried)
        if let selected, !session.tray.contains(selected) { self.selected = nil }
        tray?.show(session.tray, selected: selected)
        goButton.removeAllChildren()
        goButton.addChild(MachineHUD.goButton(size: T.goSize, running: isRunning))
        goButton.alpha = 1
        hintButton.alpha = isRunning ? 0.4 : 1
    }

    var bannerSpot: CGPoint {
        CGPoint(x: size.width / 2, y: (board?.position.y ?? 0) + (board?.gridSize.height ?? 0) - 34)
    }

    func say(_ text: String, duration: TimeInterval = 1.8, fill: UIColor = MachineHUD.plateFill,
             at spot: CGPoint? = nil) {
        children.filter { $0.name == "banner" }.forEach { $0.removeFromParent() }
        addChild(MachineHUD.banner(text, at: spot ?? bannerSpot, duration: duration, fill: fill))
    }

    /// Over the beaker the ball fell into, kept on screen.
    var beakerSpot: CGPoint? {
        guard let board, let beaker = board.parts.first(where: { $0.piece.kind == .beaker }) else { return nil }
        let x = board.position.x + beaker.position.x + board.cell / 2
        let y = board.position.y + beaker.position.y + board.cell * 2
        return CGPoint(x: min(max(x, 110), size.width - 110), y: y)
    }

    func showIntro(_ kind: Rules.Kind) {
        guard let board else { return }
        let card = MachineHUD.introCard(kind, width: min(size.width - 32, 360), cell: board.cell)
        card.position = CGPoint(x: size.width / 2, y: board.position.y + board.gridSize.height - 70)
        card.alpha = 0
        addChild(card)
        card.run(.sequence([.fadeIn(withDuration: 0.2), .wait(forDuration: T.introTime),
                            .fadeOut(withDuration: 0.25), .removeFromParent()]))
    }

    func dismissIntro() -> Bool {
        guard let card = childNode(withName: "intro"), card.action(forKey: "out") == nil else { return false }
        card.removeAllActions()
        card.run(.sequence([.fadeOut(withDuration: 0.15), .removeFromParent()]), withKey: "out")
        return true
    }

    // MARK: - Running

    func go() {
        guard !isRunning, !isClearing, let board else { return }
        if world != nil { stopRun() }
        world = session.world()
        isRunning = true
        clock = 0
        paths = []
        board.clearTrail()
        board.outline(nil, fits: true)
        AudioManager.shared.play("sfx_machine_go")
        Haptics.impact(.medium)
        refresh()
        board.startSpinning()
    }

    /// Back to the machine as set, before anything moved.
    func stopRun() {
        isRunning = false
        world = nil
        if board != nil { refresh() }
    }

    func edited() {
        board?.outline(nil, fits: true)
        if world != nil { stopRun() }
    }

    private func advance(_ elapsed: Double) {
        guard isRunning, var current = world, let board else { return }
        clock += elapsed
        var steps = 0
        while clock >= Rules.Physics.step, current.outcome == nil, steps < 48 {
            current.advance()
            clock -= Rules.Physics.step
            steps += 1
        }
        let events = current.events
        current.events.removeAll()
        world = current
        board.show(current)
        record(current)
        events.forEach(play)
        if let outcome = current.outcome { finish(outcome) }
    }

    private func record(_ world: Rules.World) {
        guard let board else { return }
        if paths.count != world.balls.count { paths = Array(repeating: [], count: world.balls.count) }
        for (index, ball) in world.balls.enumerated() where ball.awake {
            paths[index].append(board.point(ball.position))
        }
    }

    private func play(_ event: Rules.Event) {
        switch event {
        case .bump(let speed):
            guard let time = world?.time, time - lastBump > 0.08 else { return }
            lastBump = time
            AudioManager.shared.play("sfx_machine_bump", volume: Float(min(1, speed / 9)))
        case .spring(let piece):
            board?.bounce(piece)
            AudioManager.shared.play("sfx_machine_spring")
        case .dominoes:
            AudioManager.shared.play("sfx_machine_domino")
        case .seesaw:
            AudioManager.shared.play("sfx_machine_bump")
        case .gate:
            AudioManager.shared.play("sfx_machine_turn")
            Haptics.impact(.light)
        case .tube:
            AudioManager.shared.play("sfx_machine_tube", volume: 0.7)
        case .caught(let piece):
            board?.fill(piece)
        case .push:
            break
        }
    }

    private func finish(_ outcome: Rules.Outcome) {
        isRunning = false
        if outcome == .caught { return clearLevel() }
        AudioManager.shared.play("sfx_machine_miss")
        Haptics.notify(.warning)
        board?.drawTrail(paths)
        say(String(localized: "machine.missed"), duration: 2.4, fill: MachineStyle.miss)
        goButton.removeAllChildren()
        goButton.addChild(MachineHUD.goButton(size: T.goSize, running: false))
        hintButton.alpha = 1
    }

    private func clearLevel() {
        guard !isClearing else { return }
        isClearing = true
        onRecord?(markCleared())
        AudioManager.shared.play("sfx_machine_clear")
        Haptics.notify(.success)
        say(String(localized: "machine.caught"), duration: T.clearDelay - 0.4, fill: MachineStyle.pink,
            at: beakerSpot)
        goButton.removeAllChildren()
        goButton.addChild(MachineHUD.goButton(size: T.goSize, running: false))
        goButton.alpha = 0.5
        hintButton.alpha = 0.4
        prepare(upNext)
        run(.sequence([.wait(forDuration: T.clearDelay), .run { [weak self] in self?.nextReady() }]), withKey: "next")
    }

    private func prepare(_ number: Int) {
        nextLevel = nil
        making?.cancel()
        making = Task.detached(priority: .userInitiated) { [weak self] in
            let made = MachineRules.level(number)
            await self?.receive(made)
        }
    }

    private func receive(_ made: Rules.Level) {
        guard isClearing, made.number == upNext else { return }
        nextLevel = made
        if waitingForNext { nextReady() }
    }

    private func nextReady() {
        guard let next = nextLevel else {
            waitingForNext = true
            return
        }
        waitingForNext = false
        nextLevel = nil
        level = next.number
        session = Rules.Session(level: next)
        layOut()
    }

    // MARK: - Frame

    override func update(_ currentTime: TimeInterval) {
        let elapsed = lastUpdate > 0 ? min(currentTime - lastUpdate, 0.1) : 0
        lastUpdate = currentTime
        guard !isHeld else { return }
        advance(elapsed)
        guard isDemo, !isClearing, !isRunning, !isDemoCarrying else { return }
        if nextDemoStep == 0 { nextDemoStep = currentTime + 1.4 }
        guard currentTime >= nextDemoStep else { return }
        nextDemoStep = currentTime + T.demoStep
        demoStep()
    }
}
