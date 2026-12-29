import SwiftUI

/// The cards' material: opaque paper under a band of the game's HUD color,
/// ink outline and an ink drop, like the kit's plates.
struct CardPaper: View {
    let band: Color

    static let paper = Color(red: 1, green: 0.972, blue: 0.918)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        ZStack(alignment: .top) {
            Self.paper
            band
                .overlay(alignment: .top) { Color.white.opacity(0.14).frame(height: 22) }
                .overlay(alignment: .bottom) { Color(Chrome.ink).frame(height: Chrome.outline) }
                .frame(height: 48)
        }
        .clipShape(shape)
        .overlay(shape.stroke(Color(Chrome.ink), lineWidth: 3))
        .background(shape.fill(Color(Chrome.ink)).offset(y: 5))
    }
}

/// The best score so far, read once per card: the count-up redraws the over
/// card some twenty times and iCloud answers every read across a process.
struct BestLine: View {
    let game: GameID

    var body: some View {
        Text(game.bestLine(ScoreStore().highScore(for: game)))
    }
}

/// 「新紀錄！」 as a tilted rubber stamp with the kit's star.
struct RecordStamp: View {
    var body: some View {
        let shape = Capsule()
        HStack(spacing: 6) {
            Image(uiImage: Chrome.picture(Chrome.icon(.star, size: 22)))
                .resizable()
                .frame(width: 24, height: 24)
            Text("game.new_record")
                .font(.headline.weight(.heavy))
                .foregroundStyle(.white)
                .inkRim()
        }
        .padding(.leading, 10)
        .padding(.trailing, 14)
        .padding(.vertical, 7)
        .background(shape.fill(Color(red: 0.91, green: 0.3, blue: 0.27)))
        .overlay(shape.stroke(Color(Chrome.ink), lineWidth: Chrome.outline))
        .background(shape.fill(Color(Chrome.ink)).offset(y: Chrome.drop))
        .rotationEffect(.degrees(-8))
    }
}

/// The over card's character: standing up on the card's band when it
/// cheers (a hop as the record stamp lands), tipped over when it lost.
struct OverPose: View {
    let sprite: String
    let cheering: Bool
    let hops: Bool

    var body: some View {
        Image(uiImage: UIImage(named: sprite) ?? UIImage())
            .resizable()
            .scaledToFit()
            .rotationEffect(.degrees(cheering ? 0 : -10), anchor: .bottom)
            .shadow(color: Color(Chrome.ink).opacity(0.35), radius: 0, x: 0, y: 4)
            .keyframeAnimator(initialValue: CGFloat(0), trigger: hops) { content, lift in
                content.offset(y: -lift)
            } keyframes: { _ in
                KeyframeTrack {
                    SpringKeyframe(hops ? 22 : 0, duration: 0.16)
                    SpringKeyframe(0, duration: 0.34, spring: .bouncy)
                }
            }
            .accessibilityHidden(true)
    }
}

/// This run's haul on the over card: each kind's picture over its count,
/// best first. Past ten kinds the last cell counts the rest.
struct TallyGrid: View {
    let items: [TallyItem]
    @ScaledMetric(relativeTo: .footnote) private var cell: CGFloat = 50

    private static let limit = 10

    var body: some View {
        let side = min(cell, 72)
        let shown = items.count > Self.limit ? Array(items.prefix(Self.limit - 1)) : items
        let rest = items.dropFirst(shown.count).reduce(0) { $0 + $1.count }
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(side), spacing: 4), count: 5), spacing: 6) {
            ForEach(shown, id: \.sprite) { item in
                VStack(spacing: 0) {
                    Image(uiImage: UIImage(named: item.sprite) ?? UIImage())
                        .resizable()
                        .scaledToFit()
                        .frame(width: side, height: side * 0.62)
                    Text(verbatim: "×\(item.count)")
                        .font(.footnote.weight(.heavy))
                        .monospacedDigit()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(item.name) \(item.count)"))
            }
            if rest > 0 {
                Text(verbatim: "+\(rest)")
                    .font(.headline.weight(.heavy))
                    .monospacedDigit()
                    .frame(width: side, height: side * 0.62 + 16)
            }
        }
        .frame(width: side * 5 + 16)
    }
}

struct StickerButtonStyle: ButtonStyle {
    let fill: Color?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let shape = Capsule()
        let ink = Color(Chrome.ink)
        return configuration.label
            .font(.headline.weight(.heavy))
            .foregroundStyle(fill == nil ? ink : .white)
            .inkRim(fill != nil)
            .padding(.horizontal, 26)
            .frame(minWidth: fill == nil ? 0 : 180, minHeight: 48)
            .background {
                if let fill {
                    shape.fill(fill)
                        .overlay(alignment: .top) {
                            Color.white.opacity(0.14).frame(height: 20).clipShape(shape)
                        }
                        .overlay(shape.stroke(ink, lineWidth: Chrome.outline))
                        .background(shape.fill(ink).offset(y: pressed ? 0 : Chrome.drop))
                }
            }
            .offset(y: pressed && fill != nil ? Chrome.drop : 0)
            .scaleEffect(pressed && !reduceMotion ? 0.96 : 1)
            .opacity(fill == nil && pressed ? 0.6 : 1)
            .contentShape(shape)
            .animation(.easeOut(duration: 0.12), value: pressed)
    }
}

struct PauseSticker: View {
    let fill: Color

    var body: some View {
        ZStack {
            Circle().fill(Color(Chrome.ink)).offset(y: 2.5)
            Circle().fill(fill)
            Circle().stroke(Color(Chrome.ink), lineWidth: Chrome.outline)
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 2).frame(width: 5, height: 14)
                RoundedRectangle(cornerRadius: 2).frame(width: 5, height: 14)
            }
            .foregroundStyle(.white)
        }
        .frame(width: 38, height: 38)
        .accessibilityLabel(Text("game.paused"))
    }
}

extension View {
    /// The kit's inked word (`ChromeLabel` in SwiftUI): a white word stays
    /// legible on light and dark fills alike.
    func inkRim(_ isOn: Bool = true) -> some View {
        let ink = isOn ? Color(Chrome.ink) : .clear
        return shadow(color: ink, radius: 0, x: 1.2, y: 0)
            .shadow(color: ink, radius: 0, x: -1.2, y: 0)
            .shadow(color: ink, radius: 0, x: 0, y: 1.2)
            .shadow(color: ink, radius: 0, x: 0, y: -1.2)
    }
}

extension GameID {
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

/// Long card text that scrolls fades out at the bottom edge, so a cut line
/// reads as "more below"; the content gets the same room at its end, so the
/// last line scrolls clear of the fade.
enum ScrollFade {
    static let height: CGFloat = 28
}

extension View {
    func fadesBottomEdge(_ fades: Bool) -> some View {
        mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: fades ? ScrollFade.height : 0)
            }
        }
    }
}
