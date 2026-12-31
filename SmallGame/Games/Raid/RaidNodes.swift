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
            // A touch darker than painted, so the toys stand off the ground.
            tile.color = Chrome.ink
            tile.colorBlendFactor = 0.12
            if let arrows = SecretClue.arrows(on: "bg_raid.jpg", in: CGRect(origin: .zero, size: tile.size)) {
                arrows.zPosition = 0.5
                tile.addChild(arrows)
            }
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

/// Score on a sticker plate top left, clear of the pause button; under it
/// a plate with the spare planes and the gun: its capsule in the gun's color
/// and a pip per level. The blimp's health runs across the top while it's up.
final class RaidHUD: SKNode {
    private static let pipCount = RaidRules.maxPower
    private let score = ChromePlate(icon: .star, fill: GameID.raid.plateColor, height: 40, minWidth: 120)
    private let gunIcon = SKSpriteNode(texture: RaidStyle.power(.spread), size: CGSize(width: 24, height: 24))
    private var planes: [SKSpriteNode] = []
    private var pips: [SKShapeNode] = []
    private let bossBar: SKSpriteNode
    private let bossTrack: SKSpriteNode

    init(size: CGSize) {
        let top = size.height - 62
        let barWidth = size.width - 40
        bossBar = SKSpriteNode(color: UIColor(red: 0.95, green: 0.3, blue: 0.35, alpha: 1),
                               size: CGSize(width: barWidth - 8, height: 8))
        bossTrack = Chrome.plateNode(size: CGSize(width: barWidth, height: 16), fill: Chrome.ink)
        super.init()
        zPosition = 10
        score.position = CGPoint(x: 12, y: top)
        addChild(score)
        let pipStep: CGFloat = 11
        let width: CGFloat = 14 + 3 * 24 + 10 + 24 + 6 + CGFloat(Self.pipCount) * pipStep + 10
        let rowY = top - 44
        let row = Chrome.plateNode(size: CGSize(width: width, height: 34), fill: GameID.raid.plateColor)
        row.position = CGPoint(x: 12 + width / 2, y: rowY)
        addChild(row)
        for index in 0..<RaidRules.lives {
            let plane = SKSpriteNode(texture: RaidStyle.plane, size: CGSize(width: 24, height: 24))
            plane.position = CGPoint(x: 38 + 24 * CGFloat(index), y: rowY)
            plane.zPosition = 2
            addChild(plane)
            planes.append(plane)
        }
        var x: CGFloat = 12 + 14 + 3 * 24 + 10 + 12
        gunIcon.position = CGPoint(x: x, y: rowY)
        gunIcon.zPosition = 2
        addChild(gunIcon)
        x += 12 + 6 + 4
        for index in 0..<Self.pipCount {
            let pip = SKShapeNode(circleOfRadius: 4)
            pip.lineWidth = 1.5
            pip.strokeColor = Chrome.ink
            pip.position = CGPoint(x: x + pipStep * CGFloat(index), y: rowY)
            pip.zPosition = 2
            addChild(pip)
            pips.append(pip)
        }
        bossTrack.position = CGPoint(x: size.width / 2, y: top - 84)
        addChild(bossTrack)
        bossBar.anchorPoint = CGPoint(x: 0, y: 0.5)
        bossBar.position = CGPoint(x: size.width / 2 - (barWidth - 8) / 2, y: top - 84)
        bossBar.zPosition = 2
        addChild(bossBar)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// `boss` is the blimp's remaining health fraction, nil while none is up.
    func show(score points: Int, lives: Int, gun: RaidRules.Gun, power: Int, boss: Double?) {
        score.text = "\(points)"
        for (index, plane) in planes.enumerated() {
            plane.alpha = index < lives ? 1 : 0.25
        }
        gunIcon.texture = RaidStyle.power(gun)
        let lit = RaidStyle.color(of: gun)
        for (index, pip) in pips.enumerated() {
            pip.fillColor = index < power ? lit : UIColor(white: 1, alpha: 0.25)
        }
        bossTrack.isHidden = boss == nil
        bossBar.isHidden = boss == nil
        bossBar.xScale = CGFloat(max(0, boss ?? 0))
    }
}

/// Bottom-left firecracker: tap to bomb. The badge counts the bombs left.
final class RaidBombButton: SKNode {
    static let radius: CGFloat = 32
    private let count = SKNode()
    private var shown: Int?

    override init() {
        super.init()
        addChild(Chrome.plateNode(size: CGSize(width: Self.radius * 2, height: Self.radius * 2),
                                  fill: GameID.raid.plateColor, radius: Self.radius))
        let cracker = SKSpriteNode(texture: RaidStyle.firecracker, size: CGSize(width: 42, height: 42))
        cracker.zPosition = 2
        addChild(cracker)
        let badge = Chrome.plateNode(size: CGSize(width: 24, height: 24),
                                     fill: UIColor(red: 0.86, green: 0.2, blue: 0.22, alpha: 1), radius: 12)
        badge.position = CGPoint(x: Self.radius * 0.74, y: -Self.radius * 0.7)
        badge.zPosition = 3
        addChild(badge)
        count.zPosition = 1
        badge.addChild(count)
        zPosition = 12
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(bombs: Int) {
        if shown != bombs {
            shown = bombs
            count.removeAllChildren()
            count.addChild(Chrome.label("\(bombs)", font: Chrome.numberFont(size: 14)))
        }
        alpha = bombs > 0 ? 1 : 0.5
    }
}
