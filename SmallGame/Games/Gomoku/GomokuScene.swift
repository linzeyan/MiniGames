import SpriteKit

/// "Five in a Row" — gomoku on a wooden board on the stone table under the
/// banyan by the temple. Pick an opponent (three neighbors of rising skill,
/// or a friend on the same phone) and whether renju's restrictions apply,
/// then take turns: touching shows a stone and a crosshair at the nearest
/// point, sliding moves it, lifting plays it. The record is games won
/// against the computer, saved as they're won — there's no game over.
final class GomokuScene: MiniGameScene {
    private typealias Rules = GomokuRules
    private typealias Stone = GomokuRules.Stone

    private enum T {
        /// Point spacing is `floor((width − 2 × sideMargin) / (14 + 2 ×
        /// frameMargin))`, so the board and its rim fit: 24 pt on a 393 or
        /// 402 pt phone — less than a fingertip, hence preview-and-lift.
        static let sideMargin: CGFloat = 14
        /// Board center, as a fraction of the height.
        static let boardCenter: CGFloat = 0.5
        /// The computer takes at least this long over a move; grandpa's
        /// search runs during it, off the main thread.
        static let think: TimeInterval = 0.35
        /// The red line finishes before the result comes up.
        static let endDelay: TimeInterval = 0.6
        /// The demo's stand-in player shows its preview this long first.
        static let demoAim: TimeInterval = 0.5
        static let demoPick: TimeInterval = 1.5
        static let demoReplay: TimeInterval = 5
    }

    private enum Phase {
        case picking
        case playing
        case over
    }

    /// Debug/automation hooks and the saved settings share keys: `simctl
    /// launch ... -gomoku.opponent 2 -gomoku.renju YES` shadows the saved
    /// pick for one launch.
    private static let opponentKey = "gomoku.opponent"
    private static let renjuKey = "gomoku.renju"

    private var wins: Int
    private var opponent: Rules.Opponent
    private var renju: Bool
    private var series = Rules.Series()
    private var board = Rules.Board()
    /// The player's color this game; black for two players.
    private var player = Stone.black
    private var phase = Phase.picking
    // Debug/automation hook: `simctl launch ... -gomoku.seed 1` replays the
    // same demo games every launch.
    private var rng: SeededRandom = {
        let pinned = UserDefaults.standard.integer(forKey: "gomoku.seed")
        return SeededRandom(seed: pinned > 0 ? UInt64(pinned) : UInt64.random(in: 1...UInt64.max))
    }()
    private var touch: UITouch?
    private var preview: Int?

    /// The computer's move: searched in the background while the think
    /// pause runs, played once both are done and the scene isn't held.
    private var thinking: Task<Void, Never>?
    private var pending: Int?
    private var hasThought = false
    /// Bumped whenever a game starts or ends, so a search that finishes
    /// late for an earlier position is dropped.
    private var turnToken = 0

    private lazy var table = makeBoard()
    private lazy var hud = GomokuHUD(width: size.width, centerY: size.height - 150)
    private var picker: OpponentPicker?
    private var result: ResultBar?

    // Debug/automation hook: `simctl launch ... -gomoku.demo YES` hands the
    // player's side to the grocer — without touch input, the only way to
    // watch a game on a simulator. It picks the preselected opponent and
    // replays.
    private let isDemo = UserDefaults.standard.bool(forKey: "gomoku.demo")

