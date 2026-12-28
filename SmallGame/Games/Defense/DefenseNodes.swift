import SpriteKit

/// A defender standing on a board cell.
final class DefenderNode: SKSpriteNode {
    var kind = DefenseRules.Defender.piggyBank
    var cell = DefenseRules.Cell(lane: 0, row: 0)
    var hp: Double = 0
    /// Game time of its next coin, shot or blast.
    var nextAction: TimeInterval = 0
}

/// A bug walking down its lane. `hp <= 0` means squashed: it may still be
/// on screen playing its death, but gameplay no longer sees it.
final class BugNode: SKSpriteNode {
    var kind = DefenseRules.Bug.ant
    var lane = 0
    var hp: Double = 0
}

/// A marble flying up a lane.
final class MarbleNode: SKSpriteNode {
    var lane = 0
}

/// A card in the bottom tray: the defender and its price, with a shade that
/// drains as the card recharges.
final class CardNode: SKSpriteNode {
    var kind = DefenseRules.Defender.piggyBank
    let shade = SKSpriteNode(color: UIColor(white: 0, alpha: 0.45), size: .zero)
    let ring = SKSpriteNode()
    private var shownSelected = false

    func show(selected: Bool, affordable: Bool, recharge: Double) {
        if selected != shownSelected {
            shownSelected = selected
            ring.alpha = selected ? 1 : 0
            removeAction(forKey: "lift")
            let lift = SKAction.moveTo(y: selected ? baseY + 6 : baseY, duration: 0.12)
            lift.timingMode = .easeOut
            run(lift, withKey: "lift")
        }
        alpha = affordable ? 1 : 0.55
        shade.yScale = recharge
    }

    var baseY: CGFloat = 0
}

/// Textures and node factories for the lunchbox defense.
enum DefenseStyle {
    static let wood = UIColor(red: 0.62, green: 0.4, blue: 0.22, alpha: 1)
    static let plate = GameID.defense.plateColor
    static let slipper = SKTexture(imageNamed: "def_slipper")
    static let hedge = SKTexture(imageNamed: "def_hedge")
    static let lunchbox = SKTexture(imageNamed: "def_lunchbox")
    private static let marble = SKTexture(imageNamed: "item_marble")
    private static let piggy = SKTexture(imageNamed: "def_piggy")
    private static let slingshot = SKTexture(imageNamed: "def_slingshot")
    private static let schoolbag = SKTexture(imageNamed: "def_schoolbag")
    private static let firecracker = SKTexture(imageNamed: "def_firecracker")
    private static let ant = SKTexture(imageNamed: "bug_ant")
    private static let roach = SKTexture(imageNamed: "bug_roach")
    private static let beetle = SKTexture(imageNamed: "bug_beetle")

    static func texture(for defender: DefenseRules.Defender) -> SKTexture {
        switch defender {
        case .piggyBank: piggy
        case .slingshot: slingshot
        case .schoolbag: schoolbag
        case .firecracker: firecracker
        }
    }

    static func makeDefender(_ kind: DefenseRules.Defender, cell: CGFloat) -> DefenderNode {
        let node = DefenderNode(texture: texture(for: kind), size: CGSize(width: cell * 0.8, height: cell * 0.8))
        node.kind = kind
        node.hp = kind.hp
        node.zPosition = 2
        node.addContactShadow(width: cell * 0.62, below: cell * 0.34, alpha: 0.28)
        if kind == .firecracker {
            // The lit fuse: jitter until it goes off.
            node.run(.repeatForever(.sequence([.rotate(toAngle: 0.15, duration: 0.05),
                                               .rotate(toAngle: -0.15, duration: 0.05)])))
        }
        return node
    }

    /// Size tells the kinds apart at a glance: the beetle is the one to worry about.
    static func makeBug(_ kind: DefenseRules.Bug, cell: CGFloat) -> BugNode {
        let (texture, scale): (SKTexture, CGFloat) = switch kind {
        case .ant: (ant, 0.62)
        case .roach: (roach, 0.7)
        case .beetle: (beetle, 0.92)
        }
        let node = BugNode(texture: texture, size: CGSize(width: cell * scale, height: cell * scale))
        node.kind = kind
        node.zPosition = 3
        node.addContactShadow(width: cell * scale * 0.72, below: cell * scale * 0.08, alpha: 0.3)
            .size.height = cell * scale * 0.55
        return node
    }

    static func makeMarble(lane: Int) -> MarbleNode {
        let marble = MarbleNode(texture: marble, size: CGSize(width: 15, height: 15))
        marble.lane = lane
        marble.zPosition = 4
        return marble
    }

