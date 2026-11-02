import SpriteKit

/// Puppet Stage's look: a temple stage at night, cream playbill paper
/// edged in lacquer red, gold for what can be chosen, all in PingFang TC.
enum PuppetsStyle {
    static let font = "PingFangTC-Semibold"
    static let lacquer = UIColor(red: 0.62, green: 0.1, blue: 0.08, alpha: 1)
    static let gold = UIColor(red: 0.96, green: 0.78, blue: 0.34, alpha: 1)
    static let paper = UIColor(red: 0.99, green: 0.95, blue: 0.86, alpha: 1)
    static let ink = UIColor(red: 0.24, green: 0.12, blue: 0.07, alpha: 1)
    static let faded = UIColor(red: 0.24, green: 0.12, blue: 0.07, alpha: 0.55)
    static let blood = UIColor(red: 0.85, green: 0.16, blue: 0.14, alpha: 1)
    static let jade = UIColor(red: 0.16, green: 0.5, blue: 0.36, alpha: 1)
    static let steel = UIColor(red: 0.2, green: 0.32, blue: 0.5, alpha: 1)
    static let coin = UIColor(red: 0.62, green: 0.48, blue: 0.12, alpha: 1)

    static func label(_ text: String, size: CGFloat, color: UIColor = ink) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: font)
        label.text = text
        label.fontSize = size
        label.fontColor = color
        label.verticalAlignmentMode = .center
        return label
    }

    /// Text wrapped to `width`, hanging down from its position.
    static func paragraph(_ text: String, width: CGFloat, size: CGFloat, color: UIColor = ink) -> SKLabelNode {
        let label = label(text, size: size, color: color)
        label.numberOfLines = 0
        label.preferredMaxLayoutWidth = width
        label.lineBreakMode = .byWordWrapping
        label.verticalAlignmentMode = .top
        return label
    }

    /// Shrinks a one-line label until it fits `width`.
    static func fit(_ label: SKLabelNode, width: CGFloat) {
        while label.frame.width > width, label.fontSize > 9 {
            label.fontSize -= 1
        }
    }

    /// A sheet of playbill paper: cream, a red rule round its edge, a soft
    /// shadow under it.
    static func panel(_ rect: CGRect, fill: UIColor = paper, edge: UIColor = lacquer,
                      radius: CGFloat = 14) -> SKShapeNode {
        let panel = SKShapeNode(rect: rect, cornerRadius: radius)
        panel.fillColor = fill
        panel.strokeColor = edge
        panel.lineWidth = 2
        let shadow = SKShapeNode(rect: rect.offsetBy(dx: 0, dy: -3), cornerRadius: radius)
        shadow.fillColor = UIColor(white: 0, alpha: 0.3)
        shadow.strokeColor = .clear
        shadow.zPosition = -1
        panel.addChild(shadow)
        return panel
    }

    /// A pill button: lacquer red with gold words for the main action,
    /// paper otherwise; greyed when it can't be pressed.
    static func button(_ text: String, in rect: CGRect, primary: Bool, enabled: Bool = true) -> SKShapeNode {
        let button = panel(rect, fill: primary ? lacquer : paper, edge: primary ? gold : lacquer,
                           radius: rect.height / 2)
        let caption = label(text, size: 18, color: primary ? gold : ink)
        caption.position = CGPoint(x: rect.midX, y: rect.midY)
        fit(caption, width: rect.width - 20)
        button.addChild(caption)
        button.alpha = enabled ? 1 : 0.4
        return button
    }

    /// A dark HUD pill: an SF Symbol in gold, then a value.
    static func stat(_ symbol: String, _ text: String, at origin: CGPoint, width: CGFloat) -> SKNode {
        let rect = CGRect(x: origin.x, y: origin.y, width: width, height: 32)
        let pill = SKShapeNode(rect: rect, cornerRadius: 16)
        pill.fillColor = UIColor(white: 0, alpha: 0.5)
        pill.strokeColor = gold.withAlphaComponent(0.5)
        pill.lineWidth = 1
        let icon = symbolSprite(symbol, size: 15, color: gold)
        icon.position = CGPoint(x: rect.minX + 17, y: rect.midY)
        pill.addChild(icon)
        let value = label(text, size: 15, color: .white)
        value.horizontalAlignmentMode = .left
        value.position = CGPoint(x: rect.minX + 30, y: rect.midY)
        fit(value, width: width - 36)
        pill.addChild(value)
        return pill
    }

    static func symbolSprite(_ symbol: String, size: CGFloat, color: UIColor) -> SKSpriteNode {
        let config = UIImage.SymbolConfiguration(pointSize: size, weight: .bold)
        guard let image = UIImage(systemName: symbol, withConfiguration: config)?
            .withTintColor(color, renderingMode: .alwaysOriginal) else { return SKSpriteNode() }
        // Redrawn at screen scale; a symbol's own image comes out soft as a texture.
        let sharp = UIGraphicsImageRenderer(size: image.size).image { _ in image.draw(at: .zero) }
        return SKSpriteNode(texture: SKTexture(image: sharp), size: image.size)
    }

    /// A puppet or prop picture fitted into `box`, keeping its shape.
    static func picture(_ name: String, fitting box: CGSize) -> SKSpriteNode {
        let texture = SKTexture(imageNamed: name)
        let size = texture.size()
        let scale = min(box.width / max(1, size.width), box.height / max(1, size.height))
        return SKSpriteNode(texture: texture, size: CGSize(width: size.width * scale, height: size.height * scale))
    }

    /// The picture for a hero, monster or boss id: `boss.tiger_aunt` is
    /// `puppet_tiger_aunt`.
    static func puppet(_ id: String) -> String {
        "puppet_" + (id.split(separator: ".").last.map(String.init) ?? id)
    }

    /// Inner strength as pips: ●● for two.
    static func pips(_ count: Int) -> String { String(repeating: "●", count: count) }
}

