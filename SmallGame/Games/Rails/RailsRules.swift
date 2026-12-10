import Foundation

/// Coaster Builder's rules: track blocks stacked in a 3D grid, a car that
/// rides on their faces — on top, up the side, upside down underneath.
///
/// Cells are integer points, y up. A block fills one cell; its track lies
/// on one face (or wraps over an edge, or scoops through the block) and
/// meets the next block at a joint: the middle of a cube edge. Joints are
/// kept in doubled coordinates so they stay integers. A joint side is where
/// the car stands (the joint), which way is up for it (`normal`) and which
/// way it's heading (`heading`); a block's two ends are joint sides facing
/// into the block, and two blocks join when one's end is the other's end
/// turned around.
nonisolated enum RailsRules {
    typealias Cell = SIMD3<Int>

    enum Kind: Int, CaseIterable, Codable, Sendable {
        /// Across one face.
        case straight
        /// A quarter turn on one face; left or right is the same block turned over.
        case curve
        /// A scooped block: from a floor up a wall (or down a wall to a floor).
        case valley
        /// Over a block's edge: from its top down its side, or the other way.
        case crest
    }

    /// One end of a block, or where the car stands between two blocks.
    struct JointSide: Hashable, Sendable {
        /// Doubled coordinates: a cube edge's middle.
        var point: Cell
        /// Up for the car.
        var normal: Cell
        /// Where the car is heading.
        var heading: Cell

        var turned: JointSide { JointSide(point: point, normal: normal, heading: Cell.zero &- heading) }
    }

    /// The 24 turns of a cube, as integer matrices (rows).
    struct Rotation: Hashable, Sendable {
        let rows: [Cell]

        func apply(_ vector: Cell) -> Cell {
            Cell(dot(rows[0], vector), dot(rows[1], vector), dot(rows[2], vector))
        }

        func apply(_ vector: SIMD3<Double>) -> SIMD3<Double> {
            SIMD3(rows.map { Double($0.x) * vector.x + Double($0.y) * vector.y + Double($0.z) * vector.z })
        }

        static let all: [Rotation] = {
            let axes: [Cell] = [Cell(1, 0, 0), Cell(0, 1, 0), Cell(0, 0, 1)]
            var found: [Rotation] = []
            for first in axes.indices {
                for second in axes.indices where second != first {
                    let third = 3 - first - second
                    for signs in 0..<8 {
                        let rows = [axes[first] &* (signs & 1 == 0 ? 1 : -1),
                                    axes[second] &* (signs & 2 == 0 ? 1 : -1),
                                    axes[third] &* (signs & 4 == 0 ? 1 : -1)]
                        if dot(rows[0], cross(rows[1], rows[2])) == 1 { found.append(Rotation(rows: rows)) }
                    }
                }
            }
            return found
        }()
    }

    static func dot(_ first: Cell, _ second: Cell) -> Int {
        first.x * second.x + first.y * second.y + first.z * second.z
    }

    static func cross(_ first: Cell, _ second: Cell) -> Cell {
        Cell(first.y * second.z - first.z * second.y, first.z * second.x - first.x * second.z,
             first.x * second.y - first.y * second.x)
    }

    static let up = Cell(0, 1, 0)

    // MARK: - Blocks

    /// A kind as drawn in its own frame, the car coming in over the -z edge
    /// of the top face heading +z: its two ends (relative to the doubled
    /// cell) and the cells next to it that must stay open for the car.
    private static func shape(_ kind: Kind) -> (ends: [JointSide], open: [Cell]) {
        let entry = JointSide(point: Cell(0, 1, -1), normal: up, heading: Cell(0, 0, 1))
        switch kind {
        case .straight:
            return ([entry, JointSide(point: Cell(0, 1, 1), normal: up, heading: Cell(0, 0, -1))], [up])
        case .curve:
            return ([entry, JointSide(point: Cell(1, 1, 0), normal: up, heading: Cell(-1, 0, 0))], [up])
        case .valley:
            return ([JointSide(point: Cell(0, -1, -1), normal: up, heading: Cell(0, 0, 1)),
                     JointSide(point: Cell(0, 1, 1), normal: Cell(0, 0, -1), heading: Cell(0, -1, 0))], [])
        case .crest:
            return ([entry, JointSide(point: Cell(0, -1, 1), normal: Cell(0, 0, 1), heading: up)],
                    [up, Cell(0, 0, 1), Cell(0, 1, 1)])
        }
    }

    /// A kind turned one way: its ends relative to the doubled cell, and the
    /// open cells relative to the cell.
    struct Pose: Hashable, Sendable {
        let kind: Kind
        let rotation: Rotation
        let ends: [JointSide]
        let open: [Cell]
    }

    /// Every distinct way to turn a kind (turns that only swap its ends are one pose).
    static let poses: [[Pose]] = Kind.allCases.map { kind in
        let base = shape(kind)
        var seen = Set<Set<JointSide>>()
        var list: [Pose] = []
        for rotation in Rotation.all {
            let ends = base.ends.map {
                JointSide(point: rotation.apply($0.point), normal: rotation.apply($0.normal),
                          heading: rotation.apply($0.heading))
            }
            guard seen.insert(Set(ends)).inserted else { continue }
            list.append(Pose(kind: kind, rotation: rotation, ends: ends, open: base.open.map(rotation.apply)))
        }
        return list
    }

    /// A block in the grid.
    struct Piece: Hashable, Sendable {
        let kind: Kind
        let pose: Int
        let cell: Cell

        var shape: Pose { RailsRules.poses[kind.rawValue][pose] }

        var ends: [JointSide] {
            shape.ends.map { JointSide(point: $0.point &+ cell &* 2, normal: $0.normal, heading: $0.heading) }
        }

        var open: [Cell] { shape.open.map { $0 &+ cell } }
    }

    /// Which pose, at which offset, has an end on a given joint side: the
    /// blocks the car could roll into from there.
    private struct Entry: Sendable {
        let kind: Kind
        let pose: Int
        let offset: Cell
    }

    private static let entries: [JointSide: [Entry]] = {
        var table: [JointSide: [Entry]] = [:]
        for kind in Kind.allCases {
            for (index, pose) in poses[kind.rawValue].enumerated() {
                for end in pose.ends {
                    let key = JointSide(point: .zero, normal: end.normal, heading: end.heading)
                    table[key, default: []].append(Entry(kind: kind, pose: index, offset: end.point))
                }
            }
        }
        return table
    }()

    /// Blocks of `kinds` that the car heading through `side` would roll into.
    static func pieces(entering side: JointSide, kinds: [Kind] = Kind.allCases) -> [Piece] {
        let key = JointSide(point: .zero, normal: side.normal, heading: side.heading)
        return (entries[key] ?? []).compactMap { entry in
            guard kinds.contains(entry.kind) else { return nil }
            let doubled = side.point &- entry.offset
            guard doubled.x & 1 == 0, doubled.y & 1 == 0, doubled.z & 1 == 0 else { return nil }
            return Piece(kind: entry.kind, pose: entry.pose, cell: doubled / 2)
        }
    }

    // MARK: - The run

    enum Outcome: Equatable, Sendable {
        /// Back at the platform having passed every station.
        case cleared
        /// Back at the platform, but these stations were never passed.
        case missed([Cell])
        /// Off the end of the track.
        case derailed
        /// Round and round without ever reaching the platform again.
        case looped
    }

    /// One block the car rolled through, and the end it came in by.
    struct Step: Equatable, Sendable {
        let piece: Piece
        let entry: Int
    }

    struct Run: Equatable, Sendable {
        let steps: [Step]
        let outcome: Outcome
    }

    /// The car leaves the platform through `start` and follows the track:
    /// one lap ends at the platform; a missing joint derails it.
    static func run(_ pieces: [Piece], from start: JointSide, stations: [Cell]) -> Run {
        var table: [JointSide: (piece: Piece, end: Int)] = [:]
        for piece in pieces {
            for (index, end) in piece.ends.enumerated() where table[end] == nil { table[end] = (piece, index) }
        }
        var steps: [Step] = []
        var side = start
        var seen: Set<JointSide> = [start]
        while true {
            guard let hit = table[side] else { return Run(steps: steps, outcome: .derailed) }
            steps.append(Step(piece: hit.piece, entry: hit.end))
            let exit = hit.piece.ends[1 - hit.end].turned
            if exit == start {
                let passed = Set(steps.map(\.piece.cell))
                let missed = stations.filter { !passed.contains($0) }
                return Run(steps: steps, outcome: missed.isEmpty ? .cleared : .missed(missed))
            }
            guard seen.insert(exit).inserted else { return Run(steps: steps, outcome: .looped) }
            side = exit
        }
    }

    // MARK: - Shapes in space

    /// A point on the track: where it is (cell units, the cell's middle at
    /// the origin) and which way is up there.
    struct Sample: Equatable, Sendable {
        let position: SIMD3<Double>
        let normal: SIMD3<Double>
    }

    /// The track's center line through a kind in its own frame, from its
    /// first end to its second, on the block's surface.
    static func path(_ kind: Kind, steps: Int = 12) -> [Sample] {
        let fractions = (0...steps).map { Double($0) / Double(steps) }
        switch kind {
        case .straight:
            return fractions.map { Sample(position: SIMD3(0, 0.5, $0 - 0.5), normal: SIMD3(0, 1, 0)) }
        case .curve:
            return fractions.map {
                let angle = $0 * .pi / 2
                return Sample(position: SIMD3(0.5 - 0.5 * cos(angle), 0.5, -0.5 + 0.5 * sin(angle)),
                              normal: SIMD3(0, 1, 0))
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

    /// The bend over a crest's edge: rounded with radius `crestRadius`.
    static let crestRadius = 0.25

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

    /// The track through a placed block in grid coordinates, from the end
    /// the car came in by.
    static func path(of step: Step, steps: Int = 12) -> [Sample] {
        let rotation = step.piece.shape.rotation
        let middle = SIMD3<Double>(Double(step.piece.cell.x), Double(step.piece.cell.y), Double(step.piece.cell.z))
        let samples = path(step.piece.kind, steps: steps).map {
            Sample(position: rotation.apply($0.position) + middle, normal: rotation.apply($0.normal))
        }
        return step.entry == 0 ? samples : samples.reversed()
    }

    /// Fisher–Yates with our own generator: the standard library's shuffle
    /// may change between Swift versions, and every level would change with it.
    static func shuffle<Element>(_ items: inout [Element], using rng: inout SeededRandom) {
        guard items.count > 1 else { return }
        for index in stride(from: items.count - 1, to: 0, by: -1) {
            let other = Int(rng.next() % UInt64(index + 1))
            items.swapAt(index, other)
        }
    }
}
