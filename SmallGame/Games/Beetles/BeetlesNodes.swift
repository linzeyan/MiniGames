import SpriteKit

/// Textures, colors and small node factories for Beetle Brigade.
enum BeetlesStyle {
    static let font = "PingFangTC-Semibold"
    static let numberFont = "Menlo-Bold"
    static let gold = UIColor(red: 1, green: 0.84, blue: 0.35, alpha: 1)
    static let leaf = UIColor(red: 0.55, green: 0.85, blue: 0.4, alpha: 1)
    static let bark = UIColor(red: 0.24, green: 0.15, blue: 0.09, alpha: 0.88)
    static let danger = UIColor(red: 1, green: 0.42, blue: 0.38, alpha: 1)

    static let honey = SKTexture(imageNamed: "beetles_honey")
    static let sap = SKTexture(imageNamed: "beetles_sap")

    private static var textures: [String: SKTexture] = [:]

    /// `beetle.rhino_3` → the `beetle_rhino_3` sprite.
    static func texture(species: String) -> SKTexture {
        cached(species.replacingOccurrences(of: ".", with: "_"))
    }

    static func texture(_ foe: BeetlesRules.Foe) -> SKTexture { cached("beetles_\(foe.rawValue)") }

    private static func cached(_ name: String) -> SKTexture {
        if let texture = textures[name] { return texture }
        let texture = SKTexture(imageNamed: name)
        textures[name] = texture
        return texture
    }

    /// A soft round dot for acid, sparks and heals: one texture, tinted.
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

    static func pill(_ rect: CGRect, fill: UIColor = UIColor(white: 0, alpha: 0.4),
                     radius: CGFloat? = nil) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: radius ?? rect.height / 2)
        pill.fillColor = fill
        pill.strokeColor = .clear
        return pill
    }

    /// A short announcement over the trunk that fades by itself.
    static func banner(_ text: String, at position: CGPoint, color: UIColor = .white,
                       duration: TimeInterval = 1.6) -> SKNode {
        let label = label(19, color: color)
        label.text = text
        let width = label.frame.width + 36
        let banner = pill(CGRect(x: -width / 2, y: -21, width: width, height: 42), fill: bark)
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 40
        banner.setScale(0.6)
        banner.run(.sequence([.scale(to: 1, duration: 0.12), .wait(forDuration: duration),
                              .fadeOut(withDuration: 0.3), .removeFromParent()]))
        return banner
    }
}

/// Top of the screen: stage, honey and sap on the left; the boss's clock
/// and health across the middle while a boss is out.
final class BeetlesHUD: SKNode {
    private let stage = BeetlesStyle.label(20)
    private let honey = BeetlesStyle.label(17, color: BeetlesStyle.gold, font: BeetlesStyle.numberFont)
    private let sap = BeetlesStyle.label(17, color: UIColor(red: 1, green: 0.62, blue: 0.3, alpha: 1),
                                         font: BeetlesStyle.numberFont)
    private let sapIcon = SKSpriteNode(texture: BeetlesStyle.sap, size: CGSize(width: 22, height: 22))
    private let bossBar = SKNode()
    private let bossFill = SKSpriteNode(color: BeetlesStyle.danger, size: CGSize(width: 180, height: 10))
    private let bossClock = BeetlesStyle.label(14)

