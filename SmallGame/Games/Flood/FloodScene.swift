import SpriteKit

/// "Typhoon Escape" — a match-3 on a typhoon night with the house flooding.
/// Drag a tile onto its neighbor (or tap one, then the other) to line up
/// three of a kind; every move lets the water rise. Clear tiles with stairs
/// on them to climb a floor — the board scrolls down a row and the water
/// falls a floor behind — and buckets to bail it out. The run ends when the
/// water reaches the kid on the landing; the score is the floor reached.
///
/// The rules hand back a whole move as a step script; the tray plays it
/// with input locked, and tells the scene when the water, the marks and
/// the floor change, so the HUD only ever shows what the board has shown.
final class FloodScene: MiniGameScene {
    private typealias Rules = FloodRules
    private typealias Cell = FloodRules.Cell

    private enum T {
        static let sideMargin: CGFloat = 12
        /// The ladder beside the board, and the gap between them. Cell side
        /// is `floor((width − 2 × sideMargin − ladder − gap) / 7)`: 47 pt on
        /// a 393 pt phone.
        static let ladderWidth: CGFloat = 36
        static let ladderGap: CGFloat = 4
        /// Board center, as a fraction of the height: just under the middle,
        /// toward the thumb.
        static let boardCenter: CGFloat = 0.44
        /// Drag this far, in cells, to swap.
        static let swipeThreshold: CGFloat = 0.35
        static let riseTime: TimeInterval = 0.35
        static let markFlight: TimeInterval = 0.5
        static let hintDelay: TimeInterval = 5
        static let demoDelay: TimeInterval = 0.45
        static let endDelay: TimeInterval = 1.8
        /// Water this close to the kid, in cells, and the kid starts to fret.
        static let worryMargin: Double = 2
    }

    private var game = FloodScene.newGame()
    private lazy var cellSide = floor((size.width - 2 * T.sideMargin - T.ladderWidth - T.ladderGap)
                                      / CGFloat(Rules.columns))
    private lazy var boardRect: CGRect = {
        let width = cellSide * CGFloat(Rules.columns)
        let height = cellSide * CGFloat(Rules.rows)
        let left = (size.width - T.ladderWidth - T.ladderGap - width) / 2 + T.ladderWidth + T.ladderGap
        return CGRect(x: left, y: size.height * T.boardCenter - height / 2, width: width, height: height)
    }()
    private lazy var tray = makeTray()
    private var shownCascade = 0
    private lazy var hud = FloodHUD(size: size)
    private lazy var water = FloodWater(size: size, boardRect: boardRect, cell: cellSide)
    private lazy var ladder = FloodLadder(rect: CGRect(x: boardRect.minX - T.ladderGap - T.ladderWidth,
                                                       y: boardRect.minY, width: T.ladderWidth,
                                                       height: boardRect.height), cell: cellSide)
    private var backdrop: SKSpriteNode?
    private let selection = SKShapeNode()

    /// A move is playing out: input waits.
    private var isPlaying = false
    private var gameEnded = false
    /// What the script has revealed so far; `game` is already at the end of
    /// the move.
    private var shownFloor = 1
    private var shownStairs = 0
    private var shownWater: Double = 0
    private var selected: Cell?
    private var touchCell: Cell?
    private var reader: SwipeReader?
    /// Seconds the board has sat ready without a touch.
    private var idle: TimeInterval = 0
    private var lastUpdate: TimeInterval = 0
    /// Bumped whenever the HUD jumps ahead of marks still in flight.
    private var markToken = 0

    // Debug/automation hooks: `simctl launch ... -flood.demo YES` plays the
    // greedy bot's move every 0.45 s (the simulator has no finger);
    // `-flood.floor 7` starts a run on floor 7, for the later backdrops and
    // the faster water.
    private let isDemo = UserDefaults.standard.bool(forKey: "flood.demo")

    override var isSecretOn: Bool { didSet { if view != nil { updateHUD() } } }

