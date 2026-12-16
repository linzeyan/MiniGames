import SpriteKit
import UIKit

enum MachineHUD {
    typealias Style = MachineStyle

    static func pill(_ rect: CGRect) -> SKShapeNode {
        let pill = Style.box(rect, radius: rect.height / 2, fill: Style.desk.withAlphaComponent(0.88),
                             stroke: Style.chalk.withAlphaComponent(0.25), width: 1)
        pill.zPosition = 10
        return pill
    }

    static func roundButton(_ symbol: String, radius: CGFloat) -> SKNode {
        let node = SKNode()
        node.zPosition = 10
        node.addChild(Style.disc(CGPoint(x: 0, y: -2), radius, fill: UIColor(white: 0, alpha: 0.3)))
        node.addChild(Style.disc(.zero, radius, fill: Style.desk.withAlphaComponent(0.9),
                                 stroke: Style.chalk.withAlphaComponent(0.3), width: 1))
        node.addChild(Style.symbol(symbol, size: radius * 0.8, color: Style.yellow))
        return node
    }

    /// Start while the machine is still; Reset while it runs.
    static func goButton(size: CGSize, running: Bool) -> SKNode {
        let node = SKNode()
        node.zPosition = 10
        let rect = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        let fill = running ? Style.desk : Style.pink
        node.addChild(Style.box(rect.offsetBy(dx: 0, dy: -4), radius: size.height / 2,
                                fill: MachineBoardNode.mix(fill, .black, 0.35)))
        node.addChild(Style.box(rect, radius: size.height / 2, fill: fill,
                                stroke: running ? Style.chalk : UIColor(white: 1, alpha: 0.35), width: running ? 2 : 1))
        let icon = Style.symbol(running ? "arrow.counterclockwise" : "play.fill", size: 18, color: Style.chalk)
        let label = Style.label(String(localized: running ? "machine.reset" : "machine.start"), size: 22)
        let total = icon.size.width + 8 + label.frame.width
        icon.position = CGPoint(x: -total / 2 + icon.size.width / 2, y: 0)
        label.position = CGPoint(x: -total / 2 + icon.size.width + 8 + label.frame.width / 2, y: -1)
        node.addChild(icon)
        node.addChild(label)
        return node
    }

    static func banner(_ text: String, at position: CGPoint, width limit: CGFloat, duration: TimeInterval,
                       color: UIColor = Style.chalk) -> SKNode {
        let label = Style.label(text, size: 17, color: color)
        if label.frame.width > limit - 40 {
            label.fontSize = max(12, (17 * (limit - 40) / label.frame.width).rounded(.down))
        }
        let width = label.frame.width + 40
        let banner = pill(CGRect(x: -width / 2, y: -22, width: width, height: 44))
        label.zPosition = 1
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 30
        banner.alpha = 0
        banner.name = "banner"
        banner.run(.sequence([.fadeIn(withDuration: 0.15), .wait(forDuration: duration),
                              .fadeOut(withDuration: 0.25), .removeFromParent()]))
        return banner
    }

    /// The small blackboard pinned over the shelf when a part turns up for the first time.
    static func introCard(_ kind: MachineRules.Kind, width: CGFloat, cell: CGFloat) -> SKNode {
        let card = SKNode()
        card.zPosition = 32
        card.name = "intro"
        let body = Style.label(Style.intro(kind), size: 15)
        body.numberOfLines = 0
        body.preferredMaxLayoutWidth = width - 96
        body.lineBreakMode = .byWordWrapping
        body.horizontalAlignmentMode = .left
        let height = max(72, body.frame.height + 44)
        let rect = CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
        card.addChild(Style.box(rect.offsetBy(dx: 0, dy: -4), radius: 12, fill: UIColor(white: 0, alpha: 0.3)))
        card.addChild(Style.box(rect, radius: 12, fill: Style.frame))
        card.addChild(Style.box(rect.insetBy(dx: 5, dy: 5), radius: 7, fill: Style.slate))
        let icon = MachinePartNode(piece: MachineRules.Piece(kind: kind, cell: MachineRules.Cell(x: 0, y: 0)),
                                   fixed: !kind.isTrayKind, cell: cell)
        let frame = icon.calculateAccumulatedFrame()
        let scale = min(1, 48 / max(frame.width, frame.height))
        icon.setScale(scale)
        icon.position = CGPoint(x: rect.minX + 44 - frame.midX * scale, y: -frame.midY * scale)
        card.addChild(icon)
        let title = Style.label(String(localized: "machine.newPart"), size: 12, color: Style.yellow)
        title.horizontalAlignmentMode = .left
        title.position = CGPoint(x: rect.minX + 80, y: rect.maxY - 18)
        card.addChild(title)
        body.verticalAlignmentMode = .top
        body.position = CGPoint(x: rect.minX + 80, y: rect.maxY - 30)
        card.addChild(body)
        return card
    }
}
