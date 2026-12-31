import SpriteKit

/// A creature (or junk) swimming in the water.
final class FishNode: SKSpriteNode {
    var species = FishingRules.species[0]
    var direction: CGFloat = 1
    var hooked = false
    private lazy var usualSize = size

    /// Through the size, not the scale: that one faces and breathes the fish.
    func grow(to scale: CGFloat) {
        size = CGSize(width: usualSize.width * scale, height: usualSize.height * scale)
    }
}

/// What the hook is currently doing.
enum HookState {
    case idle
    case casting(target: CGPoint)
    case waiting
    case reeling
}

/// Sprites and drawn pieces of the fishing scene: one picture per species,
/// the boat, rod and hook, the waterline and the life in the water.
enum FishingStyle {
    static let fisher = SKTexture(imageNamed: "player_stand")
    static let boat = SKTexture(imageNamed: "fishing_boat")
    static let rod = SKTexture(imageNamed: "fishing_rod")
    static let hook = SKTexture(imageNamed: "fishing_hook")
    static let plate = GameID.fishing.plateColor
    static let fisherSize = CGSize(width: 54, height: 71)
    static let boatWidth: CGFloat = 184

    private static var textures: [String: SKTexture] = [:]

    static func texture(for species: FishingRules.FishSpecies) -> SKTexture {
        if let cached = textures[species.sprite] { return cached }
        let made = SKTexture(imageNamed: species.sprite)
        textures[species.sprite] = made
        return made
    }

    /// Display size inside a `side` box, keeping the picture's own shape.
    static func size(of texture: SKTexture, side: CGFloat) -> CGSize {
        let pixels = texture.size()
        let scale = side / max(1, max(pixels.width, pixels.height * 1.25))
        return CGSize(width: pixels.width * scale, height: pixels.height * scale)
    }

    static func makeNode(for species: FishingRules.FishSpecies, direction: CGFloat) -> FishNode {
        let texture = texture(for: species)
        // Higher value = bigger creature, an instant read of what's worth chasing.
        let side: CGFloat = species.isJunk ? 34 : 56 * (0.7 + CGFloat(min(species.points, 120)) / 120 * 0.6)
        let node = FishNode(texture: texture, color: .clear, size: size(of: texture, side: side))
        node.species = species
        node.direction = direction
        node.zPosition = 1
        // Sprites face right; flip horizontally when swimming left.
        if direction < 0 {
            node.xScale = -1
        }
        if !UIAccessibility.isReduceMotionEnabled {
            let beat = 0.9 - min(0.5, species.swimSpeed / 220)
            let sway = SKAction.sequence([.rotate(toAngle: 0.06, duration: beat / 2),
                                          .rotate(toAngle: -0.06, duration: beat / 2)])
            let breathe = SKAction.sequence([.scaleY(to: 0.93, duration: beat / 2), .scaleY(to: 1, duration: beat / 2)])
            sway.timingMode = .easeInEaseOut
            breathe.timingMode = .easeInEaseOut
            node.run(.repeatForever(.group([sway, breathe])), withKey: "swim")
        }
        return node
    }

    /// The water's surface across the screen: a cel-shaded wave band with the
    /// sprites' dark outline. `front` is the lower half that laps over the boat.
    static func surface(width: CGFloat, front: Bool) -> SKNode {
        let period: CGFloat = 46
        let span = width + period * 2
        let height: CGFloat = front ? 20 : 30
        let image = UIGraphicsImageRenderer(size: CGSize(width: span, height: height + 6)).image { context in
            let cg = context.cgContext
            let top: CGFloat = 4
            let crest = wave(span: span, period: period, top: top)
            let body = UIBezierPath(cgPath: crest.cgPath)
            body.addLine(to: CGPoint(x: span, y: height + 6))
            body.addLine(to: CGPoint(x: 0, y: height + 6))
            body.close()
            let fill = front ? UIColor(red: 0.22, green: 0.66, blue: 0.84, alpha: 0.92)
                             : UIColor(red: 0.36, green: 0.78, blue: 0.9, alpha: 1)
            cg.saveGState()
            cg.addPath(body.cgPath)
            cg.clip()
            let colors = [fill.cgColor, fill.withAlphaComponent(0).cgColor] as CFArray
            if let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.35, 1]) {
                cg.drawLinearGradient(fade, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: height + 6),
                                      options: [])
            }
            cg.restoreGState()
            cg.setStrokeColor(UIColor(white: 1, alpha: 0.75).cgColor)
            cg.setLineWidth(2)
            var dash: CGFloat = 8
            while dash < span {
                cg.move(to: CGPoint(x: dash, y: top + 8))
                cg.addLine(to: CGPoint(x: dash + 12, y: top + 8))
                dash += period
            }
            cg.strokePath()
            cg.setStrokeColor(Chrome.ink.cgColor)
            cg.setLineWidth(Chrome.outline)
            cg.addPath(crest.cgPath)
            cg.strokePath()
        }
        let band = SKSpriteNode(texture: SKTexture(image: image))
        band.anchorPoint = CGPoint(x: 0, y: 1)
        let holder = SKNode()
        holder.addChild(band)
        if !UIAccessibility.isReduceMotionEnabled {
            let drift = SKAction.sequence([.moveBy(x: front ? -period : period, y: 0, duration: front ? 2.2 : 3.4),
                                           .moveBy(x: front ? period : -period, y: 0, duration: 0)])
            band.position.x = front ? 0 : -period
            band.run(.repeatForever(drift))
        } else {
            band.position.x = -period / 2
        }
        return holder
    }

    private static func wave(span: CGFloat, period: CGFloat, top: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: top + 4))
        var x: CGFloat = 0
        while x < span {
            path.addQuadCurve(to: CGPoint(x: x + period / 2, y: top + 4),
                              controlPoint: CGPoint(x: x + period / 4, y: top - 3))
            path.addQuadCurve(to: CGPoint(x: x + period, y: top + 4),
                              controlPoint: CGPoint(x: x + period * 3 / 4, y: top + 9))
            x += period
        }
        return path
    }

    /// Fish far off in the blue: no hook can reach them, they only give the
    /// water its depth.
    static func distantFish(species: FishingRules.FishSpecies) -> SKSpriteNode {
        let texture = texture(for: species)
        let node = SKSpriteNode(texture: texture, size: size(of: texture, side: 30))
        node.color = UIColor(red: 0.05, green: 0.2, blue: 0.38, alpha: 1)
        node.colorBlendFactor = 0.85
        node.alpha = 0.35
        node.zPosition = -6
        return node
    }

    /// A bubble ring drifting up from the sea floor.
    static let bubble: SKTexture = {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16)).image { context in
            let cg = context.cgContext
            cg.setStrokeColor(UIColor(white: 1, alpha: 0.85).cgColor)
            cg.setLineWidth(2)
            cg.strokeEllipse(in: CGRect(x: 2, y: 2, width: 12, height: 12))
            cg.setFillColor(UIColor(white: 1, alpha: 0.9).cgColor)
            cg.fillEllipse(in: CGRect(x: 5, y: 8, width: 3, height: 3))
        }
        return SKTexture(image: image)
    }()
}
