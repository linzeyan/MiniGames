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
        case .curve: bunting
        case .valley: awning
        case .crest: lilac
        }
    }

    static func name(_ kind: RailsRules.Kind) -> String {
        switch kind {
        case .straight: String(localized: "rails.kind.straight")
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

    private static var shapes: [RailsRules.Kind: SCNGeometry] = [:]

    /// A kind's block in its own frame: a cube, the crest's edge rounded
    /// where the track bends over, the valley scooped where it bends up.
    static func blockGeometry(_ kind: RailsRules.Kind) -> SCNGeometry {
        if let shape = shapes[kind] { return shape }
        let geometry: SCNGeometry
        switch kind {
        case .straight, .curve:
            geometry = SCNBox(width: 0.96, height: 0.96, length: 0.96, chamferRadius: 0.08)
        case .crest:
            let radius = CGFloat(RailsRules.crestRadius)
            let path = UIBezierPath()
            path.move(to: CGPoint(x: -0.5, y: -0.5))
            path.addLine(to: CGPoint(x: 0.5, y: -0.5))
            path.addLine(to: CGPoint(x: 0.5, y: 0.5 - radius))
            for step in 1...8 {
                let angle = CGFloat(step) / 8 * .pi / 2
                path.addLine(to: CGPoint(x: 0.5 - radius + radius * sin(.pi / 2 - angle),
                                         y: 0.5 - radius + radius * cos(.pi / 2 - angle)))
            }
            path.addLine(to: CGPoint(x: -0.5, y: 0.5))
            path.close()
            geometry = profile(path)
        case .valley:
            let path = UIBezierPath()
            path.move(to: CGPoint(x: -0.5, y: -0.5))
            path.addLine(to: CGPoint(x: 0.5, y: -0.5))
            path.addLine(to: CGPoint(x: 0.5, y: 0.5))
            for step in 1...16 {
                let angle = CGFloat(step) / 16 * .pi / 2
                path.addLine(to: CGPoint(x: -0.5 + cos(angle), y: 0.5 - sin(angle)))
            }
            path.close()
            geometry = profile(path)
        }
        shapes[kind] = geometry
        return geometry
    }

    /// `path` drawn in the block's (z, y) plane, extruded across x.
    private static func profile(_ path: UIBezierPath) -> SCNGeometry {
        path.flatness = 0.01
        let shape = SCNShape(path: path, extrusionDepth: 0.96)
        shape.chamferRadius = 0.04
        return shape
    }

    /// One block in its cell: its body, the track on it, and a station's
    /// dressing, all turned the block's way.
    static func block(_ piece: RailsRules.Piece, fixed: Bool, station: RailsRules.StationKind? = nil) -> SCNNode {
        let node = SCNNode()
        let body = SCNNode(geometry: blockGeometry(piece.kind).copy() as? SCNGeometry)
        body.geometry?.firstMaterial = blockMaterial(piece.kind, fixed: fixed)
        if piece.kind == .crest || piece.kind == .valley { body.simdEulerAngles = SIMD3(0, -.pi / 2, 0) }
        node.addChildNode(body)
        node.addChildNode(SCNNode(geometry: track(piece.kind)))
        if let station { node.addChildNode(dressing(station)) }
        let rows = piece.shape.rotation.rows
        let matrix = simd_float3x3(rows: rows.map { SIMD3<Float>(Float($0.x), Float($0.y), Float($0.z)) })
        node.simdOrientation = simd_quatf(matrix)
        return node
    }

    /// A bare support: a pale lattice cube.
    static func support() -> SCNNode {
        let box = SCNBox(width: 0.9, height: 1, length: 0.9, chamferRadius: 0.04)
        box.firstMaterial = material(UIColor(white: 1, alpha: 1), key: "support", shine: 6)
        box.firstMaterial?.diffuse.contents = lattice
        let node = SCNNode(geometry: box)
        return node
    }

    private static let lattice = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { context in
        cream.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        let cg = context.cgContext
        cg.setStrokeColor(mix(cream, ink, 0.25).cgColor)
        cg.setLineWidth(5)
        cg.stroke(CGRect(x: 2.5, y: 2.5, width: 59, height: 59))
        cg.setLineWidth(3)
        cg.move(to: CGPoint(x: 4, y: 4))
        cg.addLine(to: CGPoint(x: 60, y: 60))
        cg.move(to: CGPoint(x: 60, y: 4))
        cg.addLine(to: CGPoint(x: 4, y: 60))
        cg.strokePath()
    }

    // MARK: - Track

    private static var tracks: [RailsRules.Kind: SCNGeometry] = [:]

    /// A navy bed with two white rails, following the kind's path just above its surface.
    static func track(_ kind: RailsRules.Kind) -> SCNGeometry {
        if let geometry = tracks[kind] { return geometry }
        let samples = RailsRules.path(kind, steps: kind == .straight ? 2 : 16)
        let bed = sweep(samples, side: 0, lift: 0.012, halfWidth: 0.2, halfHeight: 0.012)
        let rails = [-0.12, 0.12].map { sweep(samples, side: $0, lift: 0.045, halfWidth: 0.028, halfHeight: 0.025) }
        let parts = [bed] + rails
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var elements: [SCNGeometryElement] = []
        for (vertexList, normalList, indices) in parts {
            let base = Int32(vertices.count)
            vertices += vertexList
            normals += normalList
            elements.append(SCNGeometryElement(indices: indices.map { $0 + base }, primitiveType: .triangles))
        }
        let sources = [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals)]
        let geometry = SCNGeometry(sources: sources, elements: elements)
        geometry.materials = [material(ink, key: "bed", shine: 10),
                              material(UIColor(white: 0.97, alpha: 1), key: "rail", shine: 80),
                              material(UIColor(white: 0.97, alpha: 1), key: "rail", shine: 80)]
        tracks[kind] = geometry
        return geometry
    }

    /// A box-section bar along `samples`, `side` across and `lift` above the surface.
    private static func sweep(_ samples: [RailsRules.Sample], side: Double, lift: Double, halfWidth: Double,
                              halfHeight: Double) -> ([SCNVector3], [SCNVector3], [Int32]) {
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var indices: [Int32] = []
        for (index, sample) in samples.enumerated() {
            let ahead = samples[min(index + 1, samples.count - 1)].position
            let behind = samples[max(index - 1, 0)].position
            let tangent = simd_normalize(ahead - behind)
            let up = sample.normal
            let across = simd_normalize(simd_cross(tangent, up))
            let middle = sample.position + up * (lift + halfHeight) + across * side
            let corners: [(SIMD3<Double>, SIMD3<Double>)] = [
                (middle + up * halfHeight - across * halfWidth, up),
                (middle + up * halfHeight + across * halfWidth, up),
                (middle + up * halfHeight + across * halfWidth, across),
                (middle - up * halfHeight + across * halfWidth, across),
                (middle - up * halfHeight + across * halfWidth, -up),
                (middle - up * halfHeight - across * halfWidth, -up),
                (middle - up * halfHeight - across * halfWidth, -across),
                (middle + up * halfHeight - across * halfWidth, -across)
            ]
            for (point, normal) in corners {
                vertices.append(SCNVector3(Float(point.x), Float(point.y), Float(point.z)))
                normals.append(SCNVector3(Float(normal.x), Float(normal.y), Float(normal.z)))
            }
            guard index > 0 else { continue }
            let previous = Int32((index - 1) * 8), current = Int32(index * 8)
            for face in 0..<4 {
                let first = Int32(face * 2), second = Int32(face * 2 + 1)
                indices += [previous + first, current + second, current + first,
                            previous + first, previous + second, current + second]
            }
        }
        for (ring, outward) in [(0, -1.0), (samples.count - 1, 1.0)] {
            let ahead = samples[min(ring + 1, samples.count - 1)].position
            let behind = samples[max(ring - 1, 0)].position
            let normal = simd_normalize(ahead - behind) * outward
            let base = Int32(vertices.count)
            for corner in [0, 1, 3, 5] {
                vertices.append(vertices[ring * 8 + corner])
                normals.append(SCNVector3(Float(normal.x), Float(normal.y), Float(normal.z)))
            }
            indices += outward > 0 ? [base, base + 1, base + 2, base, base + 2, base + 3]
                : [base, base + 2, base + 1, base, base + 3, base + 2]
        }
        return (vertices, normals, indices)
    }

    // MARK: - Stations

    /// A station's dressing on top of its block, in the block's frame.
    static func dressing(_ kind: RailsRules.StationKind) -> SCNNode {
        let node = SCNNode()
        switch kind {
        case .platform:
            for x in [-0.42, 0.42] {
                let post = SCNNode(geometry: SCNCylinder(radius: 0.03, height: 0.5))
                post.geometry?.firstMaterial = material(cream, key: "post")
                post.simdPosition = SIMD3(Float(x), 0.75, 0)
                node.addChildNode(post)
            }
            let roof = SCNNode(geometry: SCNBox(width: 1.02, height: 0.07, length: 0.62, chamferRadius: 0.03))
            roof.geometry?.firstMaterial = material(cream, key: "roof")
            roof.geometry?.firstMaterial?.diffuse.contents = stripes
            roof.simdPosition = SIMD3(0, 1.02, 0)
            node.addChildNode(roof)
        case .tunnel:
            let arch = SCNNode(geometry: SCNTube(innerRadius: 0.3, outerRadius: 0.42, height: 0.56))
            arch.geometry?.firstMaterial = material(mix(grass, ink, 0.15), key: "tunnel", shine: 6)
            arch.simdEulerAngles = SIMD3(.pi / 2, 0, 0)
            arch.simdPosition = SIMD3(0, 0.5, 0)
            node.addChildNode(arch)
        case .photo:
            let post = SCNNode(geometry: SCNCylinder(radius: 0.025, height: 0.5))
            post.geometry?.firstMaterial = material(ink, key: "camera-post")
            post.simdPosition = SIMD3(0.4, 0.75, -0.3)
            node.addChildNode(post)
            let camera = SCNNode(geometry: SCNBox(width: 0.2, height: 0.14, length: 0.12, chamferRadius: 0.03))
            camera.geometry?.firstMaterial = material(bunting, key: "camera")
            camera.simdPosition = SIMD3(0.4, 1.04, -0.3)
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
}
