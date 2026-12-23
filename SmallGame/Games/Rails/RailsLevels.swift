import Foundation

nonisolated extension RailsRules {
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
        /// Every block of the coaster once, in the order the car first reaches it, the platform first.
        let loop: [Piece]
        /// Where the car stands on the platform, about to roll.
        let start: JointSide
        let stations: [Station]
        /// The blocks taken out: one solution.
        let holes: [Piece]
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
        /// The room the coaster is grown in; the level is cut down to what it uses.
        let size: Cell
        let length: ClosedRange<Int>
        /// Kinds that may be taken out.
        let removable: [Kind]
        /// The coaster must ride a side face sideways somewhere.
        let side: Bool
        /// The coaster must ride upside down somewhere.
        let inverted: Bool
        /// The coaster crosses itself once, on a cross.
        let crossing: Bool
    }

    /// The first level whose coaster may cross itself.
    static let firstCrossing = 50

    static func tuning(level: Int) -> Tuning {
        let level = max(1, level)
        let crossing = level >= firstCrossing && level.isMultiple(of: 3)
        let width = crossing ? 8 : 6 + Int(DifficultyCurve.value(at: level, from: 0, to: 2.99))
        let shortest = Int(DifficultyCurve.value(at: level, from: 10, to: 20)) + (crossing ? 4 : 0)
        let removable: [Kind] = level < 20 ? [.straight, .curve] : level < 60 ? [.straight, .curve, .valley]
            : level < 120 ? [.straight, .curve, .valley, .crest] : Kind.allCases
        return Tuning(removed: min(8, max(1, Int(DifficultyCurve.value(at: level, from: 1.5, to: 8.99)))),
                      decoys: max(0, Int(DifficultyCurve.value(at: level, from: -0.6, to: 3.4))),
                      size: Cell(width, 4, crossing ? width : width - 1), length: shortest...(shortest + 8),
                      removable: removable, side: level >= 10, inverted: level >= 30, crossing: crossing)
    }

    /// Level `number`: the same for everyone, seeded by the number.
    static func level(_ number: Int) -> Level {
        let number = max(1, number)
        let tuning = tuning(level: number)
        var rng = seed(number)
        let grown = coaster(number, tuning: tuning, using: &rng)
        return carve(trimmed(grown.loop, start: grown.start), tuning: tuning, number: number, using: &rng)
    }

    private static func seed(_ number: Int) -> SeededRandom {
        SeededRandom(seed: UInt64(number) &* 0x9E37_79B9_7F4A_7C15 ^ 0x2545_F491_4F6C_DD1D)
    }

    private static func coaster(_ number: Int, tuning: Tuning,
                                using rng: inout SeededRandom) -> (loop: [Piece], start: JointSide) {
        let taken = [number - 2, number - 1, number + 1, number + 2]
            .filter { $0 >= 1 && $0 % 3 < number % 3 && Self.tuning(level: $0).crossing == tuning.crossing }
            .map { neighbor in
                var other = seed(neighbor)
                return outline(coaster(neighbor, tuning: Self.tuning(level: neighbor), using: &other).loop)
            }
        var grown = closed(tuning, using: &rng)
        for _ in 0..<8 where taken.contains(outline(grown.loop)) { grown = closed(tuning, using: &rng) }
        return grown
    }

    private static func closed(_ tuning: Tuning, using rng: inout SeededRandom) -> (loop: [Piece], start: JointSide) {
        while true {
            if let grown = grow(tuning, using: &rng) { return grown }
        }
    }

    private static func outline(_ loop: [Piece]) -> [[Int]] {
        loop.filter { $0.kind != .straight }.map { [$0.kind.rawValue] + Set($0.ends.map(\.normal.y)).sorted() }
            .sorted { $0.lexicographicallyPrecedes($1) }
    }

    // MARK: - Growing a coaster

    private struct Growth {
        let tuning: Tuning
        /// This try's room, near the tuning's size, and the length it heads home at.
        let room: Cell
        let home: Int
        let start: JointSide
        /// Cells blocks fill, and how many cars need each cell kept clear,
        /// over the room and one cell round it (not below the ground).
        var filled: [Bool]
        var needed: [Int8]
        var loop: [Piece] = []
        var used = [Int](repeating: 0, count: Kind.allCases.count)
        /// Blocks riding a side face sideways, and blocks hanging upside down.
        var sideways = 0, hanging = 0
        var budget = 150

        init(tuning: Tuning, room: Cell, home: Int, start: JointSide) {
            self.tuning = tuning
            self.room = room
            self.home = home
            self.start = start
            let cells = (room.x + 2) * (room.y + 1) * (room.z + 2)
            filled = Array(repeating: false, count: cells)
            needed = Array(repeating: 0, count: cells)
        }

        func contains(_ cell: Cell) -> Bool {
            cell.x >= 0 && cell.y >= 0 && cell.z >= 0 && cell.x < room.x && cell.y < room.y && cell.z < room.z
        }

        /// A cell in the room or one round it.
        private func index(_ cell: Cell) -> Int {
            cell.x + 1 + (room.x + 2) * (cell.y + (room.y + 1) * (cell.z + 1))
        }

        func fits(_ piece: Piece) -> Bool {
            guard piece.kind != .cross, used[piece.kind.rawValue] < box[piece.kind] ?? 0,
                  tuning.inverted || !RailsRules.hangs(piece) else { return false }
            let shape = piece.shape
            for offset in shape.solid {
                let cell = offset &+ piece.cell
                guard contains(cell), !filled[index(cell)], needed[index(cell)] == 0 else { return false }
            }
            for offset in shape.open {
                let cell = offset &+ piece.cell
                guard cell.y >= 0, !filled[index(cell)] else { return false }
            }
            return true
        }

        mutating func add(_ piece: Piece) {
            loop.append(piece)
            mark(piece, 1)
        }

        mutating func removeLast() {
            guard let piece = loop.popLast() else { return }
            mark(piece, -1)
        }

        private mutating func mark(_ piece: Piece, _ step: Int) {
            count(piece, step)
            let shape = piece.shape
            for offset in shape.solid { filled[index(offset &+ piece.cell)] = step > 0 }
            for offset in shape.open { needed[index(offset &+ piece.cell)] += Int8(step) }
        }

        /// A straight already in the loop that the car heading through
        /// `side` would run across square, on the same face: it can become
        /// the level's cross.
        func crossing(at side: JointSide) -> (index: Int, cross: Piece)? {
            guard tuning.crossing, used[Kind.cross.rawValue] == 0 else { return nil }
            let cell = inLine(side)
            guard let index = loop.indices.dropFirst().first(where: { loop[$0].cell == cell }),
                  loop[index].kind == .straight,
                  let cross = pieces(entering: side, kinds: [.cross]).first,
                  Set(loop[index].ends).isSubset(of: cross.ends) else { return nil }
            return (index, cross)
        }

        /// Where the car would come in square across a straight already
        /// laid, with room on both sides of it: heading into the straight.
        var approaches: [JointSide] {
            loop.dropFirst().filter { $0.kind == .straight }.flatMap { piece -> [JointSide] in
                let normal = piece.ends[0].normal
                let across = RailsRules.cross(normal, piece.ends[0].heading)
                return [across, Cell.zero &- across].filter { free(piece.cell &+ $0) && free(piece.cell &- $0) }
                    .map { JointSide(point: piece.cell &* 2 &+ normal &+ $0, normal: normal, heading: Cell.zero &- $0) }
            }
        }

        func free(_ cell: Cell) -> Bool { contains(cell) && !filled[index(cell)] && needed[index(cell)] == 0 }

        mutating func swap(_ index: Int, to piece: Piece) {
            count(loop[index], -1)
            count(piece, 1)
            loop[index] = piece
        }

        private mutating func count(_ piece: Piece, _ step: Int) {
            used[piece.kind.rawValue] += step
            if RailsRules.ridesSideways(piece) { sideways += step }
            if RailsRules.hangs(piece) { hanging += step }
        }

        /// How much more likely `piece` is to be tried next: blocks that
        /// bring something the coaster still lacks go first.
        func boost(_ piece: Piece) -> Double {
            var boost = 1.0
            if piece.kind == .valley || piece.kind == .crest, used[piece.kind.rawValue] == 0 { boost *= 4 }
            if tuning.side, sideways == 0, RailsRules.ridesSideways(piece) { boost *= 4 }
            if tuning.inverted, hanging == 0, RailsRules.hangs(piece) { boost *= 4 }
            return boost
        }

        /// The fewest blocks home from `side`; while the level still wants
        /// its cross, by way of one of `approaches` (a guess: a straight
        /// laid later could give a shorter way).
        func route(from side: JointSide, via approaches: [JointSide]) -> Int {
            guard seeking else { return gap(from: side, to: start) }
            return approaches.map { gap(from: side, to: $0) + gap(from: $0.moved(by: $0.heading &* 2), to: start) }
                .min() ?? gap(from: side, to: start) + 4
        }

        var seeking: Bool {
            tuning.crossing && used[Kind.cross.rawValue] == 0 && loop.count >= tuning.length.lowerBound / 3
        }

        /// Everything the level asks of its coaster is in, bar the cross.
        var ready: Bool {
            used[Kind.valley.rawValue] > 0 && used[Kind.crest.rawValue] > 0 && (!tuning.side || sideways > 0)
                && (!tuning.inverted || hanging > 0)
        }

        var closes: Bool {
            tuning.length.contains(loop.count) && ready && (used[Kind.cross.rawValue] > 0) == tuning.crossing
        }
    }

    private static let weights: [Kind: Double] = [.straight: 3, .curve: 2, .valley: 1.6, .crest: 1.6]

    /// A random closed coaster from a platform on the ground, or nil when
    /// this try ran out of steps.
    private static func grow(_ tuning: Tuning, using rng: inout SeededRandom) -> (loop: [Piece], start: JointSide)? {
        let room = Cell(min(8, tuning.size.x - 1 + Int(rng.next() % 3)), tuning.size.y,
                        min(8, tuning.size.z - 1 + Int(rng.next() % 3)))
        let home = tuning.length.lowerBound + Int(rng.next() % 5)
        let margin = tuning.crossing ? 3 : 0
        let cell = Cell(margin + Int(rng.next() % UInt64(max(1, room.x - 1 - 2 * margin))), 0,
                        margin + Int(rng.next() % UInt64(max(1, room.z - 2 * margin))))
        guard let platform = poses[Kind.straight.rawValue].indices.map({ Piece(kind: .straight, pose: $0, cell: cell) })
            .first(where: { $0.ends.contains { $0.normal == up && $0.heading == Cell(1, 0, 0) } }),
            let entry = platform.ends.firstIndex(where: { $0.heading == Cell(1, 0, 0) }) else { return nil }
        var growth = Growth(tuning: tuning, room: room, home: home, start: platform.ends[entry])
        growth.add(platform)
        guard extend(&growth, from: platform.ends[partner(entry)].turned, using: &rng) else { return nil }
        return (growth.loop, growth.start)
    }

    /// Lays blocks on from `side` until the coaster closes on the
    /// platform; false when this branch can't (or the try ran out).
    private static func extend(_ growth: inout Growth, from side: JointSide, using rng: inout SeededRandom) -> Bool {
        growth.budget -= 1
        guard growth.budget > 0 else { return false }
        if side == growth.start { return growth.closes }
        let approaches = growth.seeking ? growth.approaches : []
        let slack = growth.tuning.length.upperBound - growth.loop.count - growth.route(from: side, via: approaches)
        guard slack >= 0 else { return false }
        if let crossing = growth.crossing(at: side) {
            let straight = growth.loop[crossing.index]
            growth.swap(crossing.index, to: crossing.cross)
            let entry = crossing.cross.ends.firstIndex(of: side) ?? 0
            if extend(&growth, from: crossing.cross.ends[partner(entry)].turned, using: &rng) { return true }
            growth.swap(crossing.index, to: straight)
        }
        for (piece, next) in order(side, slack: slack, via: approaches, growth: growth, using: &rng) {
            growth.add(piece)
            if extend(&growth, from: next, using: &rng) { return true }
            growth.removeLast()
        }
        return false
    }

    /// The blocks that fit on at `side`, each with the side the car
    /// leaves it by, in the order to try them: weighted random at first;
    /// then toward a straight to cross while the level still wants its
    /// cross; once long enough (or out of slack), home.
    private static func order(_ side: JointSide, slack: Int, via approaches: [JointSide], growth: Growth,
                              using rng: inout SeededRandom) -> [(piece: Piece, next: JointSide)] {
        let homeward = growth.seeking || growth.loop.count >= growth.home && (growth.ready || slack <= 1)
        let keyed = moves(entering: side).filter { growth.fits($0.piece) }.map { piece, next in
            var key = -log(max(rng.unit(), 1e-9)) / ((weights[piece.kind] ?? 1) * growth.boost(piece))
            if homeward { key += Double(growth.route(from: next, via: approaches)) }
            return (piece: piece, next: next, key: key)
        }
        return keyed.sorted { $0.key < $1.key }.map { ($0.piece, $0.next) }
    }

    /// The coaster moved to the grid's corner, the grid cut to fit it.
    private static func trimmed(_ loop: [Piece], start: JointSide) -> (loop: [Piece], start: JointSide, size: Cell) {
        let cells = loop.flatMap(\.solid)
        let low = cells.reduce(cells[0]) { pointwiseMin($0, $1) }
        let high = cells.reduce(cells[0]) { pointwiseMax($0, $1) }
        let shift = Cell(-low.x, 0, -low.z)
        return (loop.map { $0.moved(by: shift) }, start.moved(by: shift &* 2), Cell(high.x - low.x + 1, high.y + 1,
                                                                                    high.z - low.z + 1))
    }

    // MARK: - Taking blocks out

    private static func carve(_ grown: (loop: [Piece], start: JointSide, size: Cell), tuning: Tuning, number: Int,
                              using rng: inout SeededRandom) -> Level {
        let loop = grown.loop
        var stations = [Station(cell: loop[0].cell, kind: .platform)]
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
        var inPlay = loop.map(\.kind)
        for _ in 0..<tuning.decoys {
            let room = tuning.removable.filter { kind in inPlay.filter { $0 == kind }.count < box[kind] ?? 0 }
            guard !room.isEmpty else { break }
            let decoy = room[Int(rng.next() % UInt64(room.count))]
            tray.append(decoy)
            inPlay.append(decoy)
        }
        return Level(number: number, size: grown.size, loop: loop, start: grown.start, stations: stations,
                     holes: holes, tray: tray.sorted { $0.rawValue < $1.rawValue })
    }
}
