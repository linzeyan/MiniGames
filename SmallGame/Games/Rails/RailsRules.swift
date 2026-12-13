import Foundation

/// Coaster Builder's rules: track blocks stacked in a 3D grid, a car that
/// rides on their faces — on top, up the side, upside down underneath.
///
/// Cells are integer points, y up. A block fills one or more cells; its
/// track lies on a face (or curves over an edge, or scoops through the
/// block) and meets the next block at a joint: the middle of a cube edge.
/// Joints are kept in doubled coordinates so they stay integers. A joint
/// side is where the car stands (the joint), which way is up for it
/// (`normal`) and which way it's heading (`heading`); a block's ends are
/// joint sides facing into the block, in pairs the car rides between, and
/// two blocks join when one's end is the other's end turned around.
nonisolated enum RailsRules {
    typealias Cell = SIMD3<Int>

    enum Kind: Int, CaseIterable, Codable, Sendable {
        /// Across one face.
        case straight
        /// Two straights crossing on one face: the car rides it twice, once each way across.
        case cross
        /// A 2×2 plate turning a quarter circle; left or right is the same plate turned over.
        case curve
        /// A 2×2 upright block scooped out: from a floor up a wall, or down a wall to a floor.
        case valley
        /// Over a block's rounded edge: from its top down its side, or the other way.
        case crest
    }

    /// One box of blocks: no level, decoys included, uses more of a kind than this.
    static let box: [Kind: Int] = [.straight: 14, .cross: 1, .curve: 8, .valley: 8, .crest: 4]

    /// One end of a block, or where the car stands between two blocks.
    struct JointSide: Hashable, Sendable {
        /// Doubled coordinates: a cube edge's middle.
        var point: Cell
        /// Up for the car.
        var normal: Cell
        /// Where the car is heading.
        var heading: Cell

        var turned: JointSide { JointSide(point: point, normal: normal, heading: Cell.zero &- heading) }

        func moved(by doubled: Cell) -> JointSide {
            JointSide(point: point &+ doubled, normal: normal, heading: heading)
        }
    }

    /// The cell a block joined at `side` begins in: past the joint, under the track.
    static func inLine(_ side: JointSide) -> Cell { (side.point &+ side.heading &- side.normal) / 2 }

    /// The 24 turns of a cube, as integer matrices (rows).
    struct Rotation: Hashable, Sendable {
        let rows: [Cell]

        func apply(_ vector: Cell) -> Cell {
            Cell(dot(rows[0], vector), dot(rows[1], vector), dot(rows[2], vector))
        }

        func apply(_ vector: SIMD3<Double>) -> SIMD3<Double> {
            SIMD3(rows.map { Double($0.x) * vector.x + Double($0.y) * vector.y + Double($0.z) * vector.z })
        }

        func apply(_ side: JointSide) -> JointSide {
            JointSide(point: apply(side.point), normal: apply(side.normal), heading: apply(side.heading))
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
    static let down = Cell(0, -1, 0)

    // MARK: - Blocks

    /// A kind built around its first cell, the car coming in over the -z
    /// edge of that cell's top face heading +z: the cells it fills, the
    /// cells next to it its car needs empty, and its ends in pairs (0–1,
    /// and for the cross 2–3), relative to the doubled first cell.
    struct Shape: Sendable {
        let solid: [Cell]
        let open: [Cell]
        let ends: [JointSide]
    }

    static func shape(_ kind: Kind) -> Shape {
        let ahead = Cell(0, 0, 1), aside = Cell(1, 0, 0)
        let entry = JointSide(point: Cell(0, 1, -1), normal: up, heading: ahead)
        let exit = JointSide(point: Cell(0, 1, 1), normal: up, heading: Cell(0, 0, -1))
        switch kind {
        case .straight:
            return Shape(solid: [.zero], open: [up], ends: [entry, exit])
        case .cross:
            return Shape(solid: [.zero], open: [up],
                         ends: [entry, exit, JointSide(point: Cell(-1, 1, 0), normal: up, heading: aside),
                                JointSide(point: Cell(1, 1, 0), normal: up, heading: Cell(-1, 0, 0))])
        case .curve:
            let plate = [Cell.zero, ahead, aside, aside &+ ahead]
            return Shape(solid: plate, open: plate.map { $0 &+ up },
                         ends: [entry, JointSide(point: Cell(3, 1, 2), normal: up, heading: Cell(-1, 0, 0))])
        case .valley:
            return Shape(solid: [.zero, down, ahead, ahead &+ down], open: [],
                         ends: [JointSide(point: Cell(0, -1, -1), normal: up, heading: ahead),
                                JointSide(point: Cell(0, 1, 1), normal: Cell(0, 0, -1), heading: down)])
        case .crest:
            return Shape(solid: [.zero], open: [up, ahead, up &+ ahead],
                         ends: [entry, JointSide(point: Cell(0, -1, 1), normal: ahead, heading: up)])
        }
    }

    /// A kind turned one way, relative to its first cell (ends doubled).
    struct Pose: Hashable, Sendable {
        let kind: Kind
        let rotation: Rotation
        let ends: [JointSide]
        let solid: [Cell]
        let open: [Cell]
        /// The car rides a side face sideways on it.
        let sideways: Bool
        /// The car hangs upside down somewhere on it.
        let hangs: Bool
    }

    /// Every distinct way to turn a kind (turns that only swap its ends are one pose).
    static let poses: [[Pose]] = Kind.allCases.map { kind in
        let base = shape(kind)
        var seen = Set<Set<JointSide>>()
        var list: [Pose] = []
        for rotation in Rotation.all {
            let ends = base.ends.map(rotation.apply)
            guard seen.insert(Set(ends)).inserted else { continue }
            let flat = [.straight, .curve, .cross].contains(kind)
            let sideways = flat && ends.allSatisfy { $0.normal.y == 0 } && ends.contains { $0.heading.y == 0 }
            list.append(Pose(kind: kind, rotation: rotation, ends: ends, solid: base.solid.map(rotation.apply),
                             open: base.open.map(rotation.apply), sideways: sideways,
                             hangs: ends.contains { $0.normal == down }))
        }
        return list
    }

    /// A block in the grid, by its first cell.
    struct Piece: Hashable, Sendable {
        let kind: Kind
        let pose: Int
        let cell: Cell

        var shape: Pose { RailsRules.poses[kind.rawValue][pose] }

        var ends: [JointSide] { shape.ends.map { $0.moved(by: cell &* 2) } }

        var solid: [Cell] { shape.solid.map { $0 &+ cell } }

        var open: [Cell] { shape.open.map { $0 &+ cell } }

        func moved(by offset: Cell) -> Piece { Piece(kind: kind, pose: pose, cell: cell &+ offset) }
    }

    /// The end the car leaves by after coming in at `end`: the other of its pair.
    static func partner(_ end: Int) -> Int { end ^ 1 }

    /// Which pose, at which offset, has an end on a given joint side: the
    /// blocks the car could roll into from there, and the side it would
    /// leave by (relative to the doubled first cell).
    private struct Entry: Sendable {
        let kind: Kind
        let pose: Int
        let offset: Cell
        let exit: JointSide
    }

    private static let entries: [JointSide: [Entry]] = {
        var table: [JointSide: [Entry]] = [:]
        for kind in Kind.allCases {
            for (index, pose) in poses[kind.rawValue].enumerated() {
                for (end, side) in pose.ends.enumerated() {
                    let key = JointSide(point: .zero, normal: side.normal, heading: side.heading)
                    table[key, default: []].append(Entry(kind: kind, pose: index, offset: side.point,
                                                         exit: pose.ends[partner(end)].turned))
                }
            }
        }
        return table
    }()

    /// Blocks of `kinds` that the car heading through `side` would roll
    /// into, each with the side it would leave by.
    static func moves(entering side: JointSide, kinds: [Kind] = Kind.allCases) -> [(piece: Piece, next: JointSide)] {
        let key = JointSide(point: .zero, normal: side.normal, heading: side.heading)
        return (entries[key] ?? []).compactMap { entry in
            guard kinds.contains(entry.kind) else { return nil }
            let doubled = side.point &- entry.offset
            guard doubled.x & 1 == 0, doubled.y & 1 == 0, doubled.z & 1 == 0 else { return nil }
            return (Piece(kind: entry.kind, pose: entry.pose, cell: doubled / 2), entry.exit.moved(by: doubled))
        }
    }

    /// Blocks of `kinds` that the car heading through `side` would roll into.
    static func pieces(entering side: JointSide, kinds: [Kind] = Kind.allCases) -> [Piece] {
        moves(entering: side, kinds: kinds).map(\.piece)
    }

    /// Whether the car rides a side face sideways here.
    static func ridesSideways(_ piece: Piece) -> Bool { piece.shape.sideways }

    /// Whether the car hangs upside down somewhere on this block.
    static func hangs(_ piece: Piece) -> Bool { piece.shape.hangs }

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
            let exit = hit.piece.ends[partner(hit.end)].turned
            if exit == start {
                let passed = Set(steps.map(\.piece.cell))
                let missed = stations.filter { !passed.contains($0) }
                return Run(steps: steps, outcome: missed.isEmpty ? .cleared : .missed(missed))
            }
            guard seen.insert(exit).inserted else { return Run(steps: steps, outcome: .looped) }
            side = exit
        }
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
