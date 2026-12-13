import Foundation

extension RailsRules {
    enum StationKind: Int, Sendable {
        case platform, tunnel, photo
    }

    struct Station: Equatable, Sendable {
        let cell: Cell
        let kind: StationKind
    }

    /// A level: a closed coaster through its stations, with some blocks
    /// taken out. The tray holds those blocks' kinds plus any decoys; any
    /// track that brings the car round past every station clears it.
    struct Level: Equatable, Sendable {
        let number: Int
        /// The grid is 0..<size on each axis.
        let size: Cell
        /// The whole coaster in riding order, the platform first.
        let loop: [Piece]
        /// Where the car stands on the platform, about to roll.
        let start: JointSide
        let stations: [Station]
        /// The blocks taken out: one solution.
        let holes: [Piece]
        /// Bare blocks holding the track up.
        let supports: [Cell]
        /// Kinds in the tray, sorted, decoys included.
        let tray: [Kind]

        var fixed: [Piece] { loop.filter { !holes.contains($0) } }

        func contains(_ cell: Cell) -> Bool {
            cell.x >= 0 && cell.y >= 0 && cell.z >= 0 && cell.x < size.x && cell.y < size.y && cell.z < size.z
        }
    }

    /// The knobs at a level, from `DifficultyCurve`.
    struct Tuning: Equatable, Sendable {
        let removed: Int
        let decoys: Int
        let size: Cell
        let length: ClosedRange<Int>
        /// Kinds that may be taken out.
        let removable: [Kind]
        /// The coaster must ride a side face sideways somewhere.
        let side: Bool
        /// The coaster must ride upside down somewhere.
        let inverted: Bool
    }

    static func tuning(level: Int) -> Tuning {
        let level = max(1, level)
        let width = 4 + Int(DifficultyCurve.value(at: level, from: 0, to: 2.99))
        let height = Int(DifficultyCurve.value(at: level, from: 3, to: 4.99))
        let shortest = Int(DifficultyCurve.value(at: level, from: 10, to: 24))
        let removable: [Kind] = level < 20 ? [.straight, .curve] : level < 60 ? [.straight, .curve, .valley]
            : Kind.allCases
        return Tuning(removed: min(8, max(1, Int(DifficultyCurve.value(at: level, from: 1.5, to: 8.99)))),
                      decoys: max(0, Int(DifficultyCurve.value(at: level, from: -0.6, to: 3.4))),
                      size: Cell(width, height, width), length: shortest...(shortest + 10),
                      removable: removable, side: level >= 10, inverted: level >= 30)
    }

    /// Level `number`: the same for everyone, seeded by the number.
    static func level(_ number: Int) -> Level {
        let number = max(1, number)
        let tuning = tuning(level: number)
        var rng = SeededRandom(seed: UInt64(number) &* 0x9E37_79B9_7F4A_7C15 ^ 0x2545_F491_4F6C_DD1D)
        var loop: [Piece]?
        while loop == nil {
            loop = grow(tuning, using: &rng)
        }
        return carve(loop ?? [], tuning: tuning, number: number, using: &rng)
    }

    // MARK: - Growing a coaster

    private struct Growth {
        let tuning: Tuning
        let start: JointSide
        var blocks: Set<Cell> = []
        var open: [Cell: Int] = [:]
        var loop: [Piece] = []
        var budget = 100

        func contains(_ cell: Cell) -> Bool {
            cell.x >= 0 && cell.y >= 0 && cell.z >= 0
                && cell.x < tuning.size.x && cell.y < tuning.size.y && cell.z < tuning.size.z
        }

        func fits(_ piece: Piece) -> Bool {
            contains(piece.cell) && !blocks.contains(piece.cell) && open[piece.cell] == nil
                && piece.open.allSatisfy { $0.y >= 0 && !blocks.contains($0) }
        }

        mutating func add(_ piece: Piece) {
            loop.append(piece)
            blocks.insert(piece.cell)
            for cell in piece.open { open[cell, default: 0] += 1 }
        }

        mutating func removeLast() {
            guard let piece = loop.popLast() else { return }
            blocks.remove(piece.cell)
            for cell in piece.open {
                open[cell, default: 1] -= 1
                if open[cell] == 0 { open[cell] = nil }
            }
        }

        var hasFeatures: Bool {
            let kinds = Set(loop.map(\.kind))
            guard kinds.contains(.valley), kinds.contains(.crest) else { return false }
            if tuning.side, !loop.contains(where: RailsRules.ridesSideways) { return false }
            if tuning.inverted, !loop.contains(where: { $0.ends.contains { $0.normal == Cell(0, -1, 0) } }) {
                return false
            }
            return true
        }
    }

