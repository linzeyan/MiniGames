import SwiftUI

/// One tappable game tile: the game's backdrop, its icon large at the top,
/// and its name and personal best on a dark band at the bottom.
struct GameCard: View {
    let game: GameID
    let best: Int

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        MenuCardLayout(icon: game.menuSprite) {
            Text(game.displayNameKey)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundStyle(.white)
            Text(game.recordLine(best))
                .font(.system(.caption, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.88))
        }
        // Top-aligned: backdrops keep their centers empty for gameplay, so
        // the moon / cave mouth / tree line all sit at the top.
        .background(alignment: .top) {
            Image(uiImage: MenuArt.card(game.backdrop, scale: displayScale))
                .resizable()
                .scaledToFill()
                .overlay(LinearGradient(colors: [game.accentColors[0].opacity(0), game.accentColors[1].opacity(0.32)],
                                        startPoint: .top, endPoint: .bottom))
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.18), lineWidth: 1))
    }
}

/// Placeholder tile promising more games, always the last in the grid.
/// Deliberately inert — it matches the game cards in size, but nothing
/// happens on tap.
struct ComingSoonCard: View {
    var body: some View {
        MenuCardLayout(icon: "coming_soon_icon") {
            Text("menu.coming_soon")
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundStyle(.white.opacity(0.9))
            Text("menu.coming_soon.note")
                .font(.system(.caption, design: .rounded).weight(.semibold))
                .foregroundStyle(.white.opacity(0.72))
        }
        .background(
            LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.07)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(.white.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
        )
        .allowsHitTesting(false)
    }
}

/// The shared card body: the icon cropped to its drawing and set large at
/// the top, the text on a dark gradient band at the bottom so it reads on
/// every backdrop.
private struct MenuCardLayout<Caption: View>: View {
    let icon: String
    @ViewBuilder let caption: Caption

    var body: some View {
        VStack(spacing: 3) {
            Image(uiImage: MenuArt.icon(icon))
                .resizable()
                .scaledToFit()
                .frame(height: 112)
                .shadow(color: .black.opacity(0.35), radius: 5, y: 4)
                .padding(.top, 14)
            Spacer(minLength: 10)
            caption
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, minHeight: 220)
        .background(alignment: .bottom) {
            LinearGradient(stops: [.init(color: .black.opacity(0), location: 0),
                                   .init(color: .black.opacity(0.55), location: 0.45),
                                   .init(color: .black.opacity(0.78), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 100)
        }
    }
}
