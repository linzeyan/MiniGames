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
    private let levelLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let hintButton = WordsStyle.button("lightbulb.fill", radius: T.hintRadius)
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
        let pill = WordsStyle.pill(CGRect(x: T.hudInset, y: hudY - T.pillHeight / 2,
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

    override func willMove(from view: SKView) {
        speech.stopSpeaking(at: .immediate)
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
        levelLabel.text = String(localized: "words.level \(level)")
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
        onRecord?(level)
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

/// Letter Cross's look: four-line exercise paper for the board, white
/// vocabulary cards with a red top edge for the bank.
enum WordsStyle {
    private static let ink = UIColor(red: 0.16, green: 0.18, blue: 0.24, alpha: 1)
    private static let pencil = UIColor(red: 0.12, green: 0.32, blue: 0.7, alpha: 1)
    private static let cardRed = UIColor(red: 0.84, green: 0.22, blue: 0.2, alpha: 1)

    static let board = CrossFillBoard.Style(
        fontName: "ChalkboardSE-Bold", fontScale: 0.58, baseline: -0.14,
        ink: ink, pencil: pencil, tileInk: ink,
        cell: paper, tile: card,
        givenTint: UIColor(red: 0.93, green: 0.92, blue: 0.88, alpha: 1),
        wordTint: UIColor(red: 0.84, green: 0.91, blue: 1, alpha: 1),
        cursorTint: UIColor(red: 1, green: 0.9, blue: 0.5, alpha: 1),
        lockedTint: UIColor(red: 0.7, green: 0.9, blue: 0.68, alpha: 1),
        wrongTint: UIColor(red: 1, green: 0.62, blue: 0.6, alpha: 1))

    /// A square of English exercise paper: four guide lines, the third — the
    /// baseline capitals stand on — in red.
    private static func paper(_ side: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
            let rect = CGRect(x: 0, y: 0, width: side, height: side)
            UIColor.white.setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: side * 0.12).fill()
            for (index, fraction) in [0.22, 0.42, 0.64, 0.84].enumerated() {
                let y = side * fraction
                (index == 2 ? cardRed.withAlphaComponent(0.45) : UIColor(white: 0.55, alpha: 0.35)).setStroke()
                let line = UIBezierPath()
                line.move(to: CGPoint(x: side * 0.08, y: y))
                line.addLine(to: CGPoint(x: side * 0.92, y: y))
                line.lineWidth = 1
                line.stroke()
            }
            UIColor(white: 0, alpha: 0.12).setStroke()
            let edge = UIBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: side * 0.12)
            edge.lineWidth = 1
            edge.stroke()
        }
    }

    /// A vocabulary card: white card stock, a red band along the top.
    private static func card(_ size: CGSize) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { _ in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            let shape = UIBezierPath(roundedRect: rect, cornerRadius: 6)
            UIColor(red: 0.99, green: 0.98, blue: 0.95, alpha: 1).setFill()
            shape.fill()
            shape.addClip()
            cardRed.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.13))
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
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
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
