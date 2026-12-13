import SpriteKit
import UIKit

/// The HUD in SpriteKit: ride tickets for the tray, round buttons, the
/// red-awning Go button, pills and banners.
enum RailsHUD {
    static let font = "AvenirNext-Bold"
    static let heavy = "AvenirNext-Heavy"

    /// A ride ticket: a rounded card with a half-circle notch in each side.
    static func ticketPath(_ size: CGSize) -> CGPath {
        let path = UIBezierPath(roundedRect: CGRect(x: -size.width / 2, y: -size.height / 2,
                                                    width: size.width, height: size.height), cornerRadius: 10)
        for x in [-size.width / 2, size.width / 2] {
            path.append(UIBezierPath(arcCenter: CGPoint(x: x, y: 0), radius: 7, startAngle: 0, endAngle: 2 * .pi,
                                     clockwise: true))
        }
        path.usesEvenOddFillRule = true
        return path.cgPath
    }

    /// One kind in the tray: its block drawn, its name, how many are left.
    static func ticket(_ kind: RailsRules.Kind, count: Int, size: CGSize, selected: Bool) -> SKNode {
        let node = SKNode()
        let shadow = SKShapeNode(path: ticketPath(size))
        shadow.fillColor = RailsStyle.ink.withAlphaComponent(selected ? 0.28 : 0.18)
        shadow.strokeColor = .clear
        shadow.position = CGPoint(x: 0, y: selected ? -6 : -3)
        node.addChild(shadow)
        let card = SKShapeNode(path: ticketPath(size))
        card.fillColor = selected ? RailsStyle.cream : RailsStyle.cream.withAlphaComponent(0.9)
        card.strokeColor = selected ? RailsStyle.awning : RailsStyle.ink.withAlphaComponent(0.18)
        card.lineWidth = selected ? 3 : 1
        node.addChild(card)
        let tear = SKShapeNode(rect: CGRect(x: -size.width / 2 + 10, y: -size.height / 2 + 30, width: size.width - 20,
                                            height: 1))
        tear.strokeColor = .clear
        tear.fillColor = RailsStyle.ink.withAlphaComponent(0.15)
        node.addChild(tear)
        let art = SKSpriteNode(texture: icon(kind), size: CGSize(width: 48, height: 48))
        art.position = CGPoint(x: 0, y: 12)
        node.addChild(art)
        let name = SKLabelNode(fontNamed: font)
        name.text = RailsStyle.name(kind)
        name.fontSize = 14
        name.fontColor = RailsStyle.ink
        name.verticalAlignmentMode = .center
        name.position = CGPoint(x: 0, y: -size.height / 2 + 16)
        node.addChild(name)
        let badge = SKShapeNode(circleOfRadius: 13)
        badge.fillColor = RailsStyle.ink
        badge.strokeColor = RailsStyle.cream
        badge.lineWidth = 2
        badge.position = CGPoint(x: size.width / 2 - 14, y: size.height / 2 - 14)
        let number = SKLabelNode(fontNamed: heavy)
        number.text = "\(count)"
        number.fontSize = 14
        number.fontColor = .white
        number.verticalAlignmentMode = .center
        badge.addChild(number)
        node.addChild(badge)
        return node
    }

    private static var icons: [RailsRules.Kind: SKTexture] = [:]

