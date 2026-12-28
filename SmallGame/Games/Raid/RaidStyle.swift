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
        case .copter: (copter, 50, CGSize(width: 16, height: 12))
        case .crane: (crane, 60, CGSize(width: 20, height: 14))
        case .kite: (kite, 70, CGSize(width: 20, height: 24))
        case .balloon: (balloon, 60, CGSize(width: 16, height: 20))
        case .blimp: (blimp, 210, CGSize(width: 95, height: 40))
        }
        let node = RaidToyNode(texture: texture, size: CGSize(width: side, height: side))
        node.kind = kind
        node.body = body
        node.zPosition = 3
        node.addChild(groundShadow(texture, side: side, height: kind == .blimp ? 2 : 1))
        return node
    }

    /// The toy's own silhouette dropped on the paddies below and behind it,
    /// so it reads as flying: further off and fainter the higher it is.
    static func groundShadow(_ texture: SKTexture, side: CGFloat, height: CGFloat = 1) -> SKSpriteNode {
        let shadow = SKSpriteNode(texture: texture, size: CGSize(width: side * 0.8, height: side * 0.8))
        shadow.color = Chrome.ink
        shadow.colorBlendFactor = 1
        shadow.alpha = 0.32
        shadow.position = CGPoint(x: side * 0.2 * height, y: -side * 0.32 * height)
        shadow.zPosition = -2.5
        shadow.name = "groundShadow"
        return shadow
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

    /// "Lv3", or "MAX" at the top level: the HUD and the power-up text agree.
    static func level(_ power: Int) -> String {
        power == RaidRules.maxPower ? "MAX" : "Lv\(power)"
    }

    /// "Water Gun Lv2" in the gun's color, rising from just above the plane.
    /// Naming the gun is what tells a new player the P's color picks the
    /// weapon; the dark outline keeps the red BB gun's name off the red plane.
    static func gunText(_ loadout: RaidRules.Loadout, above plane: CGPoint) -> SKNode {
        let tag = Chrome.label("\(name(of: loadout.gun)) \(level(loadout.power))", font: Chrome.textFont(size: 18),
                               color: color(of: loadout.gun))
        tag.position = CGPoint(x: plane.x, y: plane.y + 52)
        tag.zPosition = 25
        // Held a beat longer than the score pops: a name takes longer to read.
        tag.run(.sequence([.group([.moveBy(x: 0, y: 30, duration: 1.2),
                                   .sequence([.wait(forDuration: 0.6), .fadeOut(withDuration: 0.6)])]),
                           .removeFromParent()]))
        return tag
    }

    /// "×1.8" or "+500" rising off whatever earned it.
    static func floatingText(_ text: String, at position: CGPoint,
                             color: UIColor = UIColor(red: 1, green: 0.86, blue: 0.3, alpha: 1)) -> SKNode {
        let label = Chrome.label(text, font: Chrome.numberFont(size: 18), color: color)
        label.position = position
        label.zPosition = 25
        label.run(.sequence([.group([.moveBy(x: 0, y: 36, duration: 0.8),
                                    .sequence([.wait(forDuration: 0.4), .fadeOut(withDuration: 0.4)])]),
                             .removeFromParent()]))
        return label
    }

    /// Center-screen announcement (opening hint, boss warning, next round),
    /// scaled down to fit when the words run long.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval,
                       fill: UIColor = GameID.raid.plateColor) -> SKNode {
        let banner = Chrome.banner(text, fill: fill, at: .zero, duration: duration)
        let holder = SKNode()
        holder.addChild(banner)
        holder.position = position
        holder.zPosition = 20
        holder.setScale(min(1, 370 / max(1, banner.frame.width)))
        holder.run(.sequence([.wait(forDuration: duration + 0.5), .removeFromParent()]))
        return holder
    }

    /// Paper scraps, bamboo splinters or rubber bits thrown off a downed toy.
    static func debris(of kind: RaidRules.Toy, at position: CGPoint) -> [SKNode] {
        let colors = scrapColors(kind)
        let count = kind == .blimp ? 14 : 7
        return (0..<count).map { index in
            let piece = SKSpriteNode(texture: scrap(colors[index % colors.count]),
                                     size: CGSize(width: 9, height: 7))
            piece.position = position
            piece.zPosition = 7
            piece.zRotation = CGFloat.random(in: 0...(2 * .pi))
            let angle = CGFloat(index) / CGFloat(count) * 2 * .pi + CGFloat.random(in: -0.3...0.3)
            let reach = CGFloat.random(in: 26...48) * (kind == .blimp ? 2.2 : 1)
            if UIAccessibility.isReduceMotionEnabled {
                piece.position = CGPoint(x: position.x + cos(angle) * reach * 0.5,
                                         y: position.y + sin(angle) * reach * 0.5)
                piece.run(.sequence([.wait(forDuration: 0.3), .fadeOut(withDuration: 0.2), .removeFromParent()]))
            } else {
                let fly = SKAction.group([.moveBy(x: cos(angle) * reach, y: sin(angle) * reach - 14, duration: 0.55),
                                          .rotate(byAngle: CGFloat.random(in: -6...6), duration: 0.55),
                                          .sequence([.wait(forDuration: 0.3), .fadeOut(withDuration: 0.25)])])
                fly.timingMode = .easeOut
                piece.run(.sequence([fly, .removeFromParent()]))
            }
            return piece
        }
    }

    private static func scrapColors(_ kind: RaidRules.Toy) -> [UIColor] {
        let red = UIColor(red: 0.92, green: 0.22, blue: 0.2, alpha: 1)
        return switch kind {
        case .copter: [UIColor(red: 0.86, green: 0.7, blue: 0.45, alpha: 1), red]
        case .crane: [red, UIColor(red: 1, green: 0.55, blue: 0.5, alpha: 1)]
        case .kite: [red, UIColor(red: 1, green: 0.82, blue: 0.2, alpha: 1),
                     UIColor(red: 0.25, green: 0.5, blue: 0.95, alpha: 1)]
        case .balloon: [UIColor(red: 1, green: 0.84, blue: 0.2, alpha: 1),
                        UIColor(red: 0.7, green: 0.5, blue: 0.3, alpha: 1)]
        case .blimp: [UIColor(white: 0.75, alpha: 1), red]
        }
    }

    /// A burst and the pieces it throws: a downed toy, or the plane.
    static func wreck(of kind: RaidRules.Toy, at position: CGPoint, scale: CGFloat) -> [SKNode] {
        [boom(at: position, scale: scale)] + debris(of: kind, at: position)
    }

    private static var scraps: [UIColor: SKTexture] = [:]

    private static func scrap(_ fill: UIColor) -> SKTexture {
        if let made = scraps[fill] { return made }
        let made = render(CGSize(width: 9, height: 7)) { context in
            context.move(to: CGPoint(x: 1, y: 1))
            context.addLine(to: CGPoint(x: 8, y: 2))
            context.addLine(to: CGPoint(x: 5.5, y: 6))
            context.closePath()
            context.setFillColor(fill.cgColor)
            context.setStrokeColor(Chrome.ink.cgColor)
            context.setLineWidth(1.2)
            context.setLineJoin(.round)
            context.drawPath(using: .fillStroke)
        }
        scraps[fill] = made
        return made
    }

    // MARK: - Drawn textures

    /// A BB pellet streaking ahead: long and yellow, so it never reads as
    /// enemy fire, which is round and magenta.
    private static let pellet = render(CGSize(width: 6, height: 16)) { context in
        let rect = CGRect(x: 0.75, y: 0.75, width: 4.5, height: 14.5)
        let path = CGPath(roundedRect: rect, cornerWidth: 2.25, cornerHeight: 2.25, transform: nil)
        context.setFillColor(UIColor(red: 1, green: 0.8, blue: 0.2, alpha: 1).cgColor)
        context.addPath(path)
        context.fillPath()
        context.setFillColor(UIColor.white.cgColor)
        context.fill(CGRect(x: 2.2, y: 3, width: 1.6, height: 7))
        context.setStrokeColor(Chrome.ink.cgColor)
        context.setLineWidth(1.5)
        context.addPath(path)
        context.strokePath()
    }

    /// Enemy fire: magenta, a color nothing friendly uses.
    private static let bullet = dot(diameter: 12, rim: UIColor(red: 1, green: 0.2, blue: 0.65, alpha: 1))
    private static let powerRed = capsule(color(of: .spread))
    private static let powerBlue = capsule(color(of: .jet))
    private static let powerGreen = capsule(color(of: .homing))

    /// A folded paper dart, nose up, its fold in its gun's green.
    private static let dart = render(CGSize(width: 12, height: 16)) { context in
        context.move(to: CGPoint(x: 6, y: 1))
        context.addLine(to: CGPoint(x: 11, y: 15))
        context.addLine(to: CGPoint(x: 6, y: 12))
        context.addLine(to: CGPoint(x: 1, y: 15))
        context.closePath()
        context.setFillColor(UIColor.white.cgColor)
        context.setStrokeColor(Chrome.ink.cgColor)
        context.setLineWidth(1.5)
        context.setLineJoin(.round)
        context.drawPath(using: .fillStroke)
        context.setStrokeColor(color(of: .homing).cgColor)
        context.setLineWidth(1.5)
        context.move(to: CGPoint(x: 6, y: 3))
        context.addLine(to: CGPoint(x: 6, y: 11))
        context.strokePath()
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

    /// A round shot: white core in a colored rim, outlined like the sprites,
    /// readable on any backdrop.
    private static func dot(diameter: CGFloat, rim: UIColor) -> SKTexture {
        render(CGSize(width: diameter, height: diameter)) { context in
            let rect = CGRect(x: 0, y: 0, width: diameter, height: diameter).insetBy(dx: 0.75, dy: 0.75)
            context.setFillColor(rim.cgColor)
            context.fillEllipse(in: rect)
            context.setFillColor(UIColor.white.cgColor)
            context.fillEllipse(in: rect.insetBy(dx: diameter * 0.26, dy: diameter * 0.26))
            context.setStrokeColor(Chrome.ink.cgColor)
            context.setLineWidth(1.5)
            context.strokeEllipse(in: rect)
        }
    }

    /// The power-up: a glossy toy capsule in a gun's color with a "P" on it,
    /// outlined and shaded like the sticker HUD.
    private static func capsule(_ fill: UIColor) -> SKTexture {
        render(CGSize(width: 30, height: 30)) { context in
            let rect = CGRect(x: 2, y: 2, width: 26, height: 26)
            context.setFillColor(fill.cgColor)
            context.fillEllipse(in: rect)
            context.saveGState()
            context.addEllipse(in: rect)
            context.clip()
            context.setFillColor(UIColor(white: 0, alpha: 0.18).cgColor)
            context.fill(CGRect(x: 0, y: 17, width: 30, height: 13))
            context.setFillColor(UIColor(white: 1, alpha: 0.35).cgColor)
            context.fillEllipse(in: CGRect(x: 7, y: 4.5, width: 10, height: 6))
            context.restoreGState()
            context.setStrokeColor(Chrome.ink.cgColor)
            context.setLineWidth(2.5)
            context.strokeEllipse(in: rect)
            let letter = NSAttributedString(string: "P", attributes: [
                .font: Chrome.numberFont(size: 17), .foregroundColor: UIColor.white,
                .strokeColor: Chrome.ink, .strokeWidth: -100 * Chrome.outline / 2 / 17
            ])
            let size = letter.size()
            letter.draw(at: CGPoint(x: 15 - size.width / 2, y: 15.5 - size.height / 2))
        }
    }

    private static func render(_ size: CGSize, draw: (CGContext) -> Void) -> SKTexture {
        SKTexture(image: UIGraphicsImageRenderer(size: size).image { draw($0.cgContext) })
    }
}
