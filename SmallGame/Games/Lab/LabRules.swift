import Foundation

/// Pure rules for "Test Tube Sort", after the Water Sort puzzles: layers of
/// colored potion in test tubes, poured tube to tube until each tube holds a
/// single color. No timer and no losing. Level `n` is the same rack for every
/// player — generated from its number and proven solvable before it's dealt.
enum LabRules {
    /// Layers a tube holds.
    static let capacity = 4
    /// Palette size. Twelve colors is fourteen tubes, two rows of seven.
    static let maxColors = 12
    /// The most tubes two rows of seven show.
    static let maxTubes = 14
    /// Positions the solver may visit before giving up on a shuffle.
    static let searchLimit = 20000

    /// A tube's layers, bottom first; each is a palette index.
    typealias Tube = [Int]

    struct Move: Hashable {
        let from: Int
        let to: Int
    }

    /// The rack's stage on `DifficultyCurve`, 0 at level 1 to 20 at level
    /// 400: about sixteen levels a stage through the ramp, one per step past
    /// 200. The half-stage offset keeps a stage edge off the exact 0.05 marks
    /// the curve steps to, where rounding could land either side.
    private static func stage(level: Int) -> Int {
        Int(DifficultyCurve.value(at: level, from: 0.5, to: 20.5))
    }

    /// Two colors to learn the pour; then each new color arrives with a third
    /// spare tube, which a later stage takes away — so a stage never adds
    /// both a color and a tighter rack at once.
    static func colors(level: Int) -> Int {
        min(maxColors, 2 + (stage(level: level) + 1) / 2)
    }

    /// Empty tubes dealt: two is the classic count (one leaves most shuffles
    /// unsolvable), three is the easier half of each color's stages — until
    /// the rack runs out of room for it.
    static func spareTubes(level: Int) -> Int {
        let colors = colors(level: level)
        return stage(level: level).isMultiple(of: 2) || colors + 3 > maxTubes ? 2 : 3
    }

    // MARK: - Pouring

    /// Layers a pour moves: the source's whole top run of one color, as far
    /// as the target has room. Zero when the target is full or topped with
    /// another color, or the source is finished — a done tube is corked.
    static func pourAmount(from source: Tube, to target: Tube) -> Int {
        guard let color = source.last, !isComplete(source), target.count < capacity,
              (target.last ?? color) == color else { return 0 }
        return min(topRun(source), capacity - target.count)
    }

    /// The rack after `move`, or nil when it isn't a legal pour.
    static func pour(_ rack: [Tube], _ move: Move) -> [Tube]? {
        guard move.from != move.to else { return nil }
        let amount = pourAmount(from: rack[move.from], to: rack[move.to])
        guard amount > 0 else { return nil }
        var rack = rack
        rack[move.to] += rack[move.from].suffix(amount)
        rack[move.from].removeLast(amount)
        return rack
    }

    /// Full of one color: done, and corked in the scene.
    static func isComplete(_ tube: Tube) -> Bool {
        tube.count == capacity && Set(tube).count == 1
    }

    static func isSolved(_ rack: [Tube]) -> Bool {
        rack.allSatisfy { $0.isEmpty || isComplete($0) }
    }

    /// Nothing worth pouring is left — every legal pour just shuffles a
    /// tube back and forth — so the scene suggests undo or a restart.
    static func isStuck(_ rack: [Tube]) -> Bool {
        !isSolved(rack) && moves(rack).isEmpty
    }

    /// Pours worth making, those onto a matching color first. Skipped: a
    /// one-color tube into an empty one (it only trades places), and all but
    /// the first empty target (they're alike).
    static func moves(_ rack: [Tube]) -> [Move] {
        let firstEmpty = rack.firstIndex(where: \.isEmpty)
        var onto: [Move] = []
        var into: [Move] = []
        for (from, source) in rack.enumerated() where !source.isEmpty {
            for (to, target) in rack.enumerated() where to != from && pourAmount(from: source, to: target) > 0 {
                if !target.isEmpty {
                    onto.append(Move(from: from, to: to))
                } else if to == firstEmpty, topRun(source) < source.count {
                    into.append(Move(from: from, to: to))
                }
            }
        }
        return onto + into
    }

    enum Hint: Equatable {
        case pour(Move)
        case undo
    }

