import SpriteKit

/// "Lucky Doubles" — a 4×4 slide-and-merge on a New Year table. Swipe and
/// every red envelope slides that way; two of the same amount that meet
/// become one of double the amount, and a new 2 or 4 lands after every
/// swipe that moved anything. The first gold envelope of a run (2048) sets
/// off firecrackers and play goes on; the run ends when nothing can move.
///
/// `nodes` always mirrors the rules' board, the instant a swipe is played;
/// the animations only catch the picture up. A swipe during them snaps
/// every envelope to where it already is in the rules, then plays — input
/// never waits on an animation and never queues.
final class EnvelopesScene: MiniGameScene {
    private typealias Rules = EnvelopesRules
    private typealias Cell = EnvelopesRules.Cell

    private enum T {
        /// Cell side is `floor((width − 2 × sideMargin) / 4)`: 86 pt on a
        /// 393 pt phone.
        static let sideMargin: CGFloat = 24
        /// Board center, as a fraction of the height: just under the middle,
        /// toward the thumb.
        static let boardCenter: CGFloat = 0.44
        /// A swipe anywhere on the screen counts, so a short flick will do.
        static let swipeThreshold: CGFloat = 24
        static let slideTime: TimeInterval = 0.1
        static let popTime: TimeInterval = 0.1
        static let growTime: TimeInterval = 0.1
        static let popScale: CGFloat = 1.16
        /// From this amount on a merge throws a ring of gold glints; the
        /// small, constant merges stay quiet.
        static let glintFrom = 128
        /// Faster than the animations, so the demo exercises the snap too.
        static let demoInterval: TimeInterval = 0.15
        static let stuckDelay: TimeInterval = 0.3
        static let endDelay: TimeInterval = 1.4
    }

    private var game = EnvelopesScene.newGame()
    private var best: Int
    private lazy var cellSide = floor((size.width - 2 * T.sideMargin) / CGFloat(Rules.side))
    private lazy var boardRect: CGRect = {
        let width = cellSide * CGFloat(Rules.side)
        return CGRect(x: (size.width - width) / 2, y: size.height * T.boardCenter - width / 2,
                      width: width, height: width)
    }()
    private lazy var envelopeSize = EnvelopesStyle.envelopeSize(cell: cellSide)
    private lazy var hud = EnvelopesHUD(size: size)

    private var nodes: [Cell: EnvelopeNode] = [:]
    /// The second envelope of each merge, still sliding under its partner.
    private var leaving: [EnvelopeNode] = []
    private var reader: SwipeReader?
    private var gameEnded = false
    private var lastUpdate: TimeInterval = 0
    private var sinceDemoMove: TimeInterval = 0

    // Debug/automation hooks: `simctl launch ... -envelopes.demo YES` swipes
    // by the corner strategy every 0.15 s (the simulator has no finger);
    // `-envelopes.showcase YES` opens on a table one swipe down from the
    // gold envelope, with every smaller amount on show.
    private let isDemo = UserDefaults.standard.bool(forKey: "envelopes.demo")

