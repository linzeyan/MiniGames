import SpriteKit
import UIKit

/// Textures and node factories for the toy dogfight. Shots are drawn in code:
/// they need exact sizes and colors to read against the paddies, not art.
enum RaidStyle {
    static let plane = SKTexture(imageNamed: "toy_plane")
    static let firecracker = SKTexture(imageNamed: "def_firecracker")
    private static let coin = SKTexture(imageNamed: "item_coin")
    private static let copter = SKTexture(imageNamed: "toy_copter")
    private static let crane = SKTexture(imageNamed: "toy_crane")
    private static let kite = SKTexture(imageNamed: "toy_kite")
    private static let balloon = SKTexture(imageNamed: "toy_balloon")
    private static let blimp = SKTexture(imageNamed: "toy_blimp")

    /// Each gun's color, shared by its shots, its power-up and the HUD.
    static func color(of gun: RaidRules.Gun) -> UIColor {
        switch gun {
        case .spread: UIColor(red: 1, green: 0.42, blue: 0.3, alpha: 1)
        case .jet: UIColor(red: 0.3, green: 0.65, blue: 1, alpha: 1)
        case .homing: UIColor(red: 0.35, green: 0.85, blue: 0.4, alpha: 1)
        }
    }

    /// Shown with the level when a power-up is caught, so a color change says
    /// which gun it brought.
    static func name(of gun: RaidRules.Gun) -> String {
        switch gun {
        case .spread: String(localized: "raid.gun.spread")
        case .jet: String(localized: "raid.gun.jet")
        case .homing: String(localized: "raid.gun.homing")
        }
    }

    static func makeToy(_ kind: RaidRules.Toy) -> RaidToyNode {
        let (texture, side, body): (SKTexture, CGFloat, CGSize) = switch kind {
        case .copter: (copter, 40, CGSize(width: 16, height: 12))
        case .crane: (crane, 48, CGSize(width: 20, height: 14))
        case .kite: (kite, 56, CGSize(width: 20, height: 24))
        case .balloon: (balloon, 48, CGSize(width: 16, height: 20))
        case .blimp: (blimp, 210, CGSize(width: 95, height: 40))
        }
        let node = RaidToyNode(texture: texture, size: CGSize(width: side, height: side))
        node.kind = kind
        node.body = body
        node.zPosition = 3
        return node
    }

    static func makePellet(at position: CGPoint, angle: CGFloat) -> RaidShotNode {
        let node = RaidShotNode(texture: pellet, size: CGSize(width: 6, height: 16))
        node.position = position
        node.velocity = CGVector(dx: sin(angle) * RaidRules.pelletSpeed, dy: cos(angle) * RaidRules.pelletSpeed)
        node.zRotation = -angle
        node.damage = RaidRules.pelletDamage
        node.zPosition = 4
        return node
    }

    static func makeDart(at position: CGPoint, heading: CGFloat) -> RaidShotNode {
        let node = RaidShotNode(texture: dart, size: CGSize(width: 12, height: 16))
        node.position = position
        node.velocity = CGVector(dx: cos(heading) * RaidRules.dartSpeed, dy: sin(heading) * RaidRules.dartSpeed)
        node.zRotation = heading - .pi / 2
        node.damage = RaidRules.dartDamage
        node.isHoming = true
        node.zPosition = 4
        return node
    }

    static func makeBullet(at position: CGPoint, velocity: CGVector) -> RaidBulletNode {
        let node = RaidBulletNode(texture: bullet, size: CGSize(width: 12, height: 12))
        node.position = position
        node.velocity = velocity
        // Above the plane: an enemy bullet must never hide behind anything.
        node.zPosition = 6
        return node
    }

    /// The water jet, anchored at the plane's nose; the scene sets its size.
    static func makeJet() -> SKSpriteNode {
        let node = SKSpriteNode(texture: jet)
        node.anchorPoint = CGPoint(x: 0.5, y: 0)
        node.zPosition = 4
        node.isHidden = true
        return node
    }

    static func makeItem(_ item: RaidRules.Item, at position: CGPoint) -> RaidItemNode {
        let texture = switch item {
        case .power: power(.spread)
        case .bomb: firecracker
        case .coin: coin
        }
        let node = RaidItemNode(texture: texture, size: CGSize(width: 30, height: 30))
        node.item = item
        node.position = position
        node.zPosition = 2
        return node
    }

    static func power(_ gun: RaidRules.Gun) -> SKTexture {
        switch gun {
        case .spread: powerRed
        case .jet: powerBlue
        case .homing: powerGreen
        }
    }

