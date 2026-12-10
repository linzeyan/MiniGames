import SpriteKit

/// The little museum's look: bottle-green walls, gilt frames for what's
/// hung, walnut for what isn't yet, brass plaques with dark ink, and the
/// velvet rope's red for the one thing to press.
enum GalleryStyle {
    static let wall = UIColor(red: 0.13, green: 0.23, blue: 0.18, alpha: 1)
    static let wallDeep = UIColor(red: 0.07, green: 0.12, blue: 0.1, alpha: 1)
    static let gilt = UIColor(red: 0.79, green: 0.64, blue: 0.31, alpha: 1)
    static let giltLight = UIColor(red: 0.95, green: 0.84, blue: 0.55, alpha: 1)
    static let giltDark = UIColor(red: 0.42, green: 0.3, blue: 0.11, alpha: 1)
    static let walnut = UIColor(red: 0.3, green: 0.2, blue: 0.13, alpha: 1)
    static let walnutLight = UIColor(red: 0.45, green: 0.32, blue: 0.21, alpha: 1)
    static let plaque = UIColor(red: 0.91, green: 0.85, blue: 0.7, alpha: 1)
    static let ink = UIColor(red: 0.17, green: 0.13, blue: 0.09, alpha: 1)
    static let cream = UIColor(red: 0.97, green: 0.93, blue: 0.84, alpha: 1)
    static let rope = UIColor(red: 0.62, green: 0.16, blue: 0.16, alpha: 1)
    static let linen = UIColor(red: 0.2, green: 0.19, blue: 0.16, alpha: 1)

    static let display = "Didot-Bold"
    static let body = "AvenirNext-DemiBold"
    static let caption = "AvenirNext-Medium"

    static func label(_ text: String, size: CGFloat, color: UIColor = cream, font: String = body) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: font)
        label.text = text
        label.fontSize = size
        label.fontColor = color
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        return label
    }

    /// Shortens `label` with an ellipsis until it fits `width`.
    static func fit(_ label: SKLabelNode, width: CGFloat) {
        guard var text = label.text, label.frame.width > width else { return }
        while label.frame.width > width, text.count > 1 {
            text.removeLast()
            label.text = text + "…"
        }
    }

    /// A picture frame around a `size` picture centered on the origin:
    /// gilt moulding for a hung painting, plain walnut for one still waiting.
    static func frame(around size: CGSize, width: CGFloat, gilt: Bool) -> SKNode {
        let node = SKNode()
        let outer = CGRect(x: -size.width / 2 - width, y: -size.height / 2 - width,
                           width: size.width + 2 * width, height: size.height + 2 * width)
        let path = CGMutablePath()
        path.addRect(outer)
        path.addRect(CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
        let moulding = SKShapeNode(path: path)
        moulding.fillColor = gilt ? GalleryStyle.gilt : walnut
        moulding.strokeColor = gilt ? giltDark : UIColor(white: 0, alpha: 0.5)
        moulding.lineWidth = 1
        node.addChild(moulding)
        let bevel = SKShapeNode(rect: outer.insetBy(dx: width * 0.35, dy: width * 0.35))
        bevel.fillColor = .clear
        bevel.strokeColor = gilt ? giltLight.withAlphaComponent(0.8) : walnutLight
        bevel.lineWidth = max(1, width * 0.15)
        node.addChild(bevel)
        let shadow = SKShapeNode(rect: outer.offsetBy(dx: 0, dy: -4).insetBy(dx: -2, dy: -2), cornerRadius: 3)
        shadow.fillColor = UIColor(white: 0, alpha: 0.35)
        shadow.strokeColor = .clear
        shadow.zPosition = -1
        node.addChild(shadow)
        return node
    }

    /// The brass lamp above a hung painting and the warm pool it throws.
    static func pictureLight(width: CGFloat) -> SKNode {
        let node = SKNode()
        let glow = SKSpriteNode(texture: lightPool, size: CGSize(width: width * 1.4, height: width * 0.7))
        glow.position = CGPoint(x: 0, y: -width * 0.18)
        glow.zPosition = -2
        node.addChild(glow)
        let lamp = SKShapeNode(rect: CGRect(x: -width * 0.18, y: -3, width: width * 0.36, height: 6), cornerRadius: 3)
        lamp.fillColor = gilt
        lamp.strokeColor = giltDark
        lamp.lineWidth = 1
        node.addChild(lamp)
        return node
    }

    /// The lamp's light on the wall: warm in the middle, gone at the edge.
    private static let lightPool: SKTexture = {
        let side: CGFloat = 128
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let colors = [giltLight.withAlphaComponent(0.26).cgColor, giltLight.withAlphaComponent(0).cgColor]
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray,
                                            locations: [0, 1]) else { return }
            let center = CGPoint(x: side / 2, y: side / 2)
            context.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center,
                                                 endRadius: side / 2, options: [])
        }
        return SKTexture(image: image)
    }()

    /// Digits that keep their width, for counts that change while you watch.
    static func tabular(_ text: String, size: CGFloat, color: UIColor) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: UIFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold),
            .foregroundColor: color
        ])
    }

    /// A brass wall label: the title, and the painter under it.
    static func plaque(title: String, subtitle: String, width: CGFloat) -> SKNode {
        let card = SKShapeNode(rect: CGRect(x: -width / 2, y: -21, width: width, height: 42), cornerRadius: 4)
        card.fillColor = plaque
        card.strokeColor = giltDark.withAlphaComponent(0.6)
        card.lineWidth = 1
        let name = label(title, size: 13, color: ink, font: body)
        name.position = CGPoint(x: 0, y: 7)
        fit(name, width: width - 12)
        let by = label(subtitle, size: 11, color: ink.withAlphaComponent(0.72), font: caption)
        by.position = CGPoint(x: 0, y: -10)
        fit(by, width: width - 12)
        card.addChild(name)
        card.addChild(by)
        return card
    }

    static func symbol(_ name: String, size: CGFloat, color: UIColor) -> SKSpriteNode {
        let config = UIImage.SymbolConfiguration(pointSize: size, weight: .semibold)
        guard let image = UIImage(systemName: name, withConfiguration: config)?
            .withTintColor(color, renderingMode: .alwaysOriginal) else { return SKSpriteNode() }
        // Redrawn at screen scale; a symbol's own image can come out soft as a texture.
        let sharp = UIGraphicsImageRenderer(size: image.size).image { _ in image.draw(at: .zero) }
        return SKSpriteNode(texture: SKTexture(image: sharp), size: image.size)
    }
}