    init(top: CGFloat, width: CGFloat) {
        super.init()
        zPosition = 30
        addChild(BeetlesStyle.pill(CGRect(x: 12, y: top - 76, width: 168, height: 76), radius: 16))
        stage.horizontalAlignmentMode = .left
        stage.position = CGPoint(x: 26, y: top - 20)
        let honeyIcon = SKSpriteNode(texture: BeetlesStyle.honey, size: CGSize(width: 22, height: 22))
        honeyIcon.position = CGPoint(x: 36, y: top - 52)
        honey.horizontalAlignmentMode = .left
        honey.position = CGPoint(x: 52, y: top - 52)
        sapIcon.position = CGPoint(x: 122, y: top - 52)
        sap.horizontalAlignmentMode = .left
        sap.position = CGPoint(x: 138, y: top - 52)
        for node in [stage, honeyIcon, honey, sapIcon, sap] as [SKNode] {
            addChild(node)
        }
        bossBar.position = CGPoint(x: width / 2, y: top - 100)
        bossBar.addChild(BeetlesStyle.pill(CGRect(x: -100, y: -24, width: 200, height: 40), radius: 12))
        let track = SKSpriteNode(color: UIColor(white: 1, alpha: 0.2), size: bossFill.size)
        track.position = CGPoint(x: 0, y: -12)
        bossFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        bossFill.position = CGPoint(x: -90, y: -12)
        bossClock.position = CGPoint(x: 0, y: 5)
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
        sap.isHidden = game.save.sap == 0
        sapIcon.isHidden = sap.isHidden
        guard let left = game.bossTimeLeft, let boss = game.foes.first(where: \.isBoss) else {
            bossBar.isHidden = true
            return
        }
        bossBar.isHidden = false
        bossClock.text = String(localized: "beetles.boss_time \(Int(left.rounded(.up)))")
        bossFill.xScale = max(0, boss.hp / boss.maxHP)
    }
}

/// The hollow at the roots where beetles hatch: an egg in a ring that fills
/// with each tap, and the trunk's head count under it.
final class BeetlesNestNode: SKNode {
    static let height: CGFloat = 92
    private let ring = SKShapeNode()
    private let count = BeetlesStyle.label(15, font: BeetlesStyle.numberFont)
    private let hint = BeetlesStyle.label(15)
    private let egg = SKShapeNode(ellipseOf: CGSize(width: 26, height: 32))
    private var shownProgress = -1.0

    init(width: CGFloat) {
        super.init()
        let hollow = SKShapeNode(ellipseOf: CGSize(width: 96, height: 56))
        hollow.fillColor = UIColor(red: 0.16, green: 0.09, blue: 0.05, alpha: 0.85)
        hollow.strokeColor = UIColor(red: 0.45, green: 0.3, blue: 0.18, alpha: 1)
        hollow.lineWidth = 3
        hollow.position = CGPoint(x: width / 2, y: 46)
        addChild(hollow)
        egg.fillColor = UIColor(red: 0.98, green: 0.95, blue: 0.85, alpha: 1)
        egg.strokeColor = UIColor(red: 0.6, green: 0.5, blue: 0.35, alpha: 1)
        egg.lineWidth = 2
        egg.position = CGPoint(x: width / 2, y: 50)
        addChild(egg)
        ring.strokeColor = BeetlesStyle.gold
        ring.lineWidth = 5
        ring.lineCap = .round
        ring.position = egg.position
        addChild(ring)
        count.position = CGPoint(x: width / 2 + 92, y: 50)
        hint.position = CGPoint(x: width / 2 - 104, y: 50)
        addChild(count)
        addChild(hint)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ game: BeetlesRules.Game) {
        let progress = game.isFieldFull ? 1 : Double(game.hatchProgress) / Double(game.save.hatchCost)
        if progress != shownProgress {
            shownProgress = progress
            let path = UIBezierPath(arcCenter: .zero, radius: 26, startAngle: .pi / 2,
                                    endAngle: .pi / 2 - 2 * .pi * progress, clockwise: false)
            ring.path = progress > 0 ? path.cgPath : nil
        }
        ring.strokeColor = game.isFieldFull ? BeetlesStyle.leaf : BeetlesStyle.gold
        count.text = "\(game.beetles.count)/\(BeetlesRules.fieldCap)"
        hint.text = String(localized: game.isFieldFull
                           ? (game.isCheering ? "beetles.cheer" : "beetles.tap_cheer") : "beetles.tap_hatch")
    }

    /// The egg wobbles on a tap and pops on a hatch.
    func bump(hatched: Bool) {
        egg.removeAction(forKey: "bump")
        egg.setScale(1)
        let action: SKAction = hatched
            ? .sequence([.scale(to: 1.35, duration: 0.06), .scale(to: 1, duration: 0.12)])
            : .sequence([.rotate(toAngle: 0.18, duration: 0.04), .rotate(toAngle: -0.12, duration: 0.05),
                         .rotate(toAngle: 0, duration: 0.04)])
        egg.run(action, withKey: "bump")
    }
}
