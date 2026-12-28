import SpriteKit

/// A bug closing in on the kid. `hp <= 0` means squashed: it may still be
/// on screen fading out, but gameplay no longer sees it.
final class SwarmBugNode: SKSpriteNode {
    var kind = SwarmRules.Bug.ant
    var hp: Double = 0
    /// Offset from the kid this bug heads for, so the swarm closes in as a
    /// ring instead of stacking into one sprite.
    var aim = CGVector.zero
    var topImmuneUntil: TimeInterval = 0

    /// Turns the bug (drawn facing down the screen) toward where it walks,
    /// and swaps its mirror image every step so the legs seem to move.
    func walk(toward heading: CGVector, time: TimeInterval) {
        zRotation = atan2(heading.dy, heading.dx) + .pi / 2
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let step = Int(time / (kind == .beetle ? 0.2 : 0.12) + Double(abs(hashValue % 7)))
        xScale = step.isMultiple(of: 2) ? 1 : -1
    }
}

/// Experience dropped by a squashed bug.
final class CandyNode: SKSpriteNode {
    var xp = 1
}

final class FlyingMarble: SKSpriteNode {
    var velocity = CGVector.zero
}

/// The HUD along the top, clear of the pause button: hearts and the
/// experience bar on one plate, level, time and score on the row below.
final class SwarmHUD: SKNode {
    private let heartIcons: [SKSpriteNode]
    private let xpFill: SKSpriteNode
    private let xpWidth: CGFloat
    private let levelPlate = ChromePlate(icon: .flag, fill: SwarmStyle.plate, height: 34, minWidth: 64, fontSize: 18)
    private let timePlate = ChromePlate(icon: .clock, fill: SwarmStyle.plate, height: 34, minWidth: 84, fontSize: 18)
    private let scorePlate = ChromePlate(icon: .star, fill: SwarmStyle.plate, height: 34, minWidth: 72, fontSize: 18)
    private var shownHP = -1

