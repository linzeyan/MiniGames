import SpriteKit

/// Textures, colors, names and small node factories for After-School Quest.
enum QuestStyle {
    static let font = "PingFangTC-Semibold"
    static let numberFont = "Menlo-Bold"
    static let gold = UIColor(red: 1, green: 0.84, blue: 0.35, alpha: 1)
    static let mint = UIColor(red: 0.5, green: 0.92, blue: 0.62, alpha: 1)
    static let night = UIColor(red: 0.12, green: 0.1, blue: 0.24, alpha: 0.9)
    static let chalk = UIColor(red: 0.96, green: 0.96, blue: 0.9, alpha: 1)
    static let danger = UIColor(red: 1, green: 0.45, blue: 0.42, alpha: 1)
    static let ready = UIColor(red: 0.36, green: 0.6, blue: 0.3, alpha: 0.95)

    static let coin = SKTexture(imageNamed: "quest_coin")
    static let star = SKTexture(imageNamed: "quest_star")

    private static var textures: [String: SKTexture] = [:]

    static func texture(_ hero: QuestRules.Hero) -> SKTexture { cached("quest_hero_" + hero.rawValue) }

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

    static func pill(_ rect: CGRect, fill: UIColor = UIColor(white: 0, alpha: 0.45),
                     radius: CGFloat? = nil) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: radius ?? rect.height / 2)
        pill.fillColor = fill
        pill.strokeColor = .clear
        return pill
    }

    /// A soft round dot for chalk, sparks and heals: one texture, tinted.
    static let dot: SKTexture = {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { context in
            UIColor.white.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 2, y: 2, width: 20, height: 20))
        }
        return SKTexture(image: image)
    }()

    /// A short announcement that fades by itself.
    static func banner(_ text: String, at position: CGPoint, color: UIColor = .white,
                       duration: TimeInterval = 1.6) -> SKNode {
        let label = label(18, color: color)
        label.text = text
        let width = label.frame.width + 36
        let banner = pill(CGRect(x: -width / 2, y: -20, width: width, height: 40), fill: night)
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 40
        banner.setScale(0.6)
        banner.run(.sequence([.scale(to: 1, duration: 0.12), .wait(forDuration: duration),
                              .fadeOut(withDuration: 0.3), .removeFromParent()]))
        return banner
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
            let badge = label(side * 0.26, font: numberFont)
            badge.text = "×\(count)"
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
    private let stage = QuestStyle.label(19)
    private let area = QuestStyle.label(13, color: UIColor(white: 1, alpha: 0.8))
    private let coins = QuestStyle.label(17, color: QuestStyle.gold, font: QuestStyle.numberFont)
    private let bossBar = SKNode()
    private let bossFill = SKSpriteNode(color: QuestStyle.danger, size: CGSize(width: 200, height: 10))
    private let bossName = QuestStyle.label(14)

    init(top: CGFloat, width: CGFloat) {
        super.init()
        zPosition = 30
        addChild(QuestStyle.pill(CGRect(x: 12, y: top - 78, width: 176, height: 78), radius: 16))
        stage.horizontalAlignmentMode = .left
        stage.position = CGPoint(x: 26, y: top - 20)
        area.horizontalAlignmentMode = .left
        area.position = CGPoint(x: 26, y: top - 41)
        let coinIcon = SKSpriteNode(texture: QuestStyle.coin, size: CGSize(width: 22, height: 22))
        coinIcon.position = CGPoint(x: 36, y: top - 62)
        coins.horizontalAlignmentMode = .left
        coins.position = CGPoint(x: 52, y: top - 62)
        for node in [stage, area, coinIcon, coins] as [SKNode] {
            addChild(node)
        }
        bossBar.position = CGPoint(x: width / 2, y: top - 104)
        bossBar.addChild(QuestStyle.pill(CGRect(x: -115, y: -24, width: 230, height: 42), radius: 12))
        let track = SKSpriteNode(color: UIColor(white: 1, alpha: 0.2), size: bossFill.size)
        track.position = CGPoint(x: 0, y: -12)
        bossFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        bossFill.position = CGPoint(x: -100, y: -12)
        bossName.position = CGPoint(x: 0, y: 5)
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
        area.text = QuestStyle.area(stage: game.save.stage)
        coins.text = IdleNumber.format(game.save.coins)
        guard let left = game.bossTimeLeft, let boss = game.foes.first(where: \.isBoss), let foe = boss.foe else {
            bossBar.isHidden = true
            return
        }
        bossBar.isHidden = false
        bossName.text = String(localized: "quest.boss_time \(QuestStyle.name(foe)) \(Int(left.rounded(.up)))")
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
    private let auto = SKShapeNode(rectOf: CGSize(width: 58, height: 58), cornerRadius: 14)
    private let autoLabel = QuestStyle.label(13)
    private let width: CGFloat
    private var shownParty: [QuestRules.Hero] = []

    init(width: CGFloat) {
        self.width = width
        super.init()
        zPosition = 25
        auto.lineWidth = 2
        auto.position = CGPoint(x: width - 42, y: Self.height / 2)
        autoLabel.numberOfLines = 2
        auto.addChild(autoLabel)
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
            let disc = SKShapeNode(circleOfRadius: 30)
            disc.fillColor = QuestStyle.night
            disc.strokeColor = UIColor(white: 1, alpha: 0.25)
            disc.lineWidth = 2
            node.addChild(disc)
            let face = SKSpriteNode(texture: QuestStyle.texture(hero), size: CGSize(width: 52, height: 52))
            face.position = CGPoint(x: 0, y: 2)
            node.addChild(face)
            let ring = SKShapeNode()
            ring.lineWidth = 5
            ring.lineCap = .round
            ring.strokeColor = QuestStyle.gold
            node.addChild(ring)
            let track = SKSpriteNode(color: UIColor(white: 0, alpha: 0.5), size: CGSize(width: 56, height: 6))
            track.position = CGPoint(x: 0, y: -40)
            node.addChild(track)
            let hp = SKSpriteNode(color: QuestStyle.mint, size: CGSize(width: 56, height: 6))
            hp.anchorPoint = CGPoint(x: 0, y: 0.5)
            hp.position = CGPoint(x: -28, y: -40)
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
        auto.fillColor = on ? QuestStyle.ready : UIColor(white: 0, alpha: 0.45)
        auto.strokeColor = on ? QuestStyle.gold : UIColor(white: 1, alpha: 0.3)
        autoLabel.text = String(localized: on ? "quest.auto_on" : "quest.auto_off")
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