    /// The plane's real hitbox, shown so the player knows what to dodge with.
    static func hitboxDot() -> SKShapeNode {
        let dot = SKShapeNode(circleOfRadius: 3.5)
        dot.fillColor = .white
        dot.strokeColor = UIColor(red: 1, green: 0.3, blue: 0.4, alpha: 1)
        dot.lineWidth = 1.5
        dot.glowWidth = 2
        dot.zPosition = 1
        return dot
    }

    /// A burst that swells and fades, optionally after `delay` (bomb chains).
    static func boom(at position: CGPoint, scale: CGFloat, delay: TimeInterval = 0) -> SKSpriteNode {
        let node = SKSpriteNode(texture: burst, size: CGSize(width: 64, height: 64))
        node.position = position
        node.zPosition = 7
        node.setScale(0.3 * scale)
        node.alpha = 0
        node.run(.sequence([.wait(forDuration: delay), .fadeIn(withDuration: 0),
                            .group([.scale(to: 1.2 * scale, duration: 0.3), .fadeOut(withDuration: 0.35)]),
                            .removeFromParent()]))
        return node
    }

    /// A ripple of bursts at random spots in `area`, `gap` apart: a bomb, a downed blimp.
    static func booms(in area: CGRect, count: Int, gap: TimeInterval) -> [SKNode] {
        (0..<count).map { index in
            let spot = CGPoint(x: CGFloat.random(in: area.minX...area.maxX),
                               y: CGFloat.random(in: area.minY...area.maxY))
            return boom(at: spot, scale: 2, delay: gap * Double(index))
        }
    }

    /// The bomb going off: a white flash over everything.
    static func flash(size: CGSize) -> SKSpriteNode {
        let node = SKSpriteNode(color: .white, size: size)
        node.position = CGPoint(x: size.width / 2, y: size.height / 2)
        node.zPosition = 30
        node.alpha = 0.8
        node.run(.sequence([.fadeOut(withDuration: 0.45), .removeFromParent()]))
        return node
    }

