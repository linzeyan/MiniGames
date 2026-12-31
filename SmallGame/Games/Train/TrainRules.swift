import Foundation

/// Pure rules for "Cane Train", after Nokia's Snake: a sugar-mill steam
/// engine hauls cane across a field one cell a beat. Each bundle it collects
/// hitches on another car; running into the field's bank or its own cars
/// derails it. Every fifth bundle a popsicle turns up for a few seconds.
enum TrainRules {
    static let columns = 13
    /// The engine and two cars.
    static let startLength = 3
    static let caneScore = 10
    static let popsicleScore = 50
    static let popsicleEvery = 5
    /// Seconds a popsicle stays out before it melts.
    static let popsicleLife: Double = 6
    /// Swipes held for the coming beats. Two is a U-turn flicked inside one
    /// beat; Nokia's one-slot buffer swallowed the second half of it.
    static let turnBuffer = 2

    /// Swipe directions are the train's headings: up is toward the top of
    /// the field, where rows count up.
    typealias Direction = SwipeReader.Direction

    struct Cell: Hashable {
        let x: Int
        let y: Int
    }

    static let directions: [Direction] = [.up, .down, .left, .right]

    /// Seconds per cell. Bundles are this game's levels on the shared curve
    /// (the one being chased is level `canes + 1`): 0.22 to start, slower
    /// than the old 0.18 opening, and barely quicker by the fortieth. The
    /// 13-column field holds about 300 cars before it fills, so 400 is set
    /// past reach at 0.05 to bring 300 to the old ceiling, 0.085.
    static func stepInterval(canes: Int) -> Double {
        DifficultyCurve.value(at: canes + 1, from: 0.22, to: 0.05)
    }

    static func opposite(_ direction: Direction) -> Direction {
        switch direction {
        case .up: .down
        case .down: .up
        case .left: .right
        case .right: .left
        }
    }

    static func neighbor(of cell: Cell, toward direction: Direction) -> Cell {
        switch direction {
        case .up: Cell(x: cell.x, y: cell.y + 1)
        case .down: Cell(x: cell.x, y: cell.y - 1)
        case .left: Cell(x: cell.x - 1, y: cell.y)
        case .right: Cell(x: cell.x + 1, y: cell.y)
        }
    }

    struct Popsicle: Equatable {
        let cell: Cell
        var timeLeft: Double
    }

    enum Event: Equatable {
        case moved
        /// A bundle of cane: points now, a car on the next beat.
        case collected
        case popsicleAppeared
        case popsicleEaten
        /// Ran into the bank or its own cars; the train didn't move.
        case derailed
        /// No free cell is left for the next bundle: the run ends, score kept.
        case filled
    }

    /// The field and everything on it: the train engine first, its heading
    /// and the swipes queued for it, the cane, and any popsicle.
    struct Board {
        let columns: Int
        let rows: Int
        /// Engine first, then each car back to the last.
        private(set) var train: [Cell]
        private(set) var heading: Direction
        /// Swipes waiting for their beat, oldest first.
        private(set) var turns: [Direction] = []
        private(set) var cane: Cell?
        private(set) var popsicle: Popsicle?
        private(set) var canes = 0
        private(set) var score = 0
        private(set) var isOver = false
        /// Ghost Train: the engine runs straight through its own cars.
        var isGhost = false
        /// Cars owed for cane collected: the last car holds still a beat for
        /// each, and the new car fills in behind the rest as they pull away.
        private var growth = 0
        private var rng: SeededRandom

        /// A fresh run: the engine and its cars at the bottom middle, heading
        /// up. `canes` above 0 opens as if that many bundles in — their beat
        /// and score, their cars hitching on over the first beats — for the
        /// `-train.canes` debug hook.
        init(columns: Int = TrainRules.columns, rows: Int, seed: UInt64, canes: Int = 0) {
            let head = Cell(x: columns / 2, y: TrainRules.startLength)
            self.init(columns: columns, rows: rows,
                      train: (0..<TrainRules.startLength).map { Cell(x: head.x, y: head.y - $0) },
                      heading: .up, seed: seed)
            self.canes = canes
            score = canes * TrainRules.caneScore
            growth = canes
        }

        /// A train already under way. The cane goes where given, else on a
        /// random free cell.
        init(columns: Int, rows: Int, train: [Cell], heading: Direction,
             cane: Cell? = nil, popsicle: Cell? = nil, seed: UInt64 = 1) {
            self.columns = columns
            self.rows = rows
            self.train = train
            self.heading = heading
            self.popsicle = popsicle.map { Popsicle(cell: $0, timeLeft: TrainRules.popsicleLife) }
            var rng = SeededRandom(seed: seed)
            self.cane = cane ?? Self.freeCell(columns: columns, rows: rows,
                                              taken: Set(train + [popsicle].compactMap { $0 }), using: &rng)
            self.rng = rng
        }

        var interval: Double {
            TrainRules.stepInterval(canes: canes)
        }

