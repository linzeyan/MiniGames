import Foundation

nonisolated extension MachineRules.World {
    typealias Rules = MachineRules

    /// Each fan blows along its column or row until a part's cell or the
    /// frame stops it, `Physics.windReach` cells at most.
    static func winds(_ pieces: [Rules.Piece]) -> [Rules.Wind] {
        var taken = Set<Rules.Cell>()
        for piece in pieces { taken.formUnion(piece.cells) }
        return pieces.indices.compactMap { index in
            let piece = pieces[index]
            guard piece.kind == .fan, let dir = Rules.Dir(rawValue: piece.pose) else { return nil }
            var cells: [Rules.Cell] = []
            var cell = piece.cell + dir.step
            while cells.count < Rules.Physics.windReach, cell.isOnBoard, !taken.contains(cell) {
                cells.append(cell)
                cell += dir.step
            }
            guard let first = cells.first, let last = cells.last else { return nil }
            let zone = Rules.Rect(minX: Double(min(first.x, last.x)), minY: Double(min(first.y, last.y)),
                                  maxX: Double(max(first.x, last.x) + 1), maxY: Double(max(first.y, last.y) + 1))
            return Rules.Wind(piece: index, zone: zone, push: dir.vec * Rules.Physics.windPush, cells: cells)
        }
    }

    /// For every cell, the walls a ball centred in it could touch.
    static func near(_ walls: [Rules.Segment]) -> [[Int]] {
        var near = Array(repeating: [Int](), count: Rules.columns * Rules.rows)
        for (index, segment) in walls.enumerated() {
            let pad = Rules.ballRadius + segment.thickness + 0.02
            let low = Rules.Vec(x: min(segment.from.x, segment.to.x) - pad,
                                y: min(segment.from.y, segment.to.y) - pad).cell
            let high = Rules.Vec(x: max(segment.from.x, segment.to.x) + pad,
                                 y: max(segment.from.y, segment.to.y) + pad).cell
            for y in max(0, low.y)...max(0, min(Rules.rows - 1, high.y)) {
                for x in max(0, low.x)...max(0, min(Rules.columns - 1, high.x)) {
                    near[y * Rules.columns + x].append(index)
                }
            }
        }
        return near
    }

    /// The beaker, the gate buttons and the test tubes.
    mutating func checkZones() {
        for index in balls.indices {
            let point = balls[index].position
            for goal in goals where goal.zone.contains(point) {
                outcome = .caught
                caughtBall = index
                touch(goal.piece, by: index)
                events.append(.caught(goal.piece))
                return
            }
            for button in buttons where !open[button.piece] && button.zone.contains(point) {
                open[button.piece] = true
                touch(button.piece, by: index)
                events.append(.gate(button.piece))
                if let held = homes[button.piece] { wake(held, velocity: .zero) }
            }
            guard balls[index].awake, balls[index].cooldown <= 0 else { continue }
            for piece in tubes {
                guard let mouth = shapes[piece].mouth, let exit = shapes[piece].exit,
                      (point - mouth).length < 0.3 else { continue }
                let speed = max(Rules.Physics.tubeSpeed, balls[index].velocity.length)
                balls[index].position = exit.point
                balls[index].velocity = exit.dir.vec * speed
                balls[index].cooldown = 0.25
                touch(piece, by: index)
                events.append(.tube(piece))
                break
            }
        }
    }

    static var pushDelay: Double {
        Double(Rules.dominoSpots.count - 1) * Rules.Physics.dominoGap + Rules.Physics.dominoFall
    }

    /// When the last domino has fallen it pushes the ball waiting beside it.
    mutating func runDominoes() {
        for piece in dominoes {
            guard let start = toppled[piece], !pushed[piece], time >= start + Self.pushDelay else { continue }
            pushed[piece] = true
            events.append(.push(piece))
            guard let held = homes[piece], let home = shapes[piece].home, !balls[held].awake,
                  (balls[held].position - home).length < 0.3 else { continue }
            let dir = pieces[piece].pose == 0 ? 1.0 : -1.0
            wake(held, velocity: Rules.Vec(x: dir * Rules.Physics.pushSpeed, y: 0))
        }
    }

    /// The raised end came down: the plank swaps tilt, and a ball resting
    /// on the end that was down is thrown up and outwards.
    mutating func flip(_ piece: Int, hitter: Int) {
        let side = tilt[piece]
        tilt[piece] = -side
        events.append(.seesaw(piece))
        let origin = pieces[piece].cell.origin
        let seat = Rules.seesawSeat(tilt: side, side: side) + origin
        for index in balls.indices where index != hitter {
            guard (balls[index].position - seat).length < 0.45, balls[index].velocity.length < 1.5 else { continue }
            balls[index].position = Rules.seesawSeat(tilt: -side, side: side) + origin
            wake(index, velocity: Rules.Vec(x: Double(side), y: Rules.Physics.seesawLaunch))
        }
    }
}

nonisolated extension MachineRules {
    /// Where a ball sits on the seesaw's `side` end (−1 left) when the plank tilts `tilt`.
    static func seesawSeat(tilt: Int, side: Int) -> Vec {
        let plank = plank(tilt: tilt)
        let end = (side < 0) == (tilt < 0) ? plank.low : plank.high
        let inward = seesawPivot - end
        let unit = inward * (1 / inward.length)
        return end + unit * (0.09 + ballRadius) + plank.normal * (ballRadius + 0.06)
    }

    /// The machine run from the start to its end.
    static func run(_ pieces: [Piece], nudge: Double = 0, tracks: Bool = false,
                    limit: Double = Physics.timeLimit) -> World {
        var world = World(pieces: pieces, nudge: nudge, tracks: tracks, limit: limit)
        world.finish()
        return world
    }
}
