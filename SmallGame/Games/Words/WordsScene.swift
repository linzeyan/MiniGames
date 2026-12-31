import AVFoundation
import SpriteKit

/// "Letter Cross" — a crossword fill in English class. Words cross on a page
/// of four-line exercise paper; some letters are printed in, and the missing
/// ones wait below as vocabulary cards. Tap a square, tap a card. A word is
/// checked the moment it's full: right locks it and reads it aloud, wrong
/// turns it red. No timer and no losing; the levels cleared are the record.
final class WordsScene: MiniGameScene {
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
        /// Slower than the default for learners, still a natural voice.
        static let speechRate: Float = 0.42
    }

    private var level: Int
    private var board: CrossFillBoard?
    private let levelPlate = ChromePlate(icon: .flag, fill: WordsStyle.plate, height: T.pillHeight + 6,
                                         minWidth: T.pillWidth, fontSize: 19)
    private let hintButton = WordsStyle.hintButton(radius: T.hintRadius)
    private lazy var speech = AVSpeechSynthesizer()
    private static let voice = AVSpeechSynthesisVoice(language: "en-US")
    /// Cleared: the celebration plays, then any tap deals the next level.
    private var isClearing = false
    private var awaitsNext = false

    // Debug/automation hook: `simctl launch ... -words.demo YES` fills a
    // right card every 0.4 s, and once a level a wrong one to show the red
    // judgement — without touch input, the only way to watch a level play
    // out on a simulator.
    private let isDemo = UserDefaults.standard.bool(forKey: "words.demo")
    private var nextDemoStep: TimeInterval = 0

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
        Task.detached(priority: .utility) {
            try? await Task.sleep(for: .seconds(1))
            _ = AVSpeechSynthesizer()
        }
        backgroundColor = UIColor(red: 0.2, green: 0.26, blue: 0.24, alpha: 1)
        addBackdrop("bg_words.jpg")
        levelPlate.position = CGPoint(x: T.hudInset, y: hudY)
        levelPlate.zPosition = 10
        addChild(levelPlate)
        addChild(hintButton)
        deal()
    }

    override func willMove(from view: SKView) {
        speech.stopSpeaking(at: .immediate)
    }

    override var levelPlace: LevelPlace? { LevelPlace(line: LevelLine(game: .words), level: level) }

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
        let board = CrossFillBoard(puzzle: WordsRules.puzzle(level: level), style: WordsStyle.board,
                                   frame: CGRect(x: 0, y: bottom, width: size.width, height: top - bottom))
        board.onEvent = { [weak self] event in self?.handle(event) }
        addChild(board)
        self.board = board
        levelPlate.text = String(localized: "words.level \(level)")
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
                say(slot)
            } else {
                AudioManager.shared.play("sfx_wrong")
                Haptics.notify(.warning)
                if isDemo { nextDemoStep += T.demoMistake }
            }
        case .tappedLocked(let slot):
            say(slot)
        case .cleared:
            clearLevel()
        }
    }

    /// Reads a locked word aloud, in a US voice the system has offline.
    /// Lowercase, so a short word isn't spelled out as an acronym. Silent
    /// with sound effects off, like every other cue.
    private func say(_ slot: Int) {
        guard AudioManager.shared.isSoundEffectsEnabled,
              let answer = board?.session.puzzle.slots[slot].answer else { return }
        let utterance = AVSpeechUtterance(string: String(answer).lowercased())
        utterance.voice = Self.voice
        utterance.rate = T.speechRate
        speech.speak(utterance)
    }

    private func clearLevel() {
        isClearing = true
        onRecord?(markCleared())
        AudioManager.shared.play("sfx_frenzy")
        Haptics.notify(.success)
        var steps: [SKAction] = [.wait(forDuration: T.celebration), .run { [weak self] in
            guard let self else { return }
            awaitsNext = true
            addChild(WordsStyle.banner(String(localized: "words.cleared"), at: bannerPoint))
        }]
        if isDemo {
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

/// Letter Cross's look: four-line exercise paper for the board, white
/// vocabulary cards with a red top edge for the bank.
enum WordsStyle {
    private static let ink = UIColor(red: 0.16, green: 0.18, blue: 0.24, alpha: 1)
    private static let pencil = UIColor(red: 0.12, green: 0.32, blue: 0.7, alpha: 1)
    private static let cardRed = UIColor(red: 0.84, green: 0.22, blue: 0.2, alpha: 1)
    /// The HUD's school blue, the pencil case's on the desk.
    static let plate = UIColor(red: 0.2, green: 0.45, blue: 0.78, alpha: 1)
    static let cleared = UIColor(red: 0.22, green: 0.6, blue: 0.36, alpha: 1)

    static let board = CrossFillBoard.Style(
        fontName: "ChalkboardSE-Bold", fontScale: 0.58, baseline: -0.14,
        ink: ink, pencil: pencil, tileInk: ink,
        cell: paper, tile: card,
        givenTint: UIColor(red: 0.93, green: 0.92, blue: 0.88, alpha: 1),
        wordTint: UIColor(red: 0.84, green: 0.91, blue: 1, alpha: 1),
        cursorTint: UIColor(red: 1, green: 0.9, blue: 0.5, alpha: 1),
        lockedTint: UIColor(red: 0.7, green: 0.9, blue: 0.68, alpha: 1),
        wrongTint: UIColor(red: 1, green: 0.62, blue: 0.6, alpha: 1),
        dust: UIColor(red: 1, green: 0.84, blue: 0.3, alpha: 1))

    /// A square of English exercise paper: four guide lines, the third — the
    /// baseline capitals stand on — in red; a faint tooth, a lighter top and
    /// the ink outline every sprite on the desk has.
    private static func paper(_ side: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let rect = CGRect(x: 0, y: 0, width: side, height: side)
            let shape = UIBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), cornerRadius: side * 0.1)
            UIColor(red: 1, green: 0.995, blue: 0.98, alpha: 1).setFill()
            shape.fill()
            context.cgContext.saveGState()
            shape.addClip()
            UIColor(red: 0.6, green: 0.55, blue: 0.45, alpha: 0.1).setFill()
            UIRectFill(CGRect(x: 0, y: side * 0.78, width: side, height: side * 0.22))
            grain(in: rect, context: context.cgContext)
            context.cgContext.restoreGState()
            for (index, fraction) in [0.22, 0.42, 0.64, 0.84].enumerated() {
                let y = side * fraction
                (index == 2 ? cardRed.withAlphaComponent(0.55) : UIColor(red: 0.35, green: 0.5, blue: 0.7, alpha: 0.35))
                    .setStroke()
                let line = UIBezierPath()
                line.move(to: CGPoint(x: side * 0.08, y: y))
                line.addLine(to: CGPoint(x: side * 0.92, y: y))
                line.lineWidth = 1
                line.stroke()
            }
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

    /// A vocabulary card: white card stock, a red band along the top, an
    /// ink outline.
    private static func card(_ size: CGSize) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { context in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            let shape = UIBezierPath(roundedRect: rect, cornerRadius: 7)
            UIColor(red: 0.995, green: 0.985, blue: 0.96, alpha: 1).setFill()
            shape.fill()
            context.cgContext.saveGState()
            shape.addClip()
            cardRed.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.14))
            UIColor(red: 0.6, green: 0.55, blue: 0.45, alpha: 0.12).setFill()
            UIRectFill(CGRect(x: 0, y: size.height * 0.8, width: size.width, height: size.height * 0.2))
            grain(in: rect, context: context.cgContext)
            context.cgContext.restoreGState()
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
