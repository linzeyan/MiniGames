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

    private let scores = ScoreStore()
    private let settings = SettingsStore()

    init(game: GameID, makeScene: @escaping (CGSize) -> MiniGameScene) {
        self.game = game
        self.makeScene = makeScene
        // First play per game: explain the controls before anything moves.
        _showInstructions = State(initialValue: !SettingsStore().hasSeenTutorial(for: game))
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
                    instructionsOverlay
                }
                if isPaused {
                    pauseOverlay
                }
                if let score = finalScore {
                    gameOverOverlay(score: score)
                }
            }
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
        let finalScore = $finalScore, isNewRecord = $isNewRecord, textCard = $textCard
        newScene.onGameOver = { score in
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
        menuCard(onScrimTap: { textCard = nil }, content: {
            Text(card.title).font(.title2.bold())
            ScrollView {
                cardBody(card.body)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { textCardHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            // Clipped text gives no other sign that there's more of it.
            .scrollIndicatorsFlash(onAppear: true)
            .frame(width: min(300, screen.width - 96), height: min(textCardHeight, screen.height * 0.5))
            Text(card.source)
                .font(.caption)
                .opacity(0.75)
            Button("common.ok") { textCard = nil }
                .buttonStyle(.borderedProminent)
                .foregroundStyle(game.accentColors[1]) // dark label on the white pill
        })
    }

    private func cardBody(_ text: String) -> some View {
        Text(text)
            .font(.body)
            .lineSpacing(4)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var instructionsOverlay: some View {
        menuCard {
            Text(game.displayNameKey).font(.title2.bold())
            Text(game.instructionsKey)
                .font(.callout)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: 260)
            Button("common.start") {
                settings.markTutorialSeen(for: game)
                showInstructions = false
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(game.accentColors[1]) // dark label on the white pill
        }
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
                    Image(systemName: "pause.circle.fill")
                        .font(.title)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.4))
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
            Text("game.paused").font(.title2.bold())
            Button("game.resume") {
                isPaused = false
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(game.accentColors[1]) // dark label on the white pill
            Button("common.back_to_menu") { dismiss() }
        }
    }

    private func gameOverOverlay(score: Int) -> some View {
        menuCard {
            Text("game.over").font(.title2.bold())
            if isNewRecord {
                Text("game.new_record").foregroundStyle(.orange)
            }
            Text(game.scoreLine(score))
            Text(game.bestLine(scores.highScore(for: game)))
                .foregroundStyle(.secondary)
            Button("game.restart") {
                finalScore = nil
                isNewRecord = false
                host.scene?.restart()
            }
            .buttonStyle(.borderedProminent)
            .foregroundStyle(game.accentColors[1]) // dark label on the white pill
            Button("common.back_to_menu") { dismiss() }
        }
    }

    private func menuCard(onScrimTap: (() -> Void)? = nil, @ViewBuilder content: () -> some View) -> some View {
        ZStack {
            // Scrim: dims the frozen scene and swallows touches so taps on
            // the overlay never leak into the game underneath. A card that
            // only informs closes on a tap beside it too.
            Color.black.opacity(0.35).ignoresSafeArea()
                .onTapGesture { onScrimTap?() }
            VStack(spacing: 16) {
                content()
            }
            .padding(32)
            .foregroundStyle(.white)
            .tint(.white)
            .fontDesign(.rounded)
            // The game's own menu-card gradient: a system material sheet read
            // as an iOS alert sitting on top of the game, not part of it.
            .background(
                RoundedRectangle(cornerRadius: 22)
                    .fill(LinearGradient(colors: game.accentColors,
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .stroke(.white.opacity(0.18), lineWidth: 1)
            )
        }
    }
}

/// Keeps the hosted scene in a reference SwiftUI doesn't observe, so storing
/// it while body is being computed is legal and triggers no extra update.
private final class SceneHolder {
    var scene: MiniGameScene?
}

private extension GameID {
    func scoreLine(_ score: Int) -> LocalizedStringKey {
        self == .rooftop ? "game.meters \(score)" : "game.score \(score)"
    }

    func bestLine(_ best: Int) -> LocalizedStringKey {
        self == .rooftop ? "game.best_meters \(best)" : "game.best \(best)"
    }
}
