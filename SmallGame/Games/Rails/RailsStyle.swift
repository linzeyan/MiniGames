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
    static let grass = UIColor(red: 0.55, green: 0.74, blue: 0.47, alpha: 1)
    static let soil = UIColor(red: 0.62, green: 0.45, blue: 0.32, alpha: 1)
    static let stone = UIColor(red: 0.72, green: 0.7, blue: 0.66, alpha: 1)
    static let skin = UIColor(red: 1, green: 0.82, blue: 0.68, alpha: 1)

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
        material.specular.contents = shine < 10 ? UIColor.black : UIColor(white: 1, alpha: 0.35)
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
            let arch = SCNNode(geometry: archGeometry())
            arch.simdPosition = SIMD3(0, -0.02, 0)
            node.addChildNode(arch)
        case .photo:
            let stand = SCNNode()
            stand.simdPosition = SIMD3(0.44, 0, -0.18)
            for angle in [0, 2.1, 4.2] as [Float] {
                let leg = SCNNode(geometry: SCNCylinder(radius: 0.022, height: 0.62))
                leg.geometry?.firstMaterial = material(ink, key: "camera-post")
                leg.simdPosition = SIMD3(sin(angle) * 0.09, 0.29, cos(angle) * 0.09)
                leg.simdEulerAngles = SIMD3(cos(angle) * -0.28, 0, sin(angle) * 0.28)
                stand.addChildNode(leg)
            }
            let camera = SCNNode(geometry: SCNBox(width: 0.34, height: 0.24, length: 0.2, chamferRadius: 0.04))
            camera.geometry?.firstMaterial = material(bunting, key: "camera")
            camera.simdPosition = SIMD3(0, 0.66, 0)
            camera.simdEulerAngles = SIMD3(0, -0.5, 0)
            let lens = SCNNode(geometry: SCNCylinder(radius: 0.08, height: 0.12))
            lens.geometry?.firstMaterial = material(ink, key: "lens", shine: 90)
            lens.simdEulerAngles = SIMD3(.pi / 2, 0, 0)
            lens.simdPosition = SIMD3(0, 0, 0.14)
            camera.addChildNode(lens)
            let flash = SCNNode(geometry: SCNBox(width: 0.12, height: 0.07, length: 0.08, chamferRadius: 0.02))
            flash.geometry?.firstMaterial = material(cream, key: "flash")
            flash.simdPosition = SIMD3(0.08, 0.15, 0)
            camera.addChildNode(flash)
            stand.addChildNode(camera)
            node.addChildNode(stand)
        }
        return node
    }

    /// The tunnel's stone arch: a block of stone with a round-topped way
    /// through it, standing over the track.
    private static func archGeometry() -> SCNGeometry {
        let outer = UIBezierPath(roundedRect: CGRect(x: -0.5, y: 0, width: 1, height: 0.82), cornerRadius: 0.16)
        let hole = UIBezierPath()
        hole.move(to: CGPoint(x: -0.31, y: -0.01))
        hole.addLine(to: CGPoint(x: -0.31, y: 0.34))
        hole.addArc(withCenter: CGPoint(x: 0, y: 0.34), radius: 0.31, startAngle: .pi, endAngle: 0, clockwise: false)
        hole.addLine(to: CGPoint(x: 0.31, y: -0.01))
        hole.close()
        outer.append(hole.reversing())
        let shape = SCNShape(path: outer, extrusionDepth: 0.6)
        shape.chamferRadius = 0.04
        shape.firstMaterial = material(stone, key: "tunnel", shine: 4)
        return shape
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
        let tub = SCNNode(geometry: SCNBox(width: 0.42, height: 0.2, length: 0.58, chamferRadius: 0.08))
        tub.geometry?.firstMaterial = material(awning, key: "car", shine: 70)
        node.addChildNode(tub)
        let stripe = SCNNode(geometry: SCNBox(width: 0.44, height: 0.05, length: 0.6, chamferRadius: 0.025))
        stripe.geometry?.firstMaterial = material(bunting, key: "car-stripe")
        stripe.simdPosition = SIMD3(0, 0.03, 0)
        node.addChildNode(stripe)
        for seat in [-0.13, 0.13] {
            let head = SCNNode(geometry: SCNSphere(radius: 0.085))
            head.geometry?.firstMaterial = material(skin, key: "rider")
            head.simdPosition = SIMD3(0, 0.2, Float(seat))
            let cap = SCNNode(geometry: SCNSphere(radius: 0.088))
            cap.geometry?.firstMaterial = material(seat < 0 ? bunting : sky, key: seat < 0 ? "cap-a" : "cap-b")
            cap.simdScale = SIMD3(1, 0.55, 1)
            cap.simdPosition = SIMD3(0, 0.035, 0)
            head.addChildNode(cap)
            node.addChildNode(head)
        }
        return node
    }

    /// The park's lawn under the grid: a grass island with a layer of earth.
    static func lawn(_ size: RailsRules.Cell) -> SCNNode {
        let width = CGFloat(size.x) + 1.2, length = CGFloat(size.z) + 1.2
        let node = SCNNode()
        node.simdPosition = SIMD3(Float(size.x - 1) / 2, -0.6, Float(size.z - 1) / 2)
        let turf = SCNBox(width: width, height: 0.2, length: length, chamferRadius: 0.1)
        let top = material(grass, key: "lawn", shine: 4)
        top.diffuse.contents = turfTexture
        top.diffuse.wrapS = .repeat
        top.diffuse.wrapT = .repeat
        top.diffuse.contentsTransform = SCNMatrix4MakeScale(Float(width) / 2, Float(length) / 2, 1)
        let side = material(mix(grass, ink, 0.18), key: "lawn-side", shine: 4)
        turf.materials = [side, side, side, side, top, side]
        node.addChildNode(SCNNode(geometry: turf))
        let earth = SCNNode(geometry: SCNBox(width: width - 0.16, height: 0.5, length: length - 0.16,
                                             chamferRadius: 0.12))
        earth.geometry?.firstMaterial = material(soil, key: "soil", shine: 4)
        earth.simdPosition = SIMD3(0, -0.3, 0)
        node.addChildNode(earth)
        return node
    }

    /// Mown grass in two greens with short blade strokes, tiled over the lawn.
    private static let turfTexture = UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128)).image { context in
        let cg = context.cgContext
        grass.setFill()
        cg.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
        mix(grass, .white, 0.08).setFill()
        cg.fill(CGRect(x: 0, y: 0, width: 64, height: 128))
        var rng = SeededRandom(seed: 11)
        cg.setLineCap(.round)
        cg.setLineWidth(2)
        for _ in 0..<90 {
            let x = CGFloat(rng.unit()) * 128, y = CGFloat(rng.unit()) * 128
            cg.setStrokeColor(mix(grass, rng.unit() < 0.5 ? ink : .white, 0.16).cgColor)
            cg.move(to: CGPoint(x: x, y: y))
            cg.addLine(to: CGPoint(x: x + CGFloat(rng.unit() - 0.5) * 3, y: y - 5))
            cg.strokePath()
        }
    }

    /// An empty spot where a block would join the track: a see-through
    /// block outline in bunting yellow, breathing unless motion is reduced.
    static func spot() -> SCNNode {
        let box = SCNBox(width: 0.86, height: 0.86, length: 0.86, chamferRadius: 0.08)
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = bunting
        material.transparency = 0.32
        material.writesToDepthBuffer = false
        box.firstMaterial = material
        let node = SCNNode(geometry: box)
        let core = SCNNode(geometry: SCNSphere(radius: 0.12))
        let glow = SCNMaterial()
        glow.lightingModel = .constant
        glow.diffuse.contents = bunting
        core.geometry?.firstMaterial = glow
        node.addChildNode(core)
        if !UIAccessibility.isReduceMotionEnabled {
            let breathe = SCNAction.sequence([.fadeOpacity(to: 0.55, duration: 0.6),
                                              .fadeOpacity(to: 1, duration: 0.6)])
            breathe.timingMode = .easeInEaseOut
            node.runAction(.repeatForever(breathe))
        }
        return node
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
