import SpriteKit
import UIKit

/// The look of a two-player game's paper pieces: the opponent cards, the
/// result banner and the pill buttons, as stickers in the `Chrome` kit
/// (opaque, ink outline, ink drop). Each game passes its own colors, so the
/// pieces are shared but the paper and pens stay the game's.
struct VersusStyle {
    let ink: UIColor
    /// Labels, banners and secondary buttons.
    let paper: UIColor
    /// The chosen card's ring and the main button.
    let accent: UIColor
    /// The opponent cards, set off from the paper behind them.
    let cardFill: UIColor
    /// The heading plate over the cards: the game's HUD plate color.
    let plate: UIColor

    /// A paper sticker, a pill unless told otherwise.
    func card(_ rect: CGRect, cornerRadius: CGFloat? = nil) -> SKShapeNode {
        let radius = cornerRadius ?? rect.height / 2
        let card = SKShapeNode(rect: rect, cornerRadius: radius)
        card.fillColor = paper
        card.strokeColor = Chrome.ink
        card.lineWidth = Chrome.outline
        let drop = SKShapeNode(rect: rect.offsetBy(dx: 0, dy: -Chrome.drop), cornerRadius: radius)
        drop.fillColor = Chrome.ink
        drop.strokeColor = Chrome.ink
        drop.lineWidth = Chrome.outline
        drop.zPosition = -1
        card.addChild(drop)
        return card
    }

    func label(_ text: String, size: CGFloat, color: UIColor? = nil) -> SKLabelNode {
        let label = SKLabelNode()
        label.attributedText = Chrome.text(text, font: Chrome.textFont(size: size), color: color ?? ink)
        label.verticalAlignmentMode = .center
        return label
    }

    /// A pill button: accent filled with an inked white word for the main
    /// action, paper with an ink word otherwise.
    func button(_ text: String, in rect: CGRect, isPrimary: Bool) -> SKShapeNode {
        let button = card(rect)
        let caption: SKLabelNode
        if isPrimary {
            button.fillColor = accent
            caption = Chrome.label(text, font: Chrome.textFont(size: 19))
        } else {
            caption = label(text, size: 19)
            caption.horizontalAlignmentMode = .center
        }
        caption.position = CGPoint(x: rect.midX, y: rect.midY)
        caption.zPosition = 1
        button.addChild(caption)
        button.zPosition = 20
        return button
    }
}