    /// A level in play: the deal it started from, the rack now, and every
    /// rack before it for undo. Restarts go on the history too, so a
    /// mistaken restart is one undo away.
    struct Session {
        let start: [Tube]
        private(set) var rack: [Tube]
        private var history: [[Tube]] = []
        /// The way to the end the last hint found, for as long as it's followed.
        private var plan: [Move] = []

        init(start: [Tube]) {
            self.start = start
            rack = start
        }

        init(level: Int) {
            self.init(start: LabRules.rack(level: level))
        }

        var canUndo: Bool { !history.isEmpty }
        var canRestart: Bool { rack != start }

        /// Pours if the move is legal; a refused one leaves nothing to undo.
        mutating func pour(_ move: Move) -> Bool {
            guard let next = LabRules.pour(rack, move) else { return false }
            history.append(rack)
            rack = next
            plan = plan.first == move ? Array(plan.dropFirst()) : []
            return true
        }

        /// The next pour of a way through; undo when none is found from here.
        mutating func hint() -> Hint? {
            guard !LabRules.isSolved(rack) else { return nil }
            if plan.isEmpty { plan = LabRules.solve(rack) ?? [] }
            return plan.first.map(Hint.pour) ?? .undo
        }

        mutating func undo() {
            plan = []
            if let last = history.popLast() {
                rack = last
            }
        }

        mutating func restart() {
            guard canRestart else { return }
            plan = []
            history.append(rack)
            rack = start
        }
    }

    private static func topRun(_ tube: Tube) -> Int {
        guard let color = tube.last else { return 0 }
        return tube.reversed().prefix { $0 == color }.count
    }

    // MARK: - Levels

    /// Level `level`'s rack: its colors' layers shuffled into full tubes, then
    /// the spare empties. Seeded by the level number, so a level is the same
    /// rack on every device and every replay. A shuffle the solver can't
    /// finish, or one dealt with a tube already done, is reshuffled.
    static func rack(level: Int) -> [Tube] {
        var rng = SeededRandom(seed: UInt64(level) &* 0x9E37_79B9_7F4A_7C15)
        // A fresh pick of colors each level, so early racks aren't always the same two.
        let palette = shuffled(Array(0..<maxColors), using: &rng).prefix(colors(level: level))
        let layers = palette.flatMap { Array(repeating: $0, count: capacity) }
        while true {
            let dealt = shuffled(layers, using: &rng)
            let rack = stride(from: 0, to: dealt.count, by: capacity).map { Array(dealt[$0..<$0 + capacity]) }
                + Array(repeating: [], count: spareTubes(level: level))
            if !rack.contains(where: isComplete), solve(rack) != nil {
                return rack
            }
        }
    }

    /// Fisher–Yates on our own RNG: the standard library's shuffle may change
    /// between Swift versions, and with it every level.
    private static func shuffled<T>(_ items: [T], using rng: inout SeededRandom) -> [T] {
        var items = items
        for index in stride(from: items.count - 1, to: 0, by: -1) {
            items.swapAt(index, Int(rng.next() % UInt64(index + 1)))
        }
        return items
    }

    // MARK: - Solver

    /// A way to solve `start`, found by depth-first search that never visits
    /// a position twice (tubes compared sorted: which tube holds what doesn't
    /// matter). Nil when there's none — or none within `searchLimit`
    /// positions, which the generator treats the same: it deals again.
    /// Iterative, since a search path can run thousands of pours deep.
    static func solve(_ start: [Tube]) -> [Move]? {
        var seen: Set<[UInt16]> = [key(start)]
        var stack = [(rack: start, options: moves(start), tried: 0)]
        var path: [Move] = []
        while let top = stack.last {
            if isSolved(top.rack) { return path }
            guard seen.count < searchLimit else { return nil }
            guard top.tried < top.options.count else {
                stack.removeLast()
                if !path.isEmpty { path.removeLast() }
                continue
            }
            let move = top.options[top.tried]
            stack[stack.count - 1].tried += 1
            guard let next = pour(top.rack, move), seen.insert(key(next)).inserted else { continue }
            path.append(move)
            stack.append((next, moves(next), 0))
        }
        return nil
    }

    /// A position as sorted tubes, each packed four bits a layer.
    private static func key(_ rack: [Tube]) -> [UInt16] {
        rack.map { $0.reduce(0) { $0 << 4 | UInt16($1 + 1) } }.sorted()
    }
}
