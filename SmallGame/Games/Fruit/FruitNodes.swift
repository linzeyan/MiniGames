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

    /// The end of a run: the fruit over the line blinks red, the rest go dull.
    func showOverflow(_ isOver: Bool) {
        sprite.color = isOver ? UIColor(red: 0.95, green: 0.15, blue: 0.12, alpha: 1) : UIColor(white: 0.35, alpha: 1)
        sprite.colorBlendFactor = isOver ? 0.45 : 0.35
        guard isOver, !UIAccessibility.isReduceMotionEnabled else { return }
        sprite.run(.repeatForever(.sequence([.colorize(withColorBlendFactor: 0.1, duration: 0.15),
                                             .colorize(withColorBlendFactor: 0.55, duration: 0.15)])))
    }
}

/// The crate, drawn in code for exact geometry but in the sprites' look:
/// pale pine planks inside (opaque, so the stall behind never mixes with the
/// fruit), thick corner posts and a floor board in darker wood with the shared
/// dark outline and nails, a shadow on the stall, and the dashed overflow line
/// over the top. Posts and floor sit just outside `box`, so fruit resting on a
/// wall touch its inner edge rather than sink into it.
final class FruitBox: SKNode {
    private static let post: CGFloat = 16
    private static let calm = Chrome.ink.withAlphaComponent(0.45)
    private static let alarm = UIColor(red: 0.92, green: 0.16, blue: 0.14, alpha: 1)
    private let line: SKShapeNode

    init(box: CGRect) {
        let dashed = CGMutablePath()
        dashed.move(to: CGPoint(x: box.minX, y: box.maxY))
        dashed.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
        line = SKShapeNode(path: dashed.copy(dashingWithPhase: 0, lengths: [12, 8]))
        super.init()
        let crate = Self.crate(box)
        crate.zPosition = 1
        addChild(crate)
        if let arrows = SecretClue.arrows(on: "crate", in: box) {
            arrows.zPosition = 1.5
            addChild(arrows)
        }
        let shadow = Chrome.shadow(width: box.width + Self.post * 3, height: 26, alpha: 0.45)
        shadow.position = CGPoint(x: box.midX, y: box.minY - Self.post)
        shadow.zPosition = 0
        addChild(shadow)
        line.strokeColor = Self.calm
        line.lineWidth = 3
        line.lineCap = .round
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
        line.lineWidth = isWarning ? 4.5 : 3
    }

    private static func crate(_ box: CGRect) -> SKSpriteNode {
        let pad: CGFloat = 6
        let rise: CGFloat = 18
        let outer = CGRect(x: box.minX - post, y: box.minY - post, width: box.width + post * 2,
                           height: box.height + post + rise)
        let canvas = outer.insetBy(dx: -pad, dy: -pad)
        let image = UIGraphicsImageRenderer(size: canvas.size).image { context in
            let cg = context.cgContext
            cg.translateBy(x: -canvas.minX, y: canvas.maxY)
            cg.scaleBy(x: 1, y: -1)
            let inside = CGRect(x: box.minX, y: box.minY, width: box.width, height: box.height + rise)
            drawPlanks(in: inside, on: cg)
            drawFrame(outer, on: cg)
        }
        let sprite = SKSpriteNode(texture: SKTexture(image: image), size: canvas.size)
        sprite.position = CGPoint(x: canvas.midX, y: canvas.midY)
        return sprite
    }

    /// Pine planks with their seams, shaded toward the floor and the posts.
    private static func drawPlanks(in inside: CGRect, on cg: CGContext) {
        let planks = [UIColor(red: 0.97, green: 0.86, blue: 0.65, alpha: 1),
                      UIColor(red: 0.94, green: 0.8, blue: 0.58, alpha: 1)]
        let plank: CGFloat = 38
        var y = inside.minY
        var index = 0
        while y < inside.maxY {
            cg.setFillColor(planks[index % 2].cgColor)
            cg.fill(CGRect(x: inside.minX, y: y, width: inside.width, height: min(plank, inside.maxY - y)))
            y += plank
            index += 1
        }
        cg.setStrokeColor(UIColor(red: 0.62, green: 0.42, blue: 0.24, alpha: 0.55).cgColor)
        cg.setLineWidth(1.5)
        y = inside.minY + plank
        while y < inside.maxY {
            cg.move(to: CGPoint(x: inside.minX, y: y))
            cg.addLine(to: CGPoint(x: inside.maxX, y: y))
            y += plank
        }
        cg.strokePath()
        let shade = [UIColor(red: 0.45, green: 0.27, blue: 0.13, alpha: 0.35).cgColor,
                     UIColor(red: 0.45, green: 0.27, blue: 0.13, alpha: 0).cgColor]
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: shade as CFArray,
                                     locations: [0, 1]) {
            cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: inside.minY),
                                  end: CGPoint(x: 0, y: inside.minY + 120), options: [])
            for (start, end) in [(inside.minX, inside.minX + 14), (inside.maxX, inside.maxX - 14)] {
                cg.drawLinearGradient(gradient, start: CGPoint(x: start, y: 0), end: CGPoint(x: end, y: 0),
                                      options: [])
            }
        }
    }

    /// The posts and floor, outlined in ink and nailed.
    private static func drawFrame(_ outer: CGRect, on cg: CGContext) {
        let wood = UIColor(red: 0.74, green: 0.46, blue: 0.24, alpha: 1)
        let woodLight = UIColor(red: 0.88, green: 0.62, blue: 0.36, alpha: 1)
        let pieces = [CGRect(x: outer.minX, y: outer.minY, width: post, height: outer.height),
                      CGRect(x: outer.maxX - post, y: outer.minY, width: post, height: outer.height),
                      CGRect(x: outer.minX, y: outer.minY, width: outer.width, height: post)]
        for piece in pieces {
            let path = CGPath(roundedRect: piece, cornerWidth: 4, cornerHeight: 4, transform: nil)
            cg.setFillColor(wood.cgColor)
            cg.addPath(path)
            cg.fillPath()
            cg.setFillColor(woodLight.cgColor)
            let lit = piece.width > piece.height
                ? CGRect(x: piece.minX + 6, y: piece.maxY - 6, width: piece.width - 12, height: 3)
                : CGRect(x: piece.minX + 3.5, y: piece.minY + 6, width: 3.5, height: piece.height - 12)
            cg.fill(lit)
            cg.setStrokeColor(Chrome.ink.cgColor)
            cg.setLineWidth(Chrome.outline)
            cg.addPath(path)
            cg.strokePath()
        }
        cg.setFillColor(Chrome.ink.withAlphaComponent(0.8).cgColor)
        for x in [outer.minX + post / 2, outer.maxX - post / 2] {
            for nail in [outer.minY + post * 1.6, outer.maxY - 10, (outer.minY + outer.maxY) / 2] {
                cg.fillEllipse(in: CGRect(x: x - 2.2, y: nail - 2.2, width: 4.4, height: 4.4))
            }
        }
    }
}

