import SwiftUI

/// The levels as a loyalty card: forty circles to a card, a red stamp on each
/// one cleared, any of them open to play.
struct LevelCard: View {
    let game: GameID
    let place: LevelPlace
    let log: LevelLog
    let screen: CGSize
    let choose: (Int) -> Void
    let close: () -> Void

    @State private var page: Int
    @State private var asked: Int?

    static let columns = 5
    static let rows = 8
    static let perPage = columns * rows
    /// Where the difficulty curve tops out: later levels are no harder.
    static let listed = 400

    init(game: GameID, place: LevelPlace, log: LevelLog, screen: CGSize,
         choose: @escaping (Int) -> Void, close: @escaping () -> Void) {
        self.game = game
        self.place = place
        self.log = log
        self.screen = screen
        self.choose = choose
        self.close = close
        _page = State(initialValue: Self.page(of: place.level))
    }

    static func page(of level: Int) -> Int { (max(level, 1) - 1) / perPage }

    /// Enough cards for the listed levels and any the player reached past them.
    static func pages(for log: LevelLog, on level: Int) -> Int {
        page(of: max(listed, log.cleared.last ?? 0, log.current, level)) + 1
    }

    private var pages: Int { Self.pages(for: log, on: place.level) }
    private var row: CGFloat { min(54, max(44, (screen.height - 320) / CGFloat(Self.rows))) }
    private var width: CGFloat { min(320, screen.width - 84) }

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 2) {
                pager
                caption
            }
            TabView(selection: $page) {
                ForEach(0..<pages, id: \.self) { page in
                    circles(on: page).padding(.vertical, 3).tag(page)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(width: width, height: row * CGFloat(Self.rows) + 6)
            Button("levels.close", action: close)
                .buttonStyle(StickerButtonStyle(fill: nil))
        }
        .alert("levels.leave.title", isPresented: Binding { asked != nil } set: { if !$0 { asked = nil } },
               presenting: asked) { level in
            Button("levels.leave.go", role: .destructive) { choose(level) }
            Button("common.cancel", role: .cancel) {}
        } message: { _ in
            Text("levels.leave.message \(place.level)")
        }
    }

    private var pager: some View {
        HStack(spacing: 4) {
            turn(by: -1, label: "levels.previous")
            Text("levels.range \(page * Self.perPage + 1) \((page + 1) * Self.perPage)")
                .font(.title3.weight(.heavy))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
            turn(by: 1, label: "levels.next")
        }
        .frame(width: width)
    }

    private func turn(by step: Int, label: LocalizedStringKey) -> some View {
        let isOpen = (0..<pages).contains(page + step)
        return Button {
            withAnimation(.snappy(duration: 0.24)) { page += step }
        } label: {
            Image(uiImage: Chrome.picture(Chrome.glyph(.back, size: 22, color: Chrome.ink)))
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
                .scaleEffect(x: step > 0 ? -1 : 1)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isOpen ? 1 : 0.25)
        .disabled(!isOpen)
        .accessibilityLabel(Text(label))
    }

    private var caption: some View {
        HStack(spacing: 8) {
            if let title = place.title { Text(verbatim: title) }
            Text("menu.cleared \(log.cleared.count)").monospacedDigit()
        }
        .font(.subheadline.weight(.semibold))
        .opacity(0.72)
    }

    private func circles(on page: Int) -> some View {
        Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            ForEach(0..<Self.rows, id: \.self) { line in
                GridRow {
                    ForEach(1...Self.columns, id: \.self) { column in
                        circle(page * Self.perPage + line * Self.columns + column)
                    }
                }
            }
        }
    }

    private func circle(_ level: Int) -> some View {
        let isCleared = log.cleared.contains(level)
        let isHere = level == place.level
        return Button {
            if place.losesBoard, !isHere {
                asked = level
            } else {
                choose(level)
            }
        } label: {
            LevelCircle(level: level, isCleared: isCleared, isHere: isHere, fill: game.accentColors[0])
                .frame(width: row - 6, height: row - 6)
                .frame(width: width / CGFloat(Self.columns), height: row)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressedCircle())
        .accessibilityLabel(Text(isCleared ? "levels.cell.cleared \(level)" : "levels.cell \(level)"))
        .accessibilityAddTraits(isHere ? .isSelected : [])
    }
}

private struct PressedCircle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// One place on the card: an empty ring, a red stamp, or the level on screen
/// filled with the game's color.
struct LevelCircle: View {
    let level: Int
    let isCleared: Bool
    let isHere: Bool
    let fill: Color

    private static let stamp = Color(red: 0.76, green: 0.17, blue: 0.15)

    var body: some View {
        let ink = Color(Chrome.ink)
        ZStack {
            if isHere {
                Circle().fill(ink).offset(y: 2.5)
                Circle().fill(fill)
                Circle().stroke(ink, lineWidth: Chrome.outline)
                number.foregroundStyle(.white).inkRim()
            } else {
                Circle().stroke(ink.opacity(0.26), style: StrokeStyle(lineWidth: 1.5, dash: isCleared ? [] : [3, 4]))
                number.foregroundStyle(ink.opacity(isCleared ? 0 : 0.7))
            }
            if isCleared {
                stamped
            }
        }
    }

    /// Hand-stamped: each sits a little differently, always the same way.
    @ViewBuilder private var stamped: some View {
        let tilt = Double((level * 37) % 25) - 12
        let shift = CGFloat((level * 13) % 5) - 2
        if isHere {
            Circle().stroke(Self.stamp, lineWidth: 2.5).padding(-4)
        } else {
            ZStack {
                Circle().stroke(Self.stamp, lineWidth: 2.5)
                Circle().stroke(Self.stamp, lineWidth: 1).padding(4)
                number.foregroundStyle(Self.stamp)
            }
            .padding(1)
            .rotationEffect(.degrees(tilt))
            .offset(x: shift, y: shift * 0.5)
        }
    }

    private var number: some View {
        Text(verbatim: "\(level)")
            .font(.system(size: level < 1000 ? 16 : 12, weight: .heavy, design: .rounded))
            .monospacedDigit()
    }
}
