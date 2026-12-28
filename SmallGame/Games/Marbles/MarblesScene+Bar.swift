import SpriteKit

/// The pyramid's move being chosen, and the bar under it.
extension MarblesScene {
    func turned(_ shape: Rules.Shape) -> Rules.Shape { Rules.turned(shape, in: lattice) }

    func flipped(_ shape: Rules.Shape) -> Rules.Shape { Rules.flipped(shape, in: lattice) }

    func clearPreview() {
        candidates = []
        choice = 0
        anchor = nil
        pyramid?.preview(nil, cells: [], anchor: nil)
        flatBoard?.showGhost(nil)
        drawBar()
    }

    func showChoice() {
        guard let selected, candidates.indices.contains(choice) else { return clearPreview() }
        pyramid?.preview(selected, cells: candidates[choice], anchor: anchor)
        drawBar()
    }

    /// Flat: turn and flip for the chosen tray piece. Pyramid: cancel, next
    /// and place while a move is shown.
    func drawBar() {
        bar.removeAllChildren()
        if isFlat {
            let turn = lattice == .square ? String(localized: "marbles.turn90") : String(localized: "marbles.turn")
            let items = [(turn, "turn"), (String(localized: "marbles.flip"), "flip")]
            for (index, (text, name)) in items.enumerated() {
                let tag = Chrome.pill(name == "turn" ? .rotate : .flip, title: text,
                                            fill: GameID.marbles.plateColor, width: 120)
                tag.alpha = selected != nil ? 1 : 0.6
                tag.name = name
                tag.position = CGPoint(x: size.width / 2 + (CGFloat(index) - 0.5) * 132, y: barY)
                bar.addChild(tag)
            }
            return
        }
        guard !candidates.isEmpty else { return }
        let next = String(localized: "marbles.next \(choice + 1) \(candidates.count)")
        let items: [(text: String, width: CGFloat, name: String)] = [
            (String(localized: "marbles.cancel"), 84, "cancel"),
            (next, 132, "next"),
            (String(localized: "marbles.place"), 100, "place")
        ]
        var x = size.width / 2 - (84 + 132 + 100 + 20) / 2
        for (text, width, name) in items {
            let tag = MarblesStyle.tag(text, width: width, active: name != "next" || candidates.count > 1)
            tag.name = name
            tag.position = CGPoint(x: x + width / 2, y: barY)
            bar.addChild(tag)
            x += width + 10
        }
    }
}