    /// A kind's block in a small isometric drawing, track in navy and white.
    static func icon(_ kind: RailsRules.Kind) -> SKTexture {
        if let texture = icons[kind] { return texture }
        let side: CGFloat = 96
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let cg = context.cgContext
            let unit: CGFloat = 26
            let origin = CGPoint(x: side / 2, y: side * 0.56)
            func iso(_ x: CGFloat, _ y: CGFloat, _ depth: CGFloat) -> CGPoint {
                CGPoint(x: origin.x + (x - depth) * unit * 0.87, y: origin.y + (x + depth) * unit * 0.5 - y * unit)
            }
            let color = RailsStyle.color(kind)
            let faces: [([CGPoint], UIColor)] = [
                ([iso(-1, 1, -1), iso(1, 1, -1), iso(1, 1, 1), iso(-1, 1, 1)], RailsStyle.mix(color, .white, 0.25)),
                ([iso(-1, 1, 1), iso(1, 1, 1), iso(1, -1, 1), iso(-1, -1, 1)], RailsStyle.mix(color, .black, 0.08)),
                ([iso(1, 1, -1), iso(1, 1, 1), iso(1, -1, 1), iso(1, -1, -1)], RailsStyle.mix(color, .black, 0.24))
            ]
            for (points, fill) in faces {
                cg.addLines(between: points)
                cg.closePath()
                fill.setFill()
                cg.fillPath()
            }
            let track = iconTrack(kind, iso)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.addLines(between: track)
            RailsStyle.ink.setStroke()
            cg.setLineWidth(9)
            cg.strokePath()
            cg.addLines(between: track)
            UIColor.white.setStroke()
            cg.setLineWidth(2.5)
            cg.strokePath()
        }
        let texture = SKTexture(image: image)
        icons[kind] = texture
        return texture
    }

    private static func iconTrack(_ kind: RailsRules.Kind,
                                  _ iso: (CGFloat, CGFloat, CGFloat) -> CGPoint) -> [CGPoint] {
        switch kind {
        case .straight:
            return (0...8).map { iso(0, 1, -1 + CGFloat($0) / 4) }
        case .curve:
            return (0...8).map { step in
                let angle = CGFloat(step) / 8 * .pi / 2
                return iso(1 - cos(angle), 1, -1 + sin(angle))
            }
        case .crest:
            return (0...4).map { iso(0, 1, -1 + CGFloat($0) / 2) } + (1...4).map { iso(0, 1 - CGFloat($0) / 2, 1) }
        case .valley:
            return (0...10).map { step in
                let angle = CGFloat(step) / 10 * .pi / 2
                return iso(0, 1 - 2 * cos(angle), -1 + 2 * sin(angle))
            }
        }
    }

    static func pill(_ rect: CGRect) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: rect.height / 2)
        pill.fillColor = RailsStyle.ink.withAlphaComponent(0.72)
        pill.strokeColor = UIColor(white: 1, alpha: 0.18)
        pill.lineWidth = 1
        pill.zPosition = 10
        return pill
    }

    /// A cream tag for the move bar.
    static func tag(_ text: String, width: CGFloat, height: CGFloat = 44, active: Bool = true,
                    primary: Bool = false) -> SKShapeNode {
        let tag = SKShapeNode(rect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height),
                              cornerRadius: 12)
        tag.fillColor = primary ? RailsStyle.awning : RailsStyle.cream.withAlphaComponent(active ? 1 : 0.5)
        tag.strokeColor = primary ? RailsStyle.mix(RailsStyle.awning, .black, 0.2)
            : RailsStyle.ink.withAlphaComponent(0.2)
        tag.lineWidth = 1.5
        tag.zPosition = 12
        let label = SKLabelNode(fontNamed: font)
        label.text = text
        label.fontSize = 17
        label.fontColor = primary ? .white : RailsStyle.ink.withAlphaComponent(active ? 1 : 0.5)
        label.verticalAlignmentMode = .center
        tag.addChild(label)
        return tag
    }

    /// Centered announcement on a pill.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval) -> SKNode {
        let label = SKLabelNode(fontNamed: heavy)
        label.text = text
        label.fontSize = 19
        label.fontColor = RailsStyle.bunting
        label.verticalAlignmentMode = .center
        let width = label.frame.width + 44
        let banner = pill(CGRect(x: -width / 2, y: -23, width: width, height: 46))
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 30
        banner.alpha = 0
        banner.run(.sequence([.fadeIn(withDuration: 0.2), .wait(forDuration: duration),
                              .fadeOut(withDuration: 0.3), .removeFromParent()]))
        return banner
    }

    /// A round HUD button showing an SF Symbol.
    static func button(_ symbol: String, radius: CGFloat = 26) -> SKShapeNode {
        let disc = SKShapeNode(circleOfRadius: radius)
        disc.fillColor = RailsStyle.ink.withAlphaComponent(0.7)
        disc.strokeColor = UIColor(white: 1, alpha: 0.25)
        disc.lineWidth = 1
        disc.zPosition = 10
        disc.addChild(symbolSprite(symbol, size: radius * 0.77, color: .white))
        return disc
    }

    static func symbolSprite(_ name: String, size: CGFloat, color: UIColor) -> SKSpriteNode {
        let config = UIImage.SymbolConfiguration(pointSize: size, weight: .bold)
        guard let symbol = UIImage(systemName: name, withConfiguration: config)?
            .withTintColor(color, renderingMode: .alwaysOriginal) else { return SKSpriteNode() }
        let image = UIGraphicsImageRenderer(size: symbol.size).image { _ in symbol.draw(at: .zero) }
        return SKSpriteNode(texture: SKTexture(image: image), size: symbol.size)
    }

    /// The Go button: a red pill with a striped awning edge on top.
    static func goButton(width: CGFloat, height: CGFloat, enabled: Bool) -> SKNode {
        let node = SKNode()
        node.zPosition = 10
        let shadow = SKShapeNode(rect: CGRect(x: -width / 2, y: -height / 2 - 4, width: width, height: height),
                                 cornerRadius: height / 2)
        shadow.fillColor = RailsStyle.mix(RailsStyle.awning, .black, 0.4)
        shadow.strokeColor = .clear
        node.addChild(shadow)
        let body = SKShapeNode(rect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height),
                               cornerRadius: height / 2)
        body.fillColor = enabled ? RailsStyle.awning : RailsStyle.mix(RailsStyle.awning, RailsStyle.ink, 0.5)
        body.strokeColor = UIColor(white: 1, alpha: 0.35)
        body.lineWidth = 2
        node.addChild(body)
        let icon = symbolSprite("flag.checkered", size: 18, color: .white)
        let label = SKLabelNode(fontNamed: heavy)
        label.text = String(localized: "rails.go")
        label.fontSize = 22
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        let total = icon.size.width + 8 + label.frame.width
        icon.position = CGPoint(x: -total / 2 + icon.size.width / 2, y: 0)
        label.position = CGPoint(x: -total / 2 + icon.size.width + 8 + label.frame.width / 2, y: 0)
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
