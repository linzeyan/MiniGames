import SpriteKit

/// "Box Battle" — Dots and Boxes at recess, on a page of a math exercise
/// book. Pick an opponent (three classmates of rising skill, or a friend on
/// the same phone), then take turns joining two dots: close a box's fourth
/// side to win it and draw again. Touching shows the nearest line in your
/// pen, sliding changes it, lifting draws it. The record is games won
/// against the computer, saved as they're won — there's no game over.
final class BoxesScene: MiniGameScene {
    private typealias Rules = BoxesRules
    private typealias Player = BoxesRules.Player

    private enum T {
        /// Dot spacing is `floor((width − 2 × sideMargin) / 5)`: 69 pt on a
        /// 393 pt phone, a fingertip and more between neighboring lines.
        static let sideMargin: CGFloat = 24
        /// Board center, as a fraction of the height.
        static let boardCenter: CGFloat = 0.5
        /// The computer thinks this long before a line, and pauses this long
        /// between boxes it takes in a row, so each one can be followed.
        static let think: TimeInterval = 0.35
        static let chainStep: TimeInterval = 0.25
        /// The last marks finish writing before the result comes up.
        static let endDelay: TimeInterval = 0.6
        static let demoPick: TimeInterval = 1.5
        static let demoReplay: TimeInterval = 5
    }

    private enum Phase {
        case picking
        case playing
        case over
    }

    /// Debug/automation hook and the saved last pick share a key: `simctl
    /// launch ... -boxes.opponent 2` shadows the saved pick for one launch.
    private static let opponentKey = "boxes.opponent"

    private var wins: Int
    private var opponent: Rules.Opponent
    private var series = Rules.Series()
    private var board = Rules.Board()
    private var phase = Phase.picking
    // Debug/automation hook: `simctl launch ... -boxes.seed 1` replays the
    // same demo game every launch, so a screenshot can be compared byte for
    // byte across builds.
    private var rng: SeededRandom = {
        let pinned = UserDefaults.standard.integer(forKey: "boxes.seed")
        return SeededRandom(seed: pinned > 0 ? UInt64(pinned) : UInt64.random(in: 1...UInt64.max))
    }()
    private var touch: UITouch?
    private var preview: Int?

    private lazy var page = makePage()
    private lazy var hud = BoxesHUD(width: size.width, centerY: size.height - 150)
    private var picker: OpponentPicker?
    private var result: ResultBar?

    // Debug/automation hook: `simctl launch ... -boxes.demo YES` hands ○ to
    // the class leader — without touch input, the only way to watch a game
    // on a simulator. It picks the preselected opponent and replays.
    private let isDemo = UserDefaults.standard.bool(forKey: "boxes.demo")

