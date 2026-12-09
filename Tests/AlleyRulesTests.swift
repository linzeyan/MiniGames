import Testing
@testable import SmallGame

struct AlleyRulesTests {
    typealias Cell = AlleyRules.Cell
    typealias Maze = AlleyRules.Maze
    typealias Game = AlleyRules.Game

    static let sampledLevels = Array(1...200) + Array(stride(from: 210, through: 1000, by: 10))

    /// The chase is only fair if every alley has two ways out, both halves
    /// match, and every fish can be reached.
    @Test func everyMazeIsSymmetricWithoutDeadEndsAndConnected() {
        for level in Self.sampledLevels {
            let maze = Maze.generate(level: level)
            for cell in maze.cells {
                #expect(maze.isOpen(Maze.mirror(cell)), "level \(level) \(cell) has no mirror")
                #expect(maze.exits(from: cell).count >= 2, "level \(level) dead end at \(cell)")
                #expect(maze.distance(Maze.catStart, cell) != .max, "level \(level) can't reach \(cell)")
            }
            #expect(Maze.denCells.allSatisfy { !maze.isOpen($0) })
            #expect(maze.isOpen(Maze.door) && maze.isOpen(Maze.catStart))
            #expect(Maze.corners.allSatisfy(maze.isOpen))
            #expect((90...130).contains(maze.fishCells.count), "level \(level): \(maze.fishCells.count) fish")
        }
    }

    @Test func theTunnelJoinsBothSides() {
        for level in [1, 40, 200, 777] {
            let maze = Maze.generate(level: level)
            let (left, right) = (Maze.tunnelEnds[0], Maze.tunnelEnds[1])
            #expect(maze.isOpen(left) && maze.isOpen(right))
            #expect(Maze.neighbor(of: left, toward: .left) == right)
            #expect(Maze.neighbor(of: right, toward: .right) == left)
            #expect(maze.distance(left, right) == 1)
        }
    }

    /// Level N is seeded with N: the same alley every time, and a new one
    /// for the next level.
    @Test func aLevelIsAlwaysTheSameMaze() {
        for level in [1, 2, 40, 201, 999] {
            #expect(Maze.generate(level: level).cells == Maze.generate(level: level).cells)
        }
        #expect(Maze.generate(level: 1).cells != Maze.generate(level: 2).cells)
    }

    // MARK: - Moving

    /// A swipe made early waits for the first corner that turns that way.
    @Test func aQueuedTurnWaitsForTheNextOpening() throws {
        let (maze, start, corner) = try #require(Self.firstUpTurnHeadingLeft())
        var cat = AlleyRules.Mover(cell: start, heading: .left)
        var queued: AlleyRules.Direction? = .up
        var steps = 0
        while cat.heading == .left, steps < 100 {
            _ = cat.walk(0.1, queued: &queued, in: maze)
            steps += 1
        }
        #expect(cat.heading == .up)
        #expect(cat.cell == corner)
        #expect(queued == nil)
    }

    /// Touch is less exact than a stick: a swipe just after passing a
    /// corner still takes it.
    @Test func aLateSwipeStillTakesTheCornerJustPassed() throws {
        let (maze, _, corner) = try #require(Self.firstUpTurnHeadingLeft())
        var cat = AlleyRules.Mover(cell: corner, heading: .left, progress: AlleyRules.lateTurn / 2)
        var queued: AlleyRules.Direction? = .up
        _ = cat.walk(0.01, queued: &queued, in: maze)
        #expect(cat.heading == .up && cat.cell == corner)

        var late = AlleyRules.Mover(cell: corner, heading: .left, progress: AlleyRules.lateTurn + 0.1)
        queued = .up
        _ = late.walk(0.01, queued: &queued, in: maze)
        #expect(late.heading == .left)
    }

    @Test func theCatStopsAtAWallAndTurnsBackAtOnce() {
        let maze = Maze.generate(level: 1)
        var cat = AlleyRules.Mover(cell: Maze.catStart, heading: .left)
        var queued: AlleyRules.Direction?
        for _ in 0..<200 {
            _ = cat.walk(0.1, queued: &queued, in: maze)
        }
        #expect(!cat.moving)
        #expect(!maze.isOpen(Maze.neighbor(of: cat.cell, toward: cat.heading)))
        let stopped = cat
        _ = cat.walk(0.5, queued: &queued, in: maze)
        #expect(cat == stopped)

        var running = AlleyRules.Mover(cell: Maze.catStart, heading: .left, progress: 0.4)
        queued = .right
        _ = running.walk(0, queued: &queued, in: maze)
        #expect(running.heading == .right)
        #expect(running.cell == Maze.neighbor(of: Maze.catStart, toward: .left))
        #expect(abs(running.progress - 0.6) < 1e-9)
    }

