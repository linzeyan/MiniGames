import Foundation

/// The track as a line in space: drawn on the blocks and ridden by the car.
nonisolated extension RailsRules {
    /// A point on the track: where it is (cell units, the first cell's
    /// middle at the origin) and which way is up there.
    struct Sample: Equatable, Sendable {
        let position: SIMD3<Double>
        let normal: SIMD3<Double>
    }

    /// The curve's track radius, round the plate's inner corner.
    static let curveRadius = 1.5
    /// The crest's rounded edge.
    static let crestRadius = 0.65

    /// The track's center line through a kind in its own frame, from the
    /// first end of `pair` to the second, on the block's surface.
    static func path(_ kind: Kind, pair: Int = 0, steps: Int = 12) -> [Sample] {
        let fractions = (0...steps).map { Double($0) / Double(steps) }
        let flat = SIMD3<Double>(0, 1, 0)
        switch kind {
        case .straight:
            return fractions.map { Sample(position: SIMD3(0, 0.5, $0 - 0.5), normal: flat) }
        case .cross:
            return fractions.map {
                Sample(position: pair == 0 ? SIMD3(0, 0.5, $0 - 0.5) : SIMD3($0 - 0.5, 0.5, 0), normal: flat)
            }
        case .curve:
            return fractions.map {
                let angle = $0 * .pi / 2
                return Sample(position: SIMD3(curveRadius * (1 - cos(angle)), 0.5, -0.5 + curveRadius * sin(angle)),
                              normal: flat)
            }
        case .valley:
            return fractions.map {
                let angle = $0 * .pi / 2
                return Sample(position: SIMD3(0, 0.5 - cos(angle), -0.5 + sin(angle)),
                              normal: SIMD3(0, cos(angle), -sin(angle)))
            }
        case .crest:
            return crest(steps: steps)
        }
    }

    private static func crest(steps: Int) -> [Sample] {
        let radius = crestRadius
        let flat = 1 - radius
        let total = 2 * flat + radius * .pi / 2
        return (0...steps).map { step in
            let along = Double(step) / Double(steps) * total
            if along <= flat {
                return Sample(position: SIMD3(0, 0.5, -0.5 + along), normal: SIMD3(0, 1, 0))
            }
            if along >= total - flat {
                let down = along - (total - flat)
                return Sample(position: SIMD3(0, 0.5 - radius - down, 0.5), normal: SIMD3(0, 0, 1))
            }
            let angle = (along - flat) / radius
            return Sample(position: SIMD3(0, 0.5 - radius + radius * cos(angle), 0.5 - radius + radius * sin(angle)),
                          normal: SIMD3(0, cos(angle), sin(angle)))
        }
    }

    /// How finely to sample a kind's track: about eight points per cell of length.
    static func steps(_ kind: Kind) -> Int {
        switch kind {
        case .straight, .cross: 8
        case .curve: 24
        case .valley, .crest: 16
        }
    }

    /// The track through a placed block in grid coordinates, from the end
    /// the car came in by.
    static func path(of step: Step, steps: Int? = nil) -> [Sample] {
        let piece = step.piece
        let rotation = piece.shape.rotation
        let middle = SIMD3<Double>(Double(piece.cell.x), Double(piece.cell.y), Double(piece.cell.z))
        let samples = path(piece.kind, pair: step.entry / 2, steps: steps ?? Self.steps(piece.kind)).map {
            Sample(position: rotation.apply($0.position) + middle, normal: rotation.apply($0.normal))
        }
        return step.entry.isMultiple(of: 2) ? samples : samples.reversed()
    }
}