    init(size: CGSize, wins: Int) {
        self.wins = wins
        opponent = Rules.Opponent(rawValue: UserDefaults.standard.integer(forKey: Self.opponentKey)) ?? .kid
        renju = UserDefaults.standard.bool(forKey: Self.renjuKey)
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.36, green: 0.42, blue: 0.3, alpha: 1)
        addBackdrop("bg_gomoku.jpg")
        addChild(table)
        addChild(hud)
        showPicker()
    }

    override func willMove(from view: SKView) {
        thinking?.cancel()
        turnToken += 1
    }

    private func makeBoard() -> GomokuBoard {
        let spacing = Self.spacing(width: size.width)
        let side = spacing * CGFloat(Rules.size - 1)
        return GomokuBoard(origin: CGPoint(x: (size.width - side) / 2, y: size.height * T.boardCenter - side / 2),
                           spacing: spacing)
    }

    static func spacing(width: CGFloat) -> CGFloat {
        floor((width - 2 * T.sideMargin) / (CGFloat(Rules.size - 1) + 2 * GomokuBoard.frameMargin))
    }

    /// GameHostView's restart (never reached: there's no game-over card)
    /// starts a fresh game against the same opponent.
    override func restart() {
        start()
    }

    private var buttonY: CGFloat {
        table.rect.minY - 116
    }

    // MARK: - Before and after a game

    private func showPicker() {
        stopComputer()
        phase = .picking
        removeAction(forKey: "demo")
        result?.removeFromParent()
        result = nil
        table.clear()
        table.grid.isHidden = true
        hud.isHidden = true
        let cards = Rules.Opponent.allCases.map { opponent in
            OpponentPicker.Card(icon: GomokuStyle.cardFace(opponent),
                                name: GomokuStyle.name(of: opponent), level: GomokuStyle.level(of: opponent))
        }
        let toggle = OpponentPicker.Toggle(title: String(localized: "gomoku.renju"),
                                           note: String(localized: "gomoku.renju.note"), isOn: renju)
        let picker = OpponentPicker(sheet: table.rect, buttonY: buttonY, cards: cards, selected: opponent.rawValue,
                                    style: GomokuStyle.versus, toggle: toggle)
        addChild(picker)
        self.picker = picker
        if isDemo {
            run(.sequence([.wait(forDuration: T.demoPick), .run { [weak self] in self?.start() }]), withKey: "demo")
        }
    }

    private func start() {
        stopComputer()
        removeAction(forKey: "demo")
        picker?.removeFromParent()
        picker = nil
        result?.removeFromParent()
        result = nil
        UserDefaults.standard.set(opponent.rawValue, forKey: Self.opponentKey)
        UserDefaults.standard.set(renju, forKey: Self.renjuKey)
        board = Rules.Board(renju: renju)
        player = opponent.level == nil ? .black : series.player(against: opponent)
        table.clear()
        table.grid.isHidden = false
        phase = .playing
        hud.isHidden = false
        nextTurn()
    }

    private func finish(winner: Stone?) {
        phase = .over
        stopComputer()
        updateHUD()
        table.showForbidden([])
        series.finish(against: opponent)
        if let record = Rules.record(after: winner, player: player, against: opponent, wins: wins) {
            wins = record
            onRecord?(record)
        }
        let isFriend = opponent.level == nil
        let text: String
        if winner == nil {
            text = String(localized: "gomoku.draw")
        } else if isFriend {
            text = String(localized: winner == .black ? "gomoku.black_won" : "gomoku.white_won")
        } else {
            text = String(localized: winner == player ? "gomoku.won" : "gomoku.lost")
        }
        // Two friends on one phone: whoever won, it's a cheer. A draw is
        // neither.
        if let winner {
            let isCheer = winner == player || isFriend
            AudioManager.shared.play(isCheer ? "sfx_frenzy" : "sfx_gameover")
            Haptics.notify(isCheer ? .success : .warning)
        }
        let color = winner != nil && (winner == player || isFriend) ? GomokuStyle.accent : GomokuStyle.ink
        let result = ResultBar(text, color: color, at: CGPoint(x: size.width / 2, y: table.rect.minY - 48),
                               buttonY: buttonY, style: GomokuStyle.versus)
        addChild(result)
        self.result = result
        if isDemo {
            run(.sequence([.wait(forDuration: T.demoReplay), .run { [weak self] in self?.start() }]), withKey: "demo")
        }
    }

    // MARK: - Turns

    /// Who plays `stone`: the computer at some level, or nil for a person.
    /// The demo hands the player's side (both, for two players) to the
    /// grocer.
    private func computer(for stone: Stone) -> GomokuAI.Level? {
        if stone != player, let level = opponent.level { return level }
        return isDemo ? .normal : nil
    }

    /// The opponent's side, when it's the computer: its stones glow.
    private func isOpponentComputer(_ stone: Stone) -> Bool {
        opponent.level != nil && stone != player
    }

    private var isPlayersTurn: Bool {
        phase == .playing && computer(for: board.turn) == nil && !isHeld
    }

    private func nextTurn() {
        updateHUD()
        // ✕ marks guide a person's black stones (or the demo's stand-in);
        // the computer's own turn doesn't flash them.
        table.showForbidden(isOpponentComputer(board.turn) ? [] : board.forbiddenPoints)
        guard let level = computer(for: board.turn) else { return }
        turnToken += 1
        let token = turnToken
        let position = board
        let seed = rng.next()
        hasThought = false
        pending = nil
        run(.sequence([.wait(forDuration: T.think), .run { [weak self] in self?.hasThought = true }]),
            withKey: "computer")
        thinking = Task { [weak self] in
            let move = await Task.detached(priority: .userInitiated) {
                var rng = SeededRandom(seed: seed)
                return GomokuAI.move(position, level: level, using: &rng)
            }.value
            guard let self, turnToken == token else { return }
            pending = move
        }
    }

    private func stopComputer() {
        thinking?.cancel()
        thinking = nil
        turnToken += 1
        pending = nil
        hasThought = false
        removeAction(forKey: "computer")
        removeAction(forKey: "aim")
    }

    /// The computer's move is in and its pause is over: the opponent plays
    /// at once; the demo's stand-in shows its preview first, as a finger
    /// would.
    private func computerMoves(_ point: Int) {
        guard isOpponentComputer(board.turn) else {
            table.showPreview(point, board.turn)
            run(.sequence([.wait(forDuration: T.demoAim), .run { [weak self] in
                self?.table.showPreview(nil, .black)
                self?.play(point, byPerson: false)
            }]), withKey: "aim")
            return
        }
        play(point, byPerson: false)
    }

    private func play(_ point: Int, byPerson: Bool) {
        let stone = board.turn
        let outcome = board.place(point)
        if outcome == .forbidden || outcome == .occupied { return }
        table.place(point, stone)
        AudioManager.shared.play("sfx_stone")
        // Haptics answer the hand on the glass; the computer's stones are
        // heard and seen, not felt.
        if byPerson {
            Haptics.impact(.light)
        }
        // The computer's last stone glows until the player answers it.
        table.showGlow(isOpponentComputer(stone) ? point : nil)
        switch outcome {
        case .won(let row):
            phase = .over
            table.drawWin(row)
            updateHUD()
            run(.sequence([.wait(forDuration: T.endDelay), .run { [weak self] in self?.finish(winner: stone) }]))
        case .draw:
            phase = .over
            run(.sequence([.wait(forDuration: T.endDelay), .run { [weak self] in self?.finish(winner: nil) }]))
        default:
            nextTurn()
        }
    }

    private func updateHUD() {
        let turn: Stone? = phase == .playing ? board.turn : nil
        if opponent.level == nil {
            hud.show(left: (.black, String(localized: "gomoku.black")),
                     right: (.white, String(localized: "gomoku.white")), face: nil, turn: turn)
        } else {
            hud.show(left: (player, String(localized: "gomoku.you")),
                     right: (player.other, GomokuStyle.name(of: opponent)), face: GomokuStyle.face(of: opponent),
                     turn: turn)
        }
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
            } else if let isOn = picker.flipToggle(at: point) {
                renju = isOn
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

    /// Sliding moves the preview to whichever point is now nearest.
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch), isPlayersTurn else { return }
        aim(at: touch.location(in: self))
    }

    /// Lifting plays the previewed point; lifting off the board, or on a
    /// forbidden point, plays nothing.
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch) else { return }
        let point = preview
        cancelAim()
        if let point, isPlayersTurn {
            play(point, byPerson: true)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        cancelAim()
    }

    private func aim(at location: CGPoint) {
        let point = board.point(near: table.points(at: location))
        preview = point.flatMap { board.isForbidden($0) ? nil : $0 }
        table.showPreview(preview, board.turn)
    }

    private func cancelAim() {
        touch = nil
        preview = nil
        table.showPreview(nil, board.turn)
    }

    override func update(_ currentTime: TimeInterval) {
        // Freezes the computer's turn and the animations under the pause
        // and instructions overlays.
        speed = isHeld ? 0 : 1
        if isHeld, touch != nil {
            cancelAim()
        }
        if !isHeld, phase == .playing, hasThought, let move = pending {
            pending = nil
            hasThought = false
            computerMoves(move)
        }
    }
}