    init(size: CGSize, wins: Int) {
        self.wins = wins
        opponent = Rules.Opponent(rawValue: UserDefaults.standard.integer(forKey: Self.opponentKey)) ?? .deskmate
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.62, green: 0.44, blue: 0.28, alpha: 1)
        addBackdrop("bg_boxes.jpg")
        addChild(page)
        addChild(hud)
        showPicker()
    }

    private func makePage() -> BoxesPage {
        let spacing = floor((size.width - 2 * T.sideMargin) / CGFloat(Rules.size))
        let side = spacing * CGFloat(Rules.size)
        return BoxesPage(origin: CGPoint(x: (size.width - side) / 2, y: size.height * T.boardCenter - side / 2),
                         spacing: spacing)
    }

    /// GameHostView's restart (never reached: there's no game-over card)
    /// starts a fresh game against the same opponent.
    override func restart() {
        start()
    }

    private var buttonY: CGFloat {
        page.sheet.minY - 116
    }

    // MARK: - Before and after a game

    private func showPicker() {
        phase = .picking
        removeAction(forKey: "demo")
        result?.removeFromParent()
        result = nil
        page.clear(showingDots: false)
        hud.isHidden = true
        let picker = OpponentPicker(sheet: page.sheet, buttonY: buttonY, cards: BoxesStyle.pickerCards(),
                                    selected: opponent.rawValue, style: BoxesStyle.versus)
        addChild(picker)
        self.picker = picker
        if isDemo {
            run(.sequence([.wait(forDuration: T.demoPick), .run { [weak self] in self?.start() }]), withKey: "demo")
        }
    }

    private func start() {
        removeAction(forKey: "demo")
        removeAction(forKey: "computer")
        picker?.removeFromParent()
        picker = nil
        result?.removeFromParent()
        result = nil
        UserDefaults.standard.set(opponent.rawValue, forKey: Self.opponentKey)
        board = Rules.Board(first: series.first(against: opponent))
        page.clear(showingDots: true)
        phase = .playing
        hud.isHidden = false
        updateHUD()
        handOver(after: T.think)
    }

    private func finish() {
        phase = .over
        updateHUD()
        let winner = board.winner ?? .circle
        series.finish(against: opponent)
        if let record = Rules.record(after: winner, against: opponent, wins: wins) {
            wins = record
            onRecord?(record)
        }
        let circle = board.score(.circle)
        let cross = board.score(.cross)
        let text: String
        if opponent.level == nil {
            text = String(localized: winner == .circle ? "boxes.circle_won" : "boxes.cross_won")
        } else {
            text = winner == .circle ? String(localized: "boxes.won \(circle) \(cross)")
                : String(localized: "boxes.lost \(circle) \(cross)")
        }
        // Two friends on one phone: whoever won, it's a cheer.
        let isCheer = winner == .circle || opponent.level == nil
        AudioManager.shared.play(isCheer ? "sfx_frenzy" : "sfx_gameover")
        Haptics.notify(isCheer ? .success : .warning)
        let result = ResultBar(text, color: BoxesStyle.pen(winner),
                               at: CGPoint(x: size.width / 2, y: page.sheet.minY - 48),
                               buttonY: buttonY, style: BoxesStyle.versus)
        addChild(result)
        self.result = result
        page.cheer(board.owners.indices.filter { board.owners[$0] == winner })
        if isDemo {
            run(.sequence([.wait(forDuration: T.demoReplay), .run { [weak self] in self?.start() }]), withKey: "demo")
        }
    }

    // MARK: - Turns

    /// Who draws for `player`: the computer at some level, or nil for a
    /// person. The demo hands ○ (and a friend's ✕) to the class leader.
    private func computer(for player: Player) -> BoxesAI.Level? {
        if player == .cross, let level = opponent.level { return level }
        return isDemo ? .normal : nil
    }

    private var isPlayersTurn: Bool {
        phase == .playing && computer(for: board.turn) == nil
    }

    /// If the computer is to move, it draws after `delay`.
    private func handOver(after delay: TimeInterval) {
        guard phase == .playing, let level = computer(for: board.turn) else { return }
        run(.sequence([.wait(forDuration: delay), .run { [weak self] in
            guard let self else { return }
            play(BoxesAI.move(board, level: level, using: &rng), byComputer: true)
        }]), withKey: "computer")
    }

    private func play(_ line: Int, byComputer: Bool) {
        let outcome = board.apply(line)
        page.draw(line, by: outcome.player)
        AudioManager.shared.play("sfx_pencil")
        // Haptics answer the hand on the glass; the computer's lines and
        // boxes are heard and seen, not felt.
        if !byComputer {
            Haptics.impact(outcome.boxes.isEmpty ? .light : .medium)
        }
        // The computer's last line glows until ○ answers it.
        if outcome.player == .cross, opponent.level != nil {
            page.showGlow(line, by: .cross)
        } else if outcome.player == .circle {
            page.showGlow(nil, by: .circle)
        }
        for box in outcome.boxes {
            page.claim(box, by: outcome.player)
        }
        if !outcome.boxes.isEmpty {
            AudioManager.shared.play("sfx_mark")
        }
        updateHUD()
        switch outcome.next {
        case .again:
            handOver(after: T.chainStep)
        case .passed:
            handOver(after: T.think)
        case .over:
            phase = .over
            run(.sequence([.wait(forDuration: T.endDelay), .run { [weak self] in self?.finish() }]))
        }
    }

    private func updateHUD() {
        hud.show(board, opponent: opponent.level == nil ? nil : opponent, isPlaying: phase == .playing)
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, let touch = touches.first else { return }
        let point = touch.location(in: self)
        guard !isUnderPauseButton(point) else { return }
        switch phase {
        case .picking:
            guard let picker else { return }
            if picker.isStart(point) {
                start()
            } else if let index = picker.card(at: point), let pick = Rules.Opponent(rawValue: index) {
                opponent = pick
                picker.select(index)
            }
        case .over:
            switch result?.choice(at: point) {
            case .again: start()
            case .change: showPicker()
            case nil: break
            }
        case .playing:
            guard isPlayersTurn else { return }
            self.touch = touch
            aim(at: point)
        }
    }

    /// Sliding moves the preview to whichever line is now nearest.
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch), isPlayersTurn, !isHeld else { return }
        aim(at: touch.location(in: self))
    }

    /// Lifting draws the previewed line; lifting off the board draws nothing.
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch) else { return }
        let line = preview
        cancelAim()
        if let line, isPlayersTurn, !isHeld {
            play(line, byComputer: false)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        cancelAim()
    }

    private func aim(at point: CGPoint) {
        preview = board.line(near: page.dots(at: point))
        page.showPreview(preview, by: board.turn)
    }

    private func cancelAim() {
        touch = nil
        preview = nil
        page.showPreview(nil, by: board.turn)
    }

    override func update(_ currentTime: TimeInterval) {
        // Freezes the computer's turn and the strokes under the pause and
        // instructions overlays.
        speed = isHeld ? 0 : 1
        if isHeld, touch != nil {
            cancelAim()
        }
    }
}
