import SpriteKit

/// "Sweet Swap" — a match-3 in an old Taiwanese candy shop, after Candy
/// Crush Saga. Drag a sweet onto its neighbor (or tap one, then the other)
/// to line up three of a kind. Four in a line makes a stripe, an L or T a
/// wrapped sweet, five a color bomb; swap two specials together to combo.
/// Thirty moves to start, more at each score goal; the run ends when
/// they're spent and the board has settled.
///
/// The rules hand back a whole move as a step script; the tray plays it
/// with input locked, so what's on screen is always the board.
final class SweetsScene: MiniGameScene {
    private typealias Rules = SweetsRules
    private typealias Cell = SweetsRules.Cell

    private enum T {
        /// Cell side is `floor((width − 2 × sideMargin) / 8)`: 46 pt on a
        /// 393 pt phone, over the 44 pt touch minimum.
        static let sideMargin: CGFloat = 12
        /// Board center, as a fraction of the height: just under the middle,
        /// toward the thumb.
        static let boardCenter: CGFloat = 0.44
        /// Drag this far, in cells, to swap.
        static let swipeThreshold: CGFloat = 0.35
        static let hintDelay: TimeInterval = 5
        static let demoDelay: TimeInterval = 1.5
        static let endDelay: TimeInterval = 1.4
    }

    private var game = SweetsScene.newGame()
    private lazy var tray = makeTray()
    private lazy var hud = SweetsHUD(size: size)
    private let selection = SKShapeNode()
    private var owner: SweetsOwner?

    /// A move is playing out: input waits.
    private var isPlaying = false
    private var gameEnded = false
    /// The score as far as the script has revealed it; `game.score` is
    /// already the total at the end of the move.
    private var shownScore = 0
    private var selected: Cell?
    private var touchCell: Cell?
    private var reader: SwipeReader?
    /// Seconds the board has sat ready without a touch.
    private var idle: TimeInterval = 0
    private var lastUpdate: TimeInterval = 0

    // Debug/automation hook: `simctl launch ... -sweets.demo YES` plays the
    // hint move every 1.5 s — without touch input, the only way to watch
    // cascades and specials on a simulator.
    private let isDemo = UserDefaults.standard.bool(forKey: "sweets.demo")

    // `-sweets.level 250` opens a run that many moves in, for the later
    // kinds of sweet without playing up to them.
    private static func newGame() -> Rules.Game {
        Rules.Game(seed: UInt64.random(in: 1...UInt64.max),
                   level: max(1, UserDefaults.standard.integer(forKey: "sweets.level")))
    }

