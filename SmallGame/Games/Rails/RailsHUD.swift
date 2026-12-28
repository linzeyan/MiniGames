import Metal
import SceneKit
import SpriteKit
import UIKit

/// The HUD in SpriteKit, in the shared `Chrome` look: ride tickets for the
/// tray, the red-awning Go button and the move bar's tags.
enum RailsHUD {

    /// A ride ticket: a rounded card with a half-circle bite out of each side.
    static func ticketPath(_ size: CGSize) -> CGPath {
        let rect = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        let corner: CGFloat = 10, notch: CGFloat = 7
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.minX + corner, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - corner, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: 0),
                    radius: corner)
        path.addLine(to: CGPoint(x: rect.maxX, y: -notch))
        path.addArc(center: CGPoint(x: rect.maxX, y: 0), radius: notch, startAngle: -.pi / 2, endAngle: .pi / 2,
                    clockwise: true)
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: 0, y: rect.maxY),
                    radius: corner)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: 0),
                    radius: corner)
        path.addLine(to: CGPoint(x: rect.minX, y: notch))
        path.addArc(center: CGPoint(x: rect.minX, y: 0), radius: notch, startAngle: .pi / 2, endAngle: -.pi / 2,
                    clockwise: true)
        path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: 0, y: rect.minY),
                    radius: corner)
        path.closeSubpath()
        return path
    }

    /// One kind in the tray: its block drawn, its name, how many are left.
    static func ticket(_ kind: RailsRules.Kind, count: Int, size: CGSize, selected: Bool) -> SKNode {
        let node = SKNode()
        let shadow = SKShapeNode(path: ticketPath(size))
        shadow.fillColor = Chrome.ink
        shadow.strokeColor = Chrome.ink
        shadow.lineWidth = Chrome.outline
        shadow.position = CGPoint(x: 0, y: selected ? -6 : -Chrome.drop)
        node.addChild(shadow)
        let card = SKShapeNode(path: ticketPath(size))
        card.fillColor = selected ? RailsStyle.bunting : RailsStyle.cream
        card.strokeColor = Chrome.ink
        card.lineWidth = Chrome.outline
        node.addChild(card)
        let tear = SKShapeNode(rect: CGRect(x: -size.width / 2 + 10, y: -size.height / 2 + 30, width: size.width - 20,
                                            height: 1.5))
        tear.strokeColor = .clear
        tear.fillColor = Chrome.ink.withAlphaComponent(0.3)
        node.addChild(tear)
        let art = SKSpriteNode(texture: icon(kind), size: CGSize(width: 56, height: 56))
        art.position = CGPoint(x: 0, y: 10)
        node.addChild(art)
        var fontSize: CGFloat = 15
        let room = size.width - 12
        let probe = Chrome.label(RailsStyle.name(kind), font: Chrome.textFont(size: fontSize), color: RailsStyle.ink)
        if probe.frame.width > room { fontSize = max(10, (fontSize * room / probe.frame.width).rounded(.down)) }
        let name = SKLabelNode()
        name.attributedText = NSAttributedString(string: RailsStyle.name(kind), attributes: [
            .font: Chrome.textFont(size: fontSize), .foregroundColor: RailsStyle.ink
        ])
        name.verticalAlignmentMode = .center
        name.position = CGPoint(x: 0, y: -size.height / 2 + 16)
        node.addChild(name)
        let badge = Chrome.plateNode(size: CGSize(width: 26, height: 26), fill: RailsStyle.awning, radius: 13)
        badge.position = CGPoint(x: size.width / 2 - 13, y: size.height / 2 - 13)
        let number = Chrome.label("\(count)", font: Chrome.numberFont(size: 15))
        number.zPosition = 1
        badge.addChild(number)
        node.addChild(badge)
        return node
    }

    private static var icons: [RailsRules.Kind: SKTexture] = [:]

    /// A kind's block as it stands on the board, rendered once for all kinds.
    static func icon(_ kind: RailsRules.Kind) -> SKTexture {
        if icons.isEmpty, let device = MTLCreateSystemDefaultDevice() {
            let renderer = SCNRenderer(device: device, options: nil)
            for each in RailsRules.Kind.allCases {
                let portrait = RailsStyle.portrait(each)
                renderer.scene = portrait.scene
                renderer.pointOfView = portrait.eye
                let image = renderer.snapshot(atTime: 0, with: CGSize(width: 150, height: 150),
                                              antialiasingMode: .multisampling4X)
                icons[each] = SKTexture(image: image)
            }
        }
        return icons[kind] ?? SKTexture()
    }

    /// A tag for the move bar: cream, or awning red for the main action.
    static func tag(_ text: String, width: CGFloat, height: CGFloat = 44, active: Bool = true,
                    primary: Bool = false) -> SKNode {
        let tag = Chrome.plateNode(size: CGSize(width: width, height: height),
                                   fill: primary ? RailsStyle.awning : RailsStyle.cream, radius: 14)
        tag.alpha = active ? 1 : 0.55
        tag.zPosition = 12
        let label: SKLabelNode
        if primary {
            label = Chrome.label(text, font: Chrome.textFont(size: 17))
        } else {
            label = SKLabelNode()
            label.attributedText = NSAttributedString(string: text, attributes: [
                .font: Chrome.textFont(size: 17), .foregroundColor: RailsStyle.ink
            ])
            label.verticalAlignmentMode = .center
        }
        label.zPosition = 1
        tag.addChild(label)
        return tag
    }

    /// The Go button: an awning-red plate with a checkered flag.
    static func goButton(width: CGFloat, height: CGFloat, enabled: Bool) -> SKNode {
        let node = SKNode()
        node.zPosition = 10
        let fill = enabled ? RailsStyle.awning : RailsStyle.mix(RailsStyle.awning, RailsStyle.ink, 0.5)
        node.addChild(Chrome.plateNode(size: CGSize(width: width, height: height), fill: fill))
        let icon = Chrome.iconNode(.flag, size: 22)
        let label = Chrome.label(String(localized: "rails.go"), font: Chrome.textFont(size: 24))
        let total = icon.size.width + 6 + label.frame.width
        icon.position = CGPoint(x: -total / 2 + icon.size.width / 2, y: 1)
        label.position = CGPoint(x: -total / 2 + icon.size.width + 6 + label.frame.width / 2, y: 0)
        icon.zPosition = 1
        label.zPosition = 1
        node.addChild(icon)
        node.addChild(label)
        return node
    }

    /// Paper streamers falling over the scene.
    static func confetti(in size: CGSize) -> SKNode {
        let node = SKNode()
        node.zPosition = 40
        var rng = SeededRandom(seed: 7)
        let colors = [RailsStyle.awning, RailsStyle.bunting, RailsStyle.mint, RailsStyle.sky, RailsStyle.lilac]
        for index in 0..<70 {
            let bit = SKShapeNode(rectOf: CGSize(width: 7, height: 12), cornerRadius: 2)
            bit.fillColor = colors[index % colors.count]
            bit.strokeColor = .clear
            let x = CGFloat(rng.unit()) * size.width
            bit.position = CGPoint(x: x, y: size.height + 20 + CGFloat(rng.unit()) * 120)
            let drop = TimeInterval(1.6 + rng.unit() * 1.2)
            let sway = CGFloat(rng.unit() - 0.5) * 120
            bit.run(.sequence([.group([.moveBy(x: sway, y: -size.height - 180, duration: drop),
                                       .rotate(byAngle: CGFloat(rng.unit() * 12 - 6), duration: drop)]),
                               .removeFromParent()]))
            node.addChild(bit)
        }
        node.run(.sequence([.wait(forDuration: 3.2), .removeFromParent()]))
        return node
    }
}
