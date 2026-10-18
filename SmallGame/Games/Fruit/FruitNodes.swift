import SpriteKit
import UIKit

/// One fruit. The physics body sits on this node and the picture on a child
/// sprite, so the pop after a fusion scales the picture, never the body. The
/// art's round body fills the texture's width and sits on its bottom edge,
/// with any stem or crown above: the sprite is anchored at the body's
/// center, so body and physics circle coincide and the stem pokes out.
final class FruitNode: SKNode {
    let tier: Int
    let radius: CGFloat
    /// Game time it was dropped; nil for a fruit that came out of a fusion.
    var droppedAt: Double?
    /// Dropped and not yet touched anything: its first touch thuds.
    var isFalling = false
    private let sprite: SKSpriteNode

    init(tier: Int, radius: CGFloat) {
        self.tier = tier
        self.radius = radius
        let texture = FruitStyle.texture(tier)
        let tall = texture.size().height / texture.size().width
        sprite = SKSpriteNode(texture: texture, size: CGSize(width: radius * 2, height: radius * 2 * tall))
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.5 / tall)
        super.init()
        addChild(sprite)
        zPosition = 3
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Grows in from `scale` of its size, overshoots and settles: 0.12 s.
    func pop(from scale: CGFloat) {
        sprite.setScale(scale)
        let grow = SKAction.scale(to: 1.12, duration: 0.07)
        grow.timingMode = .easeOut
        sprite.run(.sequence([grow, .scale(to: 1, duration: 0.05)]))
    }
}

/// The box, drawn in code for exact geometry: a dark inside, a wooden rim up
/// the walls and across the floor, and the dashed overflow line over the top.
/// The rim sits just outside `box`, so fruit resting on a wall touch its
/// inner edge rather than sink into it.
final class FruitBox: SKNode {
    private static let rimWidth: CGFloat = 8
    private static let calm = UIColor(white: 1, alpha: 0.6)
    private static let alarm = UIColor(red: 1, green: 0.25, blue: 0.2, alpha: 1)
    private let line: SKShapeNode

    init(box: CGRect) {
        let dashed = CGMutablePath()
        dashed.move(to: CGPoint(x: box.minX, y: box.maxY))
        dashed.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
        line = SKShapeNode(path: dashed.copy(dashingWithPhase: 0, lengths: [10, 7]))
        super.init()
        let inside = SKShapeNode(rect: box)
        inside.fillColor = UIColor(red: 0.2, green: 0.11, blue: 0.05, alpha: 0.45)
        inside.strokeColor = .clear
        inside.zPosition = 1
        addChild(inside)

        let half = Self.rimWidth / 2
        let rimPath = CGMutablePath()
        rimPath.move(to: CGPoint(x: box.minX - half, y: box.maxY + 14))
        rimPath.addLine(to: CGPoint(x: box.minX - half, y: box.minY - half))
        rimPath.addLine(to: CGPoint(x: box.maxX + half, y: box.minY - half))
        rimPath.addLine(to: CGPoint(x: box.maxX + half, y: box.maxY + 14))
        let rim = SKShapeNode(path: rimPath)
        rim.strokeColor = UIColor(red: 0.62, green: 0.4, blue: 0.2, alpha: 1)
        rim.lineWidth = Self.rimWidth
        rim.lineCap = .round
        rim.lineJoin = .round
        rim.zPosition = 4
        addChild(rim)
        // A pale grain along the rim's inner edge: reads as wood, not a line.
        let grain = SKShapeNode(path: rimPath)
        grain.strokeColor = UIColor(red: 0.95, green: 0.8, blue: 0.55, alpha: 0.7)
        grain.lineWidth = 2
        grain.lineCap = .round
        grain.lineJoin = .round
        grain.zPosition = 4
        addChild(grain)

        line.strokeColor = Self.calm
        line.lineWidth = 3
        line.zPosition = 4
        addChild(line)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Red while warning, blinking with `lit`.
    func showWarning(_ isWarning: Bool, lit: Bool) {
        line.strokeColor = isWarning && lit ? Self.alarm : Self.calm
        line.lineWidth = isWarning ? 4 : 3
    }
}

/// Score top-left, and the next fruit beside it: the pause button has the
/// top-right corner.
final class FruitHUD: SKNode {
    private let scoreLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let nextFruit = SKSpriteNode(texture: nil, size: CGSize(width: 34, height: 34))