/// The four opponent cards laid on the board before a game, the last pick
/// already chosen, and the button that starts it. Opponents are told apart
/// by name and the face or mark their game draws for them. A game with a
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

    private struct Slot {
        let frame: CGRect
        let node: SKShapeNode
        let ring: SKNode
        let badge: SKNode
    }

    private let style: VersusStyle
    private var slots: [Slot] = []
    private let startFrame: CGRect
    private var toggle: Toggle?
    private var toggleFrame: CGRect = .null
    private let track = SKShapeNode()
    private let knob = SKShapeNode(circleOfRadius: 12)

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
        addHeading(at: CGPoint(x: sheet.midX, y: middle + gap / 2 + height + 28))
        for (index, card) in cards.enumerated() {
            let frame = CGRect(x: sheet.minX + gap + CGFloat(index % 2) * (width + gap),
                               y: index < 2 ? middle + gap / 2 : middle - gap / 2 - height,
                               width: width, height: height)
            let slot = Self.slot(card, in: frame, style: style)
            addChild(slot.node)
            slots.append(slot)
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
        for (slotIndex, slot) in slots.enumerated() {
            let isChosen = slotIndex == index
            slot.ring.isHidden = !isChosen
            slot.badge.isHidden = !isChosen
            slot.node.run(.scale(to: isChosen ? 1.04 : 1, duration: 0.1))
        }
    }

    func card(at point: CGPoint) -> Int? {
        slots.firstIndex { $0.frame.contains(point) }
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

    /// The prompt on a plate in the game's HUD color.
    private func addHeading(at center: CGPoint) {
        let words = Chrome.label(String(localized: "versus.pick"), font: Chrome.textFont(size: 20))
        let plate = Chrome.plateNode(size: CGSize(width: words.frame.width + 40, height: 40), fill: style.plate)
        words.zPosition = 1
        plate.addChild(words)
        plate.position = center
        plate.zPosition = 21
        addChild(plate)
    }

    /// A card sticker: the game's face or mark, the name, and how hard they
    /// are; the chosen one wears an accent ring and a check. Built round its
    /// center so the chosen one can swell in place.
    private static func slot(_ card: Card, in frame: CGRect, style: VersusStyle) -> Slot {
        let local = CGRect(x: -frame.width / 2, y: -frame.height / 2, width: frame.width, height: frame.height)
        let node = style.card(local, cornerRadius: 16)
        node.fillColor = style.cardFill
        node.position = CGPoint(x: frame.midX, y: frame.midY)
        node.zPosition = 20
        let ring = SKNode()
        for (color, width) in [(Chrome.ink, Chrome.outline + 5), (style.accent, CGFloat(4))] {
            let band = SKShapeNode(rect: local.insetBy(dx: -4, dy: -4), cornerRadius: 20)
            band.strokeColor = color
            band.fillColor = .clear
            band.lineWidth = width
            ring.addChild(band)
        }
        ring.zPosition = 1
        node.addChild(ring)
        let badge = Chrome.roundButton(.check, fill: style.accent, diameter: 28)
        badge.position = CGPoint(x: local.maxX - 10, y: local.maxY - 10)
        badge.zPosition = 4
        node.addChild(badge)
        card.icon.position = CGPoint(x: 0, y: frame.height * 0.24)
        card.icon.zPosition = 2
        node.addChild(card.icon)
        let name = style.label(card.name, size: 18)
        name.position = CGPoint(x: 0, y: -frame.height * 0.13)
        let level = style.label(card.level, size: 13, color: style.ink.withAlphaComponent(0.66))
        level.position = CGPoint(x: 0, y: -frame.height * 0.33)
        for text in [name, level] {
            text.zPosition = 2
            node.addChild(text)
        }
        return Slot(frame: frame, node: node, ring: ring, badge: badge)
    }

    /// The house rule on a paper strip: its name and what it means on the
    /// left, a sticker switch on the right.
    private func addToggle(_ toggle: Toggle) {
        let row = style.card(toggleFrame, cornerRadius: 16)
        row.zPosition = 20
        addChild(row)
        let title = style.label(toggle.title, size: 17)
        title.horizontalAlignmentMode = .left
        title.position = CGPoint(x: toggleFrame.minX + 18, y: toggleFrame.midY + 9)
        let note = style.label(toggle.note, size: 11, color: style.ink.withAlphaComponent(0.66))
        note.horizontalAlignmentMode = .left
        note.position = CGPoint(x: toggleFrame.minX + 18, y: toggleFrame.midY - 11)
        let trackRect = CGRect(x: toggleFrame.maxX - 18 - 52, y: toggleFrame.midY - 15, width: 52, height: 30)
        track.path = CGPath(roundedRect: trackRect, cornerWidth: 15, cornerHeight: 15, transform: nil)
        track.strokeColor = Chrome.ink
        track.lineWidth = Chrome.outline
        knob.fillColor = .white
        knob.strokeColor = Chrome.ink
        knob.lineWidth = Chrome.outline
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
        track.fillColor = isOn ? style.accent : UIColor(white: 0.84, alpha: 1)
        let x = isOn ? toggleFrame.maxX - 18 - 15 : toggleFrame.maxX - 18 - 37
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
        let label = SKLabelNode()
        label.attributedText = Chrome.text(text, font: Chrome.numberFont(size: 26), color: color)
        label.verticalAlignmentMode = .center
        label.zPosition = 1
        let width = label.frame.width + 56
        let banner = style.card(CGRect(x: -width / 2, y: -29, width: width, height: 58))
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
