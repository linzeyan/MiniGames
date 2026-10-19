import SpriteKit

/// "Idiom Cross" — a crossword fill in Chinese class. Four-character idioms
/// and a few sayings cross on the green squares of a composition book; some
/// characters are printed in, and the missing ones wait below as character
/// cards. Tap a square, tap a card. An entry is checked the moment it's full:
/// right locks it, wrong turns it red. Tap a locked entry to read what the
/// MOE dictionary says it means. No timer and no losing; the levels cleared
/// are the record.
final class IdiomsScene: MiniGameScene {
    private enum T {
        static let pillWidth: CGFloat = 128
        static let pillHeight: CGFloat = 36
        static let hudInset: CGFloat = 16
        static let hintRadius: CGFloat = 24
        /// Below the HUD row, and above the home indicator.
        static let topClearance: CGFloat = 20
        static let bottomMargin: CGFloat = 12
        static let demoInterval: TimeInterval = 0.4
        /// The demo leaves its one mistake on show this much longer.
        static let demoMistake: TimeInterval = 1.2
        /// The board's own celebration, before "tap to go on" shows.
        static let celebration: TimeInterval = 0.8
        /// The demo's pause on a cleared level, long enough to read the banner.
        static let demoAdvance: TimeInterval = 2.5
    }

    private var level: Int
    private var board: CrossFillBoard?
    private let levelLabel = SKLabelNode(fontNamed: IdiomsStyle.hudFont)
    private let hintButton = IdiomsStyle.button("lightbulb.fill", radius: T.hintRadius)
    /// Cleared: the celebration plays, then any tap deals the next level.
    private var isClearing = false
    private var awaitsNext = false

    // Debug/automation hook: `simctl launch ... -idioms.demo YES` fills a
    // right card every 0.4 s, and once a level a wrong one to show the red
    // judgement — without touch input, the only way to watch a level play
    // out on a simulator.
    private let isDemo = UserDefaults.standard.bool(forKey: "idioms.demo")
    private var nextDemoStep: TimeInterval = 0
    // Debug/automation hook: `-idioms.card N` opens entry N's definition
    // card the moment the demo locks it, as a tap on it would, and keeps
    // the demo on that level.
    private let demoCard = UserDefaults.standard.string(forKey: "idioms.card").flatMap { Int($0) }

    init(size: CGSize, level: Int) {
        self.level = level
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The window's safe area: the HUD sits under the Dynamic Island on newer
    /// phones and at the very top on a home-button phone, where the space
    /// matters for the board.
    private var insets: UIEdgeInsets {
        view?.window?.safeAreaInsets
            ?? (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow?.safeAreaInsets ?? .zero
    }

    private var hudY: CGFloat { size.height - max(insets.top, 12) - T.pillHeight / 2 }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.36, green: 0.27, blue: 0.2, alpha: 1)
        addBackdrop("bg_idioms.jpg")
        let pill = IdiomsStyle.pill(CGRect(x: T.hudInset, y: hudY - T.pillHeight / 2,
                                           width: T.pillWidth, height: T.pillHeight))
        levelLabel.fontSize = 17
        levelLabel.fontColor = .white
        levelLabel.verticalAlignmentMode = .center
        levelLabel.position = CGPoint(x: T.hudInset + T.pillWidth / 2, y: hudY)
        levelLabel.zPosition = 11
        addChild(pill)
        addChild(levelLabel)
        hintButton.position = CGPoint(x: T.hudInset + T.pillWidth + 16 + T.hintRadius, y: hudY)
        addChild(hintButton)
        deal()
    }

    /// GameHostView's restart (never reached: the puzzle has no game over)
    /// deals the level again.
    override func restart() {
        deal()
    }

    private func deal() {
        removeAction(forKey: "clear")
        children.filter { $0.name == "banner" }.forEach { $0.removeFromParent() }
        isClearing = false
        awaitsNext = false
        board?.removeFromParent()
        let top = hudY - T.pillHeight / 2 - T.topClearance
        let bottom = max(insets.bottom, T.bottomMargin)
        let board = CrossFillBoard(puzzle: IdiomsRules.puzzle(level: level), style: IdiomsStyle.board,
                                   frame: CGRect(x: 0, y: bottom, width: size.width, height: top - bottom))
        board.onEvent = { [weak self] event in self?.handle(event) }
        addChild(board)
        self.board = board
        levelLabel.text = String(localized: "idioms.level \(level)")
    }

