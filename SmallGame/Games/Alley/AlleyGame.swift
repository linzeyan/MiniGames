import Foundation

extension AlleyRules {
    struct Game {
        private(set) var level: Int
        private(set) var maze: Maze
        private(set) var tuning: Tuning
        private(set) var fish: Set<Cell> = []
        private(set) var flakes: Set<Cell> = []
        private(set) var snack: Snack?
        private(set) var cat = Mover(cell: Maze.catStart, heading: .left)
        private(set) var queued: Direction?
        private(set) var dogs: [Dog] = []
        private(set) var score: Int
        private(set) var lives: Int
        private(set) var stage = Stage.ready
        private(set) var stageTime = AlleyRules.readyTime
        private(set) var mode = Mode.patrol
        private(set) var fright = 0.0
        /// Unseen Cat: the dogs wander, and one she brushes past takes no notice.
        var isCatUnseen = false
        private var modeTime = 0.0
        private var chain = 0
        private var totalFish = 0
        private var snacksShown = 0
        private var nextLifeAt: Int
        private var rng: SeededRandom

        init(level: Int, score: Int = 0, lives: Int = AlleyRules.startLives) {
            self.level = max(1, level)
            self.score = score
            self.lives = lives
            nextLifeAt = (score / AlleyRules.lifeEvery + 1) * AlleyRules.lifeEvery
            maze = Maze.generate(level: self.level)
            tuning = Tuning(level: self.level)
            rng = SeededRandom(seed: UInt64(self.level) &* 7919)
            load()
        }

        var snackKind: Int { (level - 1) % AlleyRules.snackScores.count }

        mutating func turn(_ direction: Direction) {
            guard stage == .ready || stage == .playing else { return }
            queued = direction
        }

        mutating func step() -> [Event] {
            let dt = AlleyRules.tick
            switch stage {
            case .over:
                return []
            case .ready:
                stageTime -= dt
                guard stageTime <= 0 else { return [] }
                stage = .playing
                return [.go]
            case .caught:
                stageTime -= dt
                guard stageTime <= 0 else { return [] }
                guard lives > 0 else {
                    stage = .over
                    return [.gameOver]
                }
                resetActors()
                return [.reset]
            case .cleared:
                stageTime -= dt
                guard stageTime <= 0 else { return [] }
                level += 1
                maze = Maze.generate(level: level)
                tuning = Tuning(level: level)
                load()
                return [.nextLevel]
            case .playing:
                return play(dt)
            }
        }

        private mutating func load() {
            fish = Set(maze.fishCells)
            flakes = Set(Maze.corners)
            totalFish = fish.count
            snacksShown = 0
            snack = nil
            resetActors()
        }

        private mutating func resetActors() {
            cat = Mover(cell: Maze.catStart, heading: .left)
            queued = nil
            dogs = Kind.allCases.map { kind in
                Dog(kind: kind, mover: Mover(cell: Maze.den, heading: .up), state: .penned,
                    penTime: tuning.releaseGap * Double(kind.rawValue))
            }
            mode = .patrol
            modeTime = tuning.patrolTime
            fright = 0
            chain = 0
            stage = .ready
            stageTime = AlleyRules.readyTime
        }

        private mutating func play(_ dt: Double) -> [Event] {
            var events: [Event] = []
            tickClocks(dt, &events)
            moveCat(dt, &events)
            if fish.isEmpty && flakes.isEmpty {
                stage = .cleared
                stageTime = AlleyRules.clearTime
                return events + [.cleared]
            }
            for index in dogs.indices {
                moveDog(index, dt)
            }
            collide(&events)
            return events
        }

        private mutating func tickClocks(_ dt: Double, _ events: inout [Event]) {
            if fright > 0 {
                fright -= dt
                if fright <= 0 {
                    fright = 0
                    for index in dogs.indices where dogs[index].state == .scared {
                        dogs[index].state = .roaming
                    }
                    events.append(.calmed)
                }
            } else {
                modeTime -= dt
                if modeTime <= 0 {
                    mode = mode == .patrol ? .chase : .patrol
                    modeTime = mode == .patrol ? tuning.patrolTime : tuning.chaseTime
                    for index in dogs.indices where dogs[index].state == .roaming {
                        dogs[index].mover.reverse()
                    }
                }
            }
            if var current = snack {
                current.timeLeft -= dt
                snack = current.timeLeft > 0 ? current : nil
            }
        }

        // MARK: - The cat

        private mutating func moveCat(_ dt: Double, _ events: inout [Event]) {
            for cell in cat.walk(AlleyRules.catSpeed * dt, queued: &queued, in: maze) {
                eat(cell, &events)
            }
        }

