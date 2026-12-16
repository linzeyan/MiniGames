import SpriteKit

/// "Magnet Ball" — science class on a school desk. Hold a finger on the
/// graph paper to set a magnet down (the longer, the stronger), then launch
/// the steel ball and watch the magnets bend it into the paper cup. A miss
/// leaves its trail and every magnet where it was. No timer and no losing;
/// the record is levels cleared.
final class MagnetsScene: MiniGameScene {
    enum T {
        static let holdRate = 0.55
        static let buttonY: CGFloat = 70
        static let buttonGap: CGFloat = 118
        static let buttonReach: CGFloat = 32
        static let barY: CGFloat = 128
        static let hudY: CGFloat = 80
        static let tableTop: CGFloat = 112
        static let tableBottom: CGFloat = 152
        static let launchSize = CGSize(width: 150, height: 56)
        static let dragStart: CGFloat = 10
        static let lift: CGFloat = 36
        static let magnetReach: CGFloat = 24
        static let clearDelay: TimeInterval = 2.4
        static let introHold: TimeInterval = 5
        static let noteHold: TimeInterval = 2
    }

    typealias Rules = MagnetsRules

    enum Phase {
        case placing
        case rolling
        case clearing
    }

    enum Grab {
        case hold(Rules.Vec)
        case magnet(Int, from: CGPoint)
        case button(SKNode)
    }

    var level: Int
    var session: Rules.Session
    var table: MagnetsTable?
    var phase = Phase.placing
    var grab: Grab?
    var dragging = false
    var holdPower = 0.0
    var hinted: Rules.Magnet?
    var pendingIntro = false

    var roll: Rules.Run?
    var rollTime = 0.0
    var rolledTo = 0
    var shownBells: Set<Int> = []
    var lastUpdate: TimeInterval = 0

    let levelLabel = SKNode()
    let bellsLabel = SKNode()
    let powerBar = SKNode()
    let clearButton = MagnetsStyle.button("arrow.counterclockwise")
    let hintButton = MagnetsStyle.button("lightbulb")
    let launchButton = SKNode()

