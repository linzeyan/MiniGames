import SpriteKit
import SwiftUI

/// Hosts a game scene inside SwiftUI: renders the SKScene full-screen and
/// owns the pause / game-over overlays plus high-score persistence, so every
/// game gets identical chrome for free.
struct GameHostView: View {
    let game: GameID
    let makeScene: (CGSize) -> MiniGameScene

    @Environment(\.dismiss) private var dismiss
    @State private var host = SceneHolder()
    @State private var isPaused = false
    @State private var finalScore: Int?
    @State private var isNewRecord = false
    @State private var showInstructions: Bool
    @State private var textCard: TextCard?
    @State private var textCardHeight: CGFloat = 0
    @State private var shownScore = 0
    @State private var showsRecordStamp = false
    @State private var tally: [TallyItem] = []
    @State private var note: String?
    @State private var rulesHeight: CGFloat = 0
    @ScaledMetric(relativeTo: .callout) private var pictureSide: CGFloat = 36
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private let scores = ScoreStore()
    private let settings = SettingsStore()

    init(game: GameID, makeScene: @escaping (CGSize) -> MiniGameScene) {
        self.game = game
        self.makeScene = makeScene
        // First play per game: explain the controls before anything moves.
        _showInstructions = State(initialValue: !SettingsStore().hasSeenTutorial(for: game))
        #if DEBUG
        // Debug/automation hook: `-host.card pause|over [-host.score N -host.record YES
        // -host.tally fish_tuna:2,fish_anchovy:5 -host.note text]` opens that card at launch,
        // for screenshots of the shared cards.
        let defaults = UserDefaults.standard
        switch defaults.string(forKey: "host.card") {
        case "pause": _isPaused = State(initialValue: true)
        case "over":
            _finalScore = State(initialValue: defaults.integer(forKey: "host.score"))
            _isNewRecord = State(initialValue: defaults.bool(forKey: "host.record"))
            let items = (defaults.string(forKey: "host.tally") ?? "").split(separator: ",").compactMap { pair in
                let parts = pair.split(separator: ":")
                return parts.count == 2 ? TallyItem(sprite: String(parts[0]), name: String(parts[0]),
                                                    count: Int(parts[1]) ?? 0) : nil
            }
            _tally = State(initialValue: items)
            _note = State(initialValue: defaults.string(forKey: "host.note"))
        default: break
        }
        #endif
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                SpriteView(scene: hostedScene(size: proxy.size))
                    .ignoresSafeArea()
                    .onChange(of: showInstructions) { syncHold() }
                    .onChange(of: isPaused) { syncHold() }
                    .onChange(of: textCard) { syncHold() }

                overlayControls

                if let card = textCard {
                    textCardOverlay(card, screen: proxy.size)
                }
                if showInstructions {
                    instructionsOverlay(screen: proxy.size)
                }
                if isPaused {
                    pauseOverlay
                }
                if let score = finalScore {
                    gameOverOverlay(score: score, screen: proxy.size)
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .snappy(duration: 0.24),
                       value: [showInstructions, isPaused, textCard != nil, finalScore != nil])
        }
        .navigationBarBackButtonHidden(true)
        .statusBarHidden(true)
        .onAppear { AudioManager.shared.playMusic(game.musicTrack) }
        // Back to the calm menu loop; the menu's own onAppear may not fire
        // before this view finishes leaving.
        .onDisappear { AudioManager.shared.playMusic("bgm_menu", volume: 0.22) }
    }

    private func hostedScene(size: CGSize) -> MiniGameScene {
        if let scene = host.scene { return scene }
        let newScene = makeScene(size)
        newScene.scaleMode = .resizeFill
        // The scene keeps these closures and `host` keeps the scene: capturing
        // `self` would close that loop and leak every scene on exit.
        let scores = scores, game = game
        let finalScore = $finalScore, isNewRecord = $isNewRecord, textCard = $textCard, tally = $tally, note = $note
        newScene.onGameOver = { [weak newScene] score in
            tally.wrappedValue = newScene?.overTally ?? []
            note.wrappedValue = newScene?.overNote
            isNewRecord.wrappedValue = scores.submit(score, for: game)
            finalScore.wrappedValue = score
        }
        newScene.onRecord = { score in scores.submit(score, for: game) }
        newScene.onShowText = { card in textCard.wrappedValue = card }
        newScene.isHeld = showInstructions
        // Stored at once, not deferred: a scene that shows a text card from
        // didMove makes SwiftUI re-run body before a deferred store lands, and
        // that pass built a second scene the hold flags never reached.
        host.scene = newScene
        return newScene
    }

    private func syncHold() {
        host.scene?.isHeld = showInstructions || isPaused || textCard != nil
    }

    /// A scene's text card. Short text sits as is; long text scrolls inside
    /// half the screen's height, so the card never crowds out its button.
    /// The scroll view is sized to its measured text: a scroll view, like a
    /// max-height frame, otherwise grows to all the room it's offered.
    private func textCardOverlay(_ card: TextCard, screen: CGSize) -> some View {
        menuCard(onScrimTap: { textCard = nil }, sitsLow: true, content: {
            Text(card.title)
                .font(.title2.weight(.heavy))
                .multilineTextAlignment(.center)
            ScrollView {
                cardBody(card.body)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { textCardHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            // Clipped text gives no other sign that there's more of it.
            .scrollIndicatorsFlash(onAppear: true)
            .frame(width: min(300, screen.width - 96), height: min(textCardHeight, screen.height * 0.5))
            Text(card.source)
                .font(.caption.weight(.medium))
                .multilineTextAlignment(.center)
                .opacity(0.72)
            Button("common.ok") { textCard = nil }
                .buttonStyle(StickerButtonStyle(fill: game.accentColors[0]))
        })
    }

    private func cardBody(_ text: String) -> some View {
        Text(text)
            .font(.body.weight(.medium))
            .lineSpacing(4)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The how-to card: a picture beside every rule. The rules scroll inside
    /// part of the screen when they run long (big text, long games), so the
    /// start button always stays on the card.
    private func instructionsOverlay(screen: CGSize) -> some View {
        let lines = String(localized: game.instructionsKey).split(separator: "\n").map {
            $0.hasPrefix("• ") ? String($0.dropFirst(2)) : String($0)
        }
        let pictures = game.rulePictures
        // A translation may open with an extra line before the rules (the
        // English Idiom Cross says what a chengyu is): it gets no picture.
        let intro = max(0, lines.count - pictures.count)
        let side = min(pictureSide, 56)
        // Accessibility text sizes: the picture goes above its rule, so the
        // rule keeps the card's whole width instead of four characters a line.
        let row = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                                               : AnyLayout(HStackLayout(spacing: 12))
        let width = typeSize.isAccessibilitySize ? min(340, screen.width - 72) : min(300, screen.width - 80)
        return menuCard {
            Text(game.displayNameKey).font(.title2.weight(.heavy))
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        row {
                            if index >= intro {
                                RulePictureView(picture: pictures[index - intro], accent: game.accentColors[0],
                                                side: side)
                            }
                            Text(verbatim: Self.keepingTermsWhole(line))
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .font(.callout.weight(.medium))
                .lineSpacing(2)
                .padding(.vertical, 6)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rulesHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicatorsFlash(onAppear: true)
            .frame(width: width, height: min(rulesHeight, screen.height * 0.56))
            Button("common.start") {
                settings.markTutorialSeen(for: game)
                showInstructions = false
            }
            .buttonStyle(StickerButtonStyle(fill: game.accentColors[0]))
        }
    }

    /// Glues each 「A＝B」 term between list commas with word joiners, so a
    /// wrap never strands 「＝B」 at the start of a line.
    static func keepingTermsWhole(_ line: String) -> String {
        var result = ""
        var term = ""
        func flush() {
            result += term.contains("＝") ? term.map(String.init).joined(separator: "\u{2060}") : term
            term = ""
        }
        for character in line {
            if "、，；。 ".contains(character) {
                flush()
                result.append(character)
            } else {
                term.append(character)
            }
        }
        flush()
        return result
    }

    private var overlayControls: some View {
        VStack {
            HStack {
                Spacer()
                Button {
                    isPaused = true
                } label: {
                    // Fixed 56pt target with an explicit hit shape: the games
                    // react to every stray tap, so a near-miss here reads as
                    // "pause is broken".
                    PauseSticker(fill: game.accentColors[1])
                        .frame(width: 56, height: 56)
                        .contentShape(Rectangle())
                }
                .padding(.trailing, 4)
            }
            Spacer()
        }
    }

    private var pauseOverlay: some View {
        menuCard {
            Text("game.paused").font(.title2.weight(.heavy))
            Button("game.resume") {
                isPaused = false
            }
            .buttonStyle(StickerButtonStyle(fill: game.accentColors[0]))
            Button("common.back_to_menu") { dismiss() }
                .buttonStyle(StickerButtonStyle(fill: nil))
        }
    }

    private func gameOverOverlay(score: Int, screen: CGSize) -> some View {
        menuCard(pose: game.overPose(cheering: isNewRecord)) {
            // Very large text on a small phone: the whole card scrolls.
            ViewThatFits(in: .vertical) {
                overContent
                ScrollView { overContent }
                    .frame(maxHeight: screen.height * 0.62)
            }
        }
        .task(id: score) { await countUp(to: score) }
    }

    @ViewBuilder private var overContent: some View {
        VStack(spacing: 16) {
            Text("game.over").font(.title2.weight(.heavy))
            if isNewRecord {
                RecordStamp()
                    .scaleEffect(showsRecordStamp || reduceMotion ? 1 : 1.6)
                    .opacity(showsRecordStamp ? 1 : 0)
            }
            Text(game.scoreLine(shownScore))
                .font(.title.weight(.heavy))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(shownScore)))
                .multilineTextAlignment(.center)
            if let note {
                Text(note)
                    .font(.headline.weight(.bold))
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
            }
            Text(game.bestLine(scores.highScore(for: game)))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .opacity(0.72)
            if !tally.isEmpty {
                TallyGrid(items: tally)
            }
            Button("game.restart") {
                finalScore = nil
                isNewRecord = false
                tally = []
                note = nil
                host.scene?.restart()
            }
            .buttonStyle(StickerButtonStyle(fill: game.accentColors[0]))
            Button("common.back_to_menu") { dismiss() }
                .buttonStyle(StickerButtonStyle(fill: nil))
        }
    }

    /// Counts the score up from zero, then stamps a new record on the card.
    /// Reduce Motion shows both at once.
    private func countUp(to score: Int) async {
        showsRecordStamp = false
        guard !reduceMotion else {
            shownScore = score
            showsRecordStamp = true
            return
        }
        shownScore = 0
        let steps = 18
        for step in 1...steps {
            try? await Task.sleep(for: .milliseconds(34))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy(duration: 0.1)) { shownScore = score * step / steps }
        }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.55)) { showsRecordStamp = true }
    }

    /// A card that only informs `sitsLow`, leaving the scene's subject
    /// (the painting just hung, the idiom just filled) in view above it.
    /// `pose` replaces the game's icon over the card with that sprite, as big
    /// as a character (the over card's cheer or fall).
    private func menuCard(onScrimTap: (() -> Void)? = nil, sitsLow: Bool = false, pose: String? = nil,
                          @ViewBuilder content: () -> some View) -> some View {
        ZStack(alignment: sitsLow ? .bottom : .center) {
            // Scrim: dims the frozen scene and swallows touches so taps on
            // the overlay never leak into the game underneath. A card that
            // only informs closes on a tap beside it too.
            Color.black.opacity(0.42).ignoresSafeArea()
                .onTapGesture { onScrimTap?() }
                .transition(.opacity)
            VStack(spacing: 16) {
                content()
            }
            .padding(.horizontal, 26)
            .padding(.top, 66)
            .padding(.bottom, 26)
            .frame(minWidth: 272)
            .foregroundStyle(Color(Chrome.ink))
            .tint(Color(Chrome.ink))
            .fontDesign(.rounded)
            .background(CardPaper(band: game.accentColors[1]))
            .overlay(alignment: .top) {
                if let pose {
                    OverPose(sprite: pose, cheering: isNewRecord,
                             hops: isNewRecord && showsRecordStamp && !reduceMotion)
                        .frame(width: 136, height: 128)
                        .offset(y: -72)
                } else {
                    Image(uiImage: UIImage(named: game.menuSprite) ?? UIImage())
                        .resizable()
                        .scaledToFit()
                        .frame(width: 92, height: 92)
                        .shadow(color: Color(Chrome.ink).opacity(0.35), radius: 0, x: 0, y: 4)
                        .offset(y: -50)
                        .accessibilityHidden(true)
                }
            }
            .padding(.top, pose == nil ? 44 : 74)
            .padding(.bottom, sitsLow ? 24 : 0)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.94)))
        }
        // Past this the over card's score and buttons no longer fit a phone.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }
}

/// Keeps the hosted scene in a reference SwiftUI doesn't observe, so storing
/// it while body is being computed is legal and triggers no extra update.
private final class SceneHolder {
    var scene: MiniGameScene?
}

private extension GameID {
    func scoreLine(_ score: Int) -> LocalizedStringKey {
        switch self {
        case .rooftop: "game.meters \(score)"
        case .flood: "game.floors \(score)"
        case .defense: "game.squashed \(score)"
        default: "game.score \(score)"
        }
    }

    func bestLine(_ best: Int) -> LocalizedStringKey {
        switch self {
        case .rooftop: "game.best_meters \(best)"
        case .flood: "menu.floor \(best)"
        case .defense: "game.best_squashed \(best)"
        default: "game.best \(best)"
        }
    }
}
