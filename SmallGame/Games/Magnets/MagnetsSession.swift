import Foundation

extension MagnetsRules {
    /// One level in play: the magnets down so far, the bar they've used and
    /// the last roll's trail. Launching never takes anything away, so a miss
    /// goes straight back to setting up with every magnet where it was.
    struct Session {
        let level: Level
        private(set) var magnets: [Magnet] = []
        /// The last roll that didn't make it, kept faint on the desk.
        private(set) var trail: Run?

        init(level: Level) {
            self.level = level
        }

        var board: Board { level.board }
        var used: Double { magnets.reduce(0) { $0 + $1.power } }
        var left: Double { max(0, board.budget - used) }
        var isAtLimit: Bool { board.limit.map { magnets.count >= $0 } ?? false }

        /// How strong a new magnet at `point` may grow: the room on the desk,
        /// the bar left and the count left all have a say.
        func capacity(at point: Vec) -> Double {
            guard !isAtLimit else { return 0 }
            let cap = min(space(at: point, on: board, magnets: magnets), left)
            return cap >= minPower ? cap : 0
        }

        enum Refusal {
            case limit
            case power
            case book
            case room
        }

        /// Why no magnet can start at `point`, if it can't.
        func refusal(at point: Vec) -> Refusal? {
            if isAtLimit { return .limit }
            if left < minPower { return .power }
            if board.books.contains(where: { $0.distance(to: point) < radius(power: minPower) + gap }) { return .book }
            return capacity(at: point) < minPower ? .room : nil
        }

        /// Sets a magnet down, as strong as asked or as the desk allows.
        @discardableResult
        mutating func place(at point: Vec, power: Double) -> Bool {
            let power = min(power, capacity(at: point))
            guard power >= minPower else { return false }
            magnets.append(Magnet(position: point, power: power))
            return true
        }

        /// Whether magnet `index` fits at `point` at its own strength.
        func canMove(_ index: Int, to point: Vec) -> Bool {
            guard magnets.indices.contains(index) else { return false }
            var others = magnets
            let magnet = others.remove(at: index)
            return space(at: point, on: board, magnets: others) + 1e-9 >= magnet.power
        }

        @discardableResult
        mutating func move(_ index: Int, to point: Vec) -> Bool {
            guard canMove(index, to: point) else { return false }
            magnets[index].position = point
            return true
        }

        mutating func remove(_ index: Int) {
            guard magnets.indices.contains(index) else { return }
            magnets.remove(at: index)
        }

        mutating func clear() {
            magnets = []
        }

        /// The magnet under `point`, nearest first, within `reach` of its body.
        func magnet(at point: Vec, reach: Double) -> Int? {
            magnets.indices
                .filter { magnets[$0].position.distance(to: point) <= max(magnets[$0].radius, reach) }
                .min { magnets[$0].position.distance(to: point) < magnets[$1].position.distance(to: point) }
        }

        /// Rolls the ball with the magnets as they are. A miss stays as the trail.
        mutating func launch() -> Run {
            let run = simulate(board, magnets: magnets)
            trail = run.outcome == .cleared ? nil : run
            return run
        }

        /// One magnet of the known answer the desk doesn't have yet: nothing
        /// down within a nudge of it at about its strength.
        var hint: Magnet? {
            level.answer.first { !covers($0) }
        }

        func covers(_ answer: Magnet) -> Bool {
            magnets.contains {
                $0.position.distance(to: answer.position) <= nudge * 2
                    && abs($0.power - answer.power) <= answer.power * powerNudge * 2
            }
        }
    }
}
