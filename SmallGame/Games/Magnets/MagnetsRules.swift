import Foundation

/// Pure rules for "Magnet Ball": a steel ball shot across a school desk,
/// bent by the magnets the player sets down until it rolls into a paper cup.
/// The desk is a fixed 900 × 1600 world, `y` up as in SpriteKit; the ball is
/// a point mass stepped at a fixed 1/240 s, so the same magnets always give
/// the same roll, on any frame rate and in the tests.
nonisolated enum MagnetsRules {
    static let width = 900.0
    static let height = 1600.0
    static let step = 1.0 / 240
    /// One path sample every this many steps: 60 a second.
    static let sampleEvery = 4
    static let sampleTime = step * Double(sampleEvery)
    static let timeLimit = 20.0
    static let ballRadius = 18.0
    static let pull = 1.0e7
    static let soften = 30.0
    static let minPower = 0.06
    static let maxPower = 1.5
    static let gap = 8.0
    static let launchClearance = 70.0
    static let strawRadius = 30.0
    static let bellRadius = 24.0
    static let ironRadius = 40.0
    static let ironPower = 0.45
    static let pusherRadius = 34.0
    static let pusherPower = -1.0

    /// A magnet's body grows with the square root of its power; the ball
    /// sticks once it rolls onto the body.
    static func radius(power: Double) -> Double { 16 + 34 * abs(power).squareRoot() }

    static func power(radius: Double) -> Double {
        let root = max(0, radius - 16) / 34
        return root * root
    }

    struct Vec: Hashable {
        var x: Double
        var y: Double

        static let zero = Vec(x: 0, y: 0)

        static func + (lhs: Vec, rhs: Vec) -> Vec { Vec(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
        static func - (lhs: Vec, rhs: Vec) -> Vec { Vec(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
        static func * (lhs: Vec, rhs: Double) -> Vec { Vec(x: lhs.x * rhs, y: lhs.y * rhs) }
        static func += (lhs: inout Vec, rhs: Vec) { lhs = lhs + rhs }

        var length: Double { (x * x + y * y).squareRoot() }

        func distance(to other: Vec) -> Double { (self - other).length }

        static func polar(_ length: Double, _ angle: Double) -> Vec {
            Vec(x: cos(angle) * length, y: sin(angle) * length)
        }
    }

    /// The things that only block: touching one stops the ball.
    enum Prop: String, CaseIterable {
        case eraser
        case pencilCase
        case glue
    }

    struct Obstacle: Hashable {
        var prop: Prop
        var center: Vec
        /// Full width and height; a glue bottle is round, `size.x` across.
        var size: Vec

        /// From the surface: negative inside.
        func distance(to point: Vec) -> Double {
            if prop == .glue { return point.distance(to: center) - size.x / 2 }
            let dx = abs(point.x - center.x) - size.x / 2
            let dy = abs(point.y - center.y) - size.y / 2
            if dx <= 0, dy <= 0 { return max(dx, dy) }
            return Vec(x: max(dx, 0), y: max(dy, 0)).length
        }
    }

    /// What lies on the desk and pulls or pushes: the teacher's big magnet
    /// (the ball sticks to it), an iron clip tin (pulls, and stops the ball)
    /// and a same-pole magnet (pushes, and stops the ball).
    enum Fixture: String, CaseIterable {
        case teacher
        case iron
        case pusher
    }

    struct Body: Hashable {
        var kind: Fixture
        var position: Vec
        /// Pull strength; negative pushes.
        var power: Double

        var radius: Double {
            switch kind {
            case .teacher: MagnetsRules.radius(power: power)
            case .iron: MagnetsRules.ironRadius
            case .pusher: MagnetsRules.pusherRadius
            }
        }
    }

    /// A paper cup, still or riding a turntable.
    struct Cup: Hashable {
        var center: Vec
        var radius: Double
        var orbit = 0.0
        var spin = 0.0
        var phase = 0.0

        var isTurning: Bool { orbit > 0 }

        func position(at time: Double) -> Vec {
            guard isTurning else { return center }
            return center + Vec.polar(orbit, phase + spin * time)
        }

        /// Everything the cup sweeps, for keeping other things clear of it.
        var reach: Double { orbit + radius }
    }

    /// Two holes joined by a straw under the desk: in one, out of the other
    /// at the same speed and heading.
    struct Straw: Hashable {
        var first: Vec
        var second: Vec
    }

    /// An open textbook: no magnet may be set on it.
    struct Book: Hashable {
        var center: Vec
        var size: Vec

        func distance(to point: Vec) -> Double {
            let dx = abs(point.x - center.x) - size.x / 2
            let dy = abs(point.y - center.y) - size.y / 2
            if dx <= 0, dy <= 0 { return max(dx, dy) }
            return Vec(x: max(dx, 0), y: max(dy, 0)).length
        }
    }

    struct Launch: Hashable {
        var position: Vec
        var velocity: Vec

        var isStill: Bool { velocity == .zero }
    }

    struct Magnet: Hashable {
        var position: Vec
        var power: Double

        var radius: Double { MagnetsRules.radius(power: power) }
    }

    struct Board: Hashable {
        var launch: Launch
        var cup: Cup
        var obstacles: [Obstacle] = []
        var bodies: [Body] = []
        var straws: [Straw] = []
        var bells: [Vec] = []
        var books: [Book] = []
        /// The power bar: all the magnets' powers added up may not pass it.
        var budget = 1.0
        /// "Only N magnets left", when set.
        var limit: Int?
    }

    enum Outcome: Hashable {
        case cleared
        /// Rolled onto a magnet and stuck there.
        case stuck
        /// Hit something solid and stopped.
        case crashed
        case offTable
        case timeUp
    }

    struct Run {
        var outcome: Outcome = .timeUp
        var time = 0.0
        /// The ball every `sampleTime` from the launch; the last point is
        /// where it stopped, at `time`.
        var path: [Vec] = []
        /// Path indices the ball reached by coming out of a straw: no line
        /// joins them to the point before.
        var breaks: [Int] = []
        /// Bell index → when it rang.
        var rung: [Int: Double] = [:]
        /// What the ball stuck to or crashed into.
        var contact: Vec?

        var end: Vec { path.last ?? .zero }
    }

    /// Rolls the ball until it lands in the cup (every bell rung first),
    /// sticks, crashes, leaves the desk or runs out of time. Semi-implicit
    /// Euler at `step`; each source pulls `pull · power / (d² + soften²)`.
    static func simulate(_ board: Board, magnets: [Magnet], record: Bool = true) -> Run {
        var roller = Roller(board: board, magnets: magnets, record: record)
        return roller.roll()
    }

    /// One roll in progress: the ball, what pulls it, and what it has met.
    private struct Roller {
        let board: Board
        let magnets: [Magnet]
        let record: Bool
        let sources: [(Vec, Double)]
        let stickAt: [Double]
        var run = Run()
        var position: Vec
        var velocity: Vec
        /// The straw hole the ball just came out of, until it's clear of it.
        var exit: Vec?

        init(board: Board, magnets: [Magnet], record: Bool) {
            self.board = board
            self.magnets = magnets
            self.record = record
            sources = magnets.map { ($0.position, $0.power) } + board.bodies.map { ($0.position, $0.power) }
            stickAt = magnets.map { $0.radius + ballRadius / 2 }
            position = board.launch.position
            velocity = board.launch.velocity
        }

        mutating func roll() -> Run {
            if record { run.path.append(position) }
            if sources.isEmpty, velocity == .zero { return stop(.timeUp, at: timeLimit, sampled: true) }
            let steps = Int((timeLimit / step).rounded())
            for count in 1...steps {
                move()
                passStraws()
                let sampled = count % sampleEvery == 0
                if record, sampled { run.path.append(position) }
                let time = Double(count) * step
                if let outcome = check(at: time) { return stop(outcome, at: time, sampled: sampled) }
            }
            return stop(.timeUp, at: timeLimit, sampled: true)
        }

        private mutating func move() {
            let soft2 = soften * soften
            var ax = 0.0, ay = 0.0
            for (at, power) in sources {
                let dx = at.x - position.x, dy = at.y - position.y
                let d2 = dx * dx + dy * dy
                guard d2 > 1e-9 else { continue }
                let scale = pull * power / ((d2 + soft2) * d2.squareRoot())
                ax += dx * scale
                ay += dy * scale
            }
            velocity.x += ax * step
            velocity.y += ay * step
            position.x += velocity.x * step
            position.y += velocity.y * step
        }

        private mutating func passStraws() {
            if let hole = exit, position.distance(to: hole) > strawRadius + ballRadius { exit = nil }
            guard exit == nil, let straw = board.straws.first(where: {
                position.distance(to: $0.first) < strawRadius || position.distance(to: $0.second) < strawRadius
            }) else { return }
            position = position.distance(to: straw.first) < strawRadius ? straw.second : straw.first
            exit = position
            if record { run.breaks.append(run.path.count) }
        }

        private mutating func stop(_ outcome: Outcome, at time: Double, sampled: Bool) -> Run {
            run.outcome = outcome
            run.time = time
            if !record {
                run.path = [position]
            } else if !sampled {
                run.path.append(position)
            }
            return run
        }

        private mutating func check(at time: Double) -> Outcome? {
            if position.x < 0 || position.x > width || position.y < 0 || position.y > height { return .offTable }
            for (index, bell) in board.bells.enumerated() where run.rung[index] == nil
                && position.distance(to: bell) < bellRadius + ballRadius {
                run.rung[index] = time
            }
            if run.rung.count == board.bells.count,
               position.distance(to: board.cup.position(at: time)) < board.cup.radius - ballRadius * 0.4 {
                return .cleared
            }
            for (index, magnet) in magnets.enumerated() where position.distance(to: magnet.position) < stickAt[index] {
                run.contact = magnet.position
                return .stuck
            }
            for body in board.bodies {
                let reach = body.kind == .teacher ? body.radius + ballRadius / 2 : body.radius + ballRadius
                if position.distance(to: body.position) < reach {
                    run.contact = body.position
                    return body.kind == .teacher ? .stuck : .crashed
                }
            }
            for obstacle in board.obstacles where obstacle.distance(to: position) < ballRadius {
                run.contact = obstacle.center
                return .crashed
            }
            return nil
        }
    }

    /// The widest magnet body that fits at `point`: clear of the desk's edges,
    /// the books, the launcher and everything else on the desk.
    static func room(at point: Vec, on board: Board, magnets: [Magnet]) -> Double {
        var room = min(point.x, width - point.x, point.y, height - point.y) - gap
        room = min(room, point.distance(to: board.launch.position) - launchClearance)
        room = min(room, point.distance(to: board.cup.center) - board.cup.reach - gap)
        for obstacle in board.obstacles { room = min(room, obstacle.distance(to: point) - gap) }
        for book in board.books { room = min(room, book.distance(to: point) - gap) }
        for body in board.bodies { room = min(room, point.distance(to: body.position) - body.radius - gap) }
        for magnet in magnets { room = min(room, point.distance(to: magnet.position) - magnet.radius - gap) }
        for bell in board.bells { room = min(room, point.distance(to: bell) - bellRadius - gap) }
        for straw in board.straws {
            room = min(room, point.distance(to: straw.first) - strawRadius - gap,
                       point.distance(to: straw.second) - strawRadius - gap)
        }
        return max(0, room)
    }

    /// The most power the desk has room for at `point`, 0 when not even the
    /// weakest magnet fits.
    static func space(at point: Vec, on board: Board, magnets: [Magnet]) -> Double {
        let room = room(at: point, on: board, magnets: magnets)
        guard room >= radius(power: minPower) else { return 0 }
        return min(maxPower, power(radius: room))
    }
}