    private var isReady: Bool { !isHeld && !isPlaying && !gameEnded }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.06, green: 0.09, blue: 0.17, alpha: 1)
        addChild(tray)
        let side = cellSide
        selection.path = CGPath(roundedRect: CGRect(x: -side / 2, y: -side / 2, width: side, height: side),
                                cornerWidth: 10, cornerHeight: 10, transform: nil)
        selection.strokeColor = .white
        selection.lineWidth = 3
        selection.zPosition = 3
        addChild(selection)
        addChild(ladder)
        addChild(water)
        addChild(hud)
        deal()
    }

    private static func newGame() -> Rules.Game {
        let seed = UInt64.random(in: 1...UInt64.max)
        let floor = UserDefaults.standard.integer(forKey: "flood.floor")
        guard floor > 1 else { return Rules.Game(seed: seed) }
        return Rules.Game(board: Rules.Board(seed: seed), floor: floor, water: Rules.startWater)
    }

    /// Living room, bedroom, the rooftop shack, and round again: the house
    /// never runs out of floors.
    private static func backdropName(floor: Int) -> String {
        ["bg_flood_1f.jpg", "bg_flood_2f.jpg", "bg_flood_roof.jpg"][(floor - 1) % 3]
    }

    private func makeTray() -> FloodTray {
        let tray = FloodTray(frame: boardRect, cellSide: cellSide)
        tray.onRise = { [weak self] level in self?.rose(to: level) }
        tray.onWave = { [weak self] wave in self?.revealed(wave) }
        tray.onCollect = { [weak self] tally in self?.collected(tally) }
        tray.onClimb = { [weak self] climb, duration in self?.climbed(climb, over: duration) }
        tray.onShuffle = { [weak self] in self?.shuffled() }
        return tray
    }

    override func restart() {
        removeAction(forKey: "end")
        markToken += 1
        game = Self.newGame()
        gameEnded = false
        isPlaying = false
        deal()
    }

    private func deal() {
        tray.lay(game.board)
        shownFloor = game.floor
        shownStairs = game.stairs
        shownWater = game.water
        backdrop?.removeFromParent()
        backdrop = addBackdrop(Self.backdropName(floor: shownFloor))
        ladder.reset()
        water.show(shownWater, duration: 0)
        select(nil)
        idle = 0
        updateHUD()
    }

    private func updateHUD() {
        hud.show(floor: shownFloor, stairs: shownStairs, needed: Rules.stairsNeeded(floor: shownFloor),
                 water: shownWater)
        water.preview(from: shownWater, rise: Rules.rise(floor: shownFloor, pumped: isSecretOn))
        ladder.worry(shownWater >= Rules.floodLine - T.worryMargin)
    }

    // MARK: - Moves

    private func attempt(_ swap: Rules.Swap) {
        select(nil)
        guard game.board.contains(swap.to), let moved = game.board[swap.from],
              let other = game.board[swap.to] else { return }
        isPlaying = true
        AudioManager.shared.play("sfx_swap")
        game.isPumped = isSecretOn
        guard let steps = game.play(swap) else {
            Haptics.impact(.light)
            tray.refuse(swap) { [weak self] in self?.isPlaying = false }
            return
        }
        if (moved.special != nil && other.special != nil) || moved.special == .pump || other.special == .pump {
            Haptics.impact(.heavy)
        }
        if steps.contains(where: { if case .create = $0 { true } else { false } }) {
            Haptics.impact(.medium)
        }
        tray.play(steps) { [weak self] in self?.finishMove() }
    }

    private func finishMove() {
        isPlaying = false
        idle = 0
        assert(tray.shows(game.board), "the tray drifted from the board")
        if game.isOver {
            endGame()
        }
    }

    private func endGame() {
        gameEnded = true
        let floor = game.floor
        // Over the kid's head, and the kid goes under.
        water.show(Rules.floodLine + 1.6, duration: 0.7)
        ladder.drown()
        Haptics.notify(.error)
        AudioManager.shared.play("sfx_splash")
        AudioManager.shared.play("sfx_gameover")
        addChild(FloodStyle.banner(String(localized: "flood.flooded"), at: boardMiddle,
                                   duration: T.endDelay - 0.3, fill: FloodStyle.alarm, fontSize: 30))
        let tint = SKSpriteNode(color: FloodStyle.deep, size: size)
        tint.anchorPoint = .zero
        tint.zPosition = 35
        tint.alpha = 0
        addChild(tint)
        tint.run(.sequence([.wait(forDuration: 0.4), .fadeAlpha(to: 0.35, duration: 0.3)]))
        run(.sequence([.wait(forDuration: T.endDelay), .run { [weak self] in
            self?.onGameOver?(floor)
        }]), withKey: "end")
    }

    // MARK: - Script events

    private func rose(to level: Double) {
        shownWater = level
        water.show(level, duration: T.riseTime)
        AudioManager.shared.play("sfx_splash", volume: 0.3)
        updateHUD()
    }

    private func revealed(_ wave: Rules.Wave) {
        if wave.blasts.isEmpty {
            AudioManager.shared.play("sfx_pop2")
        } else {
            AudioManager.shared.play("sfx_boom", volume: 0.7)
            Haptics.impact(.medium)
            if !UIAccessibility.isReduceMotionEnabled {
                let shake = SKAction.sequence([.moveBy(x: 4, y: 0, duration: 0.03),
                                               .moveBy(x: -8, y: 0, duration: 0.06),
                                               .moveBy(x: 4, y: 0, duration: 0.03)])
                tray.run(shake)
            }
        }
        if wave.cascade >= 3, wave.cascade > shownCascade {
            addChild(FloodStyle.banner(String(localized: "flood.cascade \(wave.cascade)"),
                                       at: CGPoint(x: boardRect.midX, y: boardRect.maxY + 34), duration: 0.5,
                                       fontSize: 20))
        }
        shownCascade = wave.cascade
    }

    /// The wave's marks fly off — stairs up to the HUD, buckets down into
    /// the water — and count once they land.
    private func collected(_ tally: Rules.Tally) {
        let side = cellSide * 0.5
        for cell in tally.stairs {
            addChild(FloodStyle.flyingMark(.stairs, from: tray.point(cell), to: hud.stairsSpot, side: side))
        }
        for cell in tally.buckets {
            let start = tray.point(cell)
            addChild(FloodStyle.flyingMark(.bucket, from: start,
                                           to: CGPoint(x: start.x, y: water.surfaceY(shownWater)), side: side))
        }
        let token = markToken
        run(.sequence([.wait(forDuration: T.markFlight), .run { [weak self] in
            // A climb (or a restart) since then has already moved the HUD on.
            guard let self, markToken == token else { return }
            if !tally.stairs.isEmpty {
                AudioManager.shared.play("sfx_catch", volume: 0.6)
                hud.cheerStairs()
            }
            if !tally.buckets.isEmpty {
                AudioManager.shared.play("sfx_bucket")
                Haptics.impact(.light)
                water.show(tally.water, duration: T.riseTime)
            }
            shownStairs = tally.stairsHeld
            shownWater = tally.water
            updateHUD()
        }]))
    }

    /// Up a floor: the backdrop scrolls down with the board and the next
    /// floor's room comes in from above, the water falls away a floor.
    private func climbed(_ climb: Rules.Climb, over duration: TimeInterval) {
        markToken += 1
        shownFloor = climb.floor
        shownStairs = climb.stairsHeld
        shownWater = climb.water
        let next = addBackdrop(Self.backdropName(floor: climb.floor))
        next.position.y += size.height
        let scroll = SKAction.moveBy(x: 0, y: -size.height, duration: duration)
        scroll.timingMode = .easeInEaseOut
        next.run(scroll)
        backdrop?.run(.sequence([scroll, .removeFromParent()]))
        backdrop = next
        water.show(climb.water, duration: duration)
        ladder.hop()
        Haptics.notify(.success)
        AudioManager.shared.play("sfx_climb")
        addChild(FloodStyle.banner(String(localized: "flood.climbed \(climb.floor)"),
                                   at: CGPoint(x: boardRect.midX, y: boardRect.maxY + 34), duration: 1.0,
                                   fill: UIColor(red: 0.9, green: 0.56, blue: 0.1, alpha: 1)))
        hud.cheerFloor()
        updateHUD()
    }

    private func shuffled() {
        addChild(FloodStyle.banner(String(localized: "flood.shuffle"), at: boardMiddle,
                                   duration: 0.6))
    }

    private var boardMiddle: CGPoint {
        CGPoint(x: boardRect.midX, y: boardRect.midY)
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
        reader = SwipeReader(anchor: point, threshold: T.swipeThreshold * cellSide)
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

    /// A touch that never dragged is a tap: pick a tile, then its neighbor.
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
        // Freezes a playing script and the end countdown under the pause and
        // instructions overlays.
        speed = isHeld ? 0 : 1
        guard isReady else { return }
        idle += dt
        if isDemo {
            if idle >= T.demoDelay, let swap = game.board.bestSwap() {
                attempt(swap)
            }
        } else if idle >= T.hintDelay, !tray.isHinting, selected == nil, let swap = game.board.bestSwap() {
            tray.showHint(swap)
        }
    }
}
