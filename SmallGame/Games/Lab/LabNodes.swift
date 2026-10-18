import SpriteKit
import UIKit

/// One test tube: the glass, potion layers clipped to its inside, and the
/// cork that seals it once it holds a single color. Its origin is the
/// bottom of the round end, so a row of tubes lines up on one baseline.
final class LabTubeNode: SKNode {
    static let width: CGFloat = 40
    static let layerHeight: CGFloat = 30
    /// The round end holds less than a straight stretch of tube, so the
    /// bottom layer is drawn taller by the missing area — otherwise it would
    /// look like less potion than the layers above it.
    private static let bottomPad = width / 2 * (1 - .pi / 4)
    private static let headroom: CGFloat = 16
    static let height = bottomPad + CGFloat(LabRules.capacity) * layerHeight + headroom
    private static let lift: CGFloat = 22
    /// How far a pouring tube tips: well past level, so a full run empties,
    /// short of upside down.
    private static let pourTilt: CGFloat = 1.15

    private let liquid = SKNode()
    private let cork = SKShapeNode(rectOf: CGSize(width: width - 2, height: 14), cornerRadius: 4)
    /// Where the tube stands when it isn't picked up.
    private(set) var home: CGPoint = .zero

    override init() {
        super.init()
        let back = SKShapeNode(path: Self.outline(inset: 0, closed: true))
        back.fillColor = UIColor(white: 1, alpha: 0.1)
        back.strokeColor = .clear
        addChild(back)

        let mask = SKShapeNode(path: Self.outline(inset: 2, closed: true))
        mask.fillColor = .white
        mask.strokeColor = .clear
        let crop = SKCropNode()
        crop.maskNode = mask
        crop.addChild(liquid)
        crop.zPosition = 1
        addChild(crop)

        let glass = SKShapeNode(path: Self.outline(inset: 0, closed: false))
        glass.strokeColor = UIColor(white: 1, alpha: 0.8)
        glass.lineWidth = 2.5
        glass.zPosition = 2
        addChild(glass)
        // A glint down the left side sells it as glass.
        let glint = SKShapeNode(rect: CGRect(x: -Self.width / 2 + 6, y: Self.width / 2, width: 3,
                                             height: Self.height - Self.width / 2 - 14), cornerRadius: 1.5)
        glint.fillColor = UIColor(white: 1, alpha: 0.3)
        glint.strokeColor = .clear
        glint.zPosition = 2
        addChild(glint)
        let lip = SKShapeNode(rectOf: CGSize(width: Self.width + 6, height: 5), cornerRadius: 2.5)
        lip.fillColor = UIColor(white: 1, alpha: 0.85)
        lip.strokeColor = .clear
        lip.position = CGPoint(x: 0, y: Self.height)
        lip.zPosition = 2
        addChild(lip)

        cork.fillColor = UIColor(red: 0.74, green: 0.54, blue: 0.34, alpha: 1)
        cork.strokeColor = UIColor(red: 0.45, green: 0.3, blue: 0.16, alpha: 1)
        cork.lineWidth = 1.5
        cork.position = CGPoint(x: 0, y: Self.height + 2)
        cork.zPosition = 3
        cork.isHidden = true
        addChild(cork)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func place(at point: CGPoint) {
        home = point
        position = point
    }

    /// Draws `tube`, its top `count` layers at `fraction` of their volume
    /// (a pour drains one tube's top while it fills the other's). The potion
    /// stays level however the tube tips: the liquid counter-rotates, and each
    /// layer thins by cos(tilt), keeping its volume across the wider slant.
    func draw(_ tube: LabRules.Tube, top count: Int = 0, fraction: CGFloat = 1) {
        liquid.removeAllChildren()
        liquid.zRotation = -zRotation
        let slant = cos(zRotation)
        let radius = Self.width / 2
        // The lowest point of the round end, which swings up as the tube tips.
        var level = radius * slant - radius
        // Wide enough to span the tube at any tilt; the mask trims it.
        let span = Self.height * 2 + Self.width
        for (index, color) in tube.enumerated() {
            var depth = (index == 0 ? Self.layerHeight + Self.bottomPad : Self.layerHeight) * slant
            if index >= tube.count - count {
                depth *= fraction
            }
            let layer = SKSpriteNode(color: LabStyle.color(color), size: CGSize(width: span, height: depth))
            layer.anchorPoint = CGPoint(x: 0.5, y: 0)
            layer.position = CGPoint(x: 0, y: level)
            liquid.addChild(layer)
            level += depth
        }
        if !tube.isEmpty {
            // The surface catches the light.
            let shine = SKSpriteNode(color: UIColor(white: 1, alpha: 0.3), size: CGSize(width: span, height: 2))
            shine.anchorPoint = CGPoint(x: 0.5, y: 1)
            shine.position = CGPoint(x: 0, y: level)
            liquid.addChild(shine)
        }
        let isCorked = LabRules.isComplete(tube) && fraction == 1
        if isCorked, cork.isHidden {
            cork.setScale(0.3)
            cork.run(.sequence([.scale(to: 1.2, duration: 0.12), .scale(to: 1, duration: 0.08)]))
        }
        cork.isHidden = !isCorked
    }

    /// Where to stand and how far to tip to pour into `target`: mouth just
    /// over its mouth, tipped toward it from this tube's own side — or from
    /// the other side when this one would swing the tube off a screen
    /// `width` wide, as it would pouring into a tube near the edge.
    func pourPose(into target: LabTubeNode, within width: CGFloat)
        -> (position: CGPoint, angle: CGFloat, mouth: CGPoint) {
        var side: CGFloat = target.home.x >= home.x ? 1 : -1
        let reach = 6 + Self.height * sin(Self.pourTilt) + Self.width / 2
        if !(0...width).contains(target.home.x - side * reach) {
            side = -side
        }
        let mouth = CGPoint(x: target.home.x - side * 6, y: target.home.y + Self.height + 16)
        let position = CGPoint(x: mouth.x - side * Self.height * sin(Self.pourTilt),
                               y: mouth.y - Self.height * cos(Self.pourTilt))
        return (position, -side * Self.pourTilt, mouth)
    }

    /// Scene height of the potion's surface, standing at home, `layers` deep.
    func surface(layers: CGFloat) -> CGFloat {
        home.y + (layers > 0 ? Self.bottomPad + layers * Self.layerHeight : 0)
    }

    /// Picked up: the tube rises clear of its row.
    func lift(_ isUp: Bool) {
        let target = isUp ? CGPoint(x: home.x, y: home.y + Self.lift) : home
        let move = SKAction.move(to: target, duration: 0.12)
        move.timingMode = .easeOut
        run(move, withKey: "lift")
    }

    /// A refused tap: a quick no-shake.
    func shake() {
        run(.sequence([.moveBy(x: -5, y: 0, duration: 0.04), .moveBy(x: 10, y: 0, duration: 0.08),
                       .moveBy(x: -5, y: 0, duration: 0.04)]), withKey: "shake")
    }

    /// The glass, open at the top: straight sides into a round end.
    private static func outline(inset: CGFloat, closed: Bool) -> CGPath {
        let radius = width / 2 - inset
        let path = CGMutablePath()
        path.move(to: CGPoint(x: -radius, y: height))
        path.addLine(to: CGPoint(x: -radius, y: width / 2))
        path.addArc(center: CGPoint(x: 0, y: width / 2), radius: radius, startAngle: .pi, endAngle: 0, clockwise: false)
        path.addLine(to: CGPoint(x: radius, y: height))
        if closed { path.closeSubpath() }
        return path
    }
}

/// Palette and HUD factories for the science-class puzzle.
enum LabStyle {
    /// Twelve potions picked to stay apart at a glance, light against dark
    /// and warm against cool, so no two neighbors in a rack read alike.
    private static let palette: [UIColor] = [
        UIColor(red: 0.91, green: 0.26, blue: 0.24, alpha: 1), // red
        UIColor(red: 0.98, green: 0.58, blue: 0.16, alpha: 1), // orange
        UIColor(red: 0.99, green: 0.85, blue: 0.2, alpha: 1), // yellow
        UIColor(red: 0.6, green: 0.85, blue: 0.25, alpha: 1), // lime
        UIColor(red: 0.13, green: 0.6, blue: 0.33, alpha: 1), // green
        UIColor(red: 0.3, green: 0.82, blue: 0.92, alpha: 1), // cyan
        UIColor(red: 0.16, green: 0.42, blue: 0.9, alpha: 1), // blue
        UIColor(red: 0.55, green: 0.3, blue: 0.85, alpha: 1), // purple
        UIColor(red: 0.98, green: 0.5, blue: 0.75, alpha: 1), // pink
        UIColor(red: 0.55, green: 0.33, blue: 0.18, alpha: 1), // brown
        UIColor(red: 0.95, green: 0.95, blue: 0.92, alpha: 1), // white
        UIColor(red: 0.45, green: 0.12, blue: 0.4, alpha: 1) // plum
    ]