    /// `top` is the pill's top edge in scene points.
    init(top: CGFloat) {
        super.init()
        let rect = CGRect(x: 12, y: top - 56, width: 204, height: 56)
        let pill = SKShapeNode(rect: rect, cornerRadius: 18)
        pill.fillColor = UIColor(white: 0, alpha: 0.35)
        pill.strokeColor = .clear
        pill.zPosition = 10
        addChild(pill)
        scoreLabel.fontSize = 24
        scoreLabel.fontColor = .white
        scoreLabel.horizontalAlignmentMode = .left
        scoreLabel.verticalAlignmentMode = .center
        scoreLabel.position = CGPoint(x: rect.minX + 16, y: rect.midY)
        scoreLabel.zPosition = 11
        addChild(scoreLabel)
        let caption = SKLabelNode(fontNamed: "Menlo-Bold")
        caption.text = String(localized: "fruit.next")
        caption.fontSize = 13
        caption.fontColor = UIColor(white: 1, alpha: 0.75)
        caption.horizontalAlignmentMode = .right
        caption.verticalAlignmentMode = .center
        caption.position = CGPoint(x: rect.maxX - 48, y: rect.midY)
        caption.zPosition = 11
        addChild(caption)
        nextFruit.position = CGPoint(x: rect.maxX - 26, y: rect.midY)
        nextFruit.zPosition = 11
        addChild(nextFruit)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(score: Int, next: Int) {
        scoreLabel.text = "\(score)"
        let texture = FruitStyle.texture(next)
        nextFruit.texture = texture
        // Fitted by height: a stem makes some fruit taller than wide.
        nextFruit.size = CGSize(width: 36 * texture.size().width / texture.size().height, height: 36)
    }
}

/// Fruit textures, juice colors and the fusion splash.
enum FruitStyle {
    private static let textures = (1...FruitRules.topTier).map { SKTexture(imageNamed: "fruit_\($0)") }

    /// Each fruit's own color, for the juice it splashes.
    private static let juice: [UIColor] = [
        UIColor(red: 0.72, green: 0.52, blue: 0.3, alpha: 1), // longan
        UIColor(red: 1, green: 0.72, blue: 0.15, alpha: 1), // kumquat
        UIColor(red: 0.92, green: 0.22, blue: 0.25, alpha: 1), // lychee
        UIColor(red: 1, green: 0.55, blue: 0.65, alpha: 1), // wax apple
        UIColor(red: 0.55, green: 0.28, blue: 0.6, alpha: 1), // passion fruit
        UIColor(red: 0.68, green: 0.88, blue: 0.45, alpha: 1), // guava
        UIColor(red: 1, green: 0.58, blue: 0.15, alpha: 1), // mango
        UIColor(red: 0.92, green: 0.2, blue: 0.6, alpha: 1), // dragon fruit
        UIColor(red: 1, green: 0.82, blue: 0.2, alpha: 1), // pineapple
        UIColor(red: 0.82, green: 0.9, blue: 0.38, alpha: 1), // pomelo
        UIColor(red: 0.95, green: 0.3, blue: 0.32, alpha: 1) // watermelon: red flesh, not the rind
    ]

    static func texture(_ tier: Int) -> SKTexture {
        textures[tier - 1]
    }

    /// A ring of juice drops flying out of a fusion and fading.
    static func splash(at position: CGPoint, tier: Int, radius: CGFloat) -> SKNode {
        let splash = SKNode()
        splash.position = position
        splash.zPosition = 6
        let count = 10
        for index in 0..<count {
            let angle = CGFloat(index) / CGFloat(count) * 2 * .pi + CGFloat.random(in: -0.25...0.25)
            let reach = radius * CGFloat.random(in: 1.1...1.6)
            let drop = SKSpriteNode(texture: dot, size: CGSize(width: 10, height: 10))
            drop.color = juice[tier - 1]
            drop.colorBlendFactor = 1
            drop.setScale(max(0.6, radius / 30))
            let fly = SKAction.moveBy(x: cos(angle) * reach, y: sin(angle) * reach, duration: 0.35)
            fly.timingMode = .easeOut
            drop.run(.sequence([.group([fly, .fadeOut(withDuration: 0.35), .scale(by: 0.4, duration: 0.35)]),
                                .removeFromParent()]))
            splash.addChild(drop)
        }
        splash.run(.sequence([.wait(forDuration: 0.4), .removeFromParent()]))
        return splash
    }

    private static let dot = SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image {
        $0.cgContext.setFillColor(UIColor.white.cgColor)
        $0.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: 20, height: 20))
    })
}