/// Every word Puppet Stage shows, looked up by content id.
enum PuppetsText {
    static func name(_ id: String) -> String {
        String(localized: String.LocalizationValue("puppets." + id))
    }

    /// A text belonging to an id: an event's title or option, a play's blurb.
    /// Concatenated, not interpolated: an interpolated LocalizationValue
    /// looks up "puppets.%@.%@" and silently falls back to the raw key.
    static func part(_ id: String, _ part: String) -> String {
        String(localized: String.LocalizationValue("puppets." + id + "." + part))
    }

    /// −2 and +3, with a real minus sign.
    static func signed(_ value: Int) -> String { value < 0 ? "−\(-value)" : "+\(value)" }

    static func describe(_ skill: PuppetsContent.Skill) -> String {
        var parts = skill.effects.map(describe)
        if skill.silverCost > 0 {
            parts.insert(String(localized: "puppets.fx.pay \(skill.silverCost)"), at: 0)
        }
        return parts.joined(separator: String(localized: "puppets.list_separator"))
    }

    static func describe(_ effect: PuppetsContent.Effect) -> String {
        switch effect {
        case .weaken(let amount): String(localized: "puppets.fx.weaken \(amount)")
        case .weakenTurn(let amount): String(localized: "puppets.fx.weaken_turn \(amount)")
        case .combo(let amount): String(localized: "puppets.fx.combo \(amount)")
        case .skip: String(localized: "puppets.fx.skip")
        case .heal(let amount): String(localized: "puppets.stat.hp") + " " + signed(amount)
        case .shield(let amount): String(localized: "puppets.fx.shield \(amount)")
        case .silver(let amount): String(localized: "puppets.stat.silver") + " " + signed(amount)
        case .silverBonus(let amount): String(localized: "puppets.fx.silver_bonus \(amount)")
        case .sharpen: String(localized: "puppets.fx.sharpen")
        case .hone(let amount): String(localized: "puppets.fx.hone \(amount)")
        case .avoid: String(localized: "puppets.fx.avoid")
        case .qi(let amount): String(localized: "puppets.stat.qi") + " " + signed(amount)
        case .draw(let count): String(localized: "puppets.fx.draw \(count)")
        case .everyPotion: String(localized: "puppets.fx.every_potion")
        case .slay(let limit): String(localized: "puppets.fx.slay \(limit)")
        case .fame(let amount): String(localized: "puppets.stat.fame") + " " + signed(amount)
        }
    }

    static func describe(_ option: PuppetsContent.Option) -> String {
        guard !option.outcomes.isEmpty else { return String(localized: "puppets.out.nothing") }
        return option.outcomes.map { outcome in
            switch outcome {
            case .hp(let amount): String(localized: "puppets.stat.hp") + " " + signed(amount)
            case .maxHp(let amount): String(localized: "puppets.stat.max_hp") + " " + signed(amount)
            case .silver(let amount): String(localized: "puppets.stat.silver") + " " + signed(amount)
            case .fame(let amount): String(localized: "puppets.stat.fame") + " " + signed(amount)
            case .card(let card): String(localized: "puppets.out.card \(name(card))")
            }
        }.joined(separator: String(localized: "puppets.list_separator"))
    }
}

