import SceneKit
import SpriteKit
import UIKit

/// The corner shop's palette: a dark wooden counter, cream price-tag paper,
/// lamplight amber for what's chosen, and a color of glass for each piece.
enum MarblesStyle {
    static let wood = UIColor(red: 0.36, green: 0.22, blue: 0.13, alpha: 1)
    static let woodLight = UIColor(red: 0.52, green: 0.34, blue: 0.2, alpha: 1)
    static let dimple = UIColor(red: 0.17, green: 0.1, blue: 0.06, alpha: 1)
    static let paper = UIColor(red: 0.96, green: 0.91, blue: 0.8, alpha: 1)
    static let ink = UIColor(red: 0.24, green: 0.15, blue: 0.1, alpha: 1)
    static let amber = UIColor(red: 0.98, green: 0.77, blue: 0.38, alpha: 1)
    static let rim = UIColor(red: 0.62, green: 0.62, blue: 0.64, alpha: 1)
    static let night = UIColor(red: 0.13, green: 0.08, blue: 0.06, alpha: 1)

    static let glass: [UIColor] = [
        UIColor(red: 0.92, green: 0.2, blue: 0.24, alpha: 1),
        UIColor(red: 0.99, green: 0.6, blue: 0.12, alpha: 1),
        UIColor(red: 1, green: 0.86, blue: 0.1, alpha: 1),
        UIColor(red: 0.06, green: 0.58, blue: 0.55, alpha: 1),
        UIColor(red: 0.28, green: 0.78, blue: 0.98, alpha: 1),
        UIColor(red: 0.18, green: 0.44, blue: 0.88, alpha: 1),
        UIColor(red: 0.62, green: 0.32, blue: 0.9, alpha: 1),
        UIColor(red: 1, green: 0.62, blue: 0.76, alpha: 1),
        UIColor(red: 0.22, green: 0.7, blue: 0.34, alpha: 1),
        UIColor(red: 0.66, green: 0.4, blue: 0.2, alpha: 1),
        UIColor(red: 0.96, green: 0.94, blue: 0.87, alpha: 1),
        UIColor(red: 0.88, green: 0.2, blue: 0.56, alpha: 1),
        UIColor(red: 0.68, green: 0.96, blue: 0.32, alpha: 1),
        UIColor(red: 0.6, green: 0.95, blue: 0.8, alpha: 1),
        UIColor(red: 0.78, green: 0.72, blue: 1, alpha: 1)
    ]

    static func color(_ piece: Int, fixed: Bool = false) -> UIColor {
        let base = glass[piece % glass.count]
        return fixed ? mix(base, rim, 0.55) : base
    }

