import Foundation

extension RooftopRules {
    struct Session {
        private(set) var course: Course
        private(set) var runner: Runner
        private(set) var knocked: Set<Int> = []
        private(set) var clock = 0.0
        private var leftover = 0.0
        private var pending: [Event] = []

        init(seed: UInt64, level: Int = 1) {
            course = Course(seed: seed, level: level)
            runner = Runner(x: course.start + 2, y: course.startHeight, speed: targetSpeed(level: max(1, level)))
            course.extend(to: runner.x + 80)
        }

        init(course: Course, runner: Runner) {
            self.course = course
            self.runner = runner
        }

        var meters: Int { max(0, Int(runner.x)) }
        var isOver: Bool { runner.isFallen }
        var level: Int { course.level(at: runner.x) }
        var hasSpringLegs: Bool {
            get { runner.hasSpringLegs }
            set { runner.hasSpringLegs = newValue }
        }

        mutating func press() { runner.press(&pending) }
        mutating func release() { runner.release() }
        mutating func swipeDown() { runner.swipeDown(&pending) }

        mutating func advance(by dt: Double) -> [Event] {
            leftover += dt
            while leftover >= step {
                leftover -= step
                tick()
            }
            defer { pending.removeAll() }
            return pending
        }

        mutating func advanceFall(by dt: Double) {
            guard runner.isFallen else { return }
            runner.vy -= gravity * dt
            runner.y += runner.vy * dt
        }

        mutating func tick() {
            guard !runner.isFallen else { return }
            clock += step
            course.extend(to: runner.x + 80)
            course.prune(before: runner.x - 40)
            let wasSliding = runner.isSliding
            runner.tickTimers(&pending)
            let nearby = course.blocks(from: runner.x - 2, to: runner.x + 3)
            let under = nearby.last { $0.x0 <= runner.x && $0.x1 > runner.x }
            runner.run(toward: targetSpeed(level: level), onSlope: under?.surface == .slope)
            runner.fall()
            moveAcross(nearby)
            moveUpOrDown(nearby)
            hitObstacles(wasSliding: wasSliding)
            checkFall()
        }

        private mutating func moveAcross(_ blocks: [Block]) {
            let goal = runner.x + (runner.isClinging ? 0 : runner.vx * step)
            let walls = blocks.filter { $0.x0 >= runner.front - 1e-6 && $0.x0 <= goal + width / 2 }
                .sorted { $0.x0 < $1.x0 }
            for block in walls where block.top > runner.y + 1e-6 {
                if runner.meetWall(at: block.x0, top: block.top, &pending) {
                    return
                }
            }
            runner.x = goal
            runner.againstWall = false
        }

        private func support(_ blocks: [Block], below top: Double) -> (height: Double, ledge: Ledge?)? {
            let left = runner.x - width / 2, right = runner.x + width / 2
            var best: (height: Double, ledge: Ledge?)?
            for block in blocks where block.x1 > left && block.x0 < right {
                let height = block.height(at: min(max(runner.x, block.x0), block.x1))
                if height <= top + 1e-6, height > (best?.height ?? -.infinity) {
                    best = (height, nil)
                }
            }
            for building in course.buildings(from: left, to: right) {
                for ledge in building.ledges where ledge.x1 > left && ledge.x0 < right && ledge.y <= top + 1e-6 {
                    if ledge.y > (best?.height ?? -.infinity) {
                        best = (ledge.y, ledge)
                    }
                }
            }
            return best
        }

        private mutating func moveUpOrDown(_ blocks: [Block]) {
            guard !runner.isClinging else { return }
            if runner.isGrounded {
                let ground = support(blocks, below: runner.y + 0.05)
                if let ground, runner.y - ground.height <= snapDown {
                    runner.y = ground.height
                } else {
                    runner.isGrounded = false
                    runner.jumped = false
                    runner.airTime = 0
                    runner.slideLeft = 0
                }
                return
            }
            let goal = runner.y + runner.vy * step
            if runner.vy <= 0, let ground = support(blocks, below: runner.y + 0.02), ground.height >= goal {
                runner.land(on: ground.height, bouncy: ground.ledge?.kind == .awning, &pending)
                return
            }
            runner.y = goal
        }

        private func overlaps(_ obstacle: Obstacle, height: Double) -> Bool {
            obstacle.x0 < runner.x + width / 2 && obstacle.x1 > runner.x - width / 2
                && obstacle.bottom < runner.y + height && obstacle.top > runner.y
        }

        private mutating func hitObstacles(wasSliding: Bool) {
            let nearby = course.buildings(from: runner.x - 2, to: runner.x + 2).flatMap(\.obstacles)
                .filter { !knocked.contains($0.id) }
            if wasSliding, !runner.isSliding, runner.isGrounded,
               nearby.contains(where: { $0.kind.isHigh && overlaps($0, height: standHeight) }) {
                runner.slideLeft = step
            }
            for obstacle in nearby where overlaps(obstacle, height: runner.height) {
                knocked.insert(obstacle.id)
                runner.stumble(obstacle.id, &pending)
            }
        }

        private mutating func checkFall() {
            let flank = course.blocks(from: runner.x - 1, to: runner.x + 16)
            guard let lowest = flank.map(\.end).min() else { return }
            if runner.y < lowest - fallDepth {
                runner.isFallen = true
                pending.append(.fell)
            }
        }
    }
}