/// A 44 pt pill: an SF Symbol and a word, dark when off, gilt when on.
final class GalleryButton: SKNode {
    private let background: SKShapeNode
    private let icon: String
    private let title: String
    let size: CGSize
    var isOn = false {
        didSet { if isOn != oldValue { redraw() } }
    }

    init(symbol: String, title: String, width: CGFloat? = nil) {
        icon = symbol
        self.title = title
        let probe = GalleryStyle.label(title, size: 15)
        size = CGSize(width: width ?? (probe.frame.width + (symbol.isEmpty ? 32 : 58)), height: 44)
        background = SKShapeNode(rect: CGRect(x: -size.width / 2, y: -22, width: size.width, height: 44),
                                 cornerRadius: 22)
        super.init()
        addChild(background)
        redraw()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func redraw() {
        background.removeAllChildren()
        background.fillColor = isOn ? GalleryStyle.gilt : UIColor(white: 0, alpha: 0.45)
        background.strokeColor = isOn ? GalleryStyle.giltLight : GalleryStyle.gilt.withAlphaComponent(0.55)
        background.lineWidth = 1
        let color = isOn ? GalleryStyle.ink : GalleryStyle.cream
        let text = GalleryStyle.label(title, size: 15, color: color)
        if icon.isEmpty {
            background.addChild(text)
            return
        }
        let glyph = GalleryStyle.symbol(icon, size: 15, color: color)
        let total = glyph.size.width + 6 + text.frame.width
        glyph.position = CGPoint(x: -total / 2 + glyph.size.width / 2, y: 0)
        text.position = CGPoint(x: total / 2 - text.frame.width / 2, y: 0)
        background.addChild(glyph)
        background.addChild(text)
    }

    /// Hit test with the pill's own bounds, a little generous.
    func hit(_ point: CGPoint, in node: SKNode) -> Bool {
        guard !isHidden, alpha > 0.5, parent != nil else { return false }
        let local = convert(point, from: node)
        return abs(local.x) <= size.width / 2 + 4 && abs(local.y) <= size.height / 2 + 4
    }

    func press() {
        run(.sequence([.scale(to: 0.96, duration: 0.06), .scale(to: 1, duration: 0.1)]))
    }
}
