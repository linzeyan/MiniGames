import SceneKit
import SpriteKit
import UIKit

/// The children's park palette: ride-ticket cream, awning red, bunting
/// yellow, mint and sky, with a navy ink for type and track beds.
enum RailsStyle {
    static let cream = UIColor(red: 1, green: 0.96, blue: 0.84, alpha: 1)
    static let awning = UIColor(red: 0.9, green: 0.28, blue: 0.3, alpha: 1)
    static let bunting = UIColor(red: 1, green: 0.79, blue: 0.24, alpha: 1)
    static let mint = UIColor(red: 0.36, green: 0.78, blue: 0.66, alpha: 1)
    static let sky = UIColor(red: 0.39, green: 0.66, blue: 0.93, alpha: 1)
    static let lilac = UIColor(red: 0.66, green: 0.55, blue: 0.88, alpha: 1)
    static let ink = UIColor(red: 0.14, green: 0.2, blue: 0.31, alpha: 1)
    static let grass = UIColor(red: 0.62, green: 0.82, blue: 0.5, alpha: 1)

    static func color(_ kind: RailsRules.Kind) -> UIColor {
        switch kind {
        case .straight: sky
        case .cross: mint
        case .curve: bunting
        case .valley: awning
        case .crest: lilac
        }
    }

    static func name(_ kind: RailsRules.Kind) -> String {
        switch kind {
        case .straight: String(localized: "rails.kind.straight")
        case .cross: String(localized: "rails.kind.cross")
        case .curve: String(localized: "rails.kind.curve")
        case .valley: String(localized: "rails.kind.valley")
        case .crest: String(localized: "rails.kind.crest")
        }
    }

