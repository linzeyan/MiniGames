import SceneKit
import UIKit

/// Block bodies and track as meshes, each in its kind's own frame.
extension RailsStyle {
    /// Blocks sit this far inside the cells they fill, so neighbors read as two blocks.
    static let inset = 0.02
    /// How round every block edge is.
    static let rounding = 0.05

    /// A point on a block's outline and the way out of the block there.
    private typealias Rim = (point: SIMD2<Double>, out: SIMD2<Double>)

    /// Vertices, normals and triangles, gathered before they become geometry.
    private struct Mesh {
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var indices: [Int32] = []

        mutating func add(_ point: SIMD3<Double>, _ normal: SIMD3<Double>) {
            vertices.append(SCNVector3(Float(point.x), Float(point.y), Float(point.z)))
            normals.append(SCNVector3(Float(normal.x), Float(normal.y), Float(normal.z)))
        }
    }

    private static func geometry(_ parts: [(mesh: Mesh, material: SCNMaterial)]) -> SCNGeometry {
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var elements: [SCNGeometryElement] = []
        for part in parts {
            let base = Int32(vertices.count)
            vertices += part.mesh.vertices
            normals += part.mesh.normals
            elements.append(SCNGeometryElement(indices: part.mesh.indices.map { $0 + base }, primitiveType: .triangles))
        }
        let sources = [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals)]
        let geometry = SCNGeometry(sources: sources, elements: elements)
        geometry.materials = parts.map(\.material)
        return geometry
    }

    /// A bar's cross-section: how far it runs to one side of the track's
    /// center line, how wide it is, and its bottom and top over the surface.
    private struct Section {
        let across: Double
        let halfWidth: Double
        let low: Double
        let high: Double
    }

    // MARK: - Bodies

    private static var bodies: [RailsRules.Kind: SCNGeometry] = [:]

    /// A kind's block: the cells it fills, a little smaller, every edge rounded.
    static func blockGeometry(_ kind: RailsRules.Kind) -> SCNGeometry {
        if let body = bodies[kind] { return body }
        let side = SIMD3<Double>(0, 0, 1), up = SIMD3<Double>(0, 1, 0), right = SIMD3<Double>(1, 0, 0)
        let mesh = switch kind {
        case .straight, .cross: extrude(square, side, up, hub: .zero)
        case .crest: extrude(crestSide, side, up, hub: .zero)
        case .valley: extrude(valleySide, side, up, hub: SIMD2(1.2, -1.2))
        case .curve: extrude(quarterRing, right, side, hub: SIMD2(0.44, 0.56))
        }
        let body = geometry([(mesh, material(color(kind), key: "body-\(kind)"))])
        bodies[kind] = body
        return body
    }

    private static func arc(_ center: SIMD2<Double>, _ radius: Double, from: Double, to: Double,
                            segments: Int) -> [Rim] {
        (0...segments).map { step in
            let angle = (from + (to - from) * Double(step) / Double(segments)) * .pi / 180
            let ray = SIMD2(cos(angle), sin(angle))
            return (center + ray * radius, to > from ? ray : -ray)
        }
    }

    private static func corner(_ x: Double, _ y: Double, from: Double) -> [Rim] {
        arc(SIMD2(x, y), rounding, from: from, to: from + 90, segments: 3)
    }

    /// A one-cell block's side, in (z, y).
    private static var square: [Rim] {
        let edge = 0.5 - inset - rounding
        return corner(edge, -edge, from: -90) + corner(edge, edge, from: 0) + corner(-edge, edge, from: 90)
            + corner(-edge, -edge, from: 180)
    }

    /// The crest's side, in (z, y): the front top edge rounded to the track's radius.
    private static var crestSide: [Rim] {
        let edge = 0.5 - inset - rounding
        let middle = 0.5 - RailsRules.crestRadius
        return corner(edge, -edge, from: -90)
            + arc(SIMD2(middle, middle), RailsRules.crestRadius - inset, from: 0, to: 90, segments: 16)
            + corner(-edge, edge, from: 90) + corner(-edge, -edge, from: 180)
    }

    /// The valley's side, in (z, y): two cells square, the first cell scooped
    /// out round the track (radius 1 about its top back edge).
    private static var valleySide: [Rim] {
        let near = -0.5 + inset + rounding, far = 1.5 - inset - rounding
        let low = -1.5 + inset + rounding, high = 0.5 - inset - rounding
        let scoop = 1 + inset, gap = inset + rounding
        let reach = ((scoop + rounding) * (scoop + rounding) - gap * gap).squareRoot()
        let tilt = atan2(gap, reach) * 180 / .pi
        return corner(near, low, from: 180) + corner(far, low, from: 270) + corner(far, high, from: 0)
            + arc(SIMD2(-0.5 + reach, high), rounding, from: 90, to: 180 - tilt, segments: 3)
            + arc(SIMD2(-0.5, 0.5), scoop, from: -tilt, to: -90 + tilt, segments: 24)
            + arc(SIMD2(near, 0.5 - reach), rounding, from: 90 + tilt, to: 180, segments: 3)
    }

    /// The curve seen from above, in (x, z): a quarter ring round the plate's
    /// corner, radii 1 to 2, the track's 1.5 down its middle. Four make a
    /// hollow ring; the ends are whole cell faces, like a straight's.
    private static var quarterRing: [Rim] {
        let center = SIMD2<Double>(1.5, -0.5)
        let outer = 2 - inset, inner = 1 + inset, gap = inset + rounding
        let reach = ((outer - rounding) * (outer - rounding) - gap * gap).squareRoot()
        let tilt = atan2(gap, reach) * 180 / .pi
        let near = ((inner + rounding) * (inner + rounding) - gap * gap).squareRoot()
        let nearTilt = atan2(gap, near) * 180 / .pi
        return arc(SIMD2(1.5 - gap, -0.5 + reach), rounding, from: 0, to: 90 + tilt, segments: 3)
            + arc(center, outer, from: 90 + tilt, to: 180 - tilt, segments: 32)
            + arc(SIMD2(1.5 - reach, -0.5 + gap), rounding, from: 180 - tilt, to: 270, segments: 3)
            + arc(SIMD2(1.5 - near, -0.5 + gap), rounding, from: 270, to: 360 - nearTilt, segments: 3)
            + arc(center, inner, from: 180 - nearTilt, to: 90 + nearTilt, segments: 24)
            + arc(SIMD2(1.5 - gap, -0.5 + near), rounding, from: 270 + nearTilt, to: 360, segments: 3)
    }

    /// `outline`, counterclockwise in the plane of `wide` and `tall`, pushed
    /// out half a cell (less the inset) each way along wide × tall, the edges
    /// rounded. The caps are fans from `hub`, which must see all of the outline.
    private static func extrude(_ outline: [Rim], _ wide: SIMD3<Double>, _ tall: SIMD3<Double>,
                                hub: SIMD2<Double>) -> Mesh {
        var rims: [Rim] = []
        for rim in outline where rims.last.map({ simd_distance($0.point, rim.point) > 1e-6 }) ?? true {
            rims.append(rim)
        }
        let deep = simd_cross(wide, tall), half = 0.5 - inset
        let quarter = (0...3).map { Double($0) / 3 * .pi / 2 }
        let rings = quarter.reversed().map { (side: -1.0, angle: $0) } + quarter.map { (side: 1.0, angle: $0) }
        var mesh = Mesh()
        for ring in rings {
            let depth = ring.side * (half - rounding + rounding * sin(ring.angle))
            for rim in rims {
                let flat = rim.point - rim.out * rounding * (1 - cos(ring.angle))
                mesh.add(wide * flat.x + tall * flat.y + deep * depth,
                         (wide * rim.out.x + tall * rim.out.y) * cos(ring.angle) + deep * ring.side * sin(ring.angle))
            }
        }
        let count = Int32(rims.count)
        for ring in 0..<Int32(rings.count - 1) {
            let back = ring * count, front = back + count
            for index in 0..<count {
                let next = (index + 1) % count
                mesh.indices += [back + index, back + next, front + next, back + index, front + next, front + index]
            }
        }
        for (side, ring) in [(-1.0, Int32(0)), (1.0, Int32(rings.count - 1))] {
            let center = Int32(mesh.vertices.count)
            mesh.add(wide * hub.x + tall * hub.y + deep * side * half, deep * side)
            for index in 0..<count {
                let first = ring * count + index, second = ring * count + (index + 1) % count
                mesh.indices += side > 0 ? [center, first, second] : [center, second, first]
            }
        }
        return mesh
    }

    // MARK: - Track

    private static var tracks: [RailsRules.Kind: SCNGeometry] = [:]

    /// A navy bed with two white rails along each pair of the kind's ends.
    /// The bed sinks a little into the block and the rails into the bed, so
    /// no two faces lie on one another; on the cross, the second bed lies
    /// lower and its rails stop short of the first's.
    static func track(_ kind: RailsRules.Kind) -> SCNGeometry {
        if let track = tracks[kind] { return track }
        let ends = RailsRules.shape(kind).ends
        let up = SIMD3<Double>(0, 1, 0), ahead = SIMD3<Double>(1, 0, 0)
        var bed = Mesh(), rails = Mesh()
        for pair in 0..<ends.count / 2 {
            let samples = RailsRules.path(kind, pair: pair, steps: drawingSteps(kind))
            let along = tangents(samples, first: vector(ends[2 * pair].heading),
                                 last: -vector(ends[2 * pair + 1].heading))
            sweep(&bed, samples, along, Section(across: 0, halfWidth: 0.22, low: -0.03, high: pair == 0 ? 0.03 : 0.022))
            for across in [-0.13, 0.13] {
                let rail = Section(across: across, halfWidth: 0.03, low: pair == 0 ? 0.02 : 0.012, high: 0.06)
                guard pair > 0 else {
                    sweep(&rails, samples, along, rail)
                    continue
                }
                for range in cut {
                    let line = [range.lowerBound, range.upperBound].map {
                        RailsRules.Sample(position: SIMD3($0, 0.5, 0), normal: up)
                    }
                    sweep(&rails, line, [ahead, ahead], rail)
                }
            }
        }
        let matte = material(ink, key: "bed", shine: 10)
        matte.specular.contents = UIColor.black
        let track = geometry([(bed, matte),
                              (rails, material(UIColor(white: 0.97, alpha: 1), key: "rail", shine: 80))])
        tracks[kind] = track
        return track
    }

    /// The cross's second rails, cut where the first rails run over them.
    private static let cut: [ClosedRange<Double>] = [-0.5 ... -0.17, -0.09...0.09, 0.17...0.5]

    private static func drawingSteps(_ kind: RailsRules.Kind) -> Int {
        switch kind {
        case .straight, .cross: 1
        case .curve: 32
        case .valley, .crest: 24
        }
    }

    private static func vector(_ cell: RailsRules.Cell) -> SIMD3<Double> {
        SIMD3(Double(cell.x), Double(cell.y), Double(cell.z))
    }

    /// Which way the track runs at each sample: exactly the joints' headings
    /// at the ends, so neighbors' bars meet face to face.
    private static func tangents(_ samples: [RailsRules.Sample], first: SIMD3<Double>,
                                 last: SIMD3<Double>) -> [SIMD3<Double>] {
        samples.indices.map { index in
            index == 0 ? first : index == samples.count - 1 ? last
                : simd_normalize(samples[index + 1].position - samples[index - 1].position)
        }
    }

    /// A box-section bar along `samples`, both ends closed.
    private static func sweep(_ mesh: inout Mesh, _ samples: [RailsRules.Sample], _ along: [SIMD3<Double>],
                              _ section: Section) {
        let start = Int32(mesh.vertices.count)
        let half = section.halfWidth
        var rings: [[SIMD3<Double>]] = []
        for (index, sample) in samples.enumerated() {
            let up = sample.normal
            let across = simd_normalize(simd_cross(along[index], up))
            let top = sample.position + across * section.across + up * section.high
            let bottom = sample.position + across * section.across + up * section.low
            let corners: [(SIMD3<Double>, SIMD3<Double>)] = [
                (top - across * half, up), (top + across * half, up),
                (top + across * half, across), (bottom + across * half, across),
                (bottom + across * half, -up), (bottom - across * half, -up),
                (bottom - across * half, -across), (top - across * half, -across)
            ]
            corners.forEach { mesh.add($0.0, $0.1) }
            rings.append(corners.map(\.0))
            guard index > 0 else { continue }
            let previous = start + Int32((index - 1) * 8), current = start + Int32(index * 8)
            for face in 0..<4 {
                let first = Int32(face * 2), second = Int32(face * 2 + 1)
                mesh.indices += [previous + first, current + second, current + first,
                                 previous + first, previous + second, current + second]
            }
        }
        for (ring, outward) in [(0, -1.0), (samples.count - 1, 1.0)] {
            let base = Int32(mesh.vertices.count)
            for corner in [0, 1, 3, 5] { mesh.add(rings[ring][corner], along[ring] * outward) }
            mesh.indices += outward > 0 ? [base, base + 1, base + 2, base, base + 2, base + 3]
                : [base, base + 2, base + 1, base, base + 3, base + 2]
        }
    }
}
