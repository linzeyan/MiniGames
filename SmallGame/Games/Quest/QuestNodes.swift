import SpriteKit

/// Textures, colors, names and small node factories for After-School Quest.
enum QuestStyle {
    static let font = "PingFangTC-Semibold"
    /// The chalkboard the HUD plates are made of, its wooden frame, and a
    /// lit button.
    static let board = UIColor(red: 0.16, green: 0.27, blue: 0.3, alpha: 1)
    static let wood = UIColor(red: 0.55, green: 0.34, blue: 0.18, alpha: 1)
    static let lit = UIColor(red: 0.96, green: 0.62, blue: 0.2, alpha: 1)
    static let slate = UIColor(red: 0.25, green: 0.3, blue: 0.4, alpha: 1)
    static let gold = UIColor(red: 1, green: 0.84, blue: 0.35, alpha: 1)
    static let mint = UIColor(red: 0.5, green: 0.92, blue: 0.62, alpha: 1)
    static let chalk = UIColor(red: 0.96, green: 0.96, blue: 0.9, alpha: 1)
    static let danger = UIColor(red: 1, green: 0.45, blue: 0.42, alpha: 1)

    static let coin = SKTexture(imageNamed: "quest_coin")
    static let star = SKTexture(imageNamed: "quest_star")
    static let chalkShot = SKTexture(imageNamed: "quest_fx_chalk")
    static let spark = SKTexture(imageNamed: "quest_fx_spark")

    private static var textures: [String: SKTexture] = [:]

    static func texture(_ hero: QuestRules.Hero) -> SKTexture { cached("quest_hero_" + hero.rawValue) }

    /// The hero mid-attack, shown for a beat after each blow.
    static func acting(_ hero: QuestRules.Hero) -> SKTexture { cached("quest_hero_" + hero.rawValue + "_act") }

    /// Head and shoulders cut from the stand drawing, for the hero bar and
    /// the ultimate's cut-in.
    static func face(_ hero: QuestRules.Hero) -> SKTexture {
        let name = "quest_hero_" + hero.rawValue + "_face"
        if let texture = textures[name] { return texture }
        let texture = SKTexture(rect: CGRect(x: 0.14, y: 0.36, width: 0.64, height: 0.64), in: texture(hero))
        textures[name] = texture
        return texture
    }

    /// The hero mid-stride, shown while it runs.
    static func running(_ hero: QuestRules.Hero) -> SKTexture { cached("quest_hero_" + hero.rawValue + "_run") }

    static func texture(_ foe: QuestRules.Foe) -> SKTexture {
        cached((foe.isBoss ? "quest_boss_" : "quest_mob_") + foe.rawValue)
    }

    /// `ruler_3` → the `quest_gear_ruler` icon; rarity is the frame around it.
    static func texture(gear id: String) -> SKTexture {
        cached("quest_gear_" + (QuestRules.parseGear(id)?.gear.rawValue ?? "ruler"))
    }

    private static func cached(_ name: String) -> SKTexture {
        if let texture = textures[name] { return texture }
        let texture = SKTexture(imageNamed: name)
        textures[name] = texture
        return texture
    }

    /// Common, fine, rare, legendary.
    static func rarityColor(_ rarity: Int) -> UIColor {
        switch rarity {
        case 2: UIColor(red: 0.45, green: 0.85, blue: 0.45, alpha: 1)
        case 3: UIColor(red: 0.4, green: 0.65, blue: 1, alpha: 1)
        case 4: gold
        default: UIColor(white: 0.85, alpha: 1)
        }
    }

    /// One room per area, in `QuestRules.area` order (the bosses' order too).
    static let backdrops = ["classroom", "corridor", "science", "music", "library", "playground", "stage", "rooftop"]
        .map { "bg_quest_" + $0 + ".jpg" }

    static func backdrop(stage: Int) -> String {
        backdrops[QuestRules.area(of: stage) % backdrops.count]
    }

