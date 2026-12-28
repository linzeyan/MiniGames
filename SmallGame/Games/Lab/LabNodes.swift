import SpriteKit
import UIKit

/// One test tube: the glass, potion layers clipped to its inside, and the
/// cork that seals it once it holds a single color. Its origin is the
/// bottom of the round end, so a row of tubes lines up on one baseline.
/// Geometry is in the tube's own units (40 wide); the node is scaled by
/// `scale` so a short rack fills the screen's width.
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
    /// The sprite is a whole tapered cork; only its wide top shows, the
    /// rest would be inside the glass.
    private static let corkTexture = SKTexture(rect: CGRect(x: 0.156, y: 0.552, width: 0.683, height: 0.448),
                                               in: SKTexture(imageNamed: "lab_cork"))

    let scale: CGFloat
    private let liquid = SKNode()
    private let cork: SKSpriteNode
    /// Where the tube stands when it isn't picked up.
    private(set) var home: CGPoint = .zero

    init(scale: CGFloat) {
        self.scale = scale
        let corkWidth = Self.width * 1.02
        cork = SKSpriteNode(texture: Self.corkTexture, size: CGSize(width: corkWidth, height: corkWidth * 0.66))
        super.init()
        setScale(scale)
        addChild(LabStyle.glass(front: false, scale: scale))

        let mask = SKShapeNode(path: Self.outline(inset: 2, closed: true))
        mask.fillColor = .white
        mask.strokeColor = .clear
        let crop = SKCropNode()
        crop.maskNode = mask
        crop.addChild(liquid)
        crop.zPosition = 1
        addChild(crop)

        cork.position = corkHome
        cork.zPosition = 1.5
        cork.isHidden = true
        addChild(cork)

        let front = LabStyle.glass(front: true, scale: scale)
        front.zPosition = 2
        addChild(front)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// A third of the cork sits inside the mouth.
    private var corkHome: CGPoint {
        CGPoint(x: 0, y: Self.height + cork.size.height * 0.22)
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
            let tint = LabStyle.color(color)
            let layer = SKSpriteNode(color: tint, size: CGSize(width: span, height: depth))
            layer.anchorPoint = CGPoint(x: 0.5, y: 0)
            layer.position = CGPoint(x: 0, y: level)
            liquid.addChild(layer)
            if index > 0 {
                let seam = SKSpriteNode(color: LabStyle.shade(tint, by: 0.3), size: CGSize(width: span, height: 1.5))
                seam.position = CGPoint(x: 0, y: level)
                liquid.addChild(seam)
            }
            level += depth
        }
        if let top = tube.last {
            let surface = SKSpriteNode(color: LabStyle.tint(LabStyle.color(top), by: 0.45),
                                       size: CGSize(width: span, height: 4))
            surface.anchorPoint = CGPoint(x: 0.5, y: 1)
            surface.position = CGPoint(x: 0, y: level)
            liquid.addChild(surface)
        }
        let isCorked = LabRules.isComplete(tube) && fraction == 1
        if isCorked, cork.isHidden {
            seal()
        }
        cork.isHidden = !isCorked
    }

    /// The cork drops in and squashes home.
    private func seal() {
        cork.removeAllActions()
        cork.position = corkHome
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        cork.position.y += 18
        cork.setScale(1)
        let drop = SKAction.move(to: corkHome, duration: 0.12)
        drop.timingMode = .easeIn
        cork.run(.sequence([drop, .scaleX(to: 1.12, y: 0.86, duration: 0.06), .scale(to: 1, duration: 0.08)]))
    }

    /// Where to stand and how far to tip to pour into `target`: mouth just
    /// over its mouth, tipped toward it from this tube's own side — or from
    /// the other side when this one would swing the tube off a screen
    /// `width` wide, as it would pouring into a tube near the edge.
    func pourPose(into target: LabTubeNode, within width: CGFloat)
        -> (position: CGPoint, angle: CGFloat, mouth: CGPoint) {
        let tall = Self.height * scale
        var side: CGFloat = target.home.x >= home.x ? 1 : -1
        let reach = (6 + Self.width / 2) * scale + tall * sin(Self.pourTilt)
        if !(0...width).contains(target.home.x - side * reach) {
            side = -side
        }
        let mouth = CGPoint(x: target.home.x - side * 6 * scale, y: target.home.y + (Self.height + 16) * target.scale)
        let position = CGPoint(x: mouth.x - side * tall * sin(Self.pourTilt),
                               y: mouth.y - tall * cos(Self.pourTilt))
        return (position, -side * Self.pourTilt, mouth)
    }

    /// Scene height of the potion's surface, standing at home, `layers` deep.
    func surface(layers: CGFloat) -> CGFloat {
        home.y + (layers > 0 ? (Self.bottomPad + layers * Self.layerHeight) * scale : 0)
    }

    /// The top of the glass, standing at home.
    var mouthY: CGFloat {
        home.y + Self.height * scale
    }

    /// Picked up: the tube rises clear of its row.
    func lift(_ isUp: Bool) {
        let target = isUp ? CGPoint(x: home.x, y: home.y + Self.lift * scale) : home
        let move = SKAction.move(to: target, duration: 0.12)
        move.timingMode = .easeOut
        run(move, withKey: "lift")
    }

    /// A refused tap: a quick no-shake.
    func shake() {
        let step = 5 * scale
        run(.sequence([.moveBy(x: -step, y: 0, duration: 0.04), .moveBy(x: step * 2, y: 0, duration: 0.08),
                       .moveBy(x: -step, y: 0, duration: 0.04)]), withKey: "shake")
    }

    /// A cleared level: a hop, `delay` into the cheer.
    func hop(after delay: TimeInterval) {
        let up = SKAction.moveBy(x: 0, y: 16 * scale, duration: 0.14)
        up.timingMode = .easeOut
        let down = up.reversed()
        down.timingMode = .easeIn
        run(.sequence([.wait(forDuration: delay), up, down]), withKey: "hop")
    }

    /// The glass, open at the top: straight sides into a round end.
    static func outline(inset: CGFloat, closed: Bool) -> CGPath {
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

/// Palette, glass, rack and HUD pieces for the science-class puzzle.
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
    static let plate = GameID.lab.plateColor

    static func color(_ index: Int) -> UIColor {
        palette[index]
    }

    static func shade(_ color: UIColor, by amount: CGFloat) -> UIColor {
        mix(color, Chrome.ink, amount)
    }

    static func tint(_ color: UIColor, by amount: CGFloat) -> UIColor {
        mix(color, .white, amount)
    }

    private static func mix(_ color: UIColor, _ other: UIColor, _ amount: CGFloat) -> UIColor {
        var (r1, g1, b1, a1, r2, g2, b2, a2) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0),
                                                CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        color.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * amount, green: g1 + (g2 - g1) * amount,
                       blue: b1 + (b2 - b1) * amount, alpha: a1)
    }

    private static var glassCache: [String: SKTexture] = [:]

    /// The glass, in the tube's own units, rendered at the pixels it covers
    /// once the tube is scaled. The back is the faint tint behind the potion;
    /// the front goes over it: a pale wall band hiding the mask's hard edge,
    /// a highlight streak down the left, shade down the right, a glint in the
    /// round end, the dark outline the sprites share and the rim of the mouth.
    static func glass(front: Bool, scale: CGFloat) -> SKSpriteNode {
        let width = LabTubeNode.width
        let height = LabTubeNode.height
        let pad: CGFloat = 8
        let size = CGSize(width: width + pad * 2, height: height + pad * 2)
        let key = "\(front)-\(scale)"
        let texture = glassCache[key] ?? {
            let format = UIGraphicsImageRendererFormat()
            format.scale = UIScreen.main.scale * scale
            let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                let cg = context.cgContext
                cg.translateBy(x: pad + width / 2, y: height + pad)
                cg.scaleBy(x: 1, y: -1)
                if front {
                    drawFront(cg)
                } else {
                    cg.addPath(LabTubeNode.outline(inset: 1.5, closed: true))
                    cg.setFillColor(UIColor(red: 0.85, green: 1, blue: 0.97, alpha: 0.16).cgColor)
                    cg.fillPath()
                }
            }
            let made = SKTexture(image: image)
            glassCache[key] = made
            return made
        }()
        let sprite = SKSpriteNode(texture: texture, size: size)
        sprite.anchorPoint = CGPoint(x: 0.5, y: pad / size.height)
        return sprite
    }

    private static func drawFront(_ cg: CGContext) {
        let radius = LabTubeNode.width / 2
        let height = LabTubeNode.height
        cg.saveGState()
        cg.addPath(LabTubeNode.outline(inset: 1.5, closed: true))
        cg.clip()
        let shade = [Chrome.ink.withAlphaComponent(0).cgColor, Chrome.ink.withAlphaComponent(0.28).cgColor]
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: shade as CFArray,
                                     locations: [0, 1]) {
            cg.drawLinearGradient(gradient, start: CGPoint(x: radius - 13, y: 0), end: CGPoint(x: radius, y: 0),
                                  options: [])
        }
        cg.setFillColor(UIColor(white: 1, alpha: 0.18).cgColor)
        cg.addPath(CGPath(roundedRect: CGRect(x: -radius + 4, y: radius - 4, width: 11, height: height - radius - 6),
                          cornerWidth: 5.5, cornerHeight: 5.5, transform: nil))
        cg.fillPath()
        cg.setFillColor(UIColor(white: 1, alpha: 0.7).cgColor)
        cg.addPath(CGPath(roundedRect: CGRect(x: -radius + 6, y: radius, width: 4, height: height - radius - 14),
                          cornerWidth: 2, cornerHeight: 2, transform: nil))
        cg.fillPath()
        cg.setFillColor(UIColor(white: 1, alpha: 0.8).cgColor)
        cg.fillEllipse(in: CGRect(x: -radius + 6, y: height - 11, width: 4, height: 4))
        cg.restoreGState()

        cg.setLineCap(.round)
        cg.setStrokeColor(UIColor(white: 1, alpha: 0.55).cgColor)
        cg.setLineWidth(2.6)
        cg.addPath(LabTubeNode.outline(inset: 2.8, closed: false))
        cg.strokePath()
        cg.setStrokeColor(UIColor(white: 1, alpha: 0.75).cgColor)
        cg.setLineWidth(2.5)
        cg.addArc(center: CGPoint(x: 0, y: radius), radius: radius - 7, startAngle: -0.35 * .pi,
                  endAngle: -0.12 * .pi, clockwise: false)
        cg.strokePath()

        cg.setStrokeColor(Chrome.ink.cgColor)
        cg.setLineWidth(Chrome.outline)
        cg.setLineJoin(.round)
        cg.addPath(LabTubeNode.outline(inset: 0, closed: false))
        cg.strokePath()
        let rim = CGRect(x: -radius - 3.5, y: height - 3.5, width: radius * 2 + 7, height: 7)
        cg.setFillColor(UIColor(red: 0.88, green: 0.98, blue: 0.97, alpha: 1).cgColor)
        cg.addPath(CGPath(roundedRect: rim, cornerWidth: 3.5, cornerHeight: 3.5, transform: nil))
        cg.drawPath(using: .fillStroke)
    }
}