/// Score top-left on a sticker plate, the next fruit beside it on a white
/// dish: the pause button has the top-right corner.
final class FruitHUD: SKNode {
    private let scoreLabel = ChromeLabel()
    private let nextFruit = SKSpriteNode(texture: nil, size: CGSize(width: 34, height: 34))

    /// `top` is the plate's top edge in scene points.
    init(top: CGFloat) {
        super.init()
        let rect = CGRect(x: 14, y: top - 58, width: 214, height: 58)
        let plate = Chrome.plateNode(size: rect.size, fill: GameID.fruit.plateColor, radius: 20)
        plate.position = CGPoint(x: rect.midX, y: rect.midY)
        plate.zPosition = 10
        addChild(plate)
        scoreLabel.horizontalAlignmentMode = .left
        scoreLabel.verticalAlignmentMode = .center
        scoreLabel.position = CGPoint(x: rect.minX + 16, y: rect.midY)
        scoreLabel.zPosition = 11
        addChild(scoreLabel)
        let caption = Chrome.label(String(localized: "fruit.next"), font: Chrome.textFont(size: 13),
                                   color: UIColor(white: 1, alpha: 0.9))
        caption.horizontalAlignmentMode = .right
        caption.position = CGPoint(x: rect.maxX - 56, y: rect.midY)
        caption.zPosition = 11
        addChild(caption)
        let dish = SKShapeNode(circleOfRadius: 22)
        dish.fillColor = UIColor(red: 1, green: 0.97, blue: 0.9, alpha: 1)
        dish.strokeColor = Chrome.ink
        dish.lineWidth = Chrome.outline
        dish.position = CGPoint(x: rect.maxX - 28, y: rect.midY)
        dish.zPosition = 11
        addChild(dish)
        nextFruit.position = dish.position
        nextFruit.zPosition = 12
        addChild(nextFruit)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(score: Int, next: Int) {
        // Grouped like the results card: 2,190.
        scoreLabel.attributedText = Chrome.text(score.formatted(), font: Chrome.numberFont(size: 26))
        let texture = FruitStyle.texture(next)
        nextFruit.texture = texture
        // Fitted by height: a stem makes some fruit taller than wide.
        nextFruit.size = CGSize(width: 32 * texture.size().width / texture.size().height, height: 32)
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

    /// A big fusion's extra weight: a white ring with the shared outline
    /// swelling off it, and its points rising. Reduce Motion keeps the
    /// points and a still ring that fades.
    static func cheer(at position: CGPoint, radius: CGFloat, points: Int) -> SKNode {
        let node = SKNode()
        node.position = position
        node.zPosition = 7
        let ring = SKShapeNode(circleOfRadius: radius)
        ring.strokeColor = .white
        ring.lineWidth = 6
        let edge = SKShapeNode(circleOfRadius: radius)
        edge.strokeColor = Chrome.ink
        edge.lineWidth = 10
        edge.zPosition = -0.1
        ring.addChild(edge)
        node.addChild(ring)
        let label = Chrome.label("+\(points)", font: Chrome.numberFont(size: 26))
        label.zPosition = 1
        node.addChild(label)
        if UIAccessibility.isReduceMotionEnabled {
            ring.run(.fadeOut(withDuration: 0.5))
        } else {
            let swell = SKAction.group([.scale(to: 1.6, duration: 0.4), .fadeOut(withDuration: 0.4)])
            swell.timingMode = .easeOut
            ring.run(swell)
            label.run(.moveBy(x: 0, y: 40, duration: 0.8))
        }
        label.run(.sequence([.wait(forDuration: 0.5), .fadeOut(withDuration: 0.3)]))
        node.run(.sequence([.wait(forDuration: 0.85), .removeFromParent()]))
        return node
    }

    private static let dot = SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image {
        $0.cgContext.setFillColor(UIColor.white.cgColor)
        $0.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: 20, height: 20))
    })
}
