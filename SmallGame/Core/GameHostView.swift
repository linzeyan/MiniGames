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
    @State private var showsLevels = false
    @State private var flicks: [Secret.Flick] = []
    @State private var secrets: [Secret] = []
    @State private var hasBentRules = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let scores = ScoreStore()
    private let levels = LevelStore()
    private let settings = SettingsStore()

    init(game: GameID, makeScene: @escaping (CGSize) -> MiniGameScene) {
        self.game = game
        self.makeScene = makeScene
        // First play per game: explain the controls before anything moves.
        _showInstructions = State(initialValue: !SettingsStore().hasSeenTutorial(for: game))
        #if DEBUG
        // Debug/automation hook: `-host.card pause|levels|over [-host.score N -host.record YES
        // -host.tally fish_tuna:2,fish_anchovy:5 -host.note text]` opens that card at launch,
        // for screenshots of the shared cards.
        // `-host.secrets mirror,handheld` starts with those secrets on.
        let defaults = UserDefaults.standard
        let names = (defaults.string(forKey: "host.secrets") ?? "").split(separator: ",").map(String.init)
        _secrets = State(initialValue: names.compactMap(Secret.init))
        switch defaults.string(forKey: "host.card") {
        case "pause": _isPaused = State(initialValue: true)
        case "levels":
            _isPaused = State(initialValue: true)
            _showsLevels = State(initialValue: true)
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
                    .handheldTint(game.hasBoard3D && secrets.contains(.handheld))
                    .turned(by: secrets)
                    .ignoresSafeArea()
                    .onChange(of: showInstructions) { syncHold() }
                    .onChange(of: isPaused) { syncHold() }
                    .onChange(of: textCard) { syncHold() }

                overlayControls
                    .turned(by: secrets)

                if let card = textCard {
                    textCardOverlay(card, screen: proxy.size)
                }
                if showInstructions {
                    InstructionsCard(game: game, screen: proxy.size) {
                        settings.markTutorialSeen(for: game)
                        showInstructions = false
                    }
                }
                if isPaused {
                    if showsLevels, let place = host.scene?.levelPlace {
                        levelsOverlay(place, screen: proxy.size)
                    } else {
                        pauseOverlay
                    }
                }
                if let score = finalScore {
                    gameOverOverlay(score: score, screen: proxy.size)
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .snappy(duration: 0.24),
                       value: [showInstructions, isPaused, showsLevels, textCard != nil, finalScore != nil])
        }
        .navigationBarBackButtonHidden(true)
        .statusBarHidden(true)
        .onAppear {
            AudioManager.shared.playMusic(game.musicTrack)
            #if DEBUG
            applySecrets()
            #endif
        }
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
            isNewRecord.wrappedValue = newScene?.hasBentRules != true && scores.submit(score, for: game)
            finalScore.wrappedValue = score
        }
        newScene.onRecord = { score in scores.submit(score, for: game) }
        let levels = levels
        newScene.onCleared = { level, line in levels.clear(level, on: line) }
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
        HostCard(game: game, onScrimTap: { textCard = nil }, sitsLow: true, content: {
            Text(card.title)
                .font(.title2.weight(.heavy))
                .multilineTextAlignment(.center)
            ScrollView {
                cardBody(card.body)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { textCardHeight = $0 }
                    .padding(.bottom, textCardHeight > screen.height * 0.5 ? ScrollFade.height : 0)
            }
            .scrollBounceBehavior(.basedOnSize)
            // Clipped text gives no other sign that there's more of it.
            .scrollIndicatorsFlash(onAppear: true)
            .fadesBottomEdge(textCardHeight > screen.height * 0.5)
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

    private var overlayControls: some View {
        VStack {
            HStack {
                Spacer()
                Button {
                    flicks = []
                    isPaused = true
                } label: {
                    // Fixed 56pt target with an explicit hit shape: the games
                    // react to every stray tap, so a near-miss here reads as
                    // "pause is broken".
                    PauseSticker(fill: secrets.contains(.handheld) ? HandheldScreen.dark : game.accentColors[1])
                        .frame(width: 56, height: 56)
                        .contentShape(Rectangle())
                }
                .padding(.trailing, 4)
            }
            Spacer()
        }
    }

    private var pauseOverlay: some View {
        HostCard(game: game, flicks: flicks, onFlick: flick) {
            Text("game.paused").font(.title2.weight(.heavy))
            secretStamps
            Button("game.resume") {
                isPaused = false
            }
            .buttonStyle(StickerButtonStyle(fill: game.accentColors[0]))
            if host.scene?.levelPlace != nil {
                Button("levels.title") { showsLevels = true }
                    .buttonStyle(StickerButtonStyle(fill: game.accentColors[1]))
            }
            Button("common.back_to_menu") { dismiss() }
                .buttonStyle(StickerButtonStyle(fill: nil))
        }
    }

    /// The secrets that are on, and what the game's own one costs the run.
    @ViewBuilder private var secretStamps: some View {
        if !secrets.isEmpty || hasBentRules {
            VStack(spacing: 10) {
                ForEach(secrets, id: \.self) { SecretStamp(secret: $0) }
                if hasBentRules {
                    Text("secret.no_record")
                        .font(.footnote.weight(.semibold))
                        .opacity(0.72)
                }
            }
        }
    }

    private func levelsOverlay(_ place: LevelPlace, screen: CGSize) -> some View {
        HostCard(game: game, onScrimTap: { showsLevels = false }, content: {
            LevelCard(game: game, place: place, log: levels.log(for: place.line), screen: screen, choose: { level in
                if level != place.level {
                    levels.open(level, on: place.line)
                    host.scene?.open(level: level)
                }
                showsLevels = false
                isPaused = false
            }, close: { showsLevels = false })
        })
    }

    private func flick(_ flick: Secret.Flick) {
        flicks = Array((flicks + [flick]).suffix(Secret.length))
        guard let secret = Secret.spelled(by: flicks, in: game) else {
            AudioManager.shared.play("sfx_marbles_turn")
            Haptics.impact(.light)
            return
        }
        flicks = []
        AudioManager.shared.play("sfx_frenzy")
        Haptics.notify(.success)
        if secrets.contains(secret) {
            secrets.removeAll { $0 == secret }
        } else {
            secrets.append(secret)
        }
        applySecrets()
    }

    private func applySecrets() {
        guard let scene = host.scene else { return }
        HandheldScreen.set(secrets.contains(.handheld) && !game.hasBoard3D, in: scene)
        scene.isSecretOn = secrets.contains(where: \.changesRules)
        scene.hasBentRules = scene.hasBentRules || scene.isSecretOn
        hasBentRules = scene.hasBentRules
    }

    private func gameOverOverlay(score: Int, screen: CGSize) -> some View {
        HostCard(game: game, pose: game.overPose(cheering: isNewRecord), cheers: isNewRecord,
                 hops: isNewRecord && showsRecordStamp && !reduceMotion) {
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
            secretStamps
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
            BestLine(game: game)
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
                host.scene?.hasBentRules = false
                applySecrets()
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
}

/// Keeps the hosted scene in a reference SwiftUI doesn't observe, so storing
/// it while body is being computed is legal and triggers no extra update.
private final class SceneHolder {
    var scene: MiniGameScene?
}
