import Foundation

struct RooftopBot {
    typealias Rules = RooftopRules

    private var holdFor: Double?

    private enum Hazard {
        case low(Double)
        case high(Double)
        case wall(Double)
        case edge(Double, gap: Double, rise: Double)

        var spot: Double {
            switch self {
            case let .low(spot), let .high(spot), let .wall(spot), let .edge(spot, _, _): spot
            }
        }
    }

    mutating func drive(_ session: inout Rules.Session, dt: Double) {
        let runner = session.runner
        guard !runner.isFallen else { return }
        if let left = holdFor {
            if left - dt <= 0 {
                session.release()
                holdFor = nil
            } else {
                holdFor = left - dt
            }
            return
        }
        if runner.isClinging {
            press(&session, holding: Rules.holdTime + 0.02)
            return
        }
        guard runner.isGrounded else { return }
        let speed = max(runner.vx, 1)
        guard let hazard = hazards(session).min(by: { $0.spot < $1.spot }) else { return }
        act(on: hazard, runner: runner, speed: speed, session: &session)
    }

    private mutating func act(on hazard: Hazard, runner: Rules.Runner, speed: Double,
                              session: inout Rules.Session) {
        let lead = Rules.tapDelay
        switch hazard {
        case let .low(center):
            let hold = 0.06
            if center - runner.x <= speed * (lead + hold + Rules.jumpSpeed / Rules.gravity) {
                press(&session, holding: lead + hold)
            }
        case let .high(start):
            if !runner.isSliding, start - runner.front <= speed * 0.1 + 0.2 {
                session.swipeDown()
            }
        case let .wall(wall):
            if wall - runner.front <= speed * (lead + 0.3) {
                press(&session, holding: lead + 0.3)
            }
        case let .edge(edge, gap, rise):
            if edge - runner.x <= speed * lead + 0.1 {
                press(&session, holding: lead + Self.hold(speed: speed, gap: gap, rise: rise))
            }
        }
    }

    private mutating func press(_ session: inout Rules.Session, holding: Double) {
        session.press()
        holdFor = holding
    }

    static func hold(speed: Double, gap: Double, rise: Double) -> Double {
        let jump = Rules.jumpSpeed, gravity = Rules.gravity
        for step in 0...11 {
            let hold = Double(step) * 0.02
            let apex = jump * hold + jump * jump / (2 * gravity)
            guard apex >= rise + 0.3 else { continue }
            let time = hold + jump / gravity + (2 * (apex - rise) / gravity).squareRoot()
            let atWall = (gap + Rules.width) / speed
            let free = max(0, atWall - hold)
            let height = jump * min(atWall, hold) + jump * free - gravity * free * free / 2
            if speed * time >= gap + 1.4, height >= rise - 0.3 {
                return hold
            }
        }
        return Rules.holdTime + 0.02
    }

    private func hazards(_ session: Rules.Session) -> [Hazard] {
        let runner = session.runner
        let horizon = runner.x + max(runner.vx, 1) * 1.5 + 2
        let buildings = session.course.buildings(from: runner.x - 1, to: horizon + 15)
        var found: [Hazard] = []
        for (index, building) in buildings.enumerated() {
            for block in building.blocks where block.x0 >= runner.front - 1e-6 && block.x0 <= horizon
                && block.top > runner.y + Rules.stepUp && block.x0 > building.x0 {
                found.append(.wall(block.x0))
            }
            for obstacle in building.obstacles where !session.knocked.contains(obstacle.id)
                && obstacle.x1 > runner.x - Rules.width / 2 && obstacle.x0 <= horizon {
                found.append(obstacle.kind.isHigh ? .high(obstacle.x0) : .low((obstacle.x0 + obstacle.x1) / 2))
            }
            if building.x1 >= runner.x, building.x1 <= horizon, index + 1 < buildings.count {
                let next = buildings[index + 1]
                found.append(.edge(building.x1, gap: next.x0 - building.x1,
                                   rise: next.startHeight - building.endHeight))
            }
        }
        return found
    }
}