    /// Whether the car rides a side face sideways here.
    static func ridesSideways(_ piece: Piece) -> Bool {
        (piece.kind == .straight || piece.kind == .curve) && piece.ends.allSatisfy { $0.normal.y == 0 }
            && piece.ends.contains { $0.heading.y == 0 }
    }

    private static let weights: [Kind: Double] = [.straight: 3, .curve: 2, .valley: 1.6, .crest: 1.6]

    /// A random closed coaster from a platform on the ground, or nil when
    /// this try ran out of steps.
    private static func grow(_ tuning: Tuning, using rng: inout SeededRandom) -> [Piece]? {
        let cell = Cell(Int(rng.next() % UInt64(tuning.size.x - 1)), 0, Int(rng.next() % UInt64(tuning.size.z)))
        guard let platform = poses[Kind.straight.rawValue].indices.map({ Piece(kind: .straight, pose: $0, cell: cell) })
            .first(where: { $0.ends.contains { $0.normal == up && $0.heading == Cell(1, 0, 0) } }),
            let entry = platform.ends.first(where: { $0.heading == Cell(1, 0, 0) }),
            let exit = platform.ends.first(where: { $0 != entry }) else { return nil }
        var growth = Growth(tuning: tuning, start: entry)
        growth.add(platform)
        return extend(&growth, from: exit.turned, using: &rng) ? growth.loop : nil
    }

    private static func extend(_ growth: inout Growth, from side: JointSide, using rng: inout SeededRandom) -> Bool {
        growth.budget -= 1
        guard growth.budget > 0 else { return false }
        let count = growth.loop.count
        if side == growth.start {
            return growth.tuning.length.contains(count) && growth.hasFeatures
        }
        let left = growth.tuning.length.upperBound - count
        let away = side.point &- growth.start.point
        guard abs(away.x) + abs(away.y) + abs(away.z) <= 4 * left else { return false }
        var options = pieces(entering: side).filter { growth.fits($0) }
        let homeward = count >= growth.tuning.length.lowerBound
        order(&options, homeward: homeward, start: growth.start, using: &rng)
        for piece in options {
            growth.add(piece)
            let entry = piece.ends.firstIndex { $0 == side } ?? 0
            if extend(&growth, from: piece.ends[1 - entry].turned, using: &rng) { return true }
            growth.removeLast()
        }
        return false
    }

    /// Weighted random order; once the coaster is long enough, nearer home first.
    private static func order(_ options: inout [Piece], homeward: Bool, start: JointSide,
                              using rng: inout SeededRandom) {
        let keyed = options.map { piece -> (piece: Piece, key: Double) in
            let weight = weights[piece.kind] ?? 1
            var key = -log(max(rng.unit(), 1e-9)) / weight
            if homeward {
                let far = piece.ends.map { end -> Int in
                    let away = end.point &- start.point
                    return abs(away.x) + abs(away.y) + abs(away.z)
                }.min() ?? 0
                key += Double(far) * 0.6
            }
            return (piece, key)
        }
        options = keyed.sorted { $0.key < $1.key }.map(\.piece)
    }

    // MARK: - Taking blocks out

    private static func carve(_ loop: [Piece], tuning: Tuning, number: Int, using rng: inout SeededRandom) -> Level {
        let platform = loop[0]
        let start = platform.ends.first { $0.heading == Cell(1, 0, 0) } ?? platform.ends[0]
        var stations = [Station(cell: platform.cell, kind: .platform)]
        for (order, kind) in [StationKind.tunnel, .photo].enumerated() {
            let target = loop.count * (order + 1) / 3
            let nearest = loop.indices.dropFirst(2).filter { loop[$0].kind == .straight || loop[$0].kind == .curve }
                .filter { index in !stations.contains { $0.cell == loop[index].cell } }
                .min { abs($0 - target) < abs($1 - target) }
            if let nearest { stations.append(Station(cell: loop[nearest].cell, kind: kind)) }
        }
        var choices = loop.dropFirst().filter { piece in
            tuning.removable.contains(piece.kind) && !stations.contains { $0.cell == piece.cell }
        }
        shuffle(&choices, using: &rng)
        let holes = Array(choices.prefix(tuning.removed))
        var tray = holes.map(\.kind)
        for _ in 0..<tuning.decoys {
            tray.append(tuning.removable[Int(rng.next() % UInt64(tuning.removable.count))])
        }
        return Level(number: number, size: tuning.size, loop: loop, start: start, stations: stations, holes: holes,
                     supports: supports(under: loop), tray: tray.sorted { $0.rawValue < $1.rawValue })
    }

