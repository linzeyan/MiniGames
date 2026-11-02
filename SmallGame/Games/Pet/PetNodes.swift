import SpriteKit

/// Capsule Pals' look: a corner-shop toy — cream cards with a warm brown
/// edge, capsule red for the main action, mountain green for what's good,
/// all in PingFang TC.
enum PetStyle {
    static let font = "PingFangTC-Semibold"
    static let card = UIColor(red: 1, green: 0.97, blue: 0.9, alpha: 0.94)
    static let edge = UIColor(red: 0.55, green: 0.36, blue: 0.2, alpha: 1)
    static let ink = UIColor(red: 0.3, green: 0.2, blue: 0.12, alpha: 1)
    static let faded = UIColor(red: 0.3, green: 0.2, blue: 0.12, alpha: 0.5)
    static let capsule = UIColor(red: 0.88, green: 0.27, blue: 0.24, alpha: 1)
    static let leaf = UIColor(red: 0.3, green: 0.62, blue: 0.36, alpha: 1)
    static let heart = UIColor(red: 0.93, green: 0.3, blue: 0.4, alpha: 1)
    static let gold = UIColor(red: 0.98, green: 0.78, blue: 0.3, alpha: 1)
    static let night = UIColor(red: 0.06, green: 0.08, blue: 0.2, alpha: 1)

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

    /// A cream card with a brown edge and a soft shadow.
    static func panel(_ rect: CGRect, fill: UIColor = card, stroke: UIColor = edge,
                      radius: CGFloat = 18) -> SKShapeNode {
        let panel = SKShapeNode(rect: rect, cornerRadius: radius)
        panel.fillColor = fill
        panel.strokeColor = stroke
        panel.lineWidth = 2
        let shadow = SKShapeNode(rect: rect.offsetBy(dx: 0, dy: -3), cornerRadius: radius)
        shadow.fillColor = UIColor(white: 0, alpha: 0.22)
        shadow.strokeColor = .clear
        shadow.zPosition = -1
        panel.addChild(shadow)
        return panel
    }

    /// A pill button: capsule red with white words for the main action,
    /// cream otherwise; faded when it can't be pressed.
    static func button(_ text: String, in rect: CGRect, primary: Bool = true, enabled: Bool = true) -> SKShapeNode {
        let button = panel(rect, fill: primary ? capsule : card, stroke: primary ? .white : edge,
                           radius: min(rect.height / 2, 22))
        let caption = label(text, size: 18, color: primary ? .white : ink)
        caption.position = CGPoint(x: rect.midX, y: rect.midY)
        fit(caption, width: rect.width - 16)
        button.addChild(caption)
        button.alpha = enabled ? 1 : 0.45
        return button
    }

    /// A care button: a symbol over its name.
    static func careButton(_ symbol: String, _ text: String, in rect: CGRect, tint: UIColor,
                           enabled: Bool) -> SKShapeNode {
        let button = panel(rect, radius: 16)
        let icon = symbolSprite(symbol, size: 22, color: tint)
        icon.position = CGPoint(x: rect.midX, y: rect.midY + 10)
        button.addChild(icon)
        let caption = label(text, size: 14)
        caption.position = CGPoint(x: rect.midX, y: rect.minY + 15)
        fit(caption, width: rect.width - 8)
        button.addChild(caption)
        button.alpha = enabled ? 1 : 0.45
        return button
    }

    static func symbolSprite(_ symbol: String, size: CGFloat, color: UIColor) -> SKSpriteNode {
        let config = UIImage.SymbolConfiguration(pointSize: size, weight: .bold)
        guard let image = UIImage(systemName: symbol, withConfiguration: config)?
            .withTintColor(color, renderingMode: .alwaysOriginal) else { return SKSpriteNode() }
        // Redrawn at screen scale; a symbol's own image comes out soft as a texture.
        let sharp = UIGraphicsImageRenderer(size: image.size).image { _ in image.draw(at: .zero) }
        return SKSpriteNode(texture: SKTexture(image: sharp), size: image.size)
    }

    /// A sprite fitted into `box`, keeping its shape.
    static func picture(_ name: String, fitting box: CGSize) -> SKSpriteNode {
        let texture = SKTexture(imageNamed: name)
        let size = texture.size()
        let scale = min(box.width / max(1, size.width), box.height / max(1, size.height))
        return SKSpriteNode(texture: texture, size: CGSize(width: size.width * scale, height: size.height * scale))
    }

    /// Four hearts, `filled` of them red.
    static func hearts(_ filled: Int, size: CGFloat = 15) -> SKNode {
        let row = SKNode()
        for index in 0..<PetTuning.hearts {
            let full = index < filled
            let heart = symbolSprite(full ? "heart.fill" : "heart", size: size,
                                     color: full ? PetStyle.heart : PetStyle.faded)
            heart.position = CGPoint(x: CGFloat(index) * (size + 5), y: 0)
            row.addChild(heart)
        }
        return row
    }

    /// A banner that floats up and fades.
    static func banner(_ text: String, at point: CGPoint, color: UIColor = .white) -> SKNode {
        let node = SKNode()
        node.position = point
        node.zPosition = 80
        let shadow = label(text, size: 24, color: UIColor(white: 0, alpha: 0.6))
        shadow.position = CGPoint(x: 1.5, y: -1.5)
        node.addChild(shadow)
        node.addChild(label(text, size: 24, color: color))
        node.setScale(0.6)
        node.run(.sequence([.scale(to: 1, duration: 0.15), .wait(forDuration: 1.1),
                            .group([.moveBy(x: 0, y: 30, duration: 0.5), .fadeOut(withDuration: 0.5)]),
                            .removeFromParent()]))
        return node
    }
}

/// Every word Capsule Pals shows, looked up by id.
enum PetText {
    static func name(_ form: String) -> String {
        String(localized: String.LocalizationValue(form))
    }

    /// A form's line in the book. Concatenated, not interpolated: an
    /// interpolated LocalizationValue looks up "%@.about" and falls back to
    /// the raw key.
    static func about(_ form: String) -> String {
        String(localized: String.LocalizationValue(form + ".about"))
    }

    static func stat(_ stat: PetContent.Stat) -> String {
        String(localized: String.LocalizationValue("pet.stat." + stat.rawValue))
    }

    static func short(_ stat: PetContent.Stat) -> String {
        String(localized: String.LocalizationValue("pet.stat_short." + stat.rawValue))
    }

    static func action(_ action: PetRules.Action) -> String {
        String(localized: String.LocalizationValue("pet.action." + action.rawValue))
    }

    static func refusal(_ refusal: PetRules.Refusal) -> String {
        String(localized: String.LocalizationValue("pet.refusal." + refusal.rawValue))
    }

    static func move(_ move: PetArena.Move) -> String {
        String(localized: String.LocalizationValue("pet.move." + move.rawValue))
    }

    static func cause(_ cause: PetRules.Cause) -> String {
        String(localized: String.LocalizationValue("pet.cause." + cause.rawValue))
    }

    /// "2 days 3 hours" / "40 minutes".
    static func span(_ seconds: TimeInterval) -> String {
        let units: Set<Duration.UnitsFormatStyle.Unit> = seconds >= 86_400 ? [.days, .hours]
            : seconds >= 3600 ? [.hours, .minutes] : [.minutes]
        return Duration.seconds(max(60, seconds)).formatted(.units(allowed: units, width: .wide, maximumUnitCount: 2))
    }
}