    static func color(_ index: Int) -> UIColor {
        palette[index]
    }

    static func pill(_ rect: CGRect) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: rect.height / 2)
        pill.fillColor = UIColor(white: 0, alpha: 0.35)
        pill.strokeColor = .clear
        pill.zPosition = 10
        return pill
    }

    /// Centered announcement (level clear, stuck) on a pill.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval) -> SKNode {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = text
        label.fontSize = 17
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        let width = label.frame.width + 32
        let banner = pill(CGRect(x: -width / 2, y: -20, width: width, height: 40))
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 20
        banner.run(.sequence([.wait(forDuration: duration), .fadeOut(withDuration: 0.3), .removeFromParent()]))
        return banner
    }

    /// A round HUD button showing an SF Symbol.
    static func button(_ symbol: String) -> SKShapeNode {
        let disc = SKShapeNode(circleOfRadius: 28)
        disc.fillColor = UIColor(white: 1, alpha: 0.16)
        disc.strokeColor = UIColor(white: 1, alpha: 0.3)
        disc.lineWidth = 1
        disc.zPosition = 10
        let config = UIImage.SymbolConfiguration(pointSize: 22, weight: .bold)
        if let symbol = UIImage(systemName: symbol, withConfiguration: config)?
            .withTintColor(.white, renderingMode: .alwaysOriginal) {
            // Redrawn at screen scale; a symbol's own image can come out soft as a texture.
            let image = UIGraphicsImageRenderer(size: symbol.size).image { _ in symbol.draw(at: .zero) }
            disc.addChild(SKSpriteNode(texture: SKTexture(image: image), size: symbol.size))
        }
        return disc
    }
}