        private mutating func eat(_ cell: Cell, _ events: inout [Event]) {
            if fish.remove(cell) != nil {
                add(AlleyRules.fishScore, &events)
                events.append(.ate(cell))
                let eaten = totalFish - fish.count
                if snacksShown < 2, eaten >= totalFish * (snacksShown + 1) / 3 {
                    snacksShown += 1
                    snack = Snack(kind: snackKind, cell: Maze.catStart, timeLeft: AlleyRules.snackLife)
                    events.append(.snackAppeared)
                }
            }
            if flakes.remove(cell) != nil {
                add(AlleyRules.flakesScore, &events)
                events.append(.flakes(cell))
                fright = tuning.frightTime
                chain = 0
                for index in dogs.indices where dogs[index].state == .roaming {
                    dogs[index].mover.reverse()
                    dogs[index].state = .scared
                }
            }
            if let current = snack, current.cell == cell {
                let points = AlleyRules.snackScores[current.kind]
                add(points, &events)
                snack = nil
                events.append(.snack(points: points))
            }
        }

        private mutating func add(_ points: Int, _ events: inout [Event]) {
            score += points
            while score >= nextLifeAt {
                nextLifeAt += AlleyRules.lifeEvery
                if lives < AlleyRules.maxLives {
                    lives += 1
                    events.append(.extraLife)
                }
            }
        }

        // MARK: - The dogs

        private mutating func moveDog(_ index: Int, _ dt: Double) {
            var dog = dogs[index]
            defer { dogs[index] = dog }
            let base = AlleyRules.catSpeed * dt
            switch dog.state {
            case .penned:
                dog.penTime -= dt
                if dog.penTime <= 0 {
                    dog.state = .leaving
                    dog.mover = Mover(cell: Maze.den, heading: .up)
                }
                return
            case .leaving:
                dog.mover.progress += base * AlleyRules.leaveSpeed
                guard dog.mover.progress >= 1 else { return }
                dog.mover = Mover(cell: Maze.door, heading: .up)
                dog.state = .roaming
                dog.mover.heading = decide(dog)
                return
            case .scared:
                advance(&dog, by: base * AlleyRules.scaredSpeed)
            case .returning:
                advance(&dog, by: base * AlleyRules.returnSpeed)
            case .roaming:
                advance(&dog, by: base * tuning.dogSpeed * dog.kind.speedShare)
            }
        }

        private mutating func advance(_ dog: inout Dog, by distance: Double) {
            var travel = distance
            while travel > 0 {
                let remaining = 1 - dog.mover.progress
                if travel < remaining {
                    dog.mover.progress += travel
                    return
                }
                travel -= remaining
                dog.mover.cell = Maze.neighbor(of: dog.mover.cell, toward: dog.mover.heading)
                dog.mover.progress = 0
                if dog.state == .returning, dog.mover.cell == Maze.door {
                    dog.state = .penned
                    dog.penTime = AlleyRules.returnRest
                    dog.mover = Mover(cell: Maze.den, heading: .up)
                    return
                }
                dog.mover.heading = decide(dog)
            }
        }

        private mutating func decide(_ dog: Dog) -> Direction {
            let cell = dog.mover.cell
            let back = AlleyRules.opposite(dog.mover.heading)
            var options = maze.exits(from: cell).filter { $0 != back }
            if options.isEmpty {
                options = [back]
            }
            guard options.count > 1 else { return options[0] }
            let target: Cell
            switch dog.state {
            case .scared:
                return options[Int(rng.next() % UInt64(options.count))]
            case .returning:
                target = Maze.door
            default:
                guard let goal = chaseTarget(dog) else {
                    return options[Int(rng.next() % UInt64(options.count))]
                }
                target = goal
            }
            return options.min { first, second in
                maze.distance(Maze.neighbor(of: cell, toward: first), target)
                    < maze.distance(Maze.neighbor(of: cell, toward: second), target)
            } ?? options[0]
        }

        func chaseTarget(_ dog: Dog) -> Cell? {
            guard mode == .chase else { return dog.kind.home }
            guard !isCatUnseen else { return nil }
            switch dog.kind {
            case .blackie:
                return cat.cell
            case .yellow:
                var cell = cat.cell
                for _ in 0..<Kind.leadCells {
                    let next = Maze.neighbor(of: cell, toward: cat.heading)
                    guard maze.isOpen(next) else { break }
                    cell = next
                }
                return cell
            case .spots:
                let near = abs(dog.mover.cell.x - cat.cell.x) + abs(dog.mover.cell.y - cat.cell.y) <= Kind.guardRange
                return near ? cat.cell : dog.kind.home
            case .chubby:
                return nil
            }
        }

        private mutating func collide(_ events: inout [Event]) {
            let here = cat.position
            for index in dogs.indices where [.roaming, .scared].contains(dogs[index].state) {
                let there = dogs[index].mover.position
                guard hypot(here.x - there.x, here.y - there.y) < AlleyRules.catchDistance else { continue }
                if dogs[index].state == .scared {
                    let points = AlleyRules.chaseScores[min(chain, AlleyRules.chaseScores.count - 1)]
                    chain += 1
                    dogs[index].state = .returning
                    add(points, &events)
                    events.append(.chasedOff(dog: index, points: points))
                } else if !isCatUnseen {
                    lives -= 1
                    stage = .caught
                    stageTime = AlleyRules.caughtTime
                    events.append(.caught)
                    return
                }
            }
        }
    }
}