    @Test func theTunnelCarriesTheCatAcross() {
        let maze = Maze.generate(level: 1)
        var cat = AlleyRules.Mover(cell: Cell(x: 1, y: Maze.tunnelRow), heading: .left)
        var queued: AlleyRules.Direction?
        let reached = cat.walk(2.5, queued: &queued, in: maze)
        #expect(reached == [Maze.tunnelEnds[0], Maze.tunnelEnds[1]])
        #expect(cat.cell == Maze.tunnelEnds[1] && cat.heading == .left && abs(cat.progress - 0.5) < 1e-9)
    }

    // MARK: - Dogs

    /// Dogs only turn round when the whole pack changes its mind (patrol to
    /// chase, or the flakes): otherwise a dog behind you stays behind you.
    @Test func dogsNeverTurnBackOnTheirOwn() {
        for level in [1, 150] {
            var game = Game(level: level, lives: 99)
            var before = game.dogs
            var mode = game.mode
            for tick in 0..<(60 * 90) {
                Self.drive(&game, tick: tick)
                let events = game.step()
                let packTurned = game.mode != mode || events.contains { if case .flakes = $0 { true } else { false } }
                for (old, dog) in zip(before, game.dogs) where old.state == dog.state && dog.state == .roaming {
                    if !packTurned && dog.mover.heading == AlleyRules.opposite(old.mover.heading) {
                        Issue.record("level \(level) tick \(tick): \(dog.kind) turned back at \(dog.mover.cell)")
                    }
                }
                if events.contains(.caught) || events.contains(.nextLevel) {
                    game.step(until: { $0.stage == .playing })
                }
                before = game.dogs
                mode = game.mode
            }
        }
    }

    @Test func eachDogChasesInItsOwnWay() throws {
        var game = Game(level: 30, lives: 99)
        var checked = Set<AlleyRules.Kind>()
        for tick in 0..<(60 * 120) where checked.count < 4 {
            Self.drive(&game, tick: tick)
            _ = game.step()
            guard game.stage == .playing else { continue }
            for dog in game.dogs where dog.state == .roaming {
                let target = game.chaseTarget(dog)
                guard game.mode == .chase else {
                    #expect(target == dog.kind.home)
                    continue
                }
                switch dog.kind {
                case .blackie:
                    #expect(target == game.cat.cell)
                case .yellow:
                    var lead = game.cat.cell
                    for _ in 0..<3 where game.maze.isOpen(Maze.neighbor(of: lead, toward: game.cat.heading)) {
                        lead = Maze.neighbor(of: lead, toward: game.cat.heading)
                    }
                    #expect(target == lead)
                case .spots:
                    let gap = abs(dog.mover.cell.x - game.cat.cell.x) + abs(dog.mover.cell.y - game.cat.cell.y)
                    #expect(target == (gap <= 5 ? game.cat.cell : dog.kind.home))
                case .chubby:
                    #expect(target == nil)
                }
                checked.insert(dog.kind)
            }
        }
        #expect(checked.count == 4)
    }

    /// The flakes scare every dog out, for the level's fright time and no
    /// longer; a dog chased off goes home and comes back out.
    @Test func frightEndsAndChasedDogsComeBack() throws {
        var game = Game(level: 1, lives: 99)
        var lastFlakes: Int?
        var calmed = false
        var chasedOff: Int?
        var cameBack = false
        var chain: [Int] = []
        for tick in 0..<(60 * 240) where !(calmed && cameBack) {
            Self.drive(&game, tick: tick)
            for event in game.step() {
                switch event {
                case .flakes:
                    lastFlakes = tick
                    chain = []
                case .calmed:
                    if let start = lastFlakes {
                        let seconds = Double(tick - start) * AlleyRules.tick
                        #expect(abs(seconds - game.tuning.frightTime) < 0.05)
                        calmed = true
                    }
                    #expect(!game.dogs.contains { $0.state == .scared })
                case let .chasedOff(dog, points):
                    chasedOff = chasedOff ?? dog
                    chain.append(points)
                    #expect(Array(AlleyRules.chaseScores.prefix(chain.count)) == chain)
                case .caught, .nextLevel:
                    lastFlakes = nil
                    chain = []
                    game.step(until: { $0.stage == .playing })
                default:
                    break
                }
            }
            if let dog = chasedOff, game.dogs[dog].state == .roaming {
                cameBack = true
            }
        }
        #expect(calmed)
        #expect(cameBack)
    }

