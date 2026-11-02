import SpriteKit
import UIKit

/// The look of a two-player game's paper pieces: the opponent cards, the
/// result banner and the pill buttons. Each game passes its own, so the
/// pieces are shared but the pens and paper stay the game's.
struct VersusStyle {
    let font: String
    let ink: UIColor
    /// Labels, banners and secondary buttons.
    let paper: UIColor
    /// The chosen card's frame and the main button.
    let accent: UIColor
    /// The opponent cards, set off from the paper behind them.
    let cardFill: UIColor

    /// A paper label: a card with a soft shadow, a pill unless told otherwise.
    func card(_ rect: CGRect, cornerRadius: CGFloat? = nil) -> SKShapeNode {
        let radius = cornerRadius ?? rect.height / 2
        let card = SKShapeNode(rect: rect, cornerRadius: radius)
        card.fillColor = paper
        card.strokeColor = UIColor(white: 0, alpha: 0.12)
        card.lineWidth = 1
        let shadow = SKShapeNode(rect: rect.offsetBy(dx: 0, dy: -3), cornerRadius: radius)
        shadow.fillColor = UIColor(white: 0, alpha: 0.22)
        shadow.strokeColor = .clear
        shadow.zPosition = -1
        card.addChild(shadow)
        return card
    }

    func label(size: CGFloat, color: UIColor? = nil) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: font)
        label.fontSize = size
        label.fontColor = color ?? ink
        label.verticalAlignmentMode = .center
        return label
    }

    /// A pill button: accent filled for the main action, paper otherwise.
    func button(_ text: String, in rect: CGRect, isPrimary: Bool) -> SKShapeNode {
        let button = card(rect)
        if isPrimary {
            button.fillColor = accent
            button.strokeColor = .clear
        }
        let caption = label(size: 18, color: isPrimary ? .white : ink)
        caption.text = text
        caption.position = CGPoint(x: rect.midX, y: rect.midY)
        button.addChild(caption)
        button.zPosition = 20
        return button
    }
}

/// The four opponent cards laid on the board before a game, the last pick
/// already chosen, and the button that starts it. Opponents are told apart
/// by name and the icon their game draws for them — no faces. A game with a
/// house rule to choose puts one switch under the cards.
final class OpponentPicker: SKNode {
    struct Card {
        /// Drawn round its own origin; placed in the card's upper part.
        let icon: SKNode
        let name: String
        let level: String
    }

    struct Toggle {
        let title: String
        let note: String
        var isOn: Bool
    }

    private let style: VersusStyle
    private var cards: [(frame: CGRect, node: SKShapeNode)] = []
    private let startFrame: CGRect
    private var toggle: Toggle?
    private var toggleFrame: CGRect = .null
    private let track = SKShapeNode()
    private let knob = SKShapeNode(circleOfRadius: 13)

