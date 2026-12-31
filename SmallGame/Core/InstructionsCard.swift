import SwiftUI

/// The how-to card: a picture beside every rule. The rules scroll inside
/// part of the screen when they run long (big text, long games), so the
/// start button always stays on the card.
struct InstructionsCard: View {
    let game: GameID
    let screen: CGSize
    let start: () -> Void
    @State private var rulesHeight: CGFloat = 0
    @ScaledMetric(relativeTo: .callout) private var pictureSide: CGFloat = 36
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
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
        HostCard(game: game) {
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
                .padding(.bottom, rulesHeight > screen.height * 0.56 ? ScrollFade.height : 0)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicatorsFlash(onAppear: true)
            .fadesBottomEdge(rulesHeight > screen.height * 0.56)
            .frame(width: width, height: min(rulesHeight, screen.height * 0.56))
            Button("common.start", action: start)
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
}