/// One card face: a field card on the table, or a skill card in the hand
/// or a shop. Built round its center so it can swell when picked.
enum PuppetsCards {
    /// A field card: its picture, its name and its number on a colored
    /// card — red monsters, steel weapons, jade potions, gold silver.
    static func field(_ card: FieldCard, size: CGSize) -> SKShapeNode {
        let rect = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        let color: UIColor = switch card.kind {
        case .monster: card.isBoss ? UIColor(red: 0.3, green: 0.04, blue: 0.06, alpha: 1) : PuppetsStyle.lacquer
        case .weapon: PuppetsStyle.steel
        case .potion: PuppetsStyle.jade
        case .silver: PuppetsStyle.coin
        }
        let node = PuppetsStyle.panel(rect, fill: color, edge: PuppetsStyle.gold, radius: 10)
        let inner = SKShapeNode(rect: rect.insetBy(dx: 4, dy: 4), cornerRadius: 7)
        inner.fillColor = UIColor(white: 1, alpha: 0.12)
        inner.strokeColor = .clear
        node.addChild(inner)
        let pictureName = switch card.kind {
        case .monster: PuppetsStyle.puppet(card.id)
        case .weapon: "puppets_weapon"
        case .potion: "puppets_gourd"
        case .silver: "puppets_ingot"
        }
        let pictureBox = card.kind == .monster ? CGSize(width: size.width - 10, height: size.height * 0.62)
                                               : CGSize(width: size.width * 0.62, height: size.height * 0.45)
        let picture = PuppetsStyle.picture(pictureName, fitting: pictureBox)
        picture.position = CGPoint(x: 0, y: size.height * 0.1)
        node.addChild(picture)
        let name = PuppetsStyle.label(PuppetsText.name(card.id), size: 12, color: .white)
        name.position = CGPoint(x: 0, y: -size.height / 2 + 14)
        PuppetsStyle.fit(name, width: size.width - 8)
        node.addChild(name)
        let badge = SKShapeNode(circleOfRadius: 15)
        badge.fillColor = PuppetsStyle.paper
        badge.strokeColor = PuppetsStyle.gold
        badge.lineWidth = 2
        badge.position = CGPoint(x: size.width / 2 - 14, y: size.height / 2 - 14)
        let value = PuppetsStyle.label("\(card.value)", size: 17, color: color)
        badge.addChild(value)
        node.addChild(badge)
        return node
    }

    /// The back of a card, for the deck still to come.
    static func back(size: CGSize) -> SKShapeNode {
        let rect = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        let node = PuppetsStyle.panel(rect, fill: PuppetsStyle.lacquer, edge: PuppetsStyle.gold, radius: 10)
        let frame = SKShapeNode(rect: rect.insetBy(dx: 7, dy: 7), cornerRadius: 6)
        frame.strokeColor = PuppetsStyle.gold.withAlphaComponent(0.7)
        frame.lineWidth = 1.5
        frame.fillColor = .clear
        node.addChild(frame)
        let diamond = SKShapeNode(rectOf: CGSize(width: size.width * 0.32, height: size.width * 0.32))
        diamond.zRotation = .pi / 4
        diamond.strokeColor = PuppetsStyle.gold
        diamond.lineWidth = 2
        diamond.fillColor = UIColor(white: 0, alpha: 0.15)
        node.addChild(diamond)
        return node
    }

    /// A skill card: name, inner strength in pips, and what it does.
    static func skill(_ id: String, size: CGSize, showsText: Bool) -> SKShapeNode {
        let rect = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        let node = PuppetsStyle.panel(rect, radius: 10)
        guard let skill = PuppetsContent.skill(id) else { return node }
        let name = PuppetsStyle.label(PuppetsText.name(id), size: showsText ? 16 : 14)
        name.position = CGPoint(x: 0, y: size.height / 2 - (showsText ? 18 : 22))
        PuppetsStyle.fit(name, width: size.width - 10)
        node.addChild(name)
        let cost = skill.cost == 0 ? String(localized: "puppets.free") : PuppetsStyle.pips(skill.cost)
        let pips = PuppetsStyle.label(cost, size: 12, color: PuppetsStyle.steel)
        pips.position = CGPoint(x: 0, y: size.height / 2 - (showsText ? 36 : 42))
        node.addChild(pips)
        if showsText {
            let text = PuppetsStyle.paragraph(PuppetsText.describe(skill), width: size.width - 16, size: 12,
                                              color: PuppetsStyle.faded)
            text.position = CGPoint(x: 0, y: size.height / 2 - 46)
            node.addChild(text)
        }
        return node
    }
}