    static func mix(_ first: UIColor, _ second: UIColor, _ amount: CGFloat) -> UIColor {
        var (r1, g1, b1, a1) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        var (r2, g2, b2, a2) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        first.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        second.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * amount, green: g1 + (g2 - g1) * amount,
                       blue: b1 + (b2 - b1) * amount, alpha: 1)
    }

    // MARK: - Flat marbles

    private static var balls: [String: SKTexture] = [:]

    /// A glass marble seen from above: deep at the rim, lit through the
    /// middle, a swirl of white inside and the lamp's glint up-left.
    static func ball(_ piece: Int, fixed: Bool) -> SKTexture {
        let key = "\(piece)-\(fixed)"
        if let texture = balls[key] { return texture }
        let side: CGFloat = 120
        let color = color(piece, fixed: fixed)
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let cg = context.cgContext
            let rect = CGRect(x: 2, y: 2, width: side - 4, height: side - 4)
            cg.addEllipse(in: rect)
            cg.clip()
            let colors = [mix(color, .white, 0.35).cgColor, color.cgColor, mix(color, .black, 0.45).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
                                         locations: [0, 0.55, 1]) {
                cg.drawRadialGradient(gradient, startCenter: CGPoint(x: side * 0.42, y: side * 0.4), startRadius: 0,
                                      endCenter: CGPoint(x: side / 2, y: side / 2), endRadius: side / 2,
                                      options: [.drawsAfterEndLocation])
            }
            if !fixed {
                let swirl = UIBezierPath()
                swirl.move(to: CGPoint(x: side * 0.28, y: side * 0.62))
                swirl.addCurve(to: CGPoint(x: side * 0.74, y: side * 0.5),
                               controlPoint1: CGPoint(x: side * 0.4, y: side * 0.36),
                               controlPoint2: CGPoint(x: side * 0.6, y: side * 0.78))
                UIColor(white: 1, alpha: 0.45).setStroke()
                swirl.lineWidth = side * 0.07
                swirl.lineCapStyle = .round
                swirl.stroke()
            }
            UIColor(white: 1, alpha: fixed ? 0.35 : 0.85).setFill()
            UIBezierPath(ovalIn: CGRect(x: side * 0.24, y: side * 0.17, width: side * 0.26, height: side * 0.17)).fill()
        }
        let texture = SKTexture(image: image)
        balls[key] = texture
        return texture
    }

    /// A piece drawn flat: glue bonds between touching balls, then the balls.
    /// `spots` are ball centers in points; fixed pieces get a gray rim.
    static func piece(_ piece: Int, spots: [CGPoint], diameter: CGFloat, fixed: Bool) -> SKNode {
        let node = SKNode()
        let bonds = CGMutablePath()
        for (index, spot) in spots.enumerated() {
            for other in spots[(index + 1)...] where hypot(other.x - spot.x, other.y - spot.y) < diameter * 1.1 {
                bonds.move(to: spot)
                bonds.addLine(to: other)
            }
        }
        let glue = SKShapeNode(path: bonds)
        glue.strokeColor = mix(color(piece, fixed: fixed), .black, 0.35)
        glue.lineWidth = diameter * 0.34
        glue.lineCap = .round
        node.addChild(glue)
        for spot in spots {
            let ball = SKSpriteNode(texture: Self.ball(piece, fixed: fixed),
                                    size: CGSize(width: diameter * 0.94, height: diameter * 0.94))
            ball.position = spot
            node.addChild(ball)
            if fixed {
                let ring = SKShapeNode(circleOfRadius: diameter * 0.47)
                ring.position = spot
                ring.strokeColor = rim
                ring.lineWidth = 2
                ring.fillColor = .clear
                node.addChild(ring)
            }
        }
        return node
    }

    // MARK: - 3D marbles

    private static var materials: [String: SCNMaterial] = [:]

    static func material(_ piece: Int, fixed: Bool) -> SCNMaterial {
        let key = "\(piece)-\(fixed)"
        if let material = materials[key] { return material }
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.diffuse.contents = color(piece, fixed: fixed)
        material.specular.contents = UIColor(white: 1, alpha: fixed ? 0.25 : 1)
        material.shininess = fixed ? 8 : 90
        material.fresnelExponent = 1.6
        material.reflective.contents = fixed ? UIColor(white: 1, alpha: 0.05) : shopGlow
        material.reflective.intensity = 0.45
        materials[key] = material
        return material
    }

    /// What the glass reflects: the lamp's warm glow above, the dark counter below.
    private static let shopGlow = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 128)).image { context in
        let colors = [UIColor(red: 1, green: 0.93, blue: 0.78, alpha: 1).cgColor,
                      UIColor(red: 0.55, green: 0.42, blue: 0.3, alpha: 1).cgColor,
                      UIColor(red: 0.1, green: 0.06, blue: 0.04, alpha: 1).cgColor] as CFArray
        let space = CGColorSpaceCreateDeviceRGB()
        if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.45, 1]) {
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 128), options: [])
        }
    }

    /// One ball of a piece, with bonds reaching halfway to its neighbors.
    static func ball3D(_ piece: Int, fixed: Bool, toward neighbors: [SIMD3<Float>]) -> SCNNode {
        let sphere = SCNSphere(radius: 0.42)
        sphere.segmentCount = 32
        sphere.firstMaterial = material(piece, fixed: fixed)
        let node = SCNNode(geometry: sphere)
        for offset in neighbors {
            let bond = SCNCylinder(radius: 0.13, height: CGFloat(simd_length(offset) / 2))
            bond.firstMaterial = material(piece, fixed: true)
            let stick = SCNNode(geometry: bond)
            stick.simdPosition = offset / 4
            stick.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: simd_normalize(offset))
            node.addChildNode(stick)
        }
        return node
    }

    /// An empty spot in the pyramid: a small pale bead, so the shape reads
    /// and the spot can be aimed at.
    static func slot3D() -> SCNNode {
        let sphere = SCNSphere(radius: 0.12)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = paper.withAlphaComponent(0.55)
        sphere.firstMaterial = material
        return SCNNode(geometry: sphere)
    }

    // MARK: - HUD

    /// A cream price tag with a dark ink label.
    static func tag(_ text: String, width: CGFloat, height: CGFloat = 44, fontSize: CGFloat = 17,
                    active: Bool = true) -> SKShapeNode {
        let tag = SKShapeNode(rect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height),
                              cornerRadius: 10)
        tag.fillColor = active ? paper : paper.withAlphaComponent(0.4)
        tag.strokeColor = amber
        tag.lineWidth = active ? 2 : 1
        tag.zPosition = 12
        let label = SKLabelNode(fontNamed: "AvenirNext-Bold")
        label.text = text
        label.fontSize = fontSize
        label.fontColor = ink
        label.verticalAlignmentMode = .center
        label.name = "label"
        tag.addChild(label)
        return tag
    }

    static func textWidth(_ text: String, fontSize: CGFloat) -> CGFloat {
        let label = SKLabelNode(fontNamed: "AvenirNext-Bold")
        label.fontSize = fontSize
        label.text = text
        return label.frame.width
    }

    static func pill(_ rect: CGRect) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: rect.height / 2)
        pill.fillColor = UIColor(red: 0.12, green: 0.07, blue: 0.04, alpha: 0.62)
        pill.strokeColor = UIColor(white: 1, alpha: 0.12)
        pill.lineWidth = 1
        pill.zPosition = 10
        return pill
    }

    /// Centered announcement on a pill.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval) -> SKNode {
        let label = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        label.text = text
        label.fontSize = 19
        label.fontColor = amber
        label.verticalAlignmentMode = .center
        let width = label.frame.width + 44
        let banner = pill(CGRect(x: -width / 2, y: -23, width: width, height: 46))
        banner.strokeColor = amber.withAlphaComponent(0.45)
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 30
        banner.alpha = 0
        banner.run(.sequence([.fadeIn(withDuration: 0.2), .wait(forDuration: duration),
                              .fadeOut(withDuration: 0.3), .removeFromParent()]))
        return banner
    }

    /// A round HUD button showing an SF Symbol.
    static func button(_ symbol: String) -> SKShapeNode {
        let disc = SKShapeNode(circleOfRadius: 28)
        disc.fillColor = UIColor(red: 0.12, green: 0.07, blue: 0.04, alpha: 0.55)
        disc.strokeColor = UIColor(white: 1, alpha: 0.25)
        disc.lineWidth = 1
        disc.zPosition = 10
        let config = UIImage.SymbolConfiguration(pointSize: 21, weight: .bold)
        if let symbol = UIImage(systemName: symbol, withConfiguration: config)?
            .withTintColor(.white, renderingMode: .alwaysOriginal) {
            let image = UIGraphicsImageRenderer(size: symbol.size).image { _ in symbol.draw(at: .zero) }
            disc.addChild(SKSpriteNode(texture: SKTexture(image: image), size: symbol.size))
        }
        return disc
    }
}
