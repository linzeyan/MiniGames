import SpriteKit

/// The move being chosen, and the bar above the tray.
extension RailsScene {
    func clearPreview() {
        candidates = []
        choice = 0
        boardNode?.preview(nil)
        drawBar()
    }

    func showChoice() {
        guard candidates.indices.contains(choice) else { return clearPreview() }
        let piece = candidates[choice]
        boardNode?.preview(piece, at: session.spot(for: piece))
        drawBar()
    }

    /// Cancel, turn and place while a move is shown.
    func drawBar() {
        bar.removeAllChildren()
        guard !candidates.isEmpty else { return }
        let turn = String(localized: "rails.turn \(choice + 1) \(candidates.count)")
        let items: [(text: String, width: CGFloat, name: String)] = [
            (String(localized: "rails.cancel"), 84, "cancel"),
            (turn, 132, "turn"),
            (String(localized: "rails.place"), 100, "place")
        ]
        var x = size.width / 2 - (84 + 132 + 100 + 20) / 2
        for (text, width, name) in items {
            let tag = RailsHUD.tag(text, width: width, active: name != "turn" || candidates.count > 1,
                                   primary: name == "place")
            tag.name = name
            tag.position = CGPoint(x: x + width / 2, y: barY)
            bar.addChild(tag)
            x += width + 10
        }
    }
}
