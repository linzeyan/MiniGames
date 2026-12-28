import SpriteKit

/// Textures, colors and small node factories for Beetle Brigade.
enum BeetlesStyle {
    static let font = "PingFangTC-Semibold"
    static let gold = UIColor(red: 1, green: 0.84, blue: 0.35, alpha: 1)
    static let leaf = UIColor(red: 0.55, green: 0.85, blue: 0.4, alpha: 1)
    static let bark = UIColor(red: 0.24, green: 0.15, blue: 0.09, alpha: 0.88)
    /// The plates' solid bark, a ready button's moss and a boss's red.
    static let plate = UIColor(red: 0.36, green: 0.22, blue: 0.12, alpha: 1)
    static let moss = UIColor(red: 0.33, green: 0.48, blue: 0.2, alpha: 1)
    static let blood = UIColor(red: 0.42, green: 0.12, blue: 0.1, alpha: 1)
    static let danger = UIColor(red: 1, green: 0.42, blue: 0.38, alpha: 1)

    static let honey = SKTexture(imageNamed: "beetles_honey")
    static let sap = SKTexture(imageNamed: "beetles_sap")

    private static var textures: [String: SKTexture] = [:]

    /// `beetle.rhino_3` → the `beetle_rhino_3` sprite.
    static func texture(species: String) -> SKTexture {
        cached(species.replacingOccurrences(of: ".", with: "_"))
    }

    /// The species seen from above, head up, as it climbs the trunk.
    static func climber(species: String) -> SKTexture {
        cached(species.replacingOccurrences(of: ".", with: "_") + "_top")
    }

    static func texture(_ foe: BeetlesRules.Foe) -> SKTexture { cached("beetles_\(foe.rawValue)") }

    private static func cached(_ name: String) -> SKTexture {
        if let texture = textures[name] { return texture }
        let texture = SKTexture(imageNamed: name)
        textures[name] = texture
        return texture
    }

    /// A soft round dot for acid and what the foes spit, tinted.
    static let dot: SKTexture = {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { context in
            UIColor.white.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 2, y: 2, width: 20, height: 20))
        }
        return SKTexture(image: image)
    }()

    /// The key is built as a String first: an interpolated literal would be
    /// read as a format, `beetles.%@`.
    static func name(species: String) -> String {
        let key = "beetles." + species
        return String(localized: String.LocalizationValue(key))
    }

    static func label(_ size: CGFloat, color: UIColor = .white, font: String = font) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: font)
        label.fontSize = size
        label.fontColor = color
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        return label
    }

    /// A short announcement on a plate from the shared kit.
    static func banner(_ text: String, at position: CGPoint, color: UIColor = .white,
                       duration: TimeInterval = 1.6) -> SKNode {
        let fill = switch color {
        case gold: UIColor(red: 0.85, green: 0.55, blue: 0.12, alpha: 1)
        case danger: UIColor(red: 0.78, green: 0.24, blue: 0.24, alpha: 1)
        case leaf: moss
        default: plate
        }
        let banner = Chrome.banner(text, fill: fill, at: position, duration: duration)
        banner.zPosition = 40
        return banner
    }

    /// A darker copy of the sprite laid under it, offset down and right as
    /// if lit from the top left.
    static func addDropShadow(to sprite: SKSpriteNode) {
        let shadow = SKSpriteNode(texture: sprite.texture, size: sprite.size)
        shadow.name = "dropShadow"
        shadow.color = .black
        shadow.colorBlendFactor = 1
        shadow.alpha = 0.35
        shadow.position = CGPoint(x: 3, y: -5)
        shadow.zPosition = -0.5
        sprite.addChild(shadow)
    }
}

/// A plate holding a painted icon and an outlined number, sized to fit.
final class BeetlesCounter: SKNode {
    private let plate = SKSpriteNode()
    private let icon: SKSpriteNode
    private let label = ChromeLabel()
    private let color: UIColor
    private var plateWidth: CGFloat = 0
    private static let height: CGFloat = 36

