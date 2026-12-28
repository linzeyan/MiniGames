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

    /// A HUD counter: a lacquer plate from the shared kit with its icon.
    static func stat(_ icon: Chrome.Icon, _ text: String) -> ChromePlate {
        let plate = ChromePlate(icon: icon, fill: lacquer, height: 36, minWidth: 64, fontSize: 19)
        plate.text = text
        return plate
    }

    private static var rowCache: [String: (lower: CGFloat, upper: CGFloat)] = [:]

    /// The fraction of a picture's height below its lowest and highest
    /// painted rows, so a puppet can stand on its hem whatever its canvas.
    static func rows(of name: String) -> (lower: CGFloat, upper: CGFloat) {
        if let cached = rowCache[name] { return cached }
        guard let image = UIImage(named: name)?.cgImage else { return (0, 1) }
        let width = image.width, height = image.height
        var alpha = [UInt8](repeating: 0, count: width * height)
        let painted: (lower: CGFloat, upper: CGFloat) = alpha.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return (0, 1) }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            let rows = buffer.bindMemory(to: UInt8.self)
            let opaque = (0..<height).filter { row in
                (0..<width).contains { rows[row * width + $0] > 40 }
            }
            guard let top = opaque.first, let bottom = opaque.last else { return (0, 1) }
            return (CGFloat(height - 1 - bottom) / CGFloat(height), CGFloat(height - top) / CGFloat(height))
        }
        rowCache[name] = painted
        return painted
    }

    /// The picture on a field card: the puppet, or the prop for its id.
    static func fieldPicture(_ card: FieldCard) -> String {
        switch card.kind {
        case .monster: puppet(card.id)
        case .weapon, .potion: "puppets_" + (card.id.split(separator: ".").last.map(String.init) ?? card.id)
        case .silver: "puppets_ingot"
        }
    }

    /// The vignette on a skill card: a round lacquer token carrying a kit
    /// icon or a painted prop for what its first effect does.
    static func vignette(_ skill: PuppetsContent.Skill, side: CGFloat) -> SKNode {
        let sky = UIColor(red: 0.2, green: 0.36, blue: 0.62, alpha: 1)
        let ember = UIColor(red: 0.86, green: 0.42, blue: 0.1, alpha: 1)
        let mark: (fill: UIColor, icon: Chrome.Icon?, prop: String?) =
            if ["card.hot_oil", "card.fire_attack"].contains(skill.id) {
                (ember, .bolt, nil)
            } else {
                switch skill.effects.first {
                case .weaken, .weakenTurn, .combo: (lacquer, .bolt, nil)
                case .skip, .avoid: (jade, .flag, nil)
                case .heal: (paper, .heart, nil)
                case .shield: (sky, .heart, nil)
                case .silver, .silverBonus: (ink, .coin, nil)
                case .sharpen, .hone: (paper, nil, "puppets_sword")
                case .qi: (sky, .bolt, nil)
                case .draw: (jade, .layers, nil)
                case .everyPotion: (paper, nil, "puppets_salve")
                case .slay: (paper, nil, "puppets_slash")
                case .fame, nil: (lacquer, .star, nil)
                }
            }
        let token = Chrome.plateNode(size: CGSize(width: side, height: side), fill: mark.fill, radius: side / 2)
        let inner = side * 0.62
        let art = mark.icon.map { Chrome.iconNode($0, size: inner) }
            ?? picture(mark.prop ?? "puppets_slash", fitting: CGSize(width: inner, height: inner))
        art.zPosition = 1
        token.addChild(art)
        return token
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
        let pictureBox = card.kind == .monster ? CGSize(width: size.width - 10, height: size.height * 0.62)
                                               : CGSize(width: size.width * 0.8, height: size.height * 0.58)
        let picture = PuppetsStyle.picture(PuppetsStyle.fieldPicture(card), fitting: pictureBox)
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
                                              color: PuppetsStyle.ink.withAlphaComponent(0.78))
            text.position = CGPoint(x: 0, y: size.height / 2 - 46)
            node.addChild(text)
            let side = min(40, size.height * 0.4)
            let art = PuppetsStyle.vignette(skill, side: side)
            art.position = CGPoint(x: -size.width / 2 + side / 2 + 6, y: size.height / 2 - side / 2 - 6)
            node.addChild(art)
        } else {
            let side = min(size.width - 10, size.height - 52)
            let art = PuppetsStyle.vignette(skill, side: side * 0.8)
            art.position = CGPoint(x: 0, y: -size.height / 2 + side / 2 + 6)
            node.addChild(art)
        }
        return node
    }
}
