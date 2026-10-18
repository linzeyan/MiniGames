import SpriteKit
import UIKit

/// A flying toy, or the blimp boss. `hp <= 0` means downed: it may still be
/// on screen breaking apart, but gameplay no longer sees it.
final class RaidToyNode: SKSpriteNode {
    var kind = RaidRules.Toy.copter
    var hp: Double = 0
    var maxHP: Double = 0
    var path = RaidRules.Path.dive(x: 0)
    /// Seconds since it set off.
    var age: Double = 0
    /// Game time it first came into view: the flash bonus counts from here,
    /// and the guns can't touch it before.
    var seenAt: Double?
    var squad: RaidSquad?
    /// Path time of its next shot; `.infinity` holds fire.
    var nextShot = Double.infinity
    var volleys = 0
    /// Half-extents of the body. Most toys are near enough round; the blimp
    /// is a long ellipse.
    var body = CGSize(width: 14, height: 14)

    /// Whether `point`, padded by `pad`, is inside the body scaled by `depth`.
    func touches(_ point: CGPoint, pad: CGFloat, depth: CGFloat = 1) -> Bool {
        let dx = (point.x - position.x) / (body.width * depth + pad)
        let dy = (point.y - position.y) / (body.height * depth + pad)
        return dx * dx + dy * dy < 1
    }
}

/// Toys launched as one wave. Downing all of them, none escaping, drops a coin.
final class RaidSquad {
    var remaining: Int
    var escaped = false

    init(size: Int) {
        remaining = size
    }

    var isWiped: Bool {
        remaining == 0 && !escaped
    }
}

/// One of the plane's shots. Darts steer; pellets fly straight.
final class RaidShotNode: SKSpriteNode {
    var velocity = CGVector.zero
    var damage: Double = 1
    var isHoming = false
    var age: Double = 0
}

final class RaidBulletNode: SKSpriteNode {
    var velocity = CGVector.zero
}

final class RaidItemNode: SKSpriteNode {
    var item = RaidRules.Item.power
    var age: Double = 0
    var velocity = CGVector.zero

    /// The gun a power-up gives if caught now.
    var gun: RaidRules.Gun {
        RaidRules.itemColor(age: age)
    }

    /// Moves by its velocity, bouncing off the sides `margin` in; a power-up
    /// recolors as it ages.
    func drift(dt: Double, width: CGFloat, margin: CGFloat) {
        age += dt
        position.x += velocity.dx * dt
        position.y += velocity.dy * dt
        if position.x < margin {
            velocity.dx = abs(velocity.dx)
        } else if position.x > width - margin {
            velocity.dx = -abs(velocity.dx)
        }
        if item == .power {
            texture = RaidStyle.power(gun)
        }
    }
}

/// Rice paddies scrolling down under the plane: copies of one seamless tile
/// stacked up the screen, each hopping back to the top as it leaves the bottom.
final class RaidBackdrop: SKNode {
    private var tiles: [SKSpriteNode] = []
    private let tileHeight: CGFloat