    private func handle(_ event: CrossFillBoard.Event) {
        switch event {
        case .placed, .returned:
            AudioManager.shared.play("sfx_tile")
        case .judged(let slot, let isCorrect):
            if isCorrect {
                AudioManager.shared.play("sfx_right")
                Haptics.impact(.light)
                if isDemo, slot == demoCard { showDefinition(slot) }
            } else {
                AudioManager.shared.play("sfx_wrong")
                Haptics.notify(.warning)
                if isDemo { nextDemoStep += T.demoMistake }
            }
        case .tappedLocked(let slot):
            showDefinition(slot)
        case .cleared:
            clearLevel()
        }
    }

    /// The dictionary's definition of a locked entry, verbatim and whole —
    /// the license forbids trimming it — on GameHostView's text card.
    private func showDefinition(_ slot: Int) {
        guard let answer = board?.session.puzzle.slots[slot].answer,
              let record = IdiomsRules.record(answer) else { return }
        let source = switch record.source {
        case .idioms: String(localized: "idioms.source.idioms")
        case .revised: String(localized: "idioms.source.revised")
        }
        onShowText?(TextCard(title: record.headword, body: record.definition, source: source))
    }

    private func clearLevel() {
        isClearing = true
        onRecord?(level)
        AudioManager.shared.play("sfx_frenzy")
        Haptics.notify(.success)
        var steps: [SKAction] = [.wait(forDuration: T.celebration), .run { [weak self] in
            guard let self else { return }
            awaitsNext = true
            addChild(IdiomsStyle.banner(String(localized: "idioms.cleared"), at: bannerPoint))
        }]
        if isDemo, demoCard == nil {
            steps += [.wait(forDuration: T.demoAdvance), .run { [weak self] in self?.nextLevel() }]
        }
        run(.sequence(steps), withKey: "clear")
    }

    private func nextLevel() {
        level += 1
        deal()
    }

    /// Over the bank, emptied by the clear: the solved board stays in view.
    private var bannerPoint: CGPoint {
        CGPoint(x: size.width / 2, y: board.map { max($0.bankFrame.midY, $0.bankFrame.minY + 30) } ?? size.height / 2)
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, let point = touches.first?.location(in: self), !isUnderPauseButton(point) else { return }
        if awaitsNext {
            nextLevel()
        } else if isClearing {
            return
        } else if hypot(point.x - hintButton.position.x, point.y - hintButton.position.y) < T.hintRadius + 10 {
            board?.hint()
        } else {
            board?.touch(at: point)
        }
    }

    override func update(_ currentTime: TimeInterval) {
        guard isDemo, !isHeld, !isClearing, currentTime >= nextDemoStep else { return }
        nextDemoStep = currentTime + T.demoInterval
        board?.playDemoStep()
    }
}

/// Idiom Cross's look: the green squares of a composition book (稿紙) for
/// the board, character cards (生字卡) with a red guide cross for the bank,
/// all in the system's PingFang TC.
enum IdiomsStyle {
    /// The board's and the cards' characters, givens and written-in alike;
    /// their colors tell them apart.
    static let fontName = "PingFangTC-Semibold"
    static let hudFont = "PingFangTC-Semibold"
    private static let ink = UIColor(red: 0.13, green: 0.12, blue: 0.11, alpha: 1)
    private static let pencil = UIColor(red: 0.1, green: 0.3, blue: 0.62, alpha: 1)
    private static let gridGreen = UIColor(red: 0.3, green: 0.58, blue: 0.4, alpha: 1)
    private static let cardRed = UIColor(red: 0.82, green: 0.24, blue: 0.2, alpha: 1)

