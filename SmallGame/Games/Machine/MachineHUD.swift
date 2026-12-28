import SpriteKit
import UIKit

enum MachineHUD {
    typealias Style = MachineStyle

    static let plateFill = Style.slate

    static func levelPlate() -> ChromePlate {
        let plate = ChromePlate(icon: .flag, fill: plateFill, height: 44, minWidth: 112, fontSize: 20)
        plate.zPosition = 10
        return plate
    }

    /// The hint button: a chalkboard plate with a lit bulb, drawn in the kit's ink.
    static func hintButton() -> SKNode {
        let node = SKNode()
        node.zPosition = 10
        node.addChild(Chrome.plateNode(size: CGSize(width: 46, height: 46), fill: plateFill, radius: 23))
        let bulb = SKSpriteNode(texture: bulbTexture, size: CGSize(width: 30, height: 30))
        bulb.zPosition = 1
        node.addChild(bulb)
        return node
    }

    private static let bulbTexture: SKTexture = {
        let side: CGFloat = 30
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let cg = context.cgContext
            let glass = UIBezierPath(ovalIn: CGRect(x: 6, y: 2.5, width: 18, height: 17))
            cg.setFillColor(Style.yellow.cgColor)
            cg.addPath(glass.cgPath)
            cg.fillPath()
            cg.setFillColor(UIColor(white: 1, alpha: 0.6).cgColor)
            cg.fillEllipse(in: CGRect(x: 10, y: 6, width: 5, height: 4))
            let base = UIBezierPath(roundedRect: CGRect(x: 10.5, y: 19.5, width: 9, height: 7.5), cornerRadius: 2)
            cg.setFillColor(Style.chalk.cgColor)
            cg.addPath(base.cgPath)
            cg.fillPath()
            cg.setStrokeColor(Chrome.ink.cgColor)
            cg.setLineWidth(Chrome.outline)
            cg.setLineJoin(.round)
            cg.addPath(glass.cgPath)
            cg.addPath(base.cgPath)
            cg.strokePath()
            cg.setLineWidth(1.5)
            cg.move(to: CGPoint(x: 11, y: 23.2))
            cg.addLine(to: CGPoint(x: 19, y: 23.2))
            cg.strokePath()
        }
        return SKTexture(image: image)
    }()

    /// Start while the machine is still (the lab's red button); Reset while it runs.
    static func goButton(size: CGSize, running: Bool) -> SKNode {
        let node = SKNode()
        node.zPosition = 10
        node.addChild(Chrome.plateNode(size: size, fill: running ? plateFill : Style.red))
        let label = Chrome.label(String(localized: running ? "machine.reset" : "machine.start"),
                                 font: Chrome.numberFont(size: 24))
        label.zPosition = 1
        node.addChild(label)
        return node
    }

    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval,
                       fill: UIColor = plateFill) -> SKNode {
        let label = Chrome.label(text, font: Chrome.numberFont(size: 20))
        label.zPosition = 1
        let banner = Chrome.plateNode(size: CGSize(width: max(140, label.frame.width + 44), height: 48), fill: fill)
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 30
        banner.alpha = 0
        if UIAccessibility.isReduceMotionEnabled {
            banner.run(.sequence([.fadeIn(withDuration: 0.15), .wait(forDuration: duration),
                                  .fadeOut(withDuration: 0.2), .removeFromParent()]))
        } else {
            banner.setScale(0.96)
            let enter = SKAction.group([.fadeIn(withDuration: 0.18), .scale(to: 1, duration: 0.18)])
            enter.timingMode = .easeOut
            let exit = SKAction.group([.fadeOut(withDuration: 0.22), .moveBy(x: 0, y: 6, duration: 0.22)])
            exit.timingMode = .easeOut
            banner.run(.sequence([enter, .wait(forDuration: duration), exit, .removeFromParent()]))
        }
        banner.name = "banner"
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
