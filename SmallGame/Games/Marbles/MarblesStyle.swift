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
    static let cleared = UIColor(red: 0.12, green: 0.5, blue: 0.62, alpha: 1)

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
            do {
                let swirl = UIBezierPath()
                swirl.move(to: CGPoint(x: side * 0.28, y: side * 0.62))
                swirl.addCurve(to: CGPoint(x: side * 0.74, y: side * 0.5),
                               controlPoint1: CGPoint(x: side * 0.4, y: side * 0.36),
                               controlPoint2: CGPoint(x: side * 0.6, y: side * 0.78))
                UIColor(white: 1, alpha: fixed ? 0.2 : 0.45).setStroke()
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
                let ring = SKShapeNode(circleOfRadius: diameter * 0.48)
                ring.position = spot
                ring.strokeColor = mix(wood, .black, 0.35)
                ring.lineWidth = max(2, diameter * 0.08)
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
            let bond = SCNCylinder(radius: 0.1, height: CGFloat(simd_length(offset) / 2))
            bond.firstMaterial = material(piece, fixed: true)
            let stick = SCNNode(geometry: bond)
            stick.simdPosition = offset / 4
            stick.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: simd_normalize(offset))
            node.addChildNode(stick)
        }
        return node
    }

    /// An empty spot in the pyramid: a faint glass shell the size of a
    /// marble, so the whole pyramid's shape reads and the spot can be aimed at.
    static func slot3D() -> SCNNode {
        let sphere = SCNSphere(radius: 0.4)
        sphere.segmentCount = 24
        sphere.firstMaterial = shell
        let node = SCNNode(geometry: sphere)
        node.castsShadow = false
        return node
    }

    private static let shell: SCNMaterial = {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = paper
        material.writesToDepthBuffer = false
        material.shaderModifiers = [.fragment: """
            #pragma transparent
            #pragma body
            float rim = pow(1.0 - saturate(abs(dot(_surface.normal, _surface.view))), 2.0);
            _output.color = float4(_output.color.rgb, 1.0) * (0.05 + 0.55 * rim);
            """]
        return material
    }()

    /// Plank grain for the wooden bases: long streaks over warm brown.
    static let woodGrain = UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256)).image { context in
        let cg = context.cgContext
        woodLight.setFill()
        cg.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
        var rng = SeededRandom(seed: 5)
        for _ in 0..<40 {
            let y = CGFloat(rng.unit()) * 256
            let grain = mix(woodLight, rng.unit() < 0.6 ? wood : .white, 0.25 + 0.2 * CGFloat(rng.unit()))
            cg.setStrokeColor(grain.cgColor)
            cg.setLineWidth(1 + CGFloat(rng.unit()) * 3)
            cg.move(to: CGPoint(x: 0, y: y))
            cg.addCurve(to: CGPoint(x: 256, y: y), control1: CGPoint(x: 90, y: y + CGFloat(rng.unit() - 0.5) * 14),
                        control2: CGPoint(x: 170, y: y + CGFloat(rng.unit() - 0.5) * 14))
            cg.strokePath()
        }
    }

    /// A dimple in the wooden board: dark, shadowed under its top lip and
    /// catching the lamp on its bottom one.
    static func dimple(square: Bool, side: CGFloat) -> SKTexture {
        let key = "dimple-\(square)-\(side)"
        if let made = balls[key] { return made }
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let cg = context.cgContext
            let rect = CGRect(x: 1, y: 1, width: side - 2, height: side - 2)
            let shape = square ? UIBezierPath(roundedRect: rect, cornerRadius: side * 0.23)
                               : UIBezierPath(ovalIn: rect)
            shape.addClip()
            dimple.setFill()
            cg.fill(rect)
            let colors = [UIColor(white: 0, alpha: 0.55).cgColor, UIColor(white: 0, alpha: 0).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
                                         locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: side * 0.45),
                                      options: [])
            }
            cg.setStrokeColor(mix(woodLight, .white, 0.3).withAlphaComponent(0.5).cgColor)
            cg.setLineWidth(side * 0.06)
            cg.addArc(center: CGPoint(x: side / 2, y: side / 2), radius: side * 0.46, startAngle: .pi * 0.15,
                      endAngle: .pi * 0.85, clockwise: false)
            cg.strokePath()
        }
        let made = SKTexture(image: image)
        balls[key] = made
        return made
    }

    // MARK: - HUD

    /// A kraft-paper price tag, a dark ink label; the chosen
    /// one is cream and sits a little proud.
    static func tag(_ text: String, width: CGFloat, height: CGFloat = 44, fontSize: CGFloat = 17,
                    active: Bool = true) -> SKNode {
        let tag = Chrome.plateNode(size: CGSize(width: width, height: height), fill: active ? paper : kraft, radius: 9)
        tag.zPosition = 12
        let label = SKLabelNode()
        label.attributedText = NSAttributedString(string: text, attributes: [
            .font: Chrome.textFont(size: fontSize), .foregroundColor: ink
        ])
        label.verticalAlignmentMode = .center
        label.name = "label"
        label.zPosition = 1
        tag.addChild(label)
        return tag
    }

    static let kraft = UIColor(red: 0.78, green: 0.62, blue: 0.43, alpha: 1)

    static func textWidth(_ text: String, fontSize: CGFloat) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: Chrome.textFont(size: fontSize)]).width
    }
}