    init(width: CGFloat, top: CGFloat) {
        let plateWidth = width - 14 - 88
        let plate = Chrome.plateNode(size: CGSize(width: plateWidth, height: 40), fill: SwarmStyle.plate)
        let side: CGFloat = 18
        heartIcons = (0..<SwarmRules.playerMaxHP).map { _ in Chrome.iconNode(.heart, size: side) }
        let heartsWidth = CGFloat(heartIcons.count) * (side + 5) + 4
        xpWidth = plateWidth - heartsWidth - 40
        xpFill = SKSpriteNode(color: UIColor(red: 1, green: 0.82, blue: 0.3, alpha: 1),
                              size: CGSize(width: xpWidth, height: 10))
        super.init()
        zPosition = 100
        plate.position = CGPoint(x: 14 + plateWidth / 2, y: top)
        addChild(plate)
        for (index, icon) in heartIcons.enumerated() {
            icon.position = CGPoint(x: 14 + 18 + CGFloat(index) * (side + 5), y: top)
            icon.zPosition = 2
            addChild(icon)
        }
        let trackX = 14 + 14 + heartsWidth + 6
        let track = Chrome.plateNode(size: CGSize(width: xpWidth + 4, height: 14), fill: UIColor(white: 0, alpha: 0.35),
                                     radius: 7)
        track.position = CGPoint(x: trackX + xpWidth / 2, y: top)
        track.zPosition = 1
        addChild(track)
        xpFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        xpFill.position = CGPoint(x: trackX, y: top + 1)
        xpFill.zPosition = 2
        addChild(xpFill)
        let candy = SKSpriteNode(texture: SwarmStyle.goldCandy, size: CGSize(width: 22, height: 22))
        candy.position = CGPoint(x: trackX, y: top)
        candy.zPosition = 3
        addChild(candy)
        levelPlate.position = CGPoint(x: 14, y: top - 44)
        for plate in [levelPlate, timePlate, scorePlate] {
            plate.zPosition = 2
            addChild(plate)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(hp: Int, level: Int, seconds: Int, squashed: Int, progress: CGFloat) {
        if hp != shownHP {
            shownHP = hp
            for (index, icon) in heartIcons.enumerated() {
                icon.texture = Chrome.icon(index < hp ? .heart : .heartEmpty, size: 18)
            }
        }
        levelPlate.text = "\(level)"
        timePlate.text = "\(seconds / 60):\(String(format: "%02d", seconds % 60))"
        scorePlate.text = "\(squashed)"
        timePlate.position = CGPoint(x: levelPlate.position.x + levelPlate.size.width + 8, y: levelPlate.position.y)
        scorePlate.position = CGPoint(x: timePlate.position.x + timePlate.size.width + 8, y: levelPlate.position.y)
        xpFill.xScale = min(1, progress)
    }
}

/// One of the three level-up choices.
final class OfferCard: SKSpriteNode {
    var upgrade = SwarmRules.Upgrade.bun
}

/// Picks moves and upgrades for `-swarm.demo` and the simulation: run from
/// the crowd, drift to the middle, and go for candy when no bug is close.
enum SwarmBot {
    static func steer(from kid: CGPoint, bugs: [SwarmBugNode], candies: [CandyNode], size: CGSize) -> CGVector {
        var push = CGVector(dx: (size.width / 2 - kid.x) * 0.0004, dy: (size.height * 0.45 - kid.y) * 0.0004)
        var nearest = CGFloat.infinity
        for bug in bugs where bug.hp > 0 {
            let dx = kid.x - bug.position.x
            let dy = kid.y - bug.position.y
            let distance = max(1, hypot(dx, dy))
            nearest = min(nearest, distance)
            guard distance < 220 else { continue }
            let weight = 1 / (distance * distance)
            push.dx += dx / distance * weight * 900
            push.dy += dy / distance * weight * 900
        }
        if nearest > 120, let candy = candies.min(by: {
            hypot($0.position.x - kid.x, $0.position.y - kid.y) < hypot($1.position.x - kid.x, $1.position.y - kid.y)
        }) {
            let dx = candy.position.x - kid.x
            let dy = candy.position.y - kid.y
            let distance = max(1, hypot(dx, dy))
            push.dx += dx / distance * 0.6
            push.dy += dy / distance * 0.6
        }
        let length = hypot(push.dx, push.dy)
        guard length > 0.05 else { return .zero }
        return CGVector(dx: push.dx / length, dy: push.dy / length)
    }

    static func rank(_ upgrade: SwarmRules.Upgrade, hp: Int) -> Int {
        switch upgrade {
        case .bun: hp <= 2 ? 0 : 6
        case .weapon(.marbles): 1
        case .weapon(.tops): 2
        case .weapon(.swatter): 3
        case .sneakers: 4
        }
    }
}

/// Textures and node factories for the bug swarm.
enum SwarmStyle {
    static let player = SKTexture(imageNamed: "player_stand")
    static let walkA = SKTexture(imageNamed: "swarm_kid_walk")
    static let walkB = SKTexture(imageNamed: "swarm_kid_walk_b")
    static let top = SKTexture(imageNamed: "item_top")
    static let goldCandy = SKTexture(imageNamed: "swarm_candy_gold")
    static let plate = GameID.swarm.plateColor
    private static let pinkCandy = SKTexture(imageNamed: "swarm_candy_pink")
    private static let marble = SKTexture(imageNamed: "item_marble")
    private static let ant = SKTexture(imageNamed: "bug_ant")
    private static let mosquito = SKTexture(imageNamed: "bug_mosquito")
    private static let beetle = SKTexture(imageNamed: "bug_beetle")
    private static let swatter = SKTexture(imageNamed: "item_swatter")
    private static let shoe = SKTexture(imageNamed: "item_shoe")
    private static let bun = SKTexture(imageNamed: "item_bun")
    private static let night = UIColor(red: 0.62, green: 0.74, blue: 0.95, alpha: 1)

    /// The park's moonlight on a sprite painted in daylight.
    static func nightLight(_ node: SKSpriteNode) {
        node.color = night
        node.colorBlendFactor = 0.22
    }

    static func makeBug(_ kind: SwarmRules.Bug, side: CGFloat) -> SwarmBugNode {
        let texture = switch kind {
        case .ant: ant
        case .mosquito: mosquito
        case .beetle: beetle
        }
        let node = SwarmBugNode(texture: texture, size: CGSize(width: side, height: side))
        node.kind = kind
        node.zPosition = 3
        nightLight(node)
        if kind == .mosquito {
            // It flies: the shadow lies on the grass below and to the side.
            let shadow = Chrome.shadow(width: side * 0.6, height: side * 0.3, alpha: 0.22)
            shadow.position = CGPoint(x: side * 0.25, y: -side * 0.55)
            shadow.zPosition = -1
            node.addChild(shadow)
        } else {
            node.addContactShadow(width: side * 0.75, below: side * 0.05, alpha: 0.3).size.height = side * 0.6
        }
        return node
    }

    static func splat(_ kind: SwarmRules.Bug) -> [UIColor] {
        let cream = UIColor(red: 1, green: 0.85, blue: 0.5, alpha: 1)
        return switch kind {
        case .ant: [UIColor(red: 0.85, green: 0.25, blue: 0.2, alpha: 1), cream]
        case .mosquito: [UIColor(white: 0.75, alpha: 1), UIColor(white: 1, alpha: 1)]
        case .beetle: [UIColor(red: 0.45, green: 0.25, blue: 0.15, alpha: 1), cream]
        }
    }

    /// Beetles drop the bigger, gold candy worth more.
    static func makeCandy(xp: Int, at position: CGPoint) -> CandyNode {
        let side: CGFloat = xp > 1 ? 26 : 20
        let candy = CandyNode(texture: xp > 1 ? goldCandy : pinkCandy, size: CGSize(width: side, height: side))
        candy.xp = xp
        candy.position = position
        candy.zPosition = 1
        guard !UIAccessibility.isReduceMotionEnabled else { return candy }
        let pop = SKAction.sequence([.moveBy(x: 0, y: 10, duration: 0.12), .moveBy(x: 0, y: -10, duration: 0.16)])
        let bob = SKAction.sequence([.moveBy(x: 0, y: 2, duration: 0.5), .moveBy(x: 0, y: -2, duration: 0.5)])
        let glint = SKAction.sequence([.wait(forDuration: Double.random(in: 0.8...1.8)),
                                       .colorize(with: .white, colorBlendFactor: 0.6, duration: 0.08),
                                       .colorize(withColorBlendFactor: 0, duration: 0.2)])
        candy.run(.sequence([pop, .repeatForever(.group([bob, glint]))]))
        return candy
    }

    static func makeMarble(at position: CGPoint, side: CGFloat, velocity: CGVector) -> FlyingMarble {
        let node = FlyingMarble(texture: marble, size: CGSize(width: side, height: side))
        node.position = position
        node.velocity = velocity
        node.zPosition = 4
        return node
    }

    static func makeTop(side: CGFloat) -> SKSpriteNode {
        let node = SKSpriteNode(texture: top, size: CGSize(width: side, height: side))
        node.zPosition = 4
        return node
    }

    /// The swatter's discharge: a ring out to its reach and a crackling arc
    /// to each bug it hits.
    static func zap(at position: CGPoint, radius: CGFloat, to victims: [CGPoint]) -> SKNode {
        let node = SKNode()
        node.zPosition = 6
        let ring = SKShapeNode(circleOfRadius: radius)
        ring.position = position
        ring.fillColor = UIColor(red: 0.4, green: 0.8, blue: 1, alpha: 0.14)
        ring.strokeColor = UIColor(red: 0.6, green: 0.95, blue: 1, alpha: 0.9)
        ring.lineWidth = 3
        node.addChild(ring)
        for target in victims {
            let path = CGMutablePath()
            path.move(to: position)
            let steps = 5
            for step in 1..<steps {
                let along = CGFloat(step) / CGFloat(steps)
                let jitter = CGFloat.random(in: -9...9)
                path.addLine(to: CGPoint(x: position.x + (target.x - position.x) * along + jitter,
                                         y: position.y + (target.y - position.y) * along - jitter))
            }
            path.addLine(to: target)
            let arc = SKShapeNode(path: path)
            arc.strokeColor = UIColor(red: 0.85, green: 1, blue: 1, alpha: 1)
            arc.lineWidth = 2.5
            arc.glowWidth = 3
            node.addChild(arc)
        }
        node.run(.sequence([.fadeOut(withDuration: 0.3), .removeFromParent()]))
        return node
    }

    /// A red edge around the screen for a moment when the kid is bitten.
    static func hurtFlash(size: CGSize) -> SKNode {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 128)).image { context in
            let colors = [UIColor(red: 1, green: 0.1, blue: 0.1, alpha: 0).cgColor,
                          UIColor(red: 1, green: 0.1, blue: 0.1, alpha: 0.55).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
                                            locations: [0.55, 1]) else { return }
            context.cgContext.scaleBy(x: 1, y: 2)
            context.cgContext.drawRadialGradient(gradient, startCenter: CGPoint(x: 32, y: 32), startRadius: 0,
                                                 endCenter: CGPoint(x: 32, y: 32), endRadius: 46, options: [])
        }
        let flash = SKSpriteNode(texture: SKTexture(image: image), size: size)
        flash.position = CGPoint(x: size.width / 2, y: size.height / 2)
        flash.zPosition = 90
        flash.run(.sequence([.wait(forDuration: 0.08), .fadeOut(withDuration: 0.25), .removeFromParent()]))
        return flash
    }