    init(size: CGSize, best: Int) {
        self.best = best
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.5, green: 0.06, blue: 0.08, alpha: 1)
        addBackdrop("bg_envelopes.jpg")
        addChild(EnvelopesStyle.board(boardRect, cell: cellSide))
        addChild(hud)
        deal()
    }

    override func restart() {
        removeAction(forKey: "end")
        best = max(best, game.score)
        game = Self.newGame()
        gameEnded = false
        deal()
    }

    private static func newGame() -> Rules.Game {
        let seed = UInt64.random(in: 1...UInt64.max)
        guard UserDefaults.standard.bool(forKey: "envelopes.showcase") else { return Rules.Game(seed: seed) }
        return Rules.Game(board: Rules.Board([[0, 0, 0, 0],
                                              [8, 4, 2, 0],
                                              [1024, 64, 32, 16],
                                              [1024, 512, 256, 128]]), seed: seed)
    }

    private func deal() {
        finishAnimations()
        nodes.values.forEach { $0.removeFromParent() }
        nodes = [:]
        for cell in Rules.Board.cells where game.board[cell] != 0 {
            let node = makeNode(game.board[cell], at: cell)
            node.setScale(0.1)
            node.run(.scale(to: 1, duration: T.growTime))
            nodes[cell] = node
        }
        updateHUD()
    }

    private func makeNode(_ value: Int, at cell: Cell) -> EnvelopeNode {
        let node = EnvelopeNode(value: value, size: envelopeSize)
        node.position = point(cell)
        addChild(node)
        return node
    }

    private func point(_ cell: Cell) -> CGPoint {
        CGPoint(x: boardRect.minX + (CGFloat(cell.column) + 0.5) * cellSide,
                y: boardRect.minY + (CGFloat(cell.row) + 0.5) * cellSide)
    }

    private func updateHUD() {
        hud.show(score: game.score, best: max(best, game.score))
    }

    // MARK: - Swipes

    private func play(_ direction: Rules.Direction) {
        finishAnimations()
        guard let turn = game.slide(direction) else { return }
        AudioManager.shared.play("sfx_rustle")
        var next: [Cell: EnvelopeNode] = [:]
        for move in turn.slide.moves {
            guard let node = nodes[move.from] else { continue }
            let slide = SKAction.move(to: point(move.to), duration: T.slideTime)
            slide.timingMode = .easeOut
            if next[move.to] == nil {
                next[move.to] = node
                node.run(slide)
            } else {
                // The later of a merging pair slides under the first and goes.
                node.zPosition = 2
                leaving.append(node)
                node.run(.sequence([slide, .removeFromParent()]))
            }
        }
        for merge in turn.slide.merges {
            guard let node = next[merge.cell] else { continue }
            node.run(.sequence([.wait(forDuration: T.slideTime),
                                .run { [weak self, weak node] in
                                    node?.show(merge.value)
                                    self?.glint(merge)
                                },
                                .scale(to: T.popScale, duration: T.popTime / 2),
                                .scale(to: 1, duration: T.popTime / 2)]))
        }
        if let spawn = turn.spawn {
            let node = makeNode(spawn.value, at: spawn.cell)
            node.setScale(0)
            node.run(.sequence([.wait(forDuration: T.slideTime), .scale(to: 1, duration: T.growTime)]))
            next[spawn.cell] = node
        }
        nodes = next
        if let biggest = turn.slide.merges.map(\.value).max() {
            AudioManager.shared.play("sfx_coin")
            Haptics.impact(biggest >= 256 ? .medium : .light)
        }
        if turn.struckGold {
            celebrate()
        }
        updateHUD()
        if game.isOver {
            endGame()
        }
    }

    /// A big merge throws gold glints; Reduce Motion keeps the pop alone.
    private func glint(_ merge: Rules.Merge) {
        guard merge.value >= T.glintFrom, !UIAccessibility.isReduceMotionEnabled else { return }
        addChild(EnvelopesStyle.glint(at: point(merge.cell)))
    }

    /// Ends every envelope's animation where the rules already have it.
    private func finishAnimations() {
        leaving.forEach { $0.removeFromParent() }
        leaving = []
        for (cell, node) in nodes {
            node.removeAllActions()
            node.position = point(cell)
            node.setScale(1)
            node.zPosition = 3
            node.show(game.board[cell])
        }
    }

    /// The run's first gold envelope: a string of firecrackers either side
    /// of the table and the New Year blessing. Play goes on underneath.
    private func celebrate() {
        Haptics.notify(.success)
        AudioManager.shared.play("sfx_frenzy")
        AudioManager.shared.play("sfx_firecracker")
        // Between the HUD and the tray, so the strings never cover the board.
        let top = size.height - 128
        let length = min(190, top - boardRect.maxY - 24)
        if !UIAccessibility.isReduceMotionEnabled {
            for x in [boardRect.minX + 34, boardRect.maxX - 34] {
                addChild(EnvelopesStyle.firecrackers(hangingFrom: CGPoint(x: x, y: top), length: length))
            }
        }
        addChild(EnvelopesStyle.banner(String(localized: "envelopes.fortune"),
                                       at: CGPoint(x: size.width / 2, y: boardRect.maxY + 56), duration: 1.6))
    }

    private func endGame() {
        gameEnded = true
        reader = nil
        let score = game.score
        // The last swipe plays out before the table is called stuck.
        run(.sequence([.wait(forDuration: T.stuckDelay), .run { [weak self] in
            guard let self else { return }
            Haptics.notify(.error)
            AudioManager.shared.play("sfx_gameover")
            addChild(EnvelopesStyle.banner(String(localized: "envelopes.stuck"),
                                           at: CGPoint(x: boardRect.midX, y: boardRect.midY),
                                           duration: T.endDelay - 0.4))
        }, .wait(forDuration: T.endDelay), .run { [weak self] in
            self?.onGameOver?(score)
        }]), withKey: "end")
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        reader = nil
        guard !isHeld, !gameEnded, let point = touches.first?.location(in: self),
              !isUnderPauseButton(point) else { return }
        reader = SwipeReader(anchor: point, threshold: T.swipeThreshold)
    }

    /// One swipe per touch: the first direction read plays, the rest of
    /// that touch is ignored.
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, !gameEnded, var reader, let point = touches.first?.location(in: self),
              let direction = reader.update(to: point) else { return }
        self.reader = nil
        play(direction)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        reader = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        reader = nil
    }

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 0.1)
        lastUpdate = currentTime
        // Freezes the animations and the end countdown under the pause and
        // instructions overlays.
        speed = isHeld ? 0 : 1
        guard isDemo, !isHeld, !gameEnded else { return }
        sinceDemoMove += dt
        if sinceDemoMove >= T.demoInterval, let direction = Rules.demoChoice(game.board) {
            sinceDemoMove = 0
            play(direction)
        }
    }
}