    static let board = CrossFillBoard.Style(
        fontName: fontName, fontScale: 0.6, baseline: -0.21,
        ink: ink, pencil: pencil, tileInk: ink,
        cell: paper, tile: card,
        givenTint: UIColor(red: 0.93, green: 0.91, blue: 0.86, alpha: 1),
        wordTint: UIColor(red: 0.84, green: 0.91, blue: 1, alpha: 1),
        cursorTint: UIColor(red: 1, green: 0.9, blue: 0.5, alpha: 1),
        lockedTint: UIColor(red: 0.72, green: 0.9, blue: 0.66, alpha: 1),
        wrongTint: UIColor(red: 1, green: 0.62, blue: 0.6, alpha: 1),
        minCell: 36, tileOffset: 0) // the card's guide square is centered

    /// One square of composition paper: cream, ruled in green.
    private static func paper(_ side: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
            let rect = CGRect(x: 0, y: 0, width: side, height: side)
            UIColor(red: 1, green: 0.99, blue: 0.96, alpha: 1).setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: side * 0.06).fill()
            gridGreen.withAlphaComponent(0.85).setStroke()
            let edge = UIBezierPath(rect: rect.insetBy(dx: 1.25, dy: 1.25))
            edge.lineWidth = 1.5
            edge.stroke()
        }
    }

    /// A character card: white card stock with the red dashed guide cross
    /// (田字格) children write their characters on.
    private static func card(_ size: CGSize) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { _ in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            let shape = UIBezierPath(roundedRect: rect, cornerRadius: 6)
            UIColor(red: 0.99, green: 0.98, blue: 0.95, alpha: 1).setFill()
            shape.fill()
            let square = rect.insetBy(dx: 4, dy: (rect.height - rect.width + 8) / 2)
            cardRed.withAlphaComponent(0.55).setStroke()
            let frame = UIBezierPath(rect: square)
            frame.lineWidth = 1
            frame.stroke()
            let cross = UIBezierPath()
            cross.move(to: CGPoint(x: square.midX, y: square.minY))
            cross.addLine(to: CGPoint(x: square.midX, y: square.maxY))
            cross.move(to: CGPoint(x: square.minX, y: square.midY))
            cross.addLine(to: CGPoint(x: square.maxX, y: square.midY))
            cross.lineWidth = 0.75
            cross.setLineDash([2, 2], count: 2, phase: 0)
            cardRed.withAlphaComponent(0.4).setStroke()
            cross.stroke()
            UIColor(white: 0, alpha: 0.25).setStroke()
            shape.lineWidth = 1.5
            shape.stroke()
        }
    }

    static func pill(_ rect: CGRect) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: rect.height / 2)
        pill.fillColor = UIColor(white: 0, alpha: 0.35)
        pill.strokeColor = .clear
        pill.zPosition = 10
        return pill
    }

    /// Centered announcement on a pill; it stays until the next level is dealt.
    static func banner(_ text: String, at position: CGPoint) -> SKNode {
        let label = SKLabelNode(fontNamed: hudFont)
        label.text = text
        label.fontSize = 17
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        let width = label.frame.width + 32
        let banner = pill(CGRect(x: -width / 2, y: -22, width: width, height: 44))
        banner.fillColor = UIColor(white: 0, alpha: 0.6)
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 20
        banner.name = "banner"
        banner.setScale(0.6)
        banner.run(.scale(to: 1, duration: 0.15))
        return banner
    }

    /// A round HUD button showing an SF Symbol.
    static func button(_ symbol: String, radius: CGFloat) -> SKShapeNode {
        let disc = SKShapeNode(circleOfRadius: radius)
        disc.fillColor = UIColor(white: 0, alpha: 0.35)
        disc.strokeColor = UIColor(white: 1, alpha: 0.3)
        disc.lineWidth = 1
        disc.zPosition = 10
        let config = UIImage.SymbolConfiguration(pointSize: radius * 0.8, weight: .bold)
        if let symbol = UIImage(systemName: symbol, withConfiguration: config)?
            .withTintColor(UIColor(red: 1, green: 0.86, blue: 0.4, alpha: 1), renderingMode: .alwaysOriginal) {
            // Redrawn at screen scale; a symbol's own image can come out soft as a texture.
            let image = UIGraphicsImageRenderer(size: symbol.size).image { _ in symbol.draw(at: .zero) }
            disc.addChild(SKSpriteNode(texture: SKTexture(image: image), size: symbol.size))
        }
        return disc
    }
}