    /// Faint ring at the thumb's anchor, so the invisible stick has a
    /// visible center; the knob sits under the thumb.
    static func stickBase() -> SKShapeNode {
        let base = SKShapeNode(circleOfRadius: RelativeSteering.fullThrow)
        base.fillColor = UIColor(white: 0, alpha: 0.12)
        base.strokeColor = UIColor(white: 1, alpha: 0.45)
        base.lineWidth = 2.5
        base.zPosition = 15
        base.alpha = 0
        return base
    }

    static func stickKnob() -> SKShapeNode {
        let knob = SKShapeNode(circleOfRadius: 18)
        knob.fillColor = UIColor(white: 1, alpha: 0.55)
        knob.strokeColor = Chrome.ink.withAlphaComponent(0.6)
        knob.lineWidth = Chrome.outline
        knob.zPosition = 15
        knob.alpha = 0
        return knob
    }

    /// Dims the field under a title and the upgrade cards to pick from.
    static func offerLayer(_ upgrades: [SwarmRules.Upgrade], levels: [SwarmRules.Weapon: Int],
                           size: CGSize) -> (SKNode, [OfferCard]) {
        let layer = SKNode()
        layer.zPosition = 40
        let dim = SKSpriteNode(color: UIColor(white: 0, alpha: 0.55), size: size)
        dim.position = CGPoint(x: size.width / 2, y: size.height / 2)
        layer.addChild(dim)
        let title = Chrome.banner(String(localized: "swarm.level_up"), fill: plate,
                                  at: CGPoint(x: size.width / 2, y: size.height / 2 + 170), duration: 3600)
        title.zPosition = 1
        layer.addChild(title)
        let cardSize = CGSize(width: size.width - 48, height: 84)
        let reduce = UIAccessibility.isReduceMotionEnabled
        let cards = upgrades.enumerated().map { index, upgrade in
            let nextLevel = switch upgrade {
            case let .weapon(weapon): levels[weapon, default: 0] + 1
            case .sneakers, .bun: 0
            }
            let card = offerCard(upgrade, nextLevel: nextLevel, size: cardSize)
            card.position = CGPoint(x: size.width / 2, y: size.height / 2 + 84 - CGFloat(index) * 100)
            card.zPosition = 1
            if !reduce {
                card.alpha = 0
                card.setScale(0.92)
                let enter = SKAction.group([.fadeIn(withDuration: 0.18), .scale(to: 1, duration: 0.18)])
                enter.timingMode = .easeOut
                card.run(.sequence([.wait(forDuration: 0.08 * Double(index)), enter]))
            }
            layer.addChild(card)
            return card
        }
        return (layer, cards)
    }

