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
    private let levelPlate = ChromePlate(icon: .flag, fill: IdiomsStyle.plate, height: T.pillHeight + 6,
                                         minWidth: T.pillWidth, fontSize: 19)
    private let hintButton = IdiomsStyle.hintButton(radius: T.hintRadius)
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
        levelPlate.position = CGPoint(x: T.hudInset, y: hudY)
        levelPlate.zPosition = 10
        addChild(levelPlate)
        addChild(hintButton)
        deal()
    }

    override var levelPlace: LevelPlace? { LevelPlace(line: LevelLine(game: .idioms), level: level) }

    override func open(level: Int) {
        removeAction(forKey: "clear")
        self.level = level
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
        levelPlate.text = String(localized: "idioms.level \(level)")
        hintButton.position = CGPoint(x: T.hudInset + levelPlate.size.width + 14 + T.hintRadius, y: hudY)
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
        onRecord?(markCleared())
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
        open(level: upNext)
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
            hintButton.run(.sequence([.scale(to: 0.96, duration: 0.05), .scale(to: 1, duration: 0.1)]))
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
    private static let ink = UIColor(red: 0.13, green: 0.12, blue: 0.11, alpha: 1)
    private static let pencil = UIColor(red: 0.1, green: 0.3, blue: 0.62, alpha: 1)
    private static let gridGreen = UIColor(red: 0.3, green: 0.58, blue: 0.4, alpha: 1)
    private static let cardRed = UIColor(red: 0.82, green: 0.24, blue: 0.2, alpha: 1)
    /// The HUD's cinnabar, a seal's red.
    static let plate = UIColor(red: 0.72, green: 0.2, blue: 0.16, alpha: 1)
    static let cleared = UIColor(red: 0.72, green: 0.2, blue: 0.16, alpha: 1)

    static let board = CrossFillBoard.Style(
        fontName: fontName, fontScale: 0.6, baseline: -0.21,
        ink: ink, pencil: pencil, tileInk: ink,
        cell: paper, tile: card,
        givenTint: UIColor(red: 0.93, green: 0.91, blue: 0.86, alpha: 1),
        wordTint: UIColor(red: 0.84, green: 0.91, blue: 1, alpha: 1),
        cursorTint: UIColor(red: 1, green: 0.9, blue: 0.5, alpha: 1),
        lockedTint: UIColor(red: 0.72, green: 0.9, blue: 0.66, alpha: 1),
        wrongTint: UIColor(red: 1, green: 0.62, blue: 0.6, alpha: 1),
        minCell: 36, tileOffset: 0, // the card's guide square is centered
        dust: UIColor(red: 0.12, green: 0.11, blue: 0.1, alpha: 0.85))

    /// One square of composition paper: cream, ruled in green, with a faint
    /// tooth, a lighter top and the ink outline every sprite on the desk has.
    private static func paper(_ side: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let rect = CGRect(x: 0, y: 0, width: side, height: side)
            let shape = UIBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), cornerRadius: side * 0.07)
            UIColor(red: 1, green: 0.985, blue: 0.94, alpha: 1).setFill()
            shape.fill()
            context.cgContext.saveGState()
            shape.addClip()
            UIColor(red: 0.6, green: 0.5, blue: 0.35, alpha: 0.1).setFill()
            UIRectFill(CGRect(x: 0, y: side * 0.78, width: side, height: side * 0.22))
            grain(in: rect, context: context.cgContext)
            context.cgContext.restoreGState()
            gridGreen.withAlphaComponent(0.9).setStroke()
            let frame = UIBezierPath(rect: rect.insetBy(dx: side * 0.08, dy: side * 0.08))
            frame.lineWidth = 1.5
            frame.stroke()
            Chrome.ink.withAlphaComponent(0.85).setStroke()
            shape.lineWidth = 1.75
            shape.stroke()
        }
    }

    /// Paper tooth: a scatter of faint specks, the same every time.
    private static func grain(in rect: CGRect, context: CGContext) {
        var seed: UInt64 = 0x9E37_79B9
        for _ in 0..<Int(rect.width * rect.height / 40) {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let x = CGFloat(seed >> 40 & 0xFFFF) / 65_535 * rect.width
            let y = CGFloat(seed >> 20 & 0xFFFF) / 65_535 * rect.height
            context.setFillColor(UIColor(white: seed & 1 == 0 ? 0.55 : 1, alpha: 0.12).cgColor)
            context.fill(CGRect(x: x, y: y, width: 1, height: 1))
        }
    }

    /// A character card: cream card stock with the red dashed guide cross
    /// (田字格) children write their characters on, and an ink outline.
    private static func card(_ size: CGSize) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { context in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            let shape = UIBezierPath(roundedRect: rect, cornerRadius: 7)
            UIColor(red: 0.995, green: 0.98, blue: 0.94, alpha: 1).setFill()
            shape.fill()
            context.cgContext.saveGState()
            shape.addClip()
            UIColor(red: 0.6, green: 0.5, blue: 0.35, alpha: 0.12).setFill()
            UIRectFill(CGRect(x: 0, y: size.height * 0.82, width: size.width, height: size.height * 0.18))
            grain(in: rect, context: context.cgContext)
            context.cgContext.restoreGState()
            let square = rect.insetBy(dx: 5, dy: (rect.height - rect.width + 10) / 2)
            cardRed.withAlphaComponent(0.7).setStroke()
            let frame = UIBezierPath(rect: square)
            frame.lineWidth = 1.25
            frame.stroke()
            let cross = UIBezierPath()
            cross.move(to: CGPoint(x: square.midX, y: square.minY))
            cross.addLine(to: CGPoint(x: square.midX, y: square.maxY))
            cross.move(to: CGPoint(x: square.minX, y: square.midY))
            cross.addLine(to: CGPoint(x: square.maxX, y: square.midY))
            cross.lineWidth = 1
            cross.setLineDash([3, 2], count: 2, phase: 0)
            cardRed.withAlphaComponent(0.6).setStroke()
            cross.stroke()
            Chrome.ink.setStroke()
            shape.lineWidth = 2
            shape.stroke()
        }
    }

    /// A banner on a plate; it stays until the next level is dealt.
    static func banner(_ text: String, at position: CGPoint) -> SKNode {
        let label = Chrome.label(text, font: Chrome.textFont(size: 20))
        let banner = Chrome.plateNode(size: CGSize(width: label.frame.width + 44, height: 50), fill: cleared)
        label.zPosition = 1
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 20
        banner.name = "banner"
        banner.alpha = 0
        banner.setScale(0.96)
        let enter = SKAction.group([.fadeIn(withDuration: 0.18), .scale(to: 1, duration: 0.18)])
        enter.timingMode = .easeOut
        banner.run(enter)
        return banner
    }

    /// The hint: a light bulb on a round HUD plate.
    static func hintButton(radius: CGFloat) -> SKNode {
        let button = Chrome.plateNode(size: CGSize(width: radius * 2, height: radius * 2), fill: plate, radius: radius)
        button.zPosition = 10
        let bulb = SKSpriteNode(imageNamed: "words_bulb")
        bulb.size = CGSize(width: radius * 1.35, height: radius * 1.35)
        bulb.zPosition = 1
        button.addChild(bulb)
        return button
    }
}