    init(icon texture: SKTexture, color: UIColor) {
        icon = SKSpriteNode(texture: texture, size: CGSize(width: 24, height: 24))
        self.color = color
        super.init()
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .left
        icon.position = CGPoint(x: 14 + 12, y: 0)
        label.position = CGPoint(x: 14 + 24 + 6, y: 0)
        icon.zPosition = 2
        label.zPosition = 2
        for node in [plate, icon, label] {
            addChild(node)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var width: CGFloat { plateWidth }

    var text: String = "" {
        didSet {
            guard text != oldValue else { return }
            label.attributedText = Chrome.text(text, font: Chrome.numberFont(size: 19), color: color)
            let width = max(72, ceil((14 * 2 + 24 + 6 + label.frame.width) / 8) * 8)
            guard width != plateWidth else { return }
            plateWidth = width
            let size = CGSize(width: width, height: Self.height)
            plate.texture = Chrome.plate(size: size, fill: BeetlesStyle.plate)
            plate.size = CGSize(width: width + 2 * (Chrome.outline + Chrome.drop),
                                height: Self.height + 2 * (Chrome.outline + Chrome.drop))
            plate.position = CGPoint(x: width / 2, y: 0)
        }
    }
}

/// Top of the screen: stage, honey and sap on the left; the boss's clock
/// and health across the middle while a boss is out.
final class BeetlesHUD: SKNode {
    private let stage = ChromePlate(icon: .flag, fill: BeetlesStyle.plate, height: 36, fontSize: 18)
    private let honey = BeetlesCounter(icon: BeetlesStyle.honey, color: BeetlesStyle.gold)
    private let sap = BeetlesCounter(icon: BeetlesStyle.sap, color: UIColor(red: 1, green: 0.7, blue: 0.4, alpha: 1))
    private let bossBar = SKNode()
    private let bossFill = SKSpriteNode(color: BeetlesStyle.danger, size: CGSize(width: 196, height: 8))
    private let bossClock = ChromeLabel()

    init(top: CGFloat, width: CGFloat) {
        super.init()
        zPosition = 30
        stage.position = CGPoint(x: 14, y: top - 22)
        honey.position = CGPoint(x: 14, y: top - 66)
        for node in [stage, honey, sap] as [SKNode] {
            addChild(node)
        }
        bossBar.position = CGPoint(x: width / 2, y: top - 112)
        bossBar.addChild(Chrome.plateNode(size: CGSize(width: 240, height: 54), fill: BeetlesStyle.blood, radius: 16))
        let track = Chrome.plateNode(size: CGSize(width: 204, height: 14), fill: UIColor(white: 0, alpha: 0.55),
                                     radius: 7)
        track.position = CGPoint(x: 0, y: -12)
        track.zPosition = 1
        bossFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        bossFill.position = CGPoint(x: -98, y: -12)
        bossFill.zPosition = 2
        bossClock.verticalAlignmentMode = .center
        bossClock.position = CGPoint(x: 0, y: 9)
        bossClock.zPosition = 2
        for node in [track, bossFill, bossClock] {
            bossBar.addChild(node)
        }
        bossBar.isHidden = true
        addChild(bossBar)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ game: BeetlesRules.Game) {
        stage.text = String(localized: "beetles.stage \(game.save.stage)")
        honey.text = IdleNumber.format(game.save.honey)
        sap.text = "\(game.save.sap)"
        sap.position = CGPoint(x: honey.position.x + honey.width + 10, y: honey.position.y)
        sap.isHidden = game.save.sap == 0
        guard let left = game.bossTimeLeft, let boss = game.foes.first(where: \.isBoss) else {
            bossBar.isHidden = true
            return
        }
        bossBar.isHidden = false
        let clock = String(localized: "beetles.boss_time \(Int(left.rounded(.up)))")
        if bossClock.attributedText?.string != clock {
            bossClock.attributedText = Chrome.text(clock, font: Chrome.textFont(size: 15))
        }
        bossFill.xScale = max(0, boss.hp / boss.maxHP)
    }
}

/// The hollow at the roots where beetles hatch: an egg in a ring that fills
/// with each tap, and the trunk's head count under it.
final class BeetlesNestNode: SKNode {
    static let height: CGFloat = 92
    private let ring = SKShapeNode()
    private let ringEdge = SKShapeNode()
    private let count = ChromeLabel()
    private let hint = ChromeLabel()
    private let egg = SKSpriteNode(imageNamed: "beetles_egg")
    private static let whole = SKTexture(imageNamed: "beetles_egg")
    private static let cracked = SKTexture(imageNamed: "beetles_egg_cracked")
    private var shownProgress = -1.0

    init(width: CGFloat) {
        super.init()
        let hollow = SKSpriteNode(imageNamed: "beetles_hollow")
        hollow.size = CGSize(width: 150, height: 150)
        hollow.position = CGPoint(x: width / 2, y: 44)
        addChild(hollow)
        egg.size = CGSize(width: 44, height: 44)
        egg.anchorPoint = CGPoint(x: 0.5, y: 0.2)
        egg.position = CGPoint(x: width / 2, y: 36)
        egg.zPosition = 2
        addChild(egg)
        for (arc, color, line) in [(ringEdge, Chrome.ink, CGFloat(9)),
                                   (ring, UIColor(red: 1, green: 0.66, blue: 0.16, alpha: 1), CGFloat(5))] {
            arc.strokeColor = color
            arc.lineWidth = line
            arc.lineCap = .round
            arc.position = CGPoint(x: width / 2, y: 50)
            arc.zPosition = 1
            addChild(arc)
        }
        count.position = CGPoint(x: width / 2 + 100, y: 50)
        hint.position = CGPoint(x: width / 2 - 110, y: 50)
        for label in [count, hint] {
            label.verticalAlignmentMode = .center
            label.zPosition = 3
            addChild(label)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ game: BeetlesRules.Game) {
        let progress = game.isFieldFull ? 1 : Double(game.hatchProgress) / Double(game.save.hatchCost)
        if progress != shownProgress {
            shownProgress = progress
            let path = UIBezierPath(arcCenter: .zero, radius: 34, startAngle: .pi / 2,
                                    endAngle: .pi / 2 - 2 * .pi * progress, clockwise: false)
            ring.path = progress > 0 ? path.cgPath : nil
            ringEdge.path = ring.path
            egg.texture = progress >= 0.5 && !game.isFieldFull ? Self.cracked : Self.whole
        }
        ring.strokeColor = game.isFieldFull ? BeetlesStyle.leaf : UIColor(red: 1, green: 0.66, blue: 0.16, alpha: 1)
        let heads = "\(game.beetles.count)/\(BeetlesRules.fieldCap)"
        if count.attributedText?.string != heads {
            count.attributedText = Chrome.text(heads, font: Chrome.numberFont(size: 17))
        }
        let tip = String(localized: game.isFieldFull
                         ? (game.isCheering ? "beetles.cheer" : "beetles.tap_cheer") : "beetles.tap_hatch")
        if hint.attributedText?.string != tip {
            hint.attributedText = Chrome.text(tip, font: Chrome.textFont(size: 15))
        }
    }

    /// The egg wobbles on a tap and pops on a hatch; with Reduce Motion it
    /// only blinks white.
    func bump(hatched: Bool) {
        egg.removeAction(forKey: "bump")
        egg.setScale(1)
        egg.zRotation = 0
        let action: SKAction = UIAccessibility.isReduceMotionEnabled
            ? .sequence([.colorize(with: .white, colorBlendFactor: 0.5, duration: 0.04),
                         .colorize(withColorBlendFactor: 0, duration: 0.12)])
            : hatched
            ? .sequence([.scale(to: 1.35, duration: 0.06), .scale(to: 1, duration: 0.12)])
            : .sequence([.rotate(toAngle: 0.18, duration: 0.04), .rotate(toAngle: -0.12, duration: 0.05),
                         .rotate(toAngle: 0, duration: 0.04)])
        egg.run(action, withKey: "bump")
    }
}
