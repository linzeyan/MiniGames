import Foundation

nonisolated extension MachineRules {
    enum Outcome: Equatable, Sendable {
        /// A ball dropped into the beaker.
        case caught
        /// Every ball came to rest somewhere else.
        case stalled
        /// Still moving at the time limit: a ball bouncing on a spring for ever.
        case timedOut
    }

    /// What just happened, for sounds and flashes; the scene drains them.
    enum Event: Equatable, Sendable {
        case bump(Double)
        case spring(Int)
        case dominoes(Int)
        case push(Int)
        case seesaw(Int)
        case gate(Int)
        case tube(Int)
        case caught(Int)
    }

    struct Ball: Sendable {
        var position: Vec
        var velocity = Vec.zero
        var awake: Bool
        var still = 0.0
        var cooldown = 0.0
    }

    /// The first ball to reach a piece, and when anything last did.
    struct Touch: Sendable {
        var ball: Int
        var first: Double
        var last: Double
    }

    /// Where a ball was, sampled 60 times a second while tracking.
    struct Sample: Sendable {
        var time: Double
        var position: Vec
        var velocity: Vec
    }

    struct Contact {
        var normal: Vec
        var into: Double
        var point: Vec
    }

    struct Wind: Sendable {
        var piece: Int
        var zone: Rect
        var push: Vec
        var cells: [Cell]
    }

    /// One run of the machine, stepped 240 times a second. Pieces are kept
    /// in `Piece.before` order, so any order of building the same layout
    /// runs exactly the same.
    struct World: Sendable {
        let pieces: [Piece]
        let shapes: [Shape]
        let winds: [Wind]
        var balls: [Ball]
        /// For each piece, the ball it held at the start.
        let homes: [Int?]
        private(set) var time = 0.0
        private(set) var steps = 0
        var outcome: Outcome?
        var caughtBall: Int?
        /// Seesaws: −1 left end down, +1 right end down.
        var tilt: [Int]
        var toppled: [Double?]
        var pushed: [Bool]
        var open: [Bool]
        var touches: [Touch?]
        var woke: [Double?]
        var events: [Event] = []
        /// Every piece's walls in one list, each knowing its piece.
        let walls: [Segment]
        /// For every cell, the walls a ball centred in it could touch.
        let near: [[Int]]
        let goals: [(piece: Int, zone: Rect)]
        let buttons: [(piece: Int, zone: Rect)]
        let tubes: [Int]
        let dominoes: [Int]
        let tracks: Bool
        private(set) var firstVisit: [Double]
        private(set) var paths: [[Sample]]

        /// How long a run may go on; the generator gives its trials less.
        let limit: Double

        init(pieces: [Piece], nudge: Double = 0, tracks: Bool = false, limit: Double = Physics.timeLimit) {
            self.limit = limit
            let sorted = pieces.sorted(by: Piece.before)
            self.pieces = sorted
            let shapes = sorted.map(MachineRules.shape)
            self.shapes = shapes
            var balls: [Ball] = []
            var homes: [Int?] = []
            for (index, piece) in sorted.enumerated() {
                guard let home = shapes[index].home else {
                    homes.append(nil)
                    continue
                }
                let first = piece.kind == .hopper
                homes.append(balls.count)
                balls.append(Ball(position: home + Vec(x: first ? nudge : 0, y: 0), awake: first))
            }
            self.balls = balls
            self.homes = homes
            tilt = sorted.map { $0.kind == .seesaw && $0.pose == 1 ? 1 : -1 }
            toppled = Array(repeating: nil, count: sorted.count)
            pushed = Array(repeating: false, count: sorted.count)
            open = Array(repeating: false, count: sorted.count)
            touches = Array(repeating: nil, count: sorted.count)
            woke = balls.map { $0.awake ? 0 : nil }
            winds = Self.winds(sorted)
            let walls = shapes.indices.flatMap { piece in
                shapes[piece].segments.map {
                    var wall = $0
                    wall.piece = piece
                    return wall
                }
            }
            self.walls = walls
            near = Self.near(walls)
            goals = shapes.indices.compactMap { piece in shapes[piece].goal.map { (piece, $0) } }
            buttons = shapes.indices.compactMap { piece in shapes[piece].button.map { (piece, $0) } }
            tubes = shapes.indices.filter { shapes[$0].mouth != nil }
            dominoes = sorted.indices.filter { sorted[$0].kind == .dominoes }
            self.tracks = tracks
            firstVisit = Array(repeating: .infinity, count: columns * rows)
            paths = Array(repeating: [], count: balls.count)
        }

        func index(of piece: Piece) -> Int? { pieces.firstIndex(of: piece) }

        /// Runs to the end: caught, stalled or out of time.
        mutating func finish() {
            while outcome == nil { advance() }
        }

        mutating func advance() {
            guard outcome == nil else { return }
            time += Physics.step
            steps += 1
            for index in balls.indices where balls[index].awake { move(index) }
            collideBalls()
            checkZones()
            runDominoes()
            settle()
            if tracks { record() }
        }

        // MARK: - Balls

        private mutating func move(_ index: Int) {
            var ball = balls[index]
            var accel = Vec(x: 0, y: -Physics.gravity)
            for wind in winds where wind.zone.contains(ball.position) {
                accel += wind.push
                touch(wind.piece, by: index)
            }
            ball.velocity += accel * Physics.step
            let speed = ball.velocity.length
            if speed > Physics.maxSpeed { ball.velocity *= Physics.maxSpeed / speed }
            ball.position += ball.velocity * Physics.step
            ball.cooldown -= Physics.step
            for _ in 0..<2 {
                collideWithFrame(&ball)
                collideWithPieces(&ball, index)
            }
            balls[index] = ball
        }

        private func collideWithFrame(_ ball: inout Ball) {
            let low = Vec(x: ballRadius, y: ballRadius)
            let high = Vec(x: Double(columns) - ballRadius, y: Double(rows) - ballRadius)
            if ball.position.x < low.x || ball.position.x > high.x {
                ball.position.x = min(high.x, max(low.x, ball.position.x))
                ball.velocity.x *= -Physics.wallBounce
            }
            if ball.position.y > high.y {
                ball.position.y = high.y
                ball.velocity.y = -abs(ball.velocity.y) * Physics.wallBounce
            }
            if ball.position.y < low.y {
                ball.position.y = low.y
                if ball.velocity.y < 0 { ball.velocity.y *= -Physics.wallBounce }
                ball.velocity.x -= ball.velocity.x * Physics.floorDrag * Physics.step
            }
        }

        private mutating func collideWithPieces(_ ball: inout Ball, _ index: Int) {
            let cell = ball.position.cell
            guard cell.isOnBoard else { return }
            for wall in near[cell.index] {
                let segment = walls[wall]
                if isStanding(segment.role, segment.piece) { hit(&ball, index, segment, segment.piece) }
            }
        }

        func isStanding(_ role: Role, _ piece: Int) -> Bool {
            switch role {
            case .solid: true
            case .domino(let order): toppled[piece].map { time < $0 + Double(order) * Physics.dominoGap } ?? true
            case .plank(let side): tilt[piece] == side
            case .gateBar: !open[piece]
            }
        }

        private mutating func hit(_ ball: inout Ball, _ index: Int, _ segment: Segment, _ piece: Int) {
            let span = segment.to - segment.from
            let squared = span.dot(span)
            let along = min(1, max(0, (ball.position - segment.from).dot(span) / squared))
            let closest = segment.from + span * along
            let offset = ball.position - closest
            let distance = offset.length
            let reach = ballRadius + segment.thickness
            guard distance < reach, distance > 1e-9 else { return }
            let normal = offset * (1 / distance)
            ball.position += normal * (reach - distance)
            let into = ball.velocity.dot(normal)
            if into < 0 {
                touch(piece, by: index)
                react(&ball, segment, Contact(normal: normal, into: into, point: closest), piece: piece, index: index)
            }
            let unit = span * (1 / squared.squareRoot())
            let slide = ball.velocity.dot(unit)
            if let drive = segment.drive, normal.y > 0.5 {
                ball.velocity += unit * ((drive - slide) * min(1, Physics.beltGrip * Physics.step))
            } else {
                ball.velocity -= unit * (slide * Physics.rollDrag * Physics.step)
            }
        }

        private mutating func react(_ ball: inout Ball, _ segment: Segment, _ contact: Contact, piece: Int,
                                    index: Int) {
            let normal = contact.normal
            let into = contact.into
            if let kick = segment.kick, normal.dot(kick) > 0.6 * Physics.springSpeed {
                ball.velocity = ball.velocity - normal * into + kick
                events.append(.spring(piece))
            } else {
                ball.velocity -= normal * (into * (1 + segment.bounce))
                if -into > 2 { events.append(.bump(-into)) }
            }
            switch segment.role {
            case .domino:
                if toppled[piece] == nil {
                    toppled[piece] = time
                    events.append(.dominoes(piece))
                }
            case .plank(let side):
                let pivot = pieces[piece].cell.origin.x + seesawPivot.x
                if -into > Physics.seesawImpact, (contact.point.x - pivot) * Double(-side) > 0.3 {
                    flip(piece, hitter: index)
                }
            case .solid, .gateBar:
                break
            }
        }

        private mutating func collideBalls() {
            guard balls.count > 1 else { return }
            for first in 0..<(balls.count - 1) {
                for second in (first + 1)..<balls.count where balls[first].awake || balls[second].awake {
                    collide(first, second)
                }
            }
        }

        private mutating func collide(_ first: Int, _ second: Int) {
            let offset = balls[second].position - balls[first].position
            let distance = offset.length
            let reach = 2 * ballRadius
            guard distance < reach, distance > 1e-9 else { return }
            let normal = offset * (1 / distance)
            let closing = (balls[first].velocity - balls[second].velocity).dot(normal)
            for (sleeper, mover) in [(first, second), (second, first)] where !balls[sleeper].awake && closing > 0.4 {
                wake(sleeper, velocity: .zero)
                touchBall(sleeper, by: mover)
            }
            let firstShare = !balls[second].awake ? 1.0 : (!balls[first].awake ? 0 : 0.5)
            balls[first].position -= normal * ((reach - distance) * firstShare)
            balls[second].position += normal * ((reach - distance) * (1 - firstShare))
            guard closing > 0 else { return }
            if !balls[first].awake || !balls[second].awake {
                let mover = balls[first].awake ? first : second
                let away = mover == first ? normal * -1 : normal
                let into = balls[mover].velocity.dot(away)
                if into < 0 { balls[mover].velocity -= away * (into * (1 + Physics.wallBounce)) }
                return
            }
            let impulse = closing * (1 + Physics.ballBounce) / 2
            balls[first].velocity -= normal * impulse
            balls[second].velocity += normal * impulse
            if closing > 2 { events.append(.bump(closing)) }
        }

        private mutating func touchBall(_ ball: Int, by other: Int) {
            guard let piece = homes.firstIndex(of: ball) else { return }
            touch(piece, by: other)
        }

        mutating func wake(_ ball: Int, velocity: Vec) {
            balls[ball].awake = true
            balls[ball].still = 0
            balls[ball].velocity = velocity
            if woke[ball] == nil { woke[ball] = time }
        }

        mutating func touch(_ piece: Int, by ball: Int) {
            if touches[piece] == nil {
                touches[piece] = Touch(ball: ball, first: time, last: time)
            } else {
                touches[piece]?.last = time
            }
        }

        private mutating func settle() {
            var moving = false
            for index in balls.indices where balls[index].awake {
                if balls[index].velocity.length < Physics.restSpeed {
                    balls[index].still += Physics.step
                    if balls[index].still >= Physics.restTime {
                        balls[index].awake = false
                        balls[index].velocity = .zero
                    }
                } else {
                    balls[index].still = 0
                }
                moving = moving || balls[index].awake
            }
            let pending = dominoes.contains { toppled[$0] != nil && !pushed[$0] }
            if !moving && !pending {
                outcome = .stalled
            } else if time >= limit {
                outcome = .timedOut
            }
        }

        private mutating func record() {
            let margin = ballRadius + 0.12
            for index in balls.indices where balls[index].awake {
                let point = balls[index].position
                let low = Vec(x: point.x - margin, y: point.y - margin).cell
                let high = Vec(x: point.x + margin, y: point.y + margin).cell
                for y in max(0, low.y)...min(rows - 1, max(0, high.y)) {
                    for x in max(0, low.x)...min(columns - 1, max(0, high.x)) where firstVisit[y * columns + x] > time {
                        firstVisit[y * columns + x] = time
                    }
                }
                if steps % 4 == 0 {
                    paths[index].append(Sample(time: time, position: point, velocity: balls[index].velocity))
                }
            }
        }
    }
}
