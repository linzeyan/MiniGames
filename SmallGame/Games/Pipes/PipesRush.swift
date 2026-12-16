import Foundation

/// Pipe Fixer's timed rush: lay pipes from the queue before the tank opens,
/// then keep ahead of the water. Water running into a side with nothing to
/// take it ends the round; a round that carried the water through enough
/// pipes goes on to the next, faster one, otherwise the run is over.
nonisolated enum PipesRush {
    typealias Cell = PipesRules.Cell
    typealias Pipe = PipesRules.Pipe

    static let width = 7
    static let height = 9
    /// Pieces shown in the queue, the first one next.
    static let visible = 5
    static let cellPoints = 10
    /// Each pipe past the round's target.
    static let bonusPoints = 50
    /// A bridge the water has crossed both ways.
    static let crossPoints = 100
    static let replaceCost = 20
    /// How much faster the water runs once the player asks it to hurry.
    static let fastForward = 6.0

    // MARK: - Knobs

    /// Rounds climb the shared curve 20 levels at a time.
    static func level(round: Int) -> Int { max(1, round) * 20 }

    static func secondsPerCell(round: Int) -> Double {
        DifficultyCurve.value(at: level(round: round), from: 2.2, to: 0.7)
    }

    static func countdown(round: Int) -> Double {
        DifficultyCurve.value(at: level(round: round), from: 20, to: 8)
    }

    static func target(round: Int) -> Int {
        Int(DifficultyCurve.value(at: level(round: round), from: 8, to: 26.99))
    }

    static func obstacles(round: Int) -> Int {
        round < 3 ? 0 : Int(DifficultyCurve.value(at: level(round: round), from: 1, to: 8.99))
    }

    /// The queue's pieces and how often each comes: rush pieces come turned
    /// and don't turn. The bridge lets the water cross its own path.
    static let deck: [(pipe: Pipe, weight: Int)] = [
        (Pipe(shape: .straight, turn: 0), 3), (Pipe(shape: .straight, turn: 1), 3),
        (Pipe(shape: .elbow, turn: 0), 3), (Pipe(shape: .elbow, turn: 1), 3),
        (Pipe(shape: .elbow, turn: 2), 3), (Pipe(shape: .elbow, turn: 3), 3),
        (Pipe(shape: .bridge), 2)
    ]

    static func draw(using rng: inout SeededRandom) -> Pipe {
        var roll = Int(rng.next() % UInt64(deck.reduce(0) { $0 + $1.weight }))
        for entry in deck {
            roll -= entry.weight
            if roll < 0 { return entry.pipe }
        }
        return deck[0].pipe
    }

    // MARK: - Rounds

    struct Round: Equatable {
        let number: Int
        let tank: Cell
        /// The side the tank's water leaves by.
        let outlet: Int
        /// Cells taken by air conditioners and planters.
        let blocked: Set<Cell>
        let target: Int
        let secondsPerCell: Double
        let countdown: Double

        var start: Cell {
            Cell(x: tank.x + PipesRules.steps[outlet].x, y: tank.y + PipesRules.steps[outlet].y)
        }
    }

    /// The tank a cell in from the sides, two from the top and bottom; the
    /// obstacles never next to the tank or the first pipe's cell.
    static func round(_ number: Int, using rng: inout SeededRandom) -> Round {
        let tank = Cell(x: 1 + Int(rng.next() % UInt64(width - 2)), y: 2 + Int(rng.next() % UInt64(height - 4)))
        let outlet = Int(rng.next() % 4)
        let start = Cell(x: tank.x + PipesRules.steps[outlet].x, y: tank.y + PipesRules.steps[outlet].y)
        var blocked: Set<Cell> = []
        let wanted = obstacles(round: number)
        while blocked.count < wanted {
            let cell = Cell(x: Int(rng.next() % UInt64(width)), y: Int(rng.next() % UInt64(height)))
            let near = [tank, start].contains { abs($0.x - cell.x) + abs($0.y - cell.y) <= 1 }
            if !near { blocked.insert(cell) }
        }
        return Round(number: number, tank: tank, outlet: outlet, blocked: blocked, target: target(round: number),
                     secondsPerCell: secondsPerCell(round: number), countdown: countdown(round: number))
    }

    // MARK: - A run

    enum Phase: Equatable {
        /// Laying pipes while the tank's gate counts down.
        case building
        case flowing
        /// The water came out somewhere: the round is over.
        case leaked(Cell, dir: Int)
    }

    /// The water's head: in `cell`, having come in through side `from`.
    struct Water: Equatable {
        var cell: Cell
        var from: Int
        var progress: Double
    }

    enum Placing: Equatable {
        case placed
        /// Laid over a dry pipe, for `replaceCost`.
        case replaced
        case refused
    }

    enum Event: Equatable {
        case opened
        /// A pipe filled; `count` pipes so far this round.
        case filled(Cell, count: Int)
        case crossed(Cell)
        case leaked(Cell, dir: Int)
    }

    struct Run {
        private var rng: SeededRandom
        private(set) var round: Round
        private(set) var cells: [Pipe?]
        /// Channels the water has filled, a bit per channel.
        private(set) var flowed: [UInt8]
        private(set) var queue: [Pipe]
        private(set) var phase = Phase.building
        /// Seconds until the gate opens.
        private(set) var clock: Double
        private(set) var water: Water?
        /// Pipes filled this round.
        private(set) var filled = 0
        private(set) var score = 0
        private(set) var isFast = false

        /// A fresh run from round `firstRound`; `round` and `layout` set a roof up by hand instead.
        init(seed: UInt64, firstRound: Int = 1, round: Round? = nil, layout: [Cell: Pipe] = [:]) {
            rng = SeededRandom(seed: PipesRules.mix(seed))
            let first = PipesRush.round(max(1, firstRound), using: &rng)
            self.round = round ?? first
            cells = Array(repeating: nil, count: width * height)
            for (cell, pipe) in layout {
                cells[Self.index(cell)] = pipe
            }
            flowed = Array(repeating: 0, count: width * height)
            queue = []
            clock = self.round.countdown
            for _ in 0..<visible {
                queue.append(draw(using: &rng))
            }
        }

        static func index(_ cell: Cell) -> Int { cell.y * width + cell.x }

        static func contains(_ cell: Cell) -> Bool {
            (0..<width).contains(cell.x) && (0..<height).contains(cell.y)
        }

        subscript(cell: Cell) -> Pipe? { cells[Self.index(cell)] }

        var isOver: Bool {
            if case .leaked = phase { true } else { false }
        }

        /// The round ended with enough pipes filled.
        var isCleared: Bool { isOver && filled >= round.target }

        /// The water is in it, or has been.
        func isWet(_ cell: Cell) -> Bool {
            flowed[Self.index(cell)] != 0 || water?.cell == cell
        }

        func canPlace(at cell: Cell) -> Bool {
            !isOver && Self.contains(cell) && cell != round.tank && !round.blocked.contains(cell) && !isWet(cell)
        }

        /// Lays the queue's first piece, over a dry pipe if one is there.
        mutating func place(at cell: Cell) -> Placing {
            guard canPlace(at: cell) else { return .refused }
            let replacing = self[cell] != nil
            cells[Self.index(cell)] = queue.removeFirst()
            queue.append(draw(using: &rng))
            if replacing { score = max(0, score - replaceCost) }
            return replacing ? .replaced : .placed
        }

        /// Opens the gate now, or once it's open, hurries the water.
        mutating func openValve() {
            switch phase {
            case .building: clock = 0
            case .flowing: isFast = true
            case .leaked: break
            }
        }

        mutating func advance(_ seconds: Double) -> [Event] {
            var events: [Event] = []
            switch phase {
            case .building:
                clock -= seconds
                guard clock <= 0 else { return events }
                phase = .flowing
                events.append(.opened)
                enter(round.start, from: PipesRules.opposite(round.outlet),
                      leaving: PipesRules.Leak(cell: round.tank, dir: round.outlet),
                      carry: -clock / round.secondsPerCell, events: &events)
                clock = 0
            case .flowing:
                guard var head = water else { return events }
                head.progress += seconds * (isFast ? fastForward : 1) / round.secondsPerCell
                water = head
                while let current = water, current.progress >= 1, !isOver {
                    fill(current, events: &events)
                }
            case .leaked:
                break
            }
            return events
        }

        private mutating func fill(_ head: Water, events: inout [Event]) {
            guard let pipe = self[head.cell], let exit = pipe.exit(from: head.from) else { return }
            let index = Self.index(head.cell)
            flowed[index] |= UInt8(1) << pipe.channel(head.from)
            filled += 1
            score += filled > round.target ? bonusPoints : cellPoints
            events.append(.filled(head.cell, count: filled))
            if pipe.shape == .bridge, flowed[index] == 3 {
                score += crossPoints
                events.append(.crossed(head.cell))
            }
            let next = Cell(x: head.cell.x + PipesRules.steps[exit].x, y: head.cell.y + PipesRules.steps[exit].y)
            enter(next, from: PipesRules.opposite(exit), leaving: PipesRules.Leak(cell: head.cell, dir: exit),
                  carry: head.progress - 1,
                  events: &events)
        }

        /// Water arriving at `cell` through side `from`: it goes in if a pipe
        /// opens there and that channel is still dry, otherwise it leaks.
        private mutating func enter(_ cell: Cell, from: Int, leaving: PipesRules.Leak, carry: Double,
                                    events: inout [Event]) {
            if Self.contains(cell), !round.blocked.contains(cell), let pipe = self[cell], !pipe.isTank,
               pipe.exit(from: from) != nil, flowed[Self.index(cell)] & UInt8(1) << pipe.channel(from) == 0 {
                water = Water(cell: cell, from: from, progress: max(0, carry))
                return
            }
            water = nil
            phase = .leaked(leaving.cell, dir: leaving.dir)
            events.append(.leaked(leaving.cell, dir: leaving.dir))
        }

        /// The next round on a clear roof; the queue and the score carry on.
        mutating func nextRound() {
            round = PipesRush.round(round.number + 1, using: &rng)
            cells = Array(repeating: nil, count: width * height)
            flowed = Array(repeating: 0, count: width * height)
            phase = .building
            clock = round.countdown
            water = nil
            filled = 0
            isFast = false
        }
    }
}
