import SwiftUI

extension Secret.Flick {
    /// A quick pencil arrow filling `box`; `wobble` 0…1 bends each one a
    /// little differently.
    func arrow(in box: CGRect, wobble: CGFloat = 0.5) -> CGPath {
        let reach = min(box.width, box.height) / 2
        let bend = (wobble - 0.5) * 0.3
        // Drawn pointing right, then turned.
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -reach, y: bend * reach))
        path.addQuadCurve(to: CGPoint(x: reach, y: 0), control: CGPoint(x: 0, y: -bend * reach * 1.6))
        path.move(to: CGPoint(x: reach * (0.34 + bend), y: reach * 0.6))
        path.addLine(to: CGPoint(x: reach, y: 0))
        path.addLine(to: CGPoint(x: reach * (0.4 - bend), y: -reach * 0.62))
        let angle = atan2(step.dy, step.dx)
        var turn = CGAffineTransform(translationX: box.midX, y: box.midY).rotated(by: angle)
        return path.copy(using: &turn) ?? path
    }
}

/// The flicks made so far, in pencil under the picture on the pause card.
struct FlickTrail: View {
    let flicks: [Secret.Flick]

    var body: some View {
        HStack(spacing: 7) {
            ForEach(Array(flicks.enumerated()), id: \.offset) { _, flick in
                Path(flick.arrow(in: CGRect(x: 0, y: 0, width: 13, height: 13)))
                    .stroke(Color(Chrome.ink).opacity(0.62),
                            style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .frame(width: 13, height: 13)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The game's picture on the pause card: it gives when flicked up, down, left
/// or right (or tapped on that side) and springs back.
struct FlickSticker: View {
    static let side: CGFloat = 92

    let sprite: String
    let onFlick: (Secret.Flick) -> Void
    @State private var offset = CGSize.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(uiImage: UIImage(named: sprite) ?? UIImage())
            .resizable()
            .scaledToFit()
            .frame(width: Self.side, height: Self.side)
            .shadow(color: Color(Chrome.ink).opacity(0.35), radius: 0, x: 0, y: 4)
            .rotationEffect(.degrees(Double(offset.width) * 0.35))
            .offset(offset)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    let reach = max(1, hypot(drag.translation.width, drag.translation.height) / 26)
                    offset = CGSize(width: drag.translation.width / reach, height: drag.translation.height / reach)
                }
                .onEnded { drag in
                    if let flick = Secret.Flick(from: drag.startLocation, by: drag.translation, side: Self.side) {
                        push(flick)
                    } else {
                        withAnimation(.easeOut(duration: 0.15)) { offset = .zero }
                    }
                })
            .accessibilityElement()
            .accessibilityLabel(Text("secret.sticker"))
            .accessibilityActions {
                ForEach(Secret.Flick.allCases, id: \.self) { flick in
                    Button { push(flick) } label: { Text(flick.nameKey) }
                }
            }
    }

    private func push(_ flick: Secret.Flick) {
        onFlick(flick)
        guard !reduceMotion else {
            offset = .zero
            return
        }
        withAnimation(.easeOut(duration: 0.07)) {
            offset = CGSize(width: flick.step.dx * 18, height: flick.step.dy * 18)
        } completion: {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { offset = .zero }
        }
    }
}

/// A secret that's on, stamped on the card.
struct SecretStamp: View {
    let secret: Secret
    @State private var hasLanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let red = Color(red: 0.76, green: 0.17, blue: 0.15)
        HStack(spacing: 8) {
            Text("secret.stamp").font(.footnote.weight(.heavy))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(red, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .foregroundStyle(CardPaper.paper)
            Text(verbatim: secret.name).font(.headline.weight(.heavy))
        }
        .foregroundStyle(red)
        .padding(.leading, 5)
        .padding(.trailing, 12)
        .padding(.vertical, 5)
        .overlay(shape.stroke(red, lineWidth: 2.5))
        .rotationEffect(.degrees(-4))
        .scaleEffect(hasLanded || reduceMotion ? 1 : 1.6)
        .opacity(hasLanded ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.55)) { hasLanded = true }
        }
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Mirror Land and Headstand. The pause button turns with the scene, so
    /// it stays over the corner every scene keeps free.
    func turned(by secrets: [Secret]) -> some View {
        scaleEffect(x: secrets.contains(.mirror) ? -1 : 1)
            .rotationEffect(.degrees(secrets.contains(.upsideDown) ? 180 : 0))
    }
}
