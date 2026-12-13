import SwiftUI

/// Category chips that jump to their section, the one on screen lit, and
/// the settings button; pinned above the menu's scrolling cards.
struct MenuHeader: View {
    @Binding var shownSection: GameCategory?
    @Binding var isShowingSettings: Bool

    var body: some View {
        HStack(spacing: 8) {
            ScrollViewReader { chips in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(MenuView.sections, id: \.category) { section in
                            Button {
                                withAnimation(.easeOut(duration: 0.3)) { shownSection = section.category }
                            } label: {
                                CategoryChip(title: section.category.titleKey, count: section.games.count,
                                             isLit: section.category == (shownSection ?? .action))
                            }
                            .buttonStyle(PressScale())
                            .id(section.category)
                        }
                    }
                    .padding(.leading, 20)
                }
                .scrollIndicators(.hidden)
                .defaultScrollAnchor(.leading)
                .onChange(of: shownSection) {
                    withAnimation(.easeOut(duration: 0.3)) { chips.scrollTo(shownSection, anchor: .center) }
                }
            }
            Button {
                isShowingSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .padding(10)
                    .background(.white.opacity(0.15), in: Circle())
            }
            .accessibilityLabel("settings.title")
            .padding(.trailing, 20)
        }
        .padding(.vertical, 10)
        .background(Color(red: 0.09, green: 0.12, blue: 0.22).opacity(0.94))
    }

}

private struct CategoryChip: View {
    let title: LocalizedStringResource
    let count: Int
    let isLit: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
            Text(count, format: .number)
                .monospacedDigit()
                .opacity(0.6)
        }
        .font(.system(.footnote, design: .rounded).weight(.bold))
        .foregroundStyle(isLit ? Color(red: 0.09, green: 0.12, blue: 0.22) : .white)
        .padding(.horizontal, 11)
        .frame(height: 34)
        .background(isLit ? Color.white : Color.white.opacity(0.15), in: Capsule())
        .frame(height: 44)
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.2), value: isLit)
    }
}

private struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.96 : 1)
    }
}