        /// Cells the engine would crash into next beat: the whole train but
        /// the last car, which pulls out of its cell on the same beat — unless
        /// it's holding still for a new car.
        var obstacles: Set<Cell> {
            isGhost ? [] : Set(growth > 0 ? train : train.dropLast())
        }

        func contains(_ cell: Cell) -> Bool {
            (0..<columns).contains(cell.x) && (0..<rows).contains(cell.y)
        }

        /// Queues a swipe for a coming beat. Dropped when the buffer is full,
        /// or when it's the way the train will already be heading, or
        /// straight back into its own cars — one slip shouldn't end a run.
        @discardableResult
        mutating func turn(_ direction: Direction) -> Bool {
            let current = turns.last ?? heading
            guard !isOver, turns.count < TrainRules.turnBuffer, direction != current,
                  direction != TrainRules.opposite(current) else { return false }
            turns.append(direction)
            return true
        }

        /// One beat: take the next queued turn, move a cell, and collect
        /// whatever is there.
        mutating func step() -> [Event] {
            guard !isOver else { return [] }
            if !turns.isEmpty {
                heading = turns.removeFirst()
            }
            let next = TrainRules.neighbor(of: train[0], toward: heading)
            guard contains(next), !obstacles.contains(next) else {
                isOver = true
                return [.derailed]
            }
            train.insert(next, at: 0)
            if growth > 0 {
                growth -= 1
            } else {
                train.removeLast()
            }
            var events: [Event] = [.moved]
            if next == cane {
                canes += 1
                score += TrainRules.caneScore
                growth += 1
                events.append(.collected)
                cane = freeCell()
                guard cane != nil else {
                    isOver = true
                    return events + [.filled]
                }
                if canes % TrainRules.popsicleEvery == 0, popsicle == nil, let cell = freeCell() {
                    popsicle = Popsicle(cell: cell, timeLeft: TrainRules.popsicleLife)
                    events.append(.popsicleAppeared)
                }
            } else if next == popsicle?.cell {
                score += TrainRules.popsicleScore
                popsicle = nil
                events.append(.popsicleEaten)
            }
            return events
        }

        /// Lets `seconds` of play pass: a popsicle left out melts away.
        mutating func advance(by seconds: Double) {
            popsicle?.timeLeft -= seconds
            if let popsicle, popsicle.timeLeft <= 0 {
                self.popsicle = nil
            }
        }

        /// A random cell clear of the train, the cane and the popsicle.
        private mutating func freeCell() -> Cell? {
            Self.freeCell(columns: columns, rows: rows,
                          taken: Set(train + [cane, popsicle?.cell].compactMap { $0 }), using: &rng)
        }

        private static func freeCell(columns: Int, rows: Int, taken: Set<Cell>,
                                     using rng: inout SeededRandom) -> Cell? {
            let free = (0..<rows).flatMap { y in (0..<columns).map { Cell(x: $0, y: y) } }
                .filter { !taken.contains($0) }
            guard !free.isEmpty else { return nil }
            return free[Int(rng.next() % UInt64(free.count))]
        }
    }

    // MARK: - Demo driver

    /// The `-train.demo` driver: the shortest way to the cane or a popsicle,
    /// and with neither in reach, the turn into the most open room — the
    /// longest run left. Lets a simulator without touch show play instead
    /// of a crash a few seconds in.
    static func autopilot(_ board: Board) -> Direction? {
        let blocked = board.obstacles
        let isOpen = { (cell: Cell) in board.contains(cell) && !blocked.contains(cell) }
        let options = directions.filter { isOpen(neighbor(of: board.train[0], toward: $0)) }
        let targets = Set([board.cane, board.popsicle?.cell].compactMap { $0 })
        var firstStep: [Cell: Direction] = [:]
        var queue: [Cell] = []
        for direction in options {
            let cell = neighbor(of: board.train[0], toward: direction)
            firstStep[cell] = direction
            queue.append(cell)
        }
        var index = 0
        while index < queue.count {
            let cell = queue[index]
            index += 1
            if targets.contains(cell) {
                return firstStep[cell]
            }
            for direction in directions {
                let next = neighbor(of: cell, toward: direction)
                if isOpen(next), firstStep[next] == nil {
                    firstStep[next] = firstStep[cell]
                    queue.append(next)
                }
            }
        }
        return options.map { ($0, room(from: neighbor(of: board.train[0], toward: $0), isOpen: isOpen)) }
            .max { $0.1 < $1.1 }?.0
    }

    /// Open cells reachable from `start`.
    private static func room(from start: Cell, isOpen: (Cell) -> Bool) -> Int {
        var seen: Set<Cell> = [start]
        var stack = [start]
        while let cell = stack.popLast() {
            for direction in directions {
                let next = neighbor(of: cell, toward: direction)
                if isOpen(next), seen.insert(next).inserted {
                    stack.append(next)
                }
            }
        }
        return seen.count
    }
}