    /// Level-up card: icon, name with the level it goes to, one-line effect.
    private static func offerCard(_ upgrade: SwarmRules.Upgrade, nextLevel: Int, size: CGSize) -> OfferCard {
        let cream = UIColor(red: 0.99, green: 0.95, blue: 0.84, alpha: 1)
        let pad = Chrome.outline + Chrome.drop
        let card = OfferCard(texture: Chrome.plate(size: size, fill: cream, radius: 18),
                             size: CGSize(width: size.width + pad * 2, height: size.height + pad * 2))
        card.upgrade = upgrade
        let (icon, name, detail) = describe(upgrade)
        let well = Chrome.plateNode(size: CGSize(width: 62, height: 62), fill: plate, radius: 16)
        well.position = CGPoint(x: -size.width / 2 + 42, y: 0)
        well.zPosition = 1
        card.addChild(well)
        let image = SKSpriteNode(texture: icon, size: CGSize(width: 54, height: 54))
        image.position = well.position
        image.zPosition = 2
        card.addChild(image)
        let left = -size.width / 2 + 86
        let ink = Chrome.ink
        let title = SKLabelNode()
        title.attributedText = NSAttributedString(string: nextLevel > 0 ? "\(name)  Lv \(nextLevel)" : name,
                                                  attributes: [.font: Chrome.textFont(size: 20), .foregroundColor: ink])
        title.horizontalAlignmentMode = .left
        title.verticalAlignmentMode = .center
        title.position = CGPoint(x: left, y: 12)
        title.zPosition = 2
        card.addChild(title)
        let body = SKLabelNode()
        body.attributedText = NSAttributedString(string: detail, attributes: [
            .font: Chrome.textFont(size: 15), .foregroundColor: ink.withAlphaComponent(0.72)
        ])
        body.horizontalAlignmentMode = .left
        body.verticalAlignmentMode = .center
        body.position = CGPoint(x: left, y: -14)
        body.zPosition = 2
        card.addChild(body)
        return card
    }

    private static func describe(_ upgrade: SwarmRules.Upgrade) -> (SKTexture, String, String) {
        switch upgrade {
        case .weapon(.marbles):
            (marble, String(localized: "swarm.marbles"), String(localized: "swarm.marbles.detail"))
        case .weapon(.tops):
            (top, String(localized: "swarm.tops"), String(localized: "swarm.tops.detail"))
        case .weapon(.swatter):
            (swatter, String(localized: "swarm.swatter"), String(localized: "swarm.swatter.detail"))
        case .sneakers:
            (shoe, String(localized: "swarm.sneakers"), String(localized: "swarm.sneakers.detail"))
        case .bun:
            (bun, String(localized: "swarm.bun"), String(localized: "swarm.bun.detail"))
        }
    }
}