    static func makeCard(for kind: DefenseRules.Defender, size: CGSize) -> CardNode {
        let pad = Chrome.outline + Chrome.drop
        let cream = UIColor(red: 0.99, green: 0.95, blue: 0.84, alpha: 1)
        let card = CardNode(texture: Chrome.plate(size: size, fill: cream, radius: 14),
                            size: CGSize(width: size.width + pad * 2, height: size.height + pad * 2))
        card.kind = kind
        card.zPosition = 10
        card.ring.texture = Chrome.plate(size: CGSize(width: size.width + 8, height: size.height + 8),
                                         fill: UIColor(red: 1, green: 0.82, blue: 0.25, alpha: 1), radius: 18)
        card.ring.size = CGSize(width: size.width + 8 + pad * 2, height: size.height + 8 + pad * 2)
        card.ring.zPosition = -1
        card.ring.alpha = 0
        card.addChild(card.ring)
        let icon = SKSpriteNode(texture: texture(for: kind),
                                size: CGSize(width: size.height * 0.62, height: size.height * 0.62))
        icon.position = CGPoint(x: 0, y: 9)
        icon.zPosition = 1
        card.addChild(icon)
        let coin = Chrome.iconNode(.coin, size: 13)
        let price = SKLabelNode()
        price.attributedText = NSAttributedString(string: "\(kind.cost)", attributes: [
            .font: Chrome.numberFont(size: 15), .foregroundColor: Chrome.ink
        ])
        price.verticalAlignmentMode = .center
        price.horizontalAlignmentMode = .left
        let rowWidth = coin.size.width + 4 + price.frame.width
        coin.position = CGPoint(x: -rowWidth / 2 + coin.size.width / 2, y: -size.height / 2 + 14)
        price.position = CGPoint(x: coin.position.x + coin.size.width / 2 + 4, y: coin.position.y)
        coin.zPosition = 1
        price.zPosition = 1
        card.addChild(coin)
        card.addChild(price)
        // Anchored at the card's bottom edge so yScale drains it downward.
        card.shade.size = CGSize(width: size.width, height: size.height)
        card.shade.anchorPoint = CGPoint(x: 0.5, y: 0)
        card.shade.position = CGPoint(x: 0, y: -size.height / 2)
        card.shade.zPosition = 2
        card.addChild(card.shade)
        card.show(selected: false, affordable: true, recharge: 0)
        return card
    }

    /// Mowed stripes down the five lanes and a soft line between the rows, so
    /// the cells read as part of the lawn rather than a grid laid over it.
    static func board(cell: CGFloat, rows: Int, bottom: CGFloat) -> SKSpriteNode {
        let size = CGSize(width: cell * CGFloat(DefenseRules.lanes), height: cell * CGFloat(rows))
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let cg = context.cgContext
            for lane in 0..<DefenseRules.lanes {
                let rect = CGRect(x: cell * CGFloat(lane), y: 0, width: cell, height: size.height)
                let light = lane.isMultiple(of: 2)
                cg.setFillColor(light ? UIColor(red: 1, green: 1, blue: 0.85, alpha: 0.16).cgColor
                                      : UIColor(red: 0, green: 0.2, blue: 0, alpha: 0.1).cgColor)
                cg.fill(rect)
            }
            for row in 0..<rows {
                for lane in 0..<DefenseRules.lanes where (lane + row).isMultiple(of: 2) {
                    cg.setFillColor(UIColor(white: 1, alpha: 0.06).cgColor)
                    cg.fill(CGRect(x: cell * CGFloat(lane), y: cell * CGFloat(row), width: cell, height: cell))
                }
            }
            cg.setStrokeColor(UIColor(red: 0.1, green: 0.3, blue: 0.05, alpha: 0.22).cgColor)
            cg.setLineWidth(2)
            for lane in 1..<DefenseRules.lanes {
                cg.move(to: CGPoint(x: cell * CGFloat(lane), y: 0))
                cg.addLine(to: CGPoint(x: cell * CGFloat(lane), y: size.height))
            }
            cg.strokePath()
            cg.setStrokeColor(UIColor(red: 0.98, green: 0.96, blue: 0.86, alpha: 0.85).cgColor)
            cg.setLineWidth(4)
            cg.move(to: CGPoint(x: 0, y: 2))
            cg.addLine(to: CGPoint(x: size.width, y: 2))
            cg.strokePath()
        }
        let node = SKSpriteNode(texture: SKTexture(image: image), size: size)
        node.anchorPoint = .zero
        node.position = CGPoint(x: 0, y: bottom)
        node.zPosition = -5
        return node
    }

    /// The wooden tray the cards and the lunchbox sit on.
    static func tray(width: CGFloat, height: CGFloat) -> SKSpriteNode {
        let node = Chrome.plateNode(size: CGSize(width: width + 20, height: height + 20), fill: wood, radius: 0)
        node.position = CGPoint(x: width / 2, y: (height + 20) / 2 - 20)
        node.zPosition = 5
        return node
    }

    /// "+25" rising off whatever just earned it.
    static func floatingText(_ text: String, at position: CGPoint) -> SKLabelNode {
        let gold = UIColor(red: 1, green: 0.85, blue: 0.3, alpha: 1)
        let label = Chrome.label(text, font: Chrome.numberFont(size: 20), color: gold)
        label.position = position
        label.zPosition = 30
        let rise = SKAction.moveBy(x: 0, y: UIAccessibility.isReduceMotionEnabled ? 0 : 36, duration: 0.8)
        rise.timingMode = .easeOut
        label.run(.sequence([.group([rise, .sequence([.wait(forDuration: 0.5), .fadeOut(withDuration: 0.3)])]),
                             .removeFromParent()]))
        return label
    }

    static func blast(at position: CGPoint, radius: CGFloat) -> SKNode {
        let node = SKNode()
        node.position = position
        node.zPosition = 25
        let ring = SKShapeNode(circleOfRadius: radius)
        ring.fillColor = UIColor(red: 1, green: 0.62, blue: 0.15, alpha: 0.55)
        ring.strokeColor = Chrome.ink
        ring.lineWidth = Chrome.outline
        ring.setScale(0.2)
        ring.run(.group([.scale(to: 1, duration: 0.18), .fadeOut(withDuration: 0.35)]))
        node.addChild(ring)
        node.addChild(BitBurst.make(at: .zero, colors: [UIColor(red: 0.9, green: 0.15, blue: 0.15, alpha: 1),
                                                        UIColor(red: 1, green: 0.8, blue: 0.2, alpha: 1)],
                                    count: 14, size: 10, reach: radius, duration: 0.5))
        node.run(.sequence([.wait(forDuration: 0.6), .removeFromParent()]))
        return node
    }
}