    init(sheet: CGRect, buttonY: CGFloat, cards: [Card], selected: Int, style: VersusStyle,
         toggle: Toggle? = nil) {
        self.style = style
        self.toggle = toggle
        let gap: CGFloat = 14
        // The switch's row takes its room out of the cards and pushes them up.
        let toggleRow: CGFloat = toggle == nil ? 0 : 66
        let width = (sheet.width - 3 * gap) / 2
        let height = min(124, (sheet.height - 3 * gap - 48 - toggleRow) / 2)
        let middle = sheet.midY - 20 + toggleRow / 2
        startFrame = CGRect(x: sheet.midX - 100, y: buttonY - 26, width: 200, height: 52)
        super.init()
        let title = style.label(size: 20)
        title.text = String(localized: "versus.pick")
        title.position = CGPoint(x: sheet.midX, y: middle + gap / 2 + height + 26)
        title.zPosition = 21
        addChild(title)
        for (index, card) in cards.enumerated() {
            let frame = CGRect(x: sheet.minX + gap + CGFloat(index % 2) * (width + gap),
                               y: index < 2 ? middle + gap / 2 : middle - gap / 2 - height,
                               width: width, height: height)
            let node = Self.node(card, in: frame, style: style)
            addChild(node)
            self.cards.append((frame, node))
        }
        if let toggle {
            toggleFrame = CGRect(x: sheet.minX + gap, y: middle - gap / 2 - height - gap - 52,
                                 width: sheet.width - 2 * gap, height: 52)
            addToggle(toggle)
        }
        addChild(style.button(String(localized: "common.start"), in: startFrame, isPrimary: true))
        select(selected)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func select(_ index: Int) {
        for (cardIndex, card) in cards.enumerated() {
            let isChosen = cardIndex == index
            card.node.strokeColor = isChosen ? style.accent : style.ink.withAlphaComponent(0.2)
            card.node.lineWidth = isChosen ? 3 : 1.5
            card.node.run(.scale(to: isChosen ? 1.04 : 1, duration: 0.1))
        }
    }

    func card(at point: CGPoint) -> Int? {
        cards.firstIndex { $0.frame.contains(point) }
    }

    func isStart(_ point: CGPoint) -> Bool {
        startFrame.insetBy(dx: -8, dy: -8).contains(point)
    }

    /// Flips the switch when `point` is on its row; the new setting, or nil
    /// for a touch elsewhere.
    func flipToggle(at point: CGPoint) -> Bool? {
        guard var toggle, toggleFrame.insetBy(dx: 0, dy: -6).contains(point) else { return nil }
        toggle.isOn.toggle()
        self.toggle = toggle
        showSwitch(toggle.isOn, animated: true)
        return toggle.isOn
    }

    /// A white card: the game's icon, the name, and how hard they are.
    /// Built round its center so the chosen one can swell in place.
    private static func node(_ card: Card, in frame: CGRect, style: VersusStyle) -> SKShapeNode {
        let node = SKShapeNode(rect: CGRect(x: -frame.width / 2, y: -frame.height / 2,
                                            width: frame.width, height: frame.height), cornerRadius: 14)
        node.position = CGPoint(x: frame.midX, y: frame.midY)
        node.fillColor = style.cardFill
        node.zPosition = 20
        card.icon.position = CGPoint(x: 0, y: frame.height * 0.22)
        node.addChild(card.icon)
        let name = style.label(size: 18)
        name.text = card.name
        name.position = CGPoint(x: 0, y: -frame.height * 0.08)
        let level = style.label(size: 13, color: style.ink.withAlphaComponent(0.6))
        level.text = card.level
        level.position = CGPoint(x: 0, y: -frame.height * 0.3)
        node.addChild(name)
        node.addChild(level)
        return node
    }

    /// The house rule on a paper strip: its name and what it means on the
    /// left, an iOS-style switch on the right.
    private func addToggle(_ toggle: Toggle) {
        let row = style.card(toggleFrame, cornerRadius: 14)
        row.zPosition = 20
        addChild(row)
        let title = style.label(size: 17)
        title.text = toggle.title
        title.horizontalAlignmentMode = .left
        title.position = CGPoint(x: toggleFrame.minX + 18, y: toggleFrame.midY + 9)
        let note = style.label(size: 11, color: style.ink.withAlphaComponent(0.6))
        note.text = toggle.note
        note.horizontalAlignmentMode = .left
        note.position = CGPoint(x: toggleFrame.minX + 18, y: toggleFrame.midY - 11)
        let trackRect = CGRect(x: toggleFrame.maxX - 18 - 50, y: toggleFrame.midY - 15, width: 50, height: 30)
        track.path = CGPath(roundedRect: trackRect, cornerWidth: 15, cornerHeight: 15, transform: nil)
        track.strokeColor = .clear
        knob.fillColor = .white
        knob.strokeColor = UIColor(white: 0, alpha: 0.15)
        knob.lineWidth = 0.5
        for node in [title, note, track, knob] {
            node.zPosition = 21
            addChild(node)
        }
        knob.zPosition = 22
        // Squeeze a long English note into the room left of the switch.
        let room = trackRect.minX - 12 - (toggleFrame.minX + 18)
        note.setScale(min(1, room / max(1, note.frame.width)))
        showSwitch(toggle.isOn, animated: false)
    }

    private func showSwitch(_ isOn: Bool, animated: Bool) {
        track.fillColor = isOn ? style.accent : style.ink.withAlphaComponent(0.2)
        let x = isOn ? toggleFrame.maxX - 18 - 15 : toggleFrame.maxX - 18 - 35
        let target = CGPoint(x: x, y: toggleFrame.midY)
        if animated {
            knob.run(.move(to: target, duration: 0.12))
        } else {
            knob.position = target
        }
    }
}

/// The end of a game: who won (and by how much, if the game counts), then
/// play again or pick another opponent (or, where there is no single
/// opponent, whatever `changeTitle` names).
final class ResultBar: SKNode {
    enum Choice {
        case again
        case change
    }

    private let againFrame: CGRect
    private let changeFrame: CGRect

    init(_ text: String, color: UIColor, at center: CGPoint, buttonY: CGFloat, style: VersusStyle,
         changeTitle: String = String(localized: "versus.change")) {
        againFrame = CGRect(x: center.x - 164, y: buttonY - 26, width: 156, height: 52)
        changeFrame = CGRect(x: center.x + 8, y: buttonY - 26, width: 156, height: 52)
        super.init()
        let label = style.label(size: 24, color: color)
        label.text = text
        label.zPosition = 1
        let width = label.frame.width + 56
        let banner = style.card(CGRect(x: -width / 2, y: -28, width: width, height: 56))
        banner.addChild(label)
        banner.position = center
        banner.zPosition = 20
        banner.setScale(0.6)
        banner.run(.sequence([.scale(to: 1.08, duration: 0.12), .scale(to: 1, duration: 0.08)]))
        addChild(banner)
        addChild(style.button(String(localized: "versus.again"), in: againFrame, isPrimary: true))
        addChild(style.button(changeTitle, in: changeFrame, isPrimary: false))
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func choice(at point: CGPoint) -> Choice? {
        if againFrame.insetBy(dx: -6, dy: -8).contains(point) { return .again }
        if changeFrame.insetBy(dx: -6, dy: -8).contains(point) { return .change }
        return nil
    }
}