    static func pill(_ rect: CGRect, cornerRadius: CGFloat? = nil) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: cornerRadius ?? rect.height / 2)
        pill.fillColor = UIColor(white: 0, alpha: 0.35)
        pill.strokeColor = .clear
        pill.zPosition = 10
        return pill
    }

    /// "Lv3", or "MAX" at the top level: the HUD and the power-up text agree.
    static func level(_ power: Int) -> String {
        power == RaidRules.maxPower ? "MAX" : "Lv\(power)"
    }

    /// "Water Gun Lv2" in the gun's color, rising from just above the plane.
    /// Naming the gun is what tells a new player the P's color picks the
    /// weapon. It sits on a pill clear of the sprite: bare text started on the
    /// plane, and the red BB gun's name vanished into the red fuselage.
    static func gunText(_ loadout: RaidRules.Loadout, above plane: CGPoint) -> SKNode {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = "\(name(of: loadout.gun)) \(level(loadout.power))"
        label.fontSize = 15
        label.fontColor = color(of: loadout.gun)
        label.verticalAlignmentMode = .center
        let width = label.frame.width + 20
        let tag = pill(CGRect(x: -width / 2, y: -13, width: width, height: 26))
        tag.addChild(label)
        tag.position = CGPoint(x: plane.x, y: plane.y + 44)
        tag.zPosition = 25
        // Held a beat longer than the score pops: a name takes longer to read.
        tag.run(.sequence([.group([.moveBy(x: 0, y: 30, duration: 1.2),
                                   .sequence([.wait(forDuration: 0.6), .fadeOut(withDuration: 0.6)])]),
                           .removeFromParent()]))
        return tag
    }

    /// "×1.8" or "+500" rising off whatever earned it.
    static func floatingText(_ text: String, at position: CGPoint, color: UIColor = .systemYellow) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = text
        label.fontSize = 16
        label.fontColor = color
        label.position = position
        label.zPosition = 25
        label.run(.sequence([.group([.moveBy(x: 0, y: 36, duration: 0.8), .fadeOut(withDuration: 0.8)]),
                             .removeFromParent()]))
        return label
    }

    /// Center-screen announcement (opening hint, boss warning, next round) on a pill.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval,
                       color: UIColor = .white) -> SKNode {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = text
        label.fontSize = 17
        label.fontColor = color
        label.verticalAlignmentMode = .center
        let width = label.frame.width + 32
        let banner = pill(CGRect(x: -width / 2, y: -20, width: width, height: 40))
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 20
        banner.run(.sequence([.wait(forDuration: duration), .fadeOut(withDuration: 0.3), .removeFromParent()]))
        return banner
    }

    // MARK: - Drawn textures

    /// A BB pellet streaking ahead: long and yellow, so it never reads as
    /// enemy fire, which is round and magenta.
    private static let pellet = render(CGSize(width: 6, height: 16)) { context in
        let rect = CGRect(x: 0, y: 0, width: 6, height: 16)
        context.setFillColor(UIColor(red: 1, green: 0.8, blue: 0.2, alpha: 1).cgColor)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: 3, cornerHeight: 3, transform: nil))
        context.fillPath()
        context.setFillColor(UIColor.white.cgColor)
        context.addPath(CGPath(roundedRect: rect.insetBy(dx: 1.5, dy: 3), cornerWidth: 1.5, cornerHeight: 1.5,
                               transform: nil))
        context.fillPath()
    }

    /// Enemy fire: magenta, a color nothing friendly uses.
    private static let bullet = dot(diameter: 12, rim: UIColor(red: 1, green: 0.2, blue: 0.65, alpha: 1))
    private static let powerRed = capsule(color(of: .spread))
    private static let powerBlue = capsule(color(of: .jet))
    private static let powerGreen = capsule(color(of: .homing))

    /// A folded paper dart, nose up, edged in its gun's green.
    private static let dart = render(CGSize(width: 12, height: 16)) { context in
        context.move(to: CGPoint(x: 6, y: 1))
        context.addLine(to: CGPoint(x: 11, y: 15))
        context.addLine(to: CGPoint(x: 6, y: 12))
        context.addLine(to: CGPoint(x: 1, y: 15))
        context.closePath()
        context.setFillColor(UIColor.white.cgColor)
        context.setStrokeColor(color(of: .homing).cgColor)
        context.setLineWidth(1.5)
        context.drawPath(using: .fillStroke)
    }

    /// Water across the jet: clear at the edges, white in the middle.
    private static let jet = render(CGSize(width: 24, height: 4)) { context in
        let blue = color(of: .jet)
        let colors = [blue.withAlphaComponent(0), blue.withAlphaComponent(0.85), UIColor.white,
                      blue.withAlphaComponent(0.85), blue.withAlphaComponent(0)].map(\.cgColor)
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray,
                                        locations: [0, 0.3, 0.5, 0.7, 1]) else { return }
        context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 24, y: 0), options: [])
    }

    private static let burst = render(CGSize(width: 64, height: 64)) { context in
        let colors = [UIColor.white, UIColor(red: 1, green: 0.8, blue: 0.3, alpha: 1),
                      UIColor(red: 1, green: 0.4, blue: 0.1, alpha: 0)].map(\.cgColor)
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray,
                                        locations: [0, 0.35, 1]) else { return }
        let center = CGPoint(x: 32, y: 32)
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                   endCenter: center, endRadius: 32, options: [])
    }

    /// A round shot: white core in a colored rim, readable on any backdrop.
    private static func dot(diameter: CGFloat, rim: UIColor) -> SKTexture {
        render(CGSize(width: diameter, height: diameter)) { context in
            let rect = CGRect(x: 0, y: 0, width: diameter, height: diameter)
            context.setFillColor(rim.cgColor)
            context.fillEllipse(in: rect)
            context.setFillColor(UIColor.white.cgColor)
            context.fillEllipse(in: rect.insetBy(dx: diameter * 0.28, dy: diameter * 0.28))
        }
    }

    /// The power-up: a "P" disc in a gun's color.
    private static func capsule(_ fill: UIColor) -> SKTexture {
        render(CGSize(width: 30, height: 30)) { context in
            let rect = CGRect(x: 2, y: 2, width: 26, height: 26)
            context.setFillColor(fill.cgColor)
            context.fillEllipse(in: rect)
            context.setStrokeColor(UIColor.white.cgColor)
            context.setLineWidth(2.5)
            context.strokeEllipse(in: rect)
            let letter = NSAttributedString(string: "P", attributes: [
                .font: UIFont.systemFont(ofSize: 17, weight: .black),
                .foregroundColor: UIColor.white
            ])
            let size = letter.size()
            letter.draw(at: CGPoint(x: 15 - size.width / 2, y: 15 - size.height / 2))
        }
    }

    private static func render(_ size: CGSize, draw: (CGContext) -> Void) -> SKTexture {
        SKTexture(image: UIGraphicsImageRenderer(size: size).image { draw($0.cgContext) })
    }
}
