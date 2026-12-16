import Foundation

/// Builds one level the way the plan says: drop the ball, put a part where
/// it goes so it goes somewhere else, again and again; set the beaker where
/// the ball finally falls; take some parts out into the tray. Every step is
/// a full run of the world, so the level is known to work, and known not
/// to work with the tray parts missing.
nonisolated struct LevelBuilder {
    typealias Rules = MachineRules
    typealias Piece = Rules.Piece
    typealias Cell = Rules.Cell

    let number: Int
    let tuning: Rules.Tuning
    var rng: SeededRandom
    private var pieces: [Piece] = []
    private var chain: [Piece] = []
    private var world = Rules.World(pieces: [])
    /// The piece whose ball the chain follows now: the hopper, then a
    /// domino row, seesaw or gate that set its own ball going.
    private var owner = Piece(kind: .hopper, cell: Cell(x: 0, y: 0))
    /// When the followed ball left the last part.
    private var since = 0.0
    private var runs = 0

    /// Runs one attempt may spend growing its chain, stepping back a part
    /// when the ball has nowhere left to go.
    static let budget = 160

    /// How far the first ball is moved either way to check a machine
    /// doesn't work only by a hair, in cells.
    static let nudge = 0.002

    /// A trial run stops here: a working machine finishes well inside it.
    static let trialLimit = 16.0

    private struct Saved {
        var pieces: [Piece]
        var chain: [Piece]
        var world: Rules.World
        var owner: Piece
        var since: Double
    }

    init(number: Int, tuning: Rules.Tuning, rng: SeededRandom) {
        self.number = number
        self.tuning = tuning
        self.rng = rng
    }

    static let weights: [Rules.Kind: Double] = [
        .ramp: 3, .longRamp: 2, .spring: 1.2, .belt: 1.5, .fan: 1.4, .funnel: 1, .dominoes: 1.2, .seesaw: 1,
        .tube: 0.8, .gate: 0.7
    ]

    mutating func build() -> Rules.Level? {
        owner = Piece(kind: .hopper, cell: Cell(x: 1 + rng.below(Rules.columns - 2), y: Rules.rows - 1))
        pieces = [owner]
        world = Rules.run(pieces, tracks: true)
        since = 0
        let forced = rng.below(max(1, tuning.chain - 1))
        var saved: [Saved] = []
        while runs < Self.budget {
            if chain.count == tuning.chain {
                let before = Saved(pieces: pieces, chain: chain, world: world, owner: owner, since: since)
                if placeBeaker(), let level = finish() { return level }
                (pieces, world) = (before.pieces, before.world)
            } else {
                var kinds = pick(step: chain.count)
                if chain.count == forced, let introduces = tuning.introduces { kinds = [introduces] }
                let before = Saved(pieces: pieces, chain: chain, world: world, owner: owner, since: since)
                if kinds.contains(where: { extend(with: $0) }) {
                    saved.append(before)
                    continue
                }
            }
            guard let back = saved.popLast() else { return nil }
            (pieces, chain, world, owner, since) = (back.pieces, back.chain, back.world, back.owner, back.since)
        }
        return nil
    }

    /// Up to three kinds to try, weighted; the tube and the gate at most
    /// once each and only while enough tray parts can still follow.
    private mutating func pick(step: Int) -> [Rules.Kind] {
        let trayParts = chain.filter(\.kind.isTrayKind).count
        let fixedRoom = tuning.chain - step - (tuning.removed - trayParts) > 0
        var pool = tuning.kinds.filter { kind in
            kind.isTrayKind || (fixedRoom && !chain.contains { $0.kind == kind })
        }
        let low = height < Double(Rules.rows) / 2
        let weight = { (kind: Rules.Kind) in (Self.weights[kind] ?? 1) * (low ? Self.lift[kind] ?? 1 : 1) }
        var picked: [Rules.Kind] = []
        while picked.count < 3, !pool.isEmpty {
            let total = pool.reduce(0) { $0 + weight($1) }
            var roll = rng.unit() * total
            let index = pool.firstIndex { kind in
                roll -= weight(kind)
                return roll < 0
            } ?? pool.count - 1
            picked.append(pool.remove(at: index))
        }
        return picked
    }

    /// Parts that can send a ball back up, favoured once it has fallen to the lower half.
    static let lift: [Rules.Kind: Double] = [.tube: 3, .gate: 3, .seesaw: 2.5, .spring: 1.5, .fan: 1.5]

    /// How high the followed ball was when it left the last part.
    private var height: Double {
        guard let ball = followed else { return 0 }
        return world.paths[ball].first { $0.time >= since }?.position.y ?? 0
    }

    private var followed: Int? {
        world.index(of: owner).flatMap { world.homes[$0] }
    }

    /// The cells the followed ball enters after `since`, first entry each, in time order.
    private func entries() -> [(cell: Cell, time: Double)] {
        guard let ball = followed else { return [] }
        var seen = Set<Cell>()
        var found: [(cell: Cell, time: Double)] = []
        for sample in world.paths[ball] where sample.time > since + 0.02 {
            let cell = sample.position.cell
            guard cell.isOnBoard, cell.y >= 2, !seen.contains(cell) else { continue }
            seen.insert(cell)
            if world.firstVisit[cell.index] >= since { found.append((cell, sample.time)) }
        }
        return found
    }

    /// Where the followed ball falls through a cell's top near its middle:
    /// a beaker or a button cup set there catches it.
    private func crossings() -> [Cell] {
        guard let ball = followed else { return [] }
        let path = world.paths[ball].filter { $0.time > since }
        var found: [Cell] = []
        for (before, after) in zip(path, path.dropFirst()) where after.velocity.y < 0 {
            let top = before.position.y.rounded(.down)
            let row = Int(top) - 1
            guard row >= 0, after.position.y < top else { continue }
            let share = (before.position.y - top) / (before.position.y - after.position.y)
            let x = before.position.x + (after.position.x - before.position.x) * share
            let cell = Cell(x: Int(x.rounded(.down)), y: row)
            if cell.isOnBoard, abs(x - Double(cell.x) - 0.5) <= 0.16, world.firstVisit[cell.index] >= since,
               !taken.contains(cell), !found.contains(cell) {
                found.append(cell)
            }
        }
        return found
    }

    private var taken: Set<Cell> { Set(pieces.flatMap(\.cells)) }

    // MARK: - Growing the chain

    private mutating func extend(with kind: Rules.Kind) -> Bool {
        let entries = entries()
        let crossings = kind == .gate ? crossings() : []
        guard !(kind == .gate ? crossings.isEmpty : entries.isEmpty) else { return false }
        var tried = 0
        for _ in 0..<40 where tried < 6 {
            let candidate = kind == .gate
                ? gate(at: crossings[rng.below(crossings.count)])
                : propose(kind, at: entries[min(rng.below(entries.count), rng.below(entries.count))].cell)
            guard let candidate, fits(candidate), reaches(candidate) else { continue }
            tried += 1
            let next = Rules.run(pieces + [candidate], tracks: true, limit: Self.trialLimit)
            runs += 1
            if accept(candidate, in: next) { return true }
        }
        return false
    }

    /// Whether the followed ball's present path runs into `candidate` at
    /// all — a cheap look before a full run. A spring must be met at a
    /// slant: one hit square on bounces the ball in place for ever.
    private func reaches(_ candidate: Piece) -> Bool {
        guard let ball = followed else { return false }
        let shape = Rules.shape(candidate)
        let wind = candidate.kind == .fan ? Rules.World.winds(pieces + [candidate]).last { _ in true } : nil
        for sample in world.paths[ball] where sample.time > since {
            let point = sample.position
            if let wind, wind.zone.contains(point) { return true }
            if let mouth = shape.mouth, (point - mouth).length < 0.3 { return true }
            if let button = shape.button, button.contains(point) { return true }
            for segment in shape.segments
            where Self.distance(point, segment) < Rules.ballRadius + segment.thickness + 0.04 {
                guard let kick = segment.kick else { return true }
                let face = kick * (1 / kick.length)
                let slant = sample.velocity - face * sample.velocity.dot(face)
                return slant.length > 1
            }
        }
        return false
    }

    private static func distance(_ point: Rules.Vec, _ segment: Rules.Segment) -> Double {
        let span = segment.to - segment.from
        let along = min(1, max(0, (point - segment.from).dot(span) / span.dot(span)))
        return (point - segment.from - span * along).length
    }

    private mutating func propose(_ kind: Rules.Kind, at cell: Cell) -> Piece? {
        let pose = rng.below(kind.poses)
        switch kind {
        case .fan:
            let dir = Rules.Dir(rawValue: pose) ?? .up
            let distance = 1 + rng.below(3)
            let back = Cell(x: dir.step.x * distance, y: dir.step.y * distance)
            return Piece(kind: .fan, cell: cell - back, pose: pose)
        case .tube:
            let free = (0..<(Rules.columns * Rules.rows)).map { Cell(x: $0 % Rules.columns, y: $0 / Rules.columns) }
                .filter { world.firstVisit[$0.index] == .infinity && abs($0.x - cell.x) + abs($0.y - cell.y) >= 3 }
            let high = free.filter { $0.y >= Rules.rows / 2 }
            let pool = high.isEmpty ? free : high
            guard !pool.isEmpty else { return nil }
            return Piece(kind: .tube, cell: cell, pose: pose, partner: pool[rng.below(pool.count)])
        default:
            let body = Piece(kind: kind, cell: .init(x: 0, y: 0), pose: pose).body
            return Piece(kind: kind, cell: cell - body[rng.below(body.count)], pose: pose)
        }
    }

    /// A gate whose button catches the ball at `button`, its own ball held somewhere untouched.
    private mutating func gate(at button: Cell) -> Piece? {
        let pose = rng.below(2)
        let spots = (0..<(Rules.columns * Rules.rows)).map { Cell(x: $0 % Rules.columns, y: $0 / Rules.columns) }
            .filter { spot in
                let body = [spot, spot + Cell(x: 1, y: 0)]
                return body.allSatisfy { $0.isOnBoard && world.firstVisit[$0.index] == .infinity && $0 != button }
            }
        let high = spots.filter { $0.y >= Rules.rows / 2 }
        let pool = high.isEmpty ? spots : high
        guard !pool.isEmpty else { return nil }
        return Piece(kind: .gate, cell: pool[rng.below(pool.count)], pose: pose, partner: button)
    }

    private func fits(_ piece: Piece) -> Bool {
        let cells = piece.cells
        guard piece.isInside, Set(cells).count == cells.count, taken.isDisjoint(with: cells) else { return false }
        return changed(by: piece).allSatisfy { world.firstVisit[$0.index] >= since }
    }

    /// The cells whose walls or wind the piece changes: its own, and any
    /// fan's reach it adds or cuts short.
    private func changed(by piece: Piece) -> [Cell] {
        let before = Set(Rules.World.winds(pieces).flatMap(\.cells))
        let after = Set(Rules.World.winds(pieces + [piece]).flatMap(\.cells))
        return piece.cells + before.symmetricDifference(after).sorted { $0.index < $1.index }
    }

    /// Keeps `candidate` if the followed ball reaches it and goes on
    /// somewhere new, or — for a domino row, seesaw or gate — its own ball does.
    private mutating func accept(_ candidate: Piece, in next: Rules.World) -> Bool {
        guard next.outcome != .timedOut, let index = next.index(of: candidate), let touch = next.touches[index],
              let ownerIndex = next.index(of: owner), touch.ball == next.homes[ownerIndex], touch.first >= since - 0.01
        else { return false }
        let switches = [.dominoes, .seesaw, .gate].contains(candidate.kind)
        let newOwner = switches ? candidate : owner
        guard let newIndex = next.index(of: newOwner), let ball = next.homes[newIndex] else { return false }
        let leftAt = switches ? next.woke[ball] : touch.last
        guard let leftAt, moves(next.paths[ball], after: leftAt) else { return false }
        let saved = (pieces, chain, world, owner, since)
        pieces.append(candidate)
        chain.append(candidate)
        world = next
        owner = newOwner
        since = leftAt
        if chain.count == tuning.chain, crossings().isEmpty {
            (pieces, chain, world, owner, since) = saved
            return false
        }
        return true
    }

    private func moves(_ path: [Rules.Sample], after time: Double) -> Bool {
        let later = path.filter { $0.time >= time }
        guard let start = later.first, let end = later.last, end.time - start.time >= 0.25 else { return false }
        return later.contains { ($0.position - start.position).length >= 1.5 }
    }

    // MARK: - Finishing

    /// Sets the beaker where the followed ball falls, lowest first.
    private mutating func placeBeaker() -> Bool {
        let crossings = crossings()
        let low = crossings.sorted { $0.y < $1.y }.prefix(3)
        let others = (0..<min(3, crossings.count)).map { _ in crossings[rng.below(crossings.count)] }
        for cell in low + others {
            let beaker = Piece(kind: .beaker, cell: cell)
            let next = Rules.run(pieces + [beaker], tracks: true, limit: Self.trialLimit)
            runs += 3
            if next.outcome == .caught, works(pieces + [beaker]) {
                pieces.append(beaker)
                world = next
                return true
            }
        }
        return false
    }

    /// Takes parts out into the tray and checks the second promise: the
    /// machine without the tray parts doesn't work. (The first — the whole
    /// machine works, also with the first ball a hair to either side — was
    /// checked when the beaker went down.)
    private mutating func finish() -> Rules.Level? {
        var movable = chain.filter(\.kind.isTrayKind)
        guard movable.count >= tuning.removed else { return nil }
        var solution: [Piece] = []
        if let introduces = tuning.introduces, let first = movable.firstIndex(where: { $0.kind == introduces }) {
            solution.append(movable.remove(at: first))
        }
        while solution.count < tuning.removed { solution.append(movable.remove(at: rng.below(movable.count))) }
        solution.sort { lhs, rhs in (chain.firstIndex(of: lhs) ?? 0) < (chain.firstIndex(of: rhs) ?? 0) }
        let fixed = pieces.filter { !solution.contains($0) }
        guard Rules.run(fixed).outcome != .caught else { return nil }
        let blocks = blocks(fixed: fixed)
        let blocked = works(fixed + blocks + solution) && Rules.run(fixed + blocks).outcome != .caught
        let final = blocked ? fixed + blocks : fixed
        let trayKinds = tuning.kinds.filter(\.isTrayKind)
        let decoys = (0..<tuning.decoys).map { _ in trayKinds[rng.below(trayKinds.count)] }
        let tray = (solution.map(\.kind) + decoys).sorted { $0.order < $1.order }
        return Rules.Level(number: number, fixed: final, solution: solution, tray: tray, introduces: tuning.introduces)
    }

    private func works(_ machine: [Piece]) -> Bool {
        [-Self.nudge, Self.nudge, 0].allSatisfy {
            Rules.run(machine, nudge: $0, limit: Self.trialLimit).outcome == .caught
        }
    }

    /// Grey blocks where the working machine never goes, half of them in
    /// the way of the ball when the tray parts are missing.
    private mutating func blocks(fixed: [Piece]) -> [Piece] {
        guard tuning.blocks > 0 else { return [] }
        let bare = Rules.run(fixed, tracks: true)
        let hopper = pieces.first { $0.kind == .hopper }?.cell ?? Cell(x: 0, y: 0)
        let open = (0..<(Rules.columns * Rules.rows)).map { Cell(x: $0 % Rules.columns, y: $0 / Rules.columns) }
            .filter { world.firstVisit[$0.index] == .infinity && !taken.contains($0) && abs($0.x - hopper.x) > 1 }
        var inWay = open.filter { bare.firstVisit[$0.index] < .infinity }
        var elsewhere = open.filter { bare.firstVisit[$0.index] == .infinity }
        var blocks: [Piece] = []
        for _ in 0..<tuning.blocks {
            let useWay = !inWay.isEmpty && (elsewhere.isEmpty || rng.below(2) == 0)
            guard useWay || !elsewhere.isEmpty else { break }
            let cell = useWay
                ? inWay.remove(at: rng.below(inWay.count)) : elsewhere.remove(at: rng.below(elsewhere.count))
            blocks.append(Piece(kind: .block, cell: cell))
        }
        return blocks
    }
}