    // Keys are built as Strings first: an interpolated literal would be read
    // as a format, `quest.hero.%@`.
    static func localized(_ key: String) -> String { String(localized: String.LocalizationValue(key)) }
    static func name(_ hero: QuestRules.Hero) -> String { localized("quest.hero." + hero.rawValue) }
    static func role(_ hero: QuestRules.Hero) -> String { localized("quest.role." + hero.rawValue) }
    static func ultimate(_ hero: QuestRules.Hero) -> String { localized("quest.ult." + hero.rawValue) }
    static func passive(_ hero: QuestRules.Hero) -> String { localized("quest.passive." + hero.rawValue) }
    static func name(_ foe: QuestRules.Foe) -> String { localized("quest.foe." + foe.rawValue) }
    static func area(stage: Int) -> String { localized("quest.area." + String(QuestRules.area(of: stage))) }

    /// "Ruler (Fine)".
    static func name(gear id: String) -> String {
        guard let (gear, rarity) = QuestRules.parseGear(id) else { return id }
        return localized("quest.gear." + gear.rawValue) + " · " + localized("quest.rarity." + String(rarity))
    }

    /// "+20% attack" / "+20% hp".
    static func bonusText(_ id: String) -> String {
        guard let (gear, _) = QuestRules.parseGear(id) else { return "" }
        let percent = Int((QuestRules.bonus(id) * 100).rounded())
        return String(localized: gear.slot == .weapon ? "quest.bonus.attack \(percent)" : "quest.bonus.hp \(percent)")
    }

    static func label(_ size: CGFloat, color: UIColor = .white, font: String = font) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: font)
        label.fontSize = size
        label.fontColor = color
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        return label
    }

    /// A soft round dot for what the spirits throw, tinted.
    static let dot: SKTexture = {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { context in
            UIColor.white.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 2, y: 2, width: 20, height: 20))
        }
        return SKTexture(image: image)
    }()

    /// A short announcement on a plate from the shared kit.
    static func banner(_ text: String, at position: CGPoint, color: UIColor = .white,
                       duration: TimeInterval = 1.6) -> SKNode {
        let fill = switch color {
        case gold: UIColor(red: 0.85, green: 0.55, blue: 0.12, alpha: 1)
        case danger: UIColor(red: 0.78, green: 0.24, blue: 0.24, alpha: 1)
        default: board
        }
        let banner = Chrome.banner(text, fill: fill, at: position, duration: duration)
        banner.zPosition = 40
        return banner
    }

    /// Numbers in the shared kit's rounded tabular face, outlined.
    static func number(_ text: String, size: CGFloat, color: UIColor = .white) -> NSAttributedString {
        Chrome.text(text, font: Chrome.numberFont(size: size), color: color)
    }

    /// A gear icon on its rarity's tile, with how many of it under it.
    static func gearTile(_ id: String, side: CGFloat, count: Int? = nil) -> SKNode {
        let tile = SKNode()
        let rarity = QuestRules.parseGear(id)?.rarity ?? 1
        let frame = SKShapeNode(rectOf: CGSize(width: side, height: side), cornerRadius: side * 0.2)
        frame.fillColor = rarityColor(rarity).withAlphaComponent(0.25)
        frame.strokeColor = rarityColor(rarity)
        frame.lineWidth = 2
        tile.addChild(frame)
        let icon = SKSpriteNode(texture: texture(gear: id), size: CGSize(width: side * 0.78, height: side * 0.78))
        tile.addChild(icon)
        if let count, count > 1 {
            let badge = ChromeLabel()
            badge.verticalAlignmentMode = .center
            badge.attributedText = number("×\(count)", size: side * 0.26)
            badge.horizontalAlignmentMode = .right
            badge.position = CGPoint(x: side / 2 - 3, y: -side / 2 + side * 0.16)
            tile.addChild(badge)
        }
        return tile
    }
}

/// Top of the screen: stage, area and pocket money on the left; the boss's
/// clock and health across the middle while a boss is out.
final class QuestHUD: SKNode {
    private let stage = ChromePlate(icon: .flag, fill: QuestStyle.board, height: 36, fontSize: 18)
    private let coins = ChromePlate(icon: .coin, fill: QuestStyle.board, height: 36, fontSize: 18)
    private let area = ChromeLabel()
    private let bossBar = SKNode()
    private let bossFill = SKSpriteNode(color: QuestStyle.danger, size: CGSize(width: 196, height: 8))
    private let bossName = ChromeLabel()
    private var shownArea = ""