    /// Columns of bare blocks from each track block down to the ground,
    /// stopping where the car needs the space.
    private static func supports(under loop: [Piece]) -> [Cell] {
        var blocks = Set(loop.map(\.cell))
        let open = Set(loop.flatMap(\.open))
        var supports: [Cell] = []
        for piece in loop {
            var cell = piece.cell &- up
            while cell.y >= 0, !blocks.contains(cell), !open.contains(cell) {
                blocks.insert(cell)
                supports.append(cell)
                cell = cell &- up
            }
        }
        return supports
    }

    // MARK: - Session

    /// A level in play: the blocks the player has set down, by cell, and
    /// every earlier state for undo. Restarts go on the history too.
    struct Session: Sendable {
        let level: Level
        private(set) var placed: [Cell: Piece] = [:]
        private var history: [[Cell: Piece]] = []

        init(level: Level) {
            self.level = level
        }

        var canUndo: Bool { !history.isEmpty }
        var canRestart: Bool { !placed.isEmpty }

        /// Kinds left in the tray and how many of each.
        var tray: [Kind: Int] {
            var left: [Kind: Int] = [:]
            for kind in level.tray { left[kind, default: 0] += 1 }
            for piece in placed.values { left[piece.kind, default: 0] -= 1 }
            return left.filter { $0.value > 0 }
        }

        var pieces: [Piece] { level.fixed + placed.values.sorted { "\($0.cell)" < "\($1.cell)" } }

        var blocks: Set<Cell> { Set(pieces.map(\.cell) + level.supports) }

        func isFixed(_ cell: Cell) -> Bool { blocks.contains(cell) && placed[cell] == nil }

        /// Whether `piece` may go down: one of its kind left, an empty cell
        /// no other block's car needs, and room for its own car.
        func fits(_ piece: Piece) -> Bool {
            guard (tray[piece.kind] ?? 0) > 0, level.contains(piece.cell) else { return false }
            let blocks = blocks
            let open = Set(pieces.flatMap(\.open))
            return !blocks.contains(piece.cell) && !open.contains(piece.cell)
                && piece.open.allSatisfy { $0.y >= 0 && !blocks.contains($0) }
        }

        /// Track ends with nothing joined to them yet.
        var looseEnds: [JointSide] {
            let ends = pieces.flatMap(\.ends)
            let all = Set(ends)
            return ends.filter { !all.contains($0.turned) }
        }

        /// Ways to set a block of `kind` in `cell` that join the track,
        /// most joints first.
        func options(_ kind: Kind, at cell: Cell) -> [Piece] {
            guard (tray[kind] ?? 0) > 0 else { return [] }
            let loose = Set(looseEnds.map(\.turned))
            var joined: [(piece: Piece, joints: Int)] = []
            for pose in poses[kind.rawValue].indices {
                let piece = Piece(kind: kind, pose: pose, cell: cell)
                let joints = piece.ends.filter { loose.contains($0) }.count
                if joints > 0, fits(piece) { joined.append((piece, joints)) }
            }
            return joined.sorted { $0.joints != $1.joints ? $0.joints > $1.joints : $0.piece.pose < $1.piece.pose }
                .map(\.piece)
        }

        /// Empty cells where some block in the tray would join the track.
        var spots: Set<Cell> {
            var cells = Set<Cell>()
            let kinds = Array(tray.keys)
            for end in looseEnds {
                for piece in RailsRules.pieces(entering: end.turned, kinds: kinds) where fits(piece) {
                    cells.insert(piece.cell)
                }
            }
            return cells
        }

        @discardableResult
        mutating func place(_ piece: Piece) -> Bool {
            guard fits(piece) else { return false }
            history.append(placed)
            placed[piece.cell] = piece
            return true
        }

        /// Back to the tray.
        @discardableResult
        mutating func remove(at cell: Cell) -> Bool {
            guard placed[cell] != nil else { return false }
            history.append(placed)
            placed[cell] = nil
            return true
        }

        mutating func undo() {
            if let last = history.popLast() { placed = last }
        }

        mutating func restart() {
            guard canRestart else { return }
            history.append(placed)
            placed = [:]
        }

        enum Hint: Equatable {
            case place(Piece)
            case remove(Cell)
        }

        /// The next missing block of the level's own track, in ride order;
        /// or, when a block the player set is in its way, that block.
        var hint: Hint? {
            guard let next = level.loop.first(where: { level.holes.contains($0) && placed[$0.cell] != $0 }) else {
                return nil
            }
            if fits(next) { return .place(next) }
            if placed[next.cell] != nil { return .remove(next.cell) }
            let stray = placed.values.filter { !level.holes.contains($0) }
            let blocking = stray.first {
                $0.kind == next.kind || $0.open.contains(next.cell) || next.open.contains($0.cell)
            }
            return (blocking ?? stray.first).map { .remove($0.cell) }
        }

        /// The car's ride over the track as it stands.
        var run: Run {
            RailsRules.run(pieces, from: level.start, stations: level.stations.map(\.cell))
        }
    }
}
