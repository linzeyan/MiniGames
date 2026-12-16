import Foundation

/// One attempt at a level from one sub-seed.
nonisolated struct MagnetsBuilder {
    typealias Rules = MagnetsRules
    typealias Vec = Rules.Vec

    let knobs: Rules.Knobs
    var rng: SeededRandom
    var board: Rules.Board
    var answer: [Rules.Magnet] = []

    init(knobs: Rules.Knobs, rng: SeededRandom) {
        self.knobs = knobs
        self.rng = rng
        board = Rules.Board(launch: Rules.Launch(position: .zero, velocity: .zero),
                            cup: Rules.Cup(center: Vec(x: -1000, y: -1000), radius: knobs.cupRadius))
    }

    private var has: Set<Rules.Feature> { knobs.features }

    private mutating func uniform(_ low: Double, _ high: Double) -> Double { low + (high - low) * rng.unit() }

    private func inside(_ point: Vec, margin: Double) -> Bool {
        point.x >= margin && point.x <= Rules.width - margin && point.y >= margin && point.y <= Rules.height - margin
    }

    mutating func build() -> (Rules.Board, [Rules.Magnet])? {
        placeLaunch()
        guard placeBodies(), placeMagnets(), placeStraw() else { return nil }
        let run = Rules.simulate(board, magnets: answer)
        guard let goal = placeCup(on: run) else { return nil }
        let path = Array(run.path[...goal])
        guard placeBells(on: path), placeObstacles(avoiding: path), placeBook() else { return nil }
        let total = answer.reduce(0) { $0 + $1.power }
        board.budget = min(Double(answer.count) * Rules.maxPower, (total * knobs.slack * 20).rounded(.up) / 20)
        if has.contains(.limit) { board.limit = answer.count }
        return (board, answer)
    }

    private mutating func placeLaunch() {
        if has.contains(.still) {
            board.launch = Rules.Launch(position: Vec(x: uniform(200, 700), y: uniform(260, 700)), velocity: .zero)
            return
        }
        let speed = uniform(380, 460)
        let tilt = uniform(-0.42, 0.42)
        let side = knobs.magnets > 1 ? Int(rng.unit() * 3) : 0
        switch side {
        case 1:
            board.launch = Rules.Launch(position: Vec(x: 90, y: uniform(300, 700)), velocity: Vec.polar(speed, tilt))
        case 2:
            board.launch = Rules.Launch(position: Vec(x: Rules.width - 90, y: uniform(300, 700)),
                                        velocity: Vec.polar(speed, .pi + tilt))
        default:
            board.launch = Rules.Launch(position: Vec(x: uniform(220, 680), y: 130),
                                        velocity: Vec.polar(speed, .pi / 2 + tilt))
        }
    }

    private func length(of path: [Vec]) -> Double {
        zip(path, path.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
    }

    /// The roll with `magnets` down, cut off where it ends.
    private func path(with magnets: [Rules.Magnet]) -> Rules.Run { Rules.simulate(board, magnets: magnets) }

    /// A point `offset` to one side of the roll at path index `index`.
    private func beside(_ path: [Vec], _ index: Int, _ offset: Double) -> Vec {
        let before = path[max(0, index - 2)], after = path[min(path.count - 1, index + 2)]
        let along = after - before
        let length = max(along.length, 1e-6)
        return path[index] + Vec(x: -along.y / length, y: along.x / length) * offset
    }

    /// The fixed pulls and pushes, a little to one side of the bare roll.
    private mutating func placeBodies() -> Bool {
        let kinds: [Rules.Fixture] = [.teacher, .iron, .pusher].filter {
            switch $0 {
            case .teacher: has.contains(.teacher)
            case .iron: has.contains(.iron)
            case .pusher: has.contains(.pusher)
            }
        }
        for kind in kinds {
            let power = switch kind {
            case .teacher: uniform(1.3, 2.1)
            case .iron: Rules.ironPower
            case .pusher: Rules.pusherPower
            }
            let roll = path(with: []).path
            let moves = length(of: roll) > 200
            var placed = false
            for _ in 0..<20 {
                let spot: Vec
                if moves {
                    let index = Int(uniform(0.25, 0.75) * Double(roll.count - 1))
                    spot = beside(roll, index, (rng.unit() < 0.5 ? -1 : 1) * uniform(110, 260))
                } else {
                    spot = Vec(x: uniform(140, Rules.width - 140), y: uniform(200, Rules.height - 200))
                }
                let body = Rules.Body(kind: kind, position: spot, power: power)
                guard inside(spot, margin: body.radius + 50),
                      spot.distance(to: board.launch.position) > 240,
                      board.bodies.allSatisfy({ $0.position.distance(to: spot) > $0.radius + body.radius + 90 })
                else { continue }
                board.bodies.append(body)
                placed = true
                break
            }
            if !placed { return false }
        }
        return true
    }

    /// The answer, one magnet at a time: each set beside the roll as it
    /// stands, so each one bends it.
    private mutating func placeMagnets() -> Bool {
        for _ in 0..<knobs.magnets {
            let roll = path(with: answer).path
            let length = length(of: roll)
            var placed = false
            for _ in 0..<12 {
                let power = uniform(0.3, 1.15)
                let radius = Rules.radius(power: power)
                let spot: Vec
                if length < 200 {
                    spot = board.launch.position + Vec.polar(uniform(380, 620), uniform(0, 2 * .pi))
                } else {
                    let index = Int(uniform(0.15, 0.6) * Double(roll.count - 1))
                    let side: Double = rng.unit() < 0.5 ? -1 : 1
                    spot = beside(roll, index, side * (radius + Rules.ballRadius + uniform(40, 190)))
                }
                guard Rules.space(at: spot, on: board, magnets: answer) >= power + 0.1 else { continue }
                answer.append(Rules.Magnet(position: spot, power: power))
                placed = true
                break
            }
            if !placed { return false }
        }
        return true
    }

    /// Hole A on the roll, hole B somewhere open; the ball must go through.
    private mutating func placeStraw() -> Bool {
        guard has.contains(.straw) else { return true }
        let roll = path(with: answer).path
        guard roll.count > 40 else { return false }
        for _ in 0..<16 {
            let entry = roll[Int(uniform(0.3, 0.65) * Double(roll.count - 1))]
            let exit = Vec(x: uniform(130, Rules.width - 130), y: uniform(200, Rules.height - 200))
            let clear = { (point: Vec, board: Rules.Board, magnets: [Rules.Magnet]) in
                Rules.room(at: point, on: board, magnets: magnets) > Rules.strawRadius + 30
            }
            guard entry.distance(to: exit) > 360, entry.distance(to: board.launch.position) > 200,
                  exit.distance(to: board.launch.position) > 200,
                  clear(entry, board, answer), clear(exit, board, answer) else { continue }
            board.straws = [Rules.Straw(first: entry, second: exit)]
            let run = path(with: answer)
            if !run.breaks.isEmpty, run.path.count > (run.breaks.first ?? 0) + 40 { return true }
            board.straws = []
        }
        return false
    }

    /// The path index the cup is set at: past the magnets' bends (and the
    /// straw), far enough along, with room around it.
    private mutating func placeCup(on run: Rules.Run) -> Int? {
        let path = run.path
        guard path.count > 30 else { return nil }
        var start = run.breaks.first ?? 0
        if let first = answer.first, run.breaks.isEmpty, !board.launch.isStill {
            let gaps = path.map { $0.distance(to: first.position) }
            start = gaps.indices.min { gaps[$0] < gaps[$1] } ?? 0
        }
        var travelled = 0.0
        var minIndex = path.count
        let needed = board.launch.isStill ? 220.0 : 450.0
        for index in 1..<path.count {
            travelled += path[index].distance(to: path[index - 1])
            if travelled >= needed, index >= start + 6 { minIndex = index; break }
        }
        let maxIndex = path.count - 8
        guard minIndex < maxIndex else { return nil }
        let radius = knobs.cupRadius
        for _ in 0..<14 {
            let index = Int(uniform(Double(minIndex), Double(maxIndex)))
            let spot = path[index]
            var cup = Rules.Cup(center: spot, radius: radius)
            if has.contains(.turntable) {
                let orbit = uniform(80, 130)
                let spin = (rng.unit() < 0.5 ? -1 : 1) * uniform(0.45, 0.8)
                let angle = uniform(0, 2 * .pi)
                cup = Rules.Cup(center: spot - Vec.polar(orbit, angle), radius: radius, orbit: orbit, spin: spin,
                                phase: angle - spin * Double(index) * Rules.sampleTime)
            }
            guard inside(cup.center, margin: cup.reach + 12),
                  cup.center.distance(to: board.launch.position) > cup.reach + (board.launch.isStill ? 130 : 220),
                  answer.allSatisfy({ $0.position.distance(to: cup.center) > cup.reach + $0.radius + 14 }),
                  board.bodies.allSatisfy({ $0.position.distance(to: cup.center) > cup.reach + $0.radius + 20 }),
                  board.straws.allSatisfy({
                      $0.first.distance(to: cup.center) > cup.reach + Rules.strawRadius + 16
                          && $0.second.distance(to: cup.center) > cup.reach + Rules.strawRadius + 16
                  }) else { continue }
            board.cup = cup
            return index
        }
        return nil
    }

    private mutating func placeBells(on path: [Vec]) -> Bool {
        guard knobs.bells > 0 else { return true }
        for _ in 0..<knobs.bells {
            var placed = false
            for _ in 0..<16 {
                let spot = path[Int(uniform(0.25, 0.85) * Double(path.count - 1))]
                guard spot.distance(to: board.launch.position) > 160,
                      spot.distance(to: board.cup.center) > board.cup.reach + Rules.bellRadius + 60,
                      board.bells.allSatisfy({ $0.distance(to: spot) > 140 }),
                      answer.allSatisfy({ $0.position.distance(to: spot) > $0.radius + Rules.bellRadius + 12 }),
                      board.straws.allSatisfy({ $0.first.distance(to: spot) > 90 && $0.second.distance(to: spot) > 90 })
                else { continue }
                board.bells.append(spot)
                placed = true
                break
            }
            if !placed { return false }
        }
        return true
    }

    private mutating func obstacle(at center: Vec) -> Rules.Obstacle {
        let prop = Rules.Prop.allCases[Int(rng.unit() * 3)]
        let upright = rng.unit() < 0.4
        let size: Vec = switch prop {
        case .eraser: Vec(x: 112, y: 47)
        case .pencilCase: Vec(x: 236, y: 95)
        case .glue: Vec(x: 76, y: 76)
        }
        return Rules.Obstacle(prop: prop, center: center, size: upright ? Vec(x: size.y, y: size.x) : size)
    }

    /// The first across the bare roll, the rest anywhere open; none closer
    /// to the answer's roll than the ball's width and a margin.
    private mutating func placeObstacles(avoiding path: [Vec]) -> Bool {
        let bare = Rules.simulate(board, magnets: []).path
        for order in 0..<knobs.obstacles {
            for _ in 0..<24 {
                let center: Vec
                if order == 0, length(of: bare) > 200, rng.unit() < 0.85 {
                    center = bare[Int(uniform(0.3, 0.85) * Double(bare.count - 1))]
                } else {
                    center = Vec(x: uniform(80, Rules.width - 80), y: uniform(120, Rules.height - 120))
                }
                let candidate = obstacle(at: center)
                if fits(candidate, avoiding: path) {
                    board.obstacles.append(candidate)
                    break
                }
            }
        }
        return board.obstacles.count >= min(knobs.obstacles, 1)
    }

    private func fits(_ obstacle: Rules.Obstacle, avoiding path: [Vec]) -> Bool {
        let half = max(obstacle.size.x, obstacle.size.y) / 2
        guard inside(obstacle.center, margin: 20),
              obstacle.distance(to: board.launch.position) > 90,
              obstacle.distance(to: board.cup.center) > board.cup.reach + 30,
              path.allSatisfy({ obstacle.distance(to: $0) > Rules.ballRadius + 30 }),
              answer.allSatisfy({ obstacle.distance(to: $0.position) > $0.radius + 20 }),
              board.bodies.allSatisfy({ obstacle.distance(to: $0.position) > $0.radius + 20 }),
              board.bells.allSatisfy({ obstacle.distance(to: $0) > Rules.bellRadius + 20 }),
              board.straws.allSatisfy({
                  obstacle.distance(to: $0.first) > 60 && obstacle.distance(to: $0.second) > 60
              }),
              board.obstacles.allSatisfy({ $0.center.distance(to: obstacle.center) > half + 60 })
        else { return false }
        return true
    }

    /// An open book next to one of the answer's magnets, so the spots near
    /// it are fewer; never under the answer itself.
    private mutating func placeBook() -> Bool {
        guard has.contains(.book), let anchor = answer.first else { return true }
        for _ in 0..<30 {
            let size = Vec(x: uniform(220, 320), y: uniform(170, 250))
            let reach = anchor.radius + 14 + max(size.x, size.y) * 0.55
            let book = Rules.Book(center: anchor.position + Vec.polar(reach, uniform(0, 2 * .pi)), size: size)
            guard book.center.x - size.x / 2 > 10, book.center.x + size.x / 2 < Rules.width - 10,
                  book.center.y - size.y / 2 > 10, book.center.y + size.y / 2 < Rules.height - 10,
                  book.distance(to: board.launch.position) > 90,
                  book.distance(to: board.cup.center) > board.cup.reach + 12,
                  answer.allSatisfy({ book.distance(to: $0.position) > $0.radius + Rules.gap + 2 }),
                  board.bodies.allSatisfy({ book.distance(to: $0.position) > $0.radius + 10 }),
                  board.obstacles.allSatisfy({ book.distance(to: $0.center) > max($0.size.x, $0.size.y) / 2 + 10 }),
                  board.bells.allSatisfy({ book.distance(to: $0) > Rules.bellRadius + 10 }),
                  board.straws.allSatisfy({
                      book.distance(to: $0.first) > Rules.strawRadius + 10
                          && book.distance(to: $0.second) > Rules.strawRadius + 10
                  }) else { continue }
            board.books = [book]
            return true
        }
        return false
    }
}
