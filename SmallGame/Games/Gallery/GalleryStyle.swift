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
    static let velvet = UIColor(red: 0.08, green: 0.15, blue: 0.12, alpha: 1)
    static let paleLinen = UIColor(red: 0.83, green: 0.78, blue: 0.67, alpha: 1)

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

    /// The share of a frame sprite's side its moulding covers; the rest is
    /// the opening the picture fills.
    static let frameBorder: CGFloat = 0.143
    /// Where the 9-slice cuts: past the corner carving, which reaches further
    /// along the sides than the moulding is wide.
    private static let frameSlice: CGFloat = 0.22
    private static var frames: [String: SKTexture] = [:]

    /// A picture frame around a `size` picture centered on the origin:
    /// gilt moulding for a hung painting, plain walnut for one still waiting.
    /// The sprite is 9-sliced, so its corners keep their carving at any size.
    static func frame(around size: CGSize, width: CGFloat, gilt: Bool) -> SKNode {
        let name = gilt ? "gallery_frame_gilt" : "gallery_frame_walnut"
        let side = (width / frameBorder).rounded()
        let key = "\(name)-\(side)"
        let texture = frames[key] ?? {
            let image = UIImage(named: name) ?? UIImage()
            let drawn = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
                image.draw(in: CGRect(x: 0, y: 0, width: side, height: side))
            }
            let made = SKTexture(image: drawn)
            frames[key] = made
            return made
        }()
        let node = SKNode()
        for (grow, alpha) in [(CGFloat(10), CGFloat(0.14)), (4, 0.26)] {
            let shadow = SKSpriteNode(color: UIColor(white: 0, alpha: alpha),
                                      size: CGSize(width: size.width + 2 * width + grow,
                                                   height: size.height + 2 * width + grow))
            shadow.position = CGPoint(x: 0, y: -width * 0.5 - 3)
            shadow.zPosition = -1
            node.addChild(shadow)
        }
        let moulding = SKSpriteNode(texture: texture)
        moulding.centerRect = CGRect(x: frameSlice, y: frameSlice, width: 1 - 2 * frameSlice,
                                     height: 1 - 2 * frameSlice)
        moulding.size = CGSize(width: size.width + 2 * width, height: size.height + 2 * width)
        node.addChild(moulding)
        return node
    }

    /// The brass lamp above a hung painting and the warm pool it throws.
    static func pictureLight(width: CGFloat) -> SKNode {
        let node = SKNode()
        let glow = SKSpriteNode(texture: lightPool, size: CGSize(width: width * 1.5, height: width * 0.8))
        glow.position = CGPoint(x: 0, y: -width * 0.22)
        glow.zPosition = -2
        node.addChild(glow)
        let lamp = SKSpriteNode(imageNamed: "gallery_lamp")
        let lampWidth = min(max(width * 0.42, 44), 120)
        lamp.size = CGSize(width: lampWidth, height: lampWidth)
        lamp.position = CGPoint(x: 0, y: lampWidth * 0.12)
        node.addChild(lamp)
        return node
    }

    /// A four-point gold glint for the finished frame.
    static let spark: SKTexture = {
        let side: CGFloat = 44
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let cg = context.cgContext
            let center = CGPoint(x: side / 2, y: side / 2)
            let path = UIBezierPath()
            for index in 0..<8 {
                let angle = CGFloat(index) * .pi / 4
                let radius = index % 2 == 0 ? side / 2 : side * 0.1
                let point = CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.close()
            cg.setShadow(offset: .zero, blur: 6, color: giltLight.cgColor)
            cg.setFillColor(UIColor(red: 1, green: 0.95, blue: 0.75, alpha: 1).cgColor)
            cg.addPath(path.cgPath)
            cg.fillPath()
        }
        return SKTexture(image: image)
    }()

    /// The lamp's light on the wall: warm in the middle, gone at the edge.
    private static let lightPool: SKTexture = {
        let side: CGFloat = 128
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let colors = [giltLight.withAlphaComponent(0.5).cgColor, giltLight.withAlphaComponent(0).cgColor]
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray,
                                            locations: [0, 1]) else { return }
            let center = CGPoint(x: side / 2, y: side / 2)
            context.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center,
                                                 endRadius: side / 2, options: [])
        }
        return SKTexture(image: image)
    }()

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
}

/// A 44 pt pill in the kit's look: a glyph and a word, dark walnut when
/// off, gilt when on.
final class GalleryButton: SKNode {
    private let glyph: Chrome.Glyph?
    private let title: String
    let size: CGSize
    var isOn = false {
        didSet { if isOn != oldValue { redraw() } }
    }

    init(glyph: Chrome.Glyph?, title: String, width: CGFloat? = nil) {
        self.glyph = glyph
        self.title = title
        let probe = GalleryStyle.label(title, size: 15)
        size = CGSize(width: width ?? (probe.frame.width + (glyph == nil ? 32 : 56)), height: 44)
        super.init()
        redraw()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func redraw() {
        removeAllChildren()
        addChild(Chrome.plateNode(size: size, fill: isOn ? GalleryStyle.gilt : GalleryStyle.walnut))
        let color = isOn ? GalleryStyle.ink : GalleryStyle.cream
        let text = GalleryStyle.label(title, size: 15, color: color)
        text.zPosition = 1
        addChild(text)
        guard let glyph else { return }
        let mark = Chrome.glyphNode(glyph, size: 16)
        mark.zPosition = 1
        let total = mark.size.width + 2 + text.frame.width
        mark.position = CGPoint(x: -total / 2 + mark.size.width / 2, y: 0)
        text.position = CGPoint(x: total / 2 - text.frame.width / 2, y: 0)
        addChild(mark)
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
