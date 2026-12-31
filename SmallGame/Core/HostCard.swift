import SwiftUI

/// The card GameHostView lays over the scene. One that only informs
/// `sitsLow`, leaving the scene's subject (the painting just hung, the idiom
/// just filled) in view above it. `pose` replaces the game's icon over the
/// card with that sprite, as big as a character (the over card's cheer or
/// fall); with `onFlick` the icon can be flicked.
struct HostCard<Content: View>: View {
    let game: GameID
    var onScrimTap: (() -> Void)?
    var sitsLow = false
    var pose: String?
    var cheers = false
    var hops = false
    var flicks: [Secret.Flick] = []
    var onFlick: ((Secret.Flick) -> Void)?
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: sitsLow ? .bottom : .center) {
            // Scrim: dims the frozen scene and swallows touches so taps on
            // the overlay never leak into the game underneath. A card that
            // only informs closes on a tap beside it too.
            Color.black.opacity(0.42).ignoresSafeArea()
                .onTapGesture { onScrimTap?() }
                .transition(.opacity)
            VStack(spacing: 16, content: content)
                .padding(.horizontal, 26)
                .padding(.top, 66)
                .padding(.bottom, 26)
                .frame(minWidth: 272)
                .foregroundStyle(Color(Chrome.ink))
                .tint(Color(Chrome.ink))
                .fontDesign(.rounded)
                .background(CardPaper(band: game.accentColors[1]))
                .overlay(alignment: .top) { FlickTrail(flicks: flicks).offset(y: 50) }
                .overlay(alignment: .top) { picture }
                .padding(.top, pose == nil ? 44 : 74)
                .padding(.bottom, sitsLow ? 24 : 0)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.94)))
        }
        // Past this the over card's score and buttons no longer fit a phone.
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }

    @ViewBuilder private var picture: some View {
        if let pose {
            OverPose(sprite: pose, cheering: cheers, hops: hops)
                .frame(width: 136, height: 128)
                .offset(y: -72)
        } else if let onFlick {
            FlickSticker(sprite: game.menuSprite, onFlick: onFlick)
                .offset(y: -50)
        } else {
            Image(uiImage: UIImage(named: game.menuSprite) ?? UIImage())
                .resizable()
                .scaledToFit()
                .frame(width: FlickSticker.side, height: FlickSticker.side)
                .shadow(color: Color(Chrome.ink).opacity(0.35), radius: 0, x: 0, y: 4)
                .offset(y: -50)
                .accessibilityHidden(true)
        }
    }
}
