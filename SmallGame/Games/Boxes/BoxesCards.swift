import SpriteKit
import UIKit

/// The four opponent cards laid on the page before a game, the last pick
/// already chosen, and the button that starts it. Opponents are told apart
/// by name and pen only — no faces.
final class BoxesPicker: SKNode {
    private var cards: [(opponent: BoxesRules.Opponent, frame: CGRect, node: SKShapeNode)] = []
    private let startFrame: CGRect

    init(sheet: CGRect, buttonY: CGFloat, selected: BoxesRules.Opponent) {
        let gap: CGFloat = 14
        let width = (sheet.width - 3 * gap) / 2
        let height = min(124, (sheet.height - 3 * gap - 48) / 2)
        let middle = sheet.midY - 20
        startFrame = CGRect(x: sheet.midX - 100, y: buttonY - 26, width: 200, height: 52)
        super.init()
        let title = BoxesStyle.label(size: 20)
        title.text = String(localized: "boxes.pick")
        title.position = CGPoint(x: sheet.midX, y: middle + gap / 2 + height + 26)
        title.zPosition = 21
        addChild(title)
        for (index, opponent) in BoxesRules.Opponent.allCases.enumerated() {
            let frame = CGRect(x: sheet.minX + gap + CGFloat(index % 2) * (width + gap),
                               y: index < 2 ? middle + gap / 2 : middle - gap / 2 - height,
                               width: width, height: height)
            let node = Self.card(opponent, in: frame)
            addChild(node)
            cards.append((opponent, frame, node))
        }
        addChild(BoxesStyle.button(String(localized: "common.start"), in: startFrame, isPrimary: true))
        select(selected)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func select(_ opponent: BoxesRules.Opponent) {
        for card in cards {
            let isChosen = card.opponent == opponent
            card.node.strokeColor = isChosen ? BoxesStyle.pen(.circle) : BoxesStyle.ink.withAlphaComponent(0.2)
            card.node.lineWidth = isChosen ? 3 : 1.5
            card.node.run(.scale(to: isChosen ? 1.04 : 1, duration: 0.1))
        }
    }

    func opponent(at point: CGPoint) -> BoxesRules.Opponent? {
        cards.first { $0.frame.contains(point) }?.opponent
    }

    func isStart(_ point: CGPoint) -> Bool {
        startFrame.insetBy(dx: -8, dy: -8).contains(point)
    }

    /// A white card: the opponent's pen mark (both for two players), name,
    /// and how hard they are. Built round its center so the chosen one can
    /// swell in place.
    private static func card(_ opponent: BoxesRules.Opponent, in frame: CGRect) -> SKShapeNode {
        let node = SKShapeNode(rect: CGRect(x: -frame.width / 2, y: -frame.height / 2,
                                            width: frame.width, height: frame.height), cornerRadius: 14)
        node.position = CGPoint(x: frame.midX, y: frame.midY)
        node.fillColor = .white
        node.zPosition = 20
        let players: [BoxesRules.Player] = opponent == .friend ? [.circle, .cross] : [.cross]
        for (index, player) in players.enumerated() {
            let mark = BoxesStyle.mark(player, size: player == .circle ? 13 : 11, progress: 1)
            mark.position = CGPoint(x: CGFloat(index) * 34 - CGFloat(players.count - 1) * 17, y: frame.height * 0.22)
            node.addChild(mark)
        }
        let name = BoxesStyle.label(size: 18)
        name.text = BoxesStyle.name(of: opponent)
        name.position = CGPoint(x: 0, y: -frame.height * 0.08)
        let level = BoxesStyle.label(size: 13, color: BoxesStyle.ink.withAlphaComponent(0.6))
        level.text = BoxesStyle.level(of: opponent)
        level.position = CGPoint(x: 0, y: -frame.height * 0.3)
        node.addChild(name)
        node.addChild(level)
        return node
    }
}

/// The end of a game: who won and by how much, then play again or pick
/// another opponent.
final class BoxesResult: SKNode {
    enum Choice {
        case again
        case change
    }

    private let againFrame: CGRect
    private let changeFrame: CGRect

    init(_ text: String, color: UIColor, at center: CGPoint, buttonY: CGFloat) {
        againFrame = CGRect(x: center.x - 164, y: buttonY - 26, width: 156, height: 52)
        changeFrame = CGRect(x: center.x + 8, y: buttonY - 26, width: 156, height: 52)
        super.init()
        let label = BoxesStyle.label(size: 24, color: color)
        label.text = text
        label.zPosition = 1
        let width = label.frame.width + 56
        let banner = BoxesStyle.card(CGRect(x: -width / 2, y: -28, width: width, height: 56))
        banner.addChild(label)
        banner.position = center
        banner.zPosition = 20
        banner.setScale(0.6)
        banner.run(.sequence([.scale(to: 1.08, duration: 0.12), .scale(to: 1, duration: 0.08)]))
        addChild(banner)
        addChild(BoxesStyle.button(String(localized: "boxes.again"), in: againFrame, isPrimary: true))
        addChild(BoxesStyle.button(String(localized: "boxes.change"), in: changeFrame, isPrimary: false))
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

extension BoxesStyle {
    static func name(of opponent: BoxesRules.Opponent) -> String {
        switch opponent {
        case .deskmate: String(localized: "boxes.opponent.deskmate")
        case .leader: String(localized: "boxes.opponent.leader")
        case .tutor: String(localized: "boxes.opponent.tutor")
        case .friend: String(localized: "boxes.opponent.friend")
        }
    }

    static func level(of opponent: BoxesRules.Opponent) -> String {
        switch opponent {
        case .deskmate: String(localized: "boxes.level.easy")
        case .leader: String(localized: "boxes.level.normal")
        case .tutor: String(localized: "boxes.level.hard")
        case .friend: String(localized: "boxes.level.two_players")
        }
    }
}