    init(top: CGFloat, width: CGFloat) {
        super.init()
        zPosition = 30
        stage.position = CGPoint(x: 14, y: top - 22)
        coins.position = CGPoint(x: 14, y: top - 66)
        coins.textColor = QuestStyle.gold
        area.verticalAlignmentMode = .center
        area.horizontalAlignmentMode = .left
        for node in [stage, coins, area] as [SKNode] {
            addChild(node)
        }
        bossBar.position = CGPoint(x: width / 2, y: top - 112)
        let plate = Chrome.plateNode(size: CGSize(width: 240, height: 54),
                                     fill: UIColor(red: 0.42, green: 0.12, blue: 0.16, alpha: 1), radius: 16)
        bossBar.addChild(plate)
        let track = Chrome.plateNode(size: CGSize(width: 204, height: 14), fill: UIColor(white: 0, alpha: 0.55),
                                     radius: 7)
        track.position = CGPoint(x: 0, y: -12)
        track.zPosition = 1
        bossFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        bossFill.position = CGPoint(x: -98, y: -12)
        bossFill.zPosition = 2
        bossName.verticalAlignmentMode = .center
        bossName.position = CGPoint(x: 0, y: 9)
        bossName.zPosition = 2
        for node in [track, bossFill, bossName] {
            bossBar.addChild(node)
        }
        bossBar.isHidden = true
        addChild(bossBar)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ game: QuestRules.Game) {
        stage.text = String(localized: "quest.stage \(game.save.stage)")
        let place = QuestStyle.area(stage: game.save.stage)
        if place != shownArea {
            shownArea = place
            area.attributedText = Chrome.text(place, font: Chrome.textFont(size: 15))
        }
        area.position = CGPoint(x: stage.position.x + stage.size.width + 14, y: stage.position.y)
        coins.text = IdleNumber.format(game.save.coins)
        guard let left = game.bossTimeLeft, let boss = game.foes.first(where: \.isBoss), let foe = boss.foe else {
            bossBar.isHidden = true
            return
        }
        bossBar.isHidden = false
        let name = String(localized: "quest.boss_time \(QuestStyle.name(foe)) \(Int(left.rounded(.up)))")
        if bossName.attributedText?.string != name {
            bossName.attributedText = Chrome.text(name, font: Chrome.textFont(size: 15))
        }
        bossFill.xScale = max(0, boss.hp / boss.maxHP)
    }
}

/// The party's portraits under the corridor: health, and the ultimate's
/// ring that fills and glows when it's ready to be tapped. "Auto" at the end.
final class QuestHeroBar: SKNode {
    static let height: CGFloat = 92
    private struct Card {
        let hero: QuestRules.Hero
        let node: SKNode
        let ring: SKShapeNode
        let hp: SKSpriteNode
        let face: SKSpriteNode
    }

    private var cards: [Card] = []
    private let auto = SKSpriteNode()
    private let autoLabel = ChromeLabel()
    private let autoIcon = Chrome.iconNode(.bolt, size: 18)
    private var autoShown: Bool?
    private let width: CGFloat
    private var shownParty: [QuestRules.Hero] = []