    private var isReady: Bool { !isHeld && !isPlaying && !gameEnded }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.32, green: 0.2, blue: 0.14, alpha: 1)
        addBackdrop("bg_sweets.jpg")
        addChild(tray)
        let side = tray.cellSide
        selection.path = CGPath(roundedRect: CGRect(x: -side / 2, y: -side / 2, width: side, height: side),
                                cornerWidth: 10, cornerHeight: 10, transform: nil)
        selection.strokeColor = .white
        selection.lineWidth = 4
        let rim = SKShapeNode(path: selection.path ?? CGMutablePath())
        rim.strokeColor = Chrome.ink
        rim.lineWidth = 8
        rim.zPosition = -0.1
        selection.addChild(rim)
        selection.zPosition = 3
        addChild(selection)
        addChild(hud)
        if let owner = SweetsOwner(floor: tray.frameRect.maxY + 1, ceiling: hud.bottom - 6, left: T.sideMargin + 8) {
            addChild(owner)
            self.owner = owner
        }
        deal()
    }

    private func makeTray() -> SweetsTray {
        let side = floor((size.width - 2 * T.sideMargin) / CGFloat(Rules.columns))
        let width = side * CGFloat(Rules.columns)
        let height = side * CGFloat(Rules.rows)
        let frame = CGRect(x: (size.width - width) / 2, y: size.height * T.boardCenter - height / 2,
                           width: width, height: height)
        let tray = SweetsTray(frame: frame, cellSide: side)
        tray.onWave = { [weak self] wave in self?.revealed(wave) }
        return tray
    }

    override func restart() {
        removeAction(forKey: "end")
        game = Self.newGame()
        gameEnded = false
        isPlaying = false
        deal()
    }

    private func deal() {
        tray.lay(game.board)
        shownScore = game.score
        select(nil)
        idle = 0
        updateHUD()
    }

    private func updateHUD() {
        let reached = Rules.goalsReached(score: shownScore)
        // Moves a goal later in this move's script buys aren't shown until
        // the score that reaches it is.
        let unseen = revealedBonus * (Rules.goalsReached(score: game.score) - reached)
        let last = reached == 0 ? 0 : Rules.goal(reached)
        let next = Rules.goal(reached + 1)
        hud.show(score: shownScore, moves: game.moves - unseen, goal: next,
                 progress: CGFloat(shownScore - last) / CGFloat(next - last))
    }

    // MARK: - Moves

    private func attempt(_ swap: Rules.Swap) {
        select(nil)
        guard game.board.contains(swap.to), let moved = game.board[swap.from],
              let other = game.board[swap.to] else { return }
        isPlaying = true
        AudioManager.shared.play("sfx_swap")
        game.isEndless = isSecretOn
        guard let steps = game.play(swap) else {
            Haptics.impact(.light)
            tray.refuse(swap) { [weak self] in self?.isPlaying = false }
            return
        }
        if moved == .bomb || other == .bomb || (moved.isSpecial && other.isSpecial) {
            Haptics.impact(.heavy)
            owner?.cheer()
        }
        for step in steps {
            if case .create = step {
                Haptics.impact(.medium)
                break
            }
        }
        tray.play(steps) { [weak self] in self?.finishMove() }
    }

    private func finishMove() {
        isPlaying = false
        idle = 0
        shownScore = game.score
        updateHUD()
        assert(tray.shows(game.board), "the tray drifted from the board")
        if game.isOver {
            endGame()
        }
    }

    private func endGame() {
        gameEnded = true
        Haptics.notify(.error)
        AudioManager.shared.play("sfx_gameover")
        addChild(SweetsStyle.banner(String(localized: "sweets.out_of_moves"), at: boardMiddle,
                                    duration: T.endDelay))
        run(.sequence([.wait(forDuration: T.endDelay), .run { [weak self] in
            guard let self else { return }
            onGameOver?(game.score)
        }]), withKey: "end")
    }

    /// A wave just cleared: sound, its points, a cheer from the third
    /// cascade on, and the moves bought by any goal it reaches.
    private func revealed(_ wave: Rules.Wave) {
        AudioManager.shared.play(wave.blasts.isEmpty ? "sfx_pop" : "sfx_boom")
        if wave.blasts.isEmpty, wave.cascade >= 3 {
            cheer(wave.cascade)
        }
        if wave.cascade == 5 {
            owner?.cheer()
        }
        let before = Rules.goalsReached(score: shownScore)
        shownScore += wave.points
        let gained = Rules.goalsReached(score: shownScore) - before
        if gained > 0 {
            Haptics.notify(.success)
            AudioManager.shared.play("sfx_frenzy")
            addChild(SweetsStyle.banner(String(localized: "sweets.bonus \(gained * revealedBonus)"),
                                        at: CGPoint(x: size.width / 2, y: tray.frameRect.maxY + 70),
                                        duration: 1.2, fill: GameID.sweets.plateAccent))
        }
        updateHUD()
    }

    /// Nice! Yum! No way!
    private func cheer(_ cascade: Int) {
        let key: String.LocalizationValue = switch cascade {
        case 3: "sweets.cheer.nice"
        case 4: "sweets.cheer.yum"
        default: "sweets.cheer.wow"
        }
        addChild(SweetsStyle.banner(String(localized: key),
                                    at: CGPoint(x: size.width / 2, y: tray.frameRect.maxY + 26), duration: 0.6,
                                    fill: UIColor(red: 0.93, green: 0.55, blue: 0.12, alpha: 1)))
    }

    /// Moves a goal buys in the move playing out: `game.play` has already
    /// counted that move, so it's the level of the last one played.
    private var revealedBonus: Int {
        Rules.bonusMoves(level: game.played)
    }

    private var boardMiddle: CGPoint {
        CGPoint(x: tray.frameRect.midX, y: tray.frameRect.midY)
    }

    private func select(_ cell: Cell?) {
        selected = cell
        selection.isHidden = cell == nil
        if let cell {
            selection.position = tray.point(cell)
        }
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        idle = 0
        tray.stopHint()
        touchCell = nil
        guard isReady, let point = touches.first?.location(in: self), !isUnderPauseButton(point),
              let cell = tray.cell(at: point) else { return }
        touchCell = cell
        reader = SwipeReader(anchor: point, threshold: T.swipeThreshold * tray.cellSide)
    }

    /// A drag swaps toward the first direction it reads; the rest of that
    /// touch is ignored.
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isReady, let from = touchCell, var reader,
              let point = touches.first?.location(in: self) else { return }
        let direction = reader.update(to: point)
        self.reader = reader
        guard let direction else { return }
        touchCell = nil
        let to = switch direction {
        case .up: Cell(from.column, from.row + 1)
        case .down: Cell(from.column, from.row - 1)
        case .left: Cell(from.column - 1, from.row)
        case .right: Cell(from.column + 1, from.row)
        }
        attempt(Rules.Swap(from: from, to: to))
    }

    /// A touch that never dragged is a tap: pick a sweet, then its neighbor.
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isReady, let cell = touchCell else { return }
        touchCell = nil
        if let selected, selected.isNeighbor(of: cell) {
            attempt(Rules.Swap(from: selected, to: cell))
        } else {
            select(selected == cell ? nil : cell)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchCell = nil
    }

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 0.1)
        lastUpdate = currentTime
        // Freezes a playing script under the pause and instructions overlays.
        speed = isHeld ? 0 : 1
        guard isReady else { return }
        idle += dt
        if isDemo {
            if idle >= T.demoDelay, let swap = game.board.hint() {
                attempt(swap)
            }
        } else if idle >= T.hintDelay, !tray.isHinting, selected == nil, let swap = game.board.hint() {
            tray.showHint(swap)
        }
    }
}