    init(size: CGSize) {
        let texture = SKTexture(imageNamed: "bg_raid.jpg")
        // Wider than the screen so a screen shake never bares an edge.
        let width = size.width + 16
        tileHeight = width * texture.size().height / texture.size().width
        super.init()
        let count = Int((size.height / tileHeight).rounded(.up)) + 1
        for index in 0..<count {
            // One point taller than the step, so no hairline opens between tiles.
            let tile = SKSpriteNode(texture: texture, size: CGSize(width: width, height: tileHeight + 1))
            tile.anchorPoint = .zero
            tile.position = CGPoint(x: -8, y: CGFloat(index) * tileHeight)
            tile.zPosition = -10
            addChild(tile)
            tiles.append(tile)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func scroll(by distance: CGFloat) {
        for tile in tiles {
            tile.position.y -= distance
            if tile.position.y <= -tileHeight {
                tile.position.y += tileHeight * CGFloat(tiles.count)
            }
        }
    }
}

/// Score with the spare planes and gun level under it, top-left clear of the
/// pause button; the blimp's health across the top while it's up.
final class RaidHUD: SKNode {
    private let scoreLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let gunLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private var planes: [SKSpriteNode] = []
    private let bossBar: SKSpriteNode
    private let bossTrack: SKShapeNode

    init(size: CGSize) {
        let top = size.height - 62
        let barWidth = size.width - 40
        bossBar = SKSpriteNode(color: UIColor(red: 1, green: 0.35, blue: 0.4, alpha: 1),
                               size: CGSize(width: barWidth, height: 8))
        bossTrack = RaidStyle.pill(CGRect(x: 16, y: top - 84, width: barWidth + 8, height: 16))
        super.init()
        addChild(RaidStyle.pill(CGRect(x: 10, y: top - 46, width: 176, height: 64), cornerRadius: 18))
        scoreLabel.fontSize = 20
        scoreLabel.position = CGPoint(x: 24, y: top)
        gunLabel.fontSize = 15
        gunLabel.position = CGPoint(x: 30 + 22 * CGFloat(RaidRules.lives), y: top - 28)
        for label in [scoreLabel, gunLabel] {
            label.fontColor = .white
            label.horizontalAlignmentMode = .left
            label.verticalAlignmentMode = .center
            label.zPosition = 11
            addChild(label)
        }
        for index in 0..<RaidRules.lives {
            let plane = SKSpriteNode(texture: RaidStyle.plane, size: CGSize(width: 20, height: 20))
            plane.position = CGPoint(x: 34 + 22 * CGFloat(index), y: top - 28)
            plane.zPosition = 11
            addChild(plane)
            planes.append(plane)
        }
        addChild(bossTrack)
        bossBar.anchorPoint = CGPoint(x: 0, y: 0.5)
        bossBar.position = CGPoint(x: 20, y: top - 76)
        bossBar.zPosition = 11
        addChild(bossBar)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// `boss` is the blimp's remaining health fraction, nil while none is up.
    func show(score: Int, lives: Int, gun: RaidRules.Gun, power: Int, boss: Double?) {
        scoreLabel.text = "\(score)"
        for (index, plane) in planes.enumerated() {
            plane.alpha = index < lives ? 1 : 0.2
        }
        gunLabel.text = RaidStyle.level(power)
        gunLabel.fontColor = RaidStyle.color(of: gun)
        bossTrack.isHidden = boss == nil
        bossBar.isHidden = boss == nil
        bossBar.xScale = CGFloat(max(0, boss ?? 0))
    }
}

/// Bottom-left firecracker: tap to bomb. The badge counts the bombs left.
final class RaidBombButton: SKNode {
    static let radius: CGFloat = 32
    private let count = SKLabelNode(fontNamed: "Menlo-Bold")

    override init() {
        super.init()
        let ring = SKShapeNode(circleOfRadius: Self.radius)
        ring.fillColor = UIColor(white: 0, alpha: 0.35)
        ring.strokeColor = UIColor(white: 1, alpha: 0.6)
        ring.lineWidth = 2
        addChild(ring)
        addChild(SKSpriteNode(texture: RaidStyle.firecracker, size: CGSize(width: 40, height: 40)))
        let badge = SKShapeNode(circleOfRadius: 11)
        badge.fillColor = UIColor(red: 0.9, green: 0.2, blue: 0.2, alpha: 1)
        badge.strokeColor = .white
        badge.lineWidth = 1.5
        badge.position = CGPoint(x: Self.radius * 0.72, y: -Self.radius * 0.72)
        addChild(badge)
        count.fontSize = 13
        count.fontColor = .white
        count.verticalAlignmentMode = .center
        badge.addChild(count)
        zPosition = 12
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(bombs: Int) {
        count.text = "\(bombs)"
        alpha = bombs > 0 ? 1 : 0.45
    }
}