    // Debug/automation hook: `simctl launch ... -magnets.demo YES` first
    // launches the bare desk, then holds each magnet of the level's answer
    // down until it's grown, and launches again — without touch input, the
    // only way to watch a level played on a simulator.
    let isDemo = UserDefaults.standard.bool(forKey: "magnets.demo")
    var demo: [DemoStep] = []
    var demoTarget: Double?
    var nextDemo: TimeInterval = 0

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
        backgroundColor = UIColor(red: 0.91, green: 0.79, blue: 0.56, alpha: 1)
        addBackdrop("bg_magnets.jpg")
        levelLabel.zPosition = 10
        bellsLabel.zPosition = 10
        powerBar.zPosition = 10
        launchButton.zPosition = 10
        clearButton.position = CGPoint(x: size.width / 2 - T.buttonGap, y: T.buttonY)
        hintButton.position = CGPoint(x: size.width / 2 + T.buttonGap, y: T.buttonY)
        launchButton.position = CGPoint(x: size.width / 2, y: T.buttonY)
        [levelLabel, bellsLabel, powerBar, launchButton, clearButton, hintButton].forEach(addChild)
        layOut()
    }

    /// GameHostView's restart (never reached: the puzzle has no game over)
    /// takes every magnet back up.
    override func restart() {
        session.clear()
        refresh()
    }

    var tableRect: CGRect {
        CGRect(x: 12, y: T.tableBottom, width: size.width - 24, height: size.height - T.tableTop - T.tableBottom)
    }

    func layOut() {
        table?.removeFromParent()
        let rect = tableRect
        let scale = min(rect.width / Rules.width, rect.height / Rules.height)
        let table = MagnetsTable(board: session.board, scale: scale)
        table.position = CGPoint(x: rect.midX, y: rect.midY)
        addChild(table)
        self.table = table
        phase = .placing
        roll = nil
        hinted = nil
        grab = nil
        dragging = false
        drawLevel()
        pendingIntro = session.level.debut != nil
        demo = isDemo ? demoPlan() : []
        refresh()
    }

    private func drawLevel() {
        levelLabel.removeAllChildren()
        let text = MagnetsStyle.label(String(localized: "magnets.level \(level)"), size: 16)
        let width = text.frame.width + 32
        levelLabel.addChild(MagnetsStyle.pill(CGRect(x: 16, y: size.height - T.hudY - 18, width: width, height: 36)))
        text.position = CGPoint(x: 16 + width / 2, y: size.height - T.hudY)
        text.zPosition = 11
        levelLabel.addChild(text)
        bellsLabel.position = CGPoint(x: 16 + width + 8, y: size.height - T.hudY)
    }

    /// Lines the HUD and the magnets up with the session.
    func refresh() {
        guard let table else { return }
        table.sync(session.magnets)
        if phase == .placing { table.showTrail(session.trail, upTo: trailEnd, faint: true) }
        if let hinted, session.covers(hinted) {
            self.hinted = nil
            table.showGhost(nil)
        }
        drawBar()
        drawBells(rung: phase == .rolling ? shownBells.count : 0)
        let rolling = phase == .rolling
        launchButton.removeAllChildren()
        launchButton.addChild(MagnetsStyle.launchButton(size: T.launchSize, rolling: rolling))
        launchButton.alpha = phase == .clearing ? 0.4 : 1
        clearButton.alpha = phase == .placing && !session.magnets.isEmpty ? 1 : 0.35
        hintButton.alpha = phase == .placing ? 1 : 0.35
    }

    /// How far the kept trail runs: all of a miss, or as far as a stopped roll got.
    var trailEnd: Int?

    func drawBar() {
        powerBar.removeAllChildren()
        let board = session.board
        var width = size.width - 48
        if let limit = board.limit {
            let count = MagnetsStyle.label(String(localized: "magnets.left \(max(0, limit - session.magnets.count))"),
                                           size: 14)
            let pill = MagnetsStyle.pill(CGRect(x: size.width - 24 - count.frame.width - 24, y: T.barY - 14,
                                                width: count.frame.width + 24, height: 28))
            count.position = CGPoint(x: pill.frame.midX, y: T.barY)
            count.zPosition = 11
            powerBar.addChild(pill)
            powerBar.addChild(count)
            width -= count.frame.width + 32
        }
        let drawing = phase == .placing && isHolding ? holdPower : 0
        let bar = MagnetsStyle.powerBar(width: width, budget: board.budget, left: session.left, drawing: drawing)
        bar.position = CGPoint(x: 24 + width / 2, y: T.barY)
        powerBar.addChild(bar)
    }

    var isHolding: Bool {
        if case .hold = grab { return true }
        return false
    }

    func drawBells(rung: Int) {
        bellsLabel.removeAllChildren()
        let total = session.board.bells.count
        guard total > 0 else { return }
        let icon = MagnetsStyle.symbol("bell.fill", size: 14, color: MagnetsStyle.brass)
        let text = MagnetsStyle.label("\(rung)/\(total)", size: 16)
        let width = icon.size.width + 6 + text.frame.width + 28
        bellsLabel.addChild(MagnetsStyle.pill(CGRect(x: 0, y: -18, width: width, height: 36)))
        icon.position = CGPoint(x: 14 + icon.size.width / 2, y: 0)
        text.position = CGPoint(x: 14 + icon.size.width + 6 + text.frame.width / 2, y: 0)
        icon.zPosition = 11
        text.zPosition = 11
        bellsLabel.addChild(icon)
        bellsLabel.addChild(text)
    }

    func note(_ text: String, duration: TimeInterval) {
        let width = min(size.width - 48, 320)
        let card = MagnetsStyle.note(text, width: width)
        card.name = "note"
        children.filter { $0.name == "note" }.forEach { $0.removeFromParent() }
        addChild(card)
        MagnetsStyle.flash(card, at: CGPoint(x: size.width / 2, y: tableRect.maxY - 44), duration: duration)
    }

    // MARK: - Moves

    func place(at point: Rules.Vec, power: Double) {
        guard session.place(at: point, power: power) else { return }
        AudioManager.shared.play("sfx_magnets_place")
        Haptics.impact(.medium)
        refresh()
    }

    func remove(_ index: Int) {
        session.remove(index)
        AudioManager.shared.play("sfx_magnets_remove")
        Haptics.impact(.light)
        refresh()
    }

    func clearMagnets() {
        guard phase == .placing, !session.magnets.isEmpty else { return }
        session.clear()
        AudioManager.shared.play("sfx_magnets_remove")
        Haptics.impact(.light)
        refresh()
    }

    func showHint() {
        guard phase == .placing, let table else { return }
        AudioManager.shared.play("sfx_magnets_remove", volume: 0.6)
        guard let hint = session.hint else {
            note(String(localized: "magnets.hint.done"), duration: T.noteHold)
            return
        }
        hinted = hint
        table.showGhost(hint)
    }

    // MARK: - The roll

    func launch() {
        guard phase == .placing, let table else { return }
        let run = session.launch()
        roll = run
        rollTime = 0
        rolledTo = 0
        shownBells = []
        trailEnd = nil
        phase = .rolling
        table.park()
        table.showTrail(nil, faint: false)
        AudioManager.shared.play("sfx_magnets_launch")
        Haptics.impact(.medium)
        refresh()
    }

    /// The stop button: back to setting up, the trail as far as the ball got.
    func stopRoll() {
        guard phase == .rolling else { return }
        trailEnd = rolledTo
        endRoll()
    }

    private func endRoll() {
        phase = .placing
        roll = nil
        table?.park()
        refresh()
    }

    func advanceRoll(by elapsed: Double) {
        guard let run = roll, let table else { return }
        rollTime = min(rollTime + elapsed, run.time)
        let position = min(rollTime / Rules.sampleTime, Double(run.path.count - 1))
        let index = min(Int(position), run.path.count - 1)
        let next = min(index + 1, run.path.count - 1)
        let from = table.point(run.path[index]), to = table.point(run.path[next])
        let blend = run.breaks.contains(next) ? 0 : CGFloat(position - Double(index))
        table.ball.position = CGPoint(x: from.x + (to.x - from.x) * blend, y: from.y + (to.y - from.y) * blend)
        table.moveCup(to: rollTime)
        if run.breaks.contains(where: { $0 > rolledTo && $0 <= index }) {
            table.blinkHoles()
            AudioManager.shared.play("sfx_magnets_straw")
        }
        for (bell, time) in run.rung where time <= rollTime && shownBells.insert(bell).inserted {
            table.ring(bell)
            AudioManager.shared.play("sfx_magnets_bell")
            Haptics.impact(.light)
            drawBells(rung: shownBells.count)
        }
        if index != rolledTo {
            rolledTo = index
            table.showTrail(run, upTo: index, faint: false)
        }
        if rollTime >= run.time { finish(run) }
    }

    private func finish(_ run: Rules.Run) {
        guard let table else { return }
        guard run.outcome != .cleared else { return clearLevel() }
        let key: String.LocalizationValue = switch run.outcome {
        case .stuck: "magnets.stuck"
        case .crashed: "magnets.crashed"
        case .offTable: "magnets.offTable"
        default: "magnets.timeUp"
        }
        AudioManager.shared.play(run.outcome == .stuck ? "sfx_magnets_stick" : "sfx_magnets_miss")
        Haptics.notify(.warning)
        note(String(localized: key), duration: T.noteHold)
        phase = .clearing
        table.ball.run(.sequence([.wait(forDuration: 0.7), .run { [weak self] in self?.endRoll() }]))
    }

    private func clearLevel() {
        guard let table else { return }
        phase = .clearing
        onRecord?(level)
        AudioManager.shared.play("sfx_magnets_clear")
        Haptics.notify(.success)
        let drop = SKAction.group([.scale(to: 0.4, duration: 0.25), .fadeAlpha(to: 0.2, duration: 0.25)])
        drop.timingMode = .easeIn
        table.ball.run(drop)
        note(String(localized: "magnets.cleared"), duration: T.clearDelay - 0.6)
        refresh()
        run(.sequence([.wait(forDuration: T.clearDelay), .run { [weak self] in
            guard let self else { return }
            level += 1
            session = Rules.Session(level: Rules.level(level))
            trailEnd = nil
            layOut()
        }]))
    }

    // MARK: - Frame

    override func update(_ currentTime: TimeInterval) {
        let elapsed = lastUpdate > 0 ? min(currentTime - lastUpdate, 0.1) : 0
        lastUpdate = currentTime
        guard !isHeld else { return }
        if pendingIntro, let feature = session.level.debut {
            pendingIntro = false
            let key = String.LocalizationValue("magnets.intro." + feature.rawValue)
            note(String(localized: key), duration: T.introHold)
        }
        switch phase {
        case .rolling: advanceRoll(by: elapsed)
        case .placing: grow(by: elapsed)
        case .clearing: break
        }
        if isDemo { demoUpdate(currentTime) }
    }

    /// A held finger's magnet grows until the room, the bar or the cap stops it.
    func grow(by elapsed: Double) {
        guard case .hold(let point) = grab, let table else { return }
        let cap = min(session.capacity(at: point), demoTarget ?? .infinity)
        let grown = min(cap, holdPower + elapsed * T.holdRate)
        if grown != holdPower {
            holdPower = grown
            table.showHold(at: point, power: holdPower)
            drawBar()
        }
    }
}