    init(width: CGFloat) {
        self.width = width
        super.init()
        zPosition = 25
        auto.position = CGPoint(x: width - 42, y: Self.height / 2 + 6)
        autoLabel.verticalAlignmentMode = .center
        autoLabel.position = CGPoint(x: 0, y: -10)
        autoLabel.zPosition = 1
        autoLabel.attributedText = Chrome.text(String(localized: "quest.auto"), font: Chrome.textFont(size: 14))
        autoIcon.position = CGPoint(x: 0, y: 10)
        autoIcon.zPosition = 1
        auto.addChild(autoLabel)
        auto.addChild(autoIcon)
        addChild(auto)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var slot: CGFloat { (width - 84) / CGFloat(QuestRules.partySize) }

    private func rebuild(_ party: [QuestRules.Hero]) {
        cards.forEach { $0.node.removeFromParent() }
        cards = []
        shownParty = party
        for (index, hero) in party.enumerated() {
            let node = SKNode()
            node.position = CGPoint(x: 12 + slot * (CGFloat(index) + 0.5), y: Self.height / 2 + 6)
            let disc = Chrome.plateNode(size: CGSize(width: 60, height: 60), fill: QuestStyle.board, radius: 30)
            node.addChild(disc)
            let face = SKSpriteNode(texture: QuestStyle.face(hero), size: CGSize(width: 54, height: 54))
            face.position = CGPoint(x: 0, y: 2)
            face.zPosition = 1
            node.addChild(face)
            let ring = SKShapeNode()
            ring.zPosition = 2
            ring.lineWidth = 5
            ring.lineCap = .round
            ring.strokeColor = QuestStyle.gold
            node.addChild(ring)
            let track = Chrome.plateNode(size: CGSize(width: 60, height: 12), fill: UIColor(white: 0, alpha: 0.6),
                                         radius: 6)
            track.position = CGPoint(x: 0, y: -42)
            node.addChild(track)
            let hp = SKSpriteNode(color: QuestStyle.mint, size: CGSize(width: 56, height: 6))
            hp.anchorPoint = CGPoint(x: 0, y: 0.5)
            hp.position = CGPoint(x: -28, y: -42)
            hp.zPosition = 1
            node.addChild(hp)
            addChild(node)
            cards.append(Card(hero: hero, node: node, ring: ring, hp: hp, face: face))
        }
    }

    func show(_ game: QuestRules.Game) {
        let party = game.save.partyHeroes
        if party != shownParty { rebuild(party) }
        for card in cards {
            let unit = game.heroes.first { $0.hero == card.hero }
            let alive = unit?.isAlive ?? false
            card.hp.xScale = alive ? CGFloat(max(0, (unit?.hp ?? 0) / (unit?.maxHP ?? 1))) : 0
            card.face.alpha = alive ? 1 : 0.35
            let charge = game.charge(card.hero)
            let path = UIBezierPath(arcCenter: .zero, radius: 30, startAngle: .pi / 2,
                                    endAngle: .pi / 2 - 2 * .pi * charge, clockwise: false)
            card.ring.path = charge > 0 ? path.cgPath : nil
            let ready = game.isReady(card.hero)
            card.ring.strokeColor = ready ? QuestStyle.mint : QuestStyle.gold
            if ready, card.node.action(forKey: "glow") == nil {
                let pulse = SKAction.sequence([.scale(to: 1.08, duration: 0.3), .scale(to: 1, duration: 0.3)])
                card.node.run(.repeatForever(pulse), withKey: "glow")
            } else if !ready, card.node.action(forKey: "glow") != nil {
                card.node.removeAction(forKey: "glow")
                card.node.setScale(1)
            }
        }
        let on = game.save.autoUltimate
        guard on != autoShown else { return }
        autoShown = on
        let side = CGSize(width: 58, height: 58)
        auto.texture = Chrome.plate(size: side, fill: on ? QuestStyle.lit : QuestStyle.slate, radius: 14)
        auto.size = CGSize(width: side.width + 2 * (Chrome.outline + Chrome.drop),
                           height: side.height + 2 * (Chrome.outline + Chrome.drop))
        autoIcon.alpha = on ? 1 : 0.35
        autoLabel.alpha = on ? 1 : 0.7
    }

    enum Tap {
        case hero(QuestRules.Hero)
        case auto
    }

    func tap(at point: CGPoint) -> Tap? {
        let local = convert(point, from: parent ?? self)
        if auto.contains(local) { return .auto }
        for card in cards where hypot(local.x - card.node.position.x, local.y - card.node.position.y) < 36 {
            return .hero(card.hero)
        }
        return nil
    }

    func contains(point: CGPoint) -> Bool {
        let local = convert(point, from: parent ?? self)
        return local.y >= 0 && local.y <= Self.height
    }
}