    // MARK: - Score and lives

    @Test func tenThousandPointsBringALifeUpToFive() {
        var game = Game(level: 1, score: 9_995)
        let events = game.step(until: { game in game.fish.count < game.maze.fishCells.count })
        #expect(events.contains(.extraLife))
        #expect(game.lives == 4)

        var full = Game(level: 1, score: 9_995, lives: AlleyRules.maxLives)
        _ = full.step(until: { game in game.fish.count < game.maze.fishCells.count })
        #expect(full.lives == AlleyRules.maxLives)
    }

    @Test func theLastLifeEndsTheRun() {
        var game = Game(level: 300, lives: 1)
        let events = game.step(until: { $0.stage == .over }, limit: 60 * 600)
        #expect(events.contains(.caught))
        #expect(events.contains(.gameOver))
        #expect(game.lives == 0)
        #expect(game.step().isEmpty)
    }

    @Test func clearingAnAlleyOpensTheNextWithTheScoreKept() {
        var game = Game(level: 1, lives: 99)
        var snacks = 0
        for tick in 0..<(60 * 300) where game.level == 1 {
            Self.drive(&game, tick: tick)
            let events = game.step()
            snacks += events.filter { $0 == .snackAppeared }.count
            if events.contains(.caught) {
                game.step(until: { $0.stage == .playing })
            }
        }
        #expect(game.level == 2)
        #expect(game.maze.level == 2)
        #expect(game.fish.count == game.maze.fishCells.count)
        #expect(game.flakes.count == 4)
        #expect(game.score > 0)
        #expect(snacks == 2)
        #expect(game.snackKind == 1)
    }

    // MARK: - Difficulty

    /// Through level 40 the dogs stay well behind the cat and the flakes
    /// last; past it every knob only ever gets harder.
    @Test func difficultyStartsGentleAndOnlyClimbs() {
        let fortieth = AlleyRules.Tuning(level: 40)
        #expect(fortieth.dogSpeed < 0.8)
        #expect(fortieth.frightTime >= 6)
        var previous = AlleyRules.Tuning(level: 1)
        for level in 2...420 {
            let tuning = AlleyRules.Tuning(level: level)
            #expect(tuning.dogSpeed >= previous.dogSpeed)
            #expect(tuning.frightTime <= previous.frightTime)
            #expect(tuning.chaseTime >= previous.chaseTime && tuning.patrolTime <= previous.patrolTime)
            #expect(tuning.releaseGap <= previous.releaseGap && tuning.loops <= previous.loops)
            previous = tuning
        }
        #expect(abs(AlleyRules.Tuning(level: 400).dogSpeed - 1.05) < 1e-9)
    }

    // MARK: - Helpers

    static func drive(_ game: inout Game, tick: Int) {
        if tick % 2 == 0, let direction = AlleyBot.direction(for: game) {
            game.turn(direction)
        }
    }

    /// The first cell left of the start where the alley turns up.
    static func firstUpTurnHeadingLeft() -> (Maze, Cell, Cell)? {
        for level in 1...50 {
            let maze = Maze.generate(level: level)
            var cell = Maze.catStart
            while maze.isOpen(Maze.neighbor(of: cell, toward: .left)) {
                cell = Maze.neighbor(of: cell, toward: .left)
                guard maze.isOpen(Maze.neighbor(of: cell, toward: .up)) else { continue }
                if cell != Maze.neighbor(of: Maze.catStart, toward: .left) {
                    return (maze, Maze.catStart, cell)
                }
                break
            }
        }
        return nil
    }
}

extension AlleyRules.Game {
    @discardableResult
    mutating func step(until done: (Self) -> Bool, limit: Int = 60 * 60) -> [AlleyRules.Event] {
        var events: [AlleyRules.Event] = []
        for _ in 0..<limit where !done(self) {
            events += step()
        }
        return events
    }
}