    static func mix(_ first: UIColor, _ second: UIColor, _ amount: CGFloat) -> UIColor {
        var (r1, g1, b1, a1) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        var (r2, g2, b2, a2) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        first.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        second.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * amount, green: g1 + (g2 - g1) * amount,
                       blue: b1 + (b2 - b1) * amount, alpha: 1)
    }

    // MARK: - Blocks

    private static var materials: [String: SCNMaterial] = [:]

    static func material(_ color: UIColor, key: String, shine: CGFloat = 30) -> SCNMaterial {
        if let material = materials[key] { return material }
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.diffuse.contents = color
        material.specular.contents = UIColor(white: 1, alpha: shine < 10 ? 0 : 0.35)
        material.shininess = shine
        materials[key] = material
        return material
    }

    /// Set pieces are chalky pastel, the player's own are full color.
    static func blockMaterial(_ kind: RailsRules.Kind, fixed: Bool) -> SCNMaterial {
        let base = color(kind)
        return material(fixed ? mix(base, cream, 0.62) : base, key: "block-\(kind)-\(fixed)", shine: fixed ? 12 : 40)
    }

    /// One block at its first cell: its body, the track on it, and a
    /// station's dressing, all turned the block's way.
    static func block(_ piece: RailsRules.Piece, fixed: Bool, station: RailsRules.StationKind? = nil) -> SCNNode {
        let node = SCNNode()
        let body = SCNNode(geometry: blockGeometry(piece.kind).copy() as? SCNGeometry)
        body.geometry?.firstMaterial = blockMaterial(piece.kind, fixed: fixed)
        node.addChildNode(body)
        node.addChildNode(SCNNode(geometry: track(piece.kind)))
        if let station { node.addChildNode(dressing(station, on: piece.kind)) }
        let rows = piece.shape.rotation.rows
        let matrix = simd_float3x3(rows: rows.map { SIMD3<Float>(Float($0.x), Float($0.y), Float($0.z)) })
        node.simdOrientation = simd_quatf(matrix)
        return node
    }

    // MARK: - Stations

    /// A station's dressing at the middle of its block's track, turned along it.
    static func dressing(_ station: RailsRules.StationKind, on kind: RailsRules.Kind) -> SCNNode {
        let path = RailsRules.path(kind, steps: 2)
        let along = simd_normalize(SIMD3<Float>(path[2].position - path[0].position))
        let up = SIMD3<Float>(path[1].normal)
        let node = dressing(station)
        node.simdOrientation = simd_quatf(simd_float3x3(columns: (simd_cross(up, along), up, along)))
        node.simdPosition = SIMD3<Float>(path[1].position)
        return node
    }

    /// A station's dressing on the track: x across it, y up from its surface, z along it.
    private static func dressing(_ kind: RailsRules.StationKind) -> SCNNode {
        let node = SCNNode()
        switch kind {
        case .platform:
            for x in [-0.42, 0.42] {
                let post = SCNNode(geometry: SCNCylinder(radius: 0.03, height: 0.54))
                post.geometry?.firstMaterial = material(cream, key: "post")
                post.simdPosition = SIMD3(Float(x), 0.23, 0)
                node.addChildNode(post)
            }
            let roof = SCNNode(geometry: SCNBox(width: 1.02, height: 0.07, length: 0.62, chamferRadius: 0.03))
            roof.geometry?.firstMaterial = material(cream, key: "roof")
            roof.geometry?.firstMaterial?.diffuse.contents = stripes
            roof.simdPosition = SIMD3(0, 0.52, 0)
            node.addChildNode(roof)
        case .tunnel:
            let arch = SCNNode(geometry: SCNTube(innerRadius: 0.36, outerRadius: 0.46, height: 0.5))
            arch.geometry?.firstMaterial = material(mix(grass, ink, 0.15), key: "tunnel", shine: 6)
            arch.simdEulerAngles = SIMD3(.pi / 2, 0, 0)
            node.addChildNode(arch)
        case .photo:
            let post = SCNNode(geometry: SCNCylinder(radius: 0.025, height: 0.54))
            post.geometry?.firstMaterial = material(ink, key: "camera-post")
            post.simdPosition = SIMD3(0.4, 0.23, -0.3)
            node.addChildNode(post)
            let camera = SCNNode(geometry: SCNBox(width: 0.2, height: 0.14, length: 0.12, chamferRadius: 0.03))
            camera.geometry?.firstMaterial = material(bunting, key: "camera")
            camera.simdPosition = SIMD3(0.4, 0.54, -0.3)
            let lens = SCNNode(geometry: SCNCylinder(radius: 0.045, height: 0.08))
            lens.geometry?.firstMaterial = material(ink, key: "lens", shine: 90)
            lens.simdEulerAngles = SIMD3(.pi / 2, 0, 0)
            lens.simdPosition = SIMD3(0, 0, 0.08)
            camera.addChildNode(lens)
            node.addChildNode(camera)
        }
        return node
    }

    private static let stripes = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 8)).image { context in
        for index in 0..<8 {
            (index.isMultiple(of: 2) ? awning : cream).setFill()
            context.fill(CGRect(x: index * 8, y: 0, width: 8, height: 8))
        }
    }

    // MARK: - Scenery

    /// The car: a red tub with a yellow stripe and two riders, nose toward +z.
    static func car() -> SCNNode {
        let node = SCNNode()
        let tub = SCNNode(geometry: SCNBox(width: 0.32, height: 0.16, length: 0.44, chamferRadius: 0.06))
        tub.geometry?.firstMaterial = material(awning, key: "car", shine: 70)
        node.addChildNode(tub)
        let stripe = SCNNode(geometry: SCNBox(width: 0.34, height: 0.04, length: 0.46, chamferRadius: 0.02))
        stripe.geometry?.firstMaterial = material(bunting, key: "car-stripe")
        stripe.simdPosition = SIMD3(0, 0.02, 0)
        node.addChildNode(stripe)
        for seat in [-0.1, 0.1] {
            let head = SCNNode(geometry: SCNSphere(radius: 0.06))
            head.geometry?.firstMaterial = material(cream, key: "rider")
            head.simdPosition = SIMD3(0, 0.13, Float(seat))
            node.addChildNode(head)
        }
        return node
    }

    /// The park's lawn under the grid.
    static func lawn(_ size: RailsRules.Cell) -> SCNNode {
        let width = CGFloat(size.x) + 1.2, length = CGFloat(size.z) + 1.2
        let slab = SCNBox(width: width, height: 0.2, length: length, chamferRadius: 0.1)
        slab.firstMaterial = material(grass, key: "lawn", shine: 4)
        let node = SCNNode(geometry: slab)
        node.simdPosition = SIMD3(Float(size.x - 1) / 2, -0.6, Float(size.z - 1) / 2)
        return node
    }

    /// An empty spot where a block would join the track: a small glowing bead.
    static func spot() -> SCNNode {
        let sphere = SCNSphere(radius: 0.13)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = bunting.withAlphaComponent(0.85)
        sphere.firstMaterial = material
        return SCNNode(geometry: sphere)
    }

    // MARK: - Ticket art

    /// A kind's block on its own, seen from the side its track shows best,
    /// framed to fill the picture and lit from the viewer's upper left.
    static func portrait(_ kind: RailsRules.Kind) -> (scene: SCNScene, eye: SCNNode) {
        let scene = SCNScene()
        scene.background.contents = UIColor.clear
        let piece = RailsRules.Piece(kind: kind, pose: 0, cell: .zero)
        scene.rootNode.addChildNode(block(piece, fixed: false))
        let low = SIMD3<Float>(piece.solid.reduce(piece.solid[0]) { pointwiseMin($0, $1) }) - 0.5
        let high = SIMD3<Float>(piece.solid.reduce(piece.solid[0]) { pointwiseMax($0, $1) }) + 0.5
        let middle = (low + high) / 2
        let toward = simd_normalize(portraitSide(kind))
        let right = simd_normalize(simd_cross(-toward, SIMD3<Float>(0, 1, 0)))
        let up = simd_cross(right, -toward)
        var reach: Float = 0
        for corner in 0..<8 {
            let point = SIMD3<Float>(corner & 1 == 0 ? low.x : high.x, corner & 2 == 0 ? low.y : high.y,
                                     corner & 4 == 0 ? low.z : high.z) - middle
            reach = max(reach, abs(simd_dot(point, right)), abs(simd_dot(point, up)))
        }
        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        camera.orthographicScale = Double(reach) * 1.04
        camera.zNear = 1
        camera.zFar = 40
        let eye = SCNNode()
        eye.camera = camera
        eye.simdPosition = middle + toward * 16
        eye.simdLook(at: middle)
        scene.rootNode.addChildNode(eye)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 420
        ambient.light?.color = UIColor(red: 1, green: 0.95, blue: 0.88, alpha: 1)
        scene.rootNode.addChildNode(ambient)
        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 820
        key.simdEulerAngles = SIMD3(-0.75, -0.55, 0)
        eye.addChildNode(key)
        return (scene, eye)
    }

    /// Where a ticket's camera looks from, in the kind's own frame.
    private static func portraitSide(_ kind: RailsRules.Kind) -> SIMD3<Float> {
        switch kind {
        case .straight: SIMD3(1, 1.1, 0.8)
        case .cross: SIMD3(1, 1.4, 0.85)
        case .curve: SIMD3(-0.85, 1.3, 1)
        case .valley: SIMD3(1, 0.9, -1.1)
        case .crest: SIMD3(1, 0.95, 1.15)
        }
    }
}
