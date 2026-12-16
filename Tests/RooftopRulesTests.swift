import Testing
@testable import SmallGame

struct RooftopRulesTests {
    private typealias Rules = RooftopRules
    private static let seeds: [UInt64] = [1, 7, 42, 2024, 987_654_321]

    private static func buildings(seed: UInt64, count: Int, level: Int = 1) -> [Rules.Building] {
        var generator = Rules.Generator(seed: seed, level: level)
        return (0..<count).map { _ in generator.next() }
    }

    private static func roof(_ x0: Double, _ x1: Double, top: Double = 0, level: Int = 1) -> Rules.Building {
        Rules.Building(level: level, blocks: [Rules.Block(x0: x0, x1: x1, top: top)])
    }

    private static func session(_ buildings: [Rules.Building], x: Double = 0, speed: Double = 8) -> Rules.Session {
        let course = Rules.Course(buildings: buildings)
        let start = buildings.first { $0.x0 <= x && $0.x1 >= x }?.startHeight ?? 0
        return Rules.Session(course: course, runner: Rules.Runner(x: x, y: start, speed: speed))
    }

    private static func run(_ session: inout Rules.Session, seconds: Double) -> [Rules.Event] {
        var events: [Rules.Event] = []
        for _ in 0..<Int(seconds / Rules.step) {
            events += session.advance(by: Rules.step)
        }
        return events
    }

    // MARK: - Generation

    /// The spec's promise: a player at the pace a building sets can always
    /// clear the next alley with a held jump taken at the edge. Checked by
    /// flying the real physics over each of the first 2000 gaps, not by
    /// trusting the generator's own formula.
    @Test func everyAlleyIsClearableAtItsPace() {
        for seed in [Self.seeds[0], Self.seeds[2]] {
            let course = Self.buildings(seed: seed, count: 2000)
            for (near, far) in zip(course, course.dropFirst()) where far.x0 > near.x1 {
                let speed = Rules.targetSpeed(level: near.level)
                let runway = Self.roof(near.x1 - 15, near.x1, top: near.endHeight, level: near.level)
                var bare = far
                bare.obstacles = []
                bare.ledges = []
                var session = Self.session([runway, bare], x: near.x1 - 0.1 - speed * Rules.tapDelay, speed: speed)
                session.press()
                var landed = false
                for _ in 0..<Int(3 / Rules.step) where !landed && !session.isOver {
                    _ = session.advance(by: Rules.step)
                    landed = session.runner.isGrounded && session.runner.x > far.x0
                }
                #expect(landed, "seed \(seed): alley at \(Int(near.x1)) m (level \(near.level)) can't be cleared")
            }
        }
    }

    /// Laundry and quilts hang high enough to slide under; sliding into each
    /// of the first 2000 buildings' hanging obstacles at that building's pace
    /// gets through without a stumble.
    @Test func everyHighObstacleCanBeSlidUnder() {
        let high = Self.buildings(seed: 42, count: 2000).flatMap { building in
            building.obstacles.filter(\.kind.isHigh).map { (building.level, $0) }
        }
        #expect(high.count > 100)
        for (level, obstacle) in high {
            #expect(obstacle.bottom - obstacle.base >= Rules.slideHeight + 0.2)
            var alone = Self.roof(obstacle.x0 - 20, obstacle.x1 + 20, top: obstacle.base, level: level)
            alone.obstacles = [obstacle]
            var session = Self.session([alone], x: obstacle.x0 - 1, speed: Rules.targetSpeed(level: level))
            session.swipeDown()
            let events = Self.run(&session, seconds: 1)
            #expect(!events.contains(.stumbled(obstacle.id)), "level \(level): \(obstacle.kind) at \(obstacle.x0)")
        }
    }

    /// A run is laid out by its seed alone, so a reported run can be replayed.
    @Test func sameSeedLaysTheSameRooftops() {
        #expect(Self.buildings(seed: 99, count: 300) == Self.buildings(seed: 99, count: 300))
        #expect(Self.buildings(seed: 99, count: 50) != Self.buildings(seed: 100, count: 50))
    }

    /// New things arrive one at a time through the easy levels, so a first
    /// run teaches each before the next.
    @Test func elementsArriveInOrder() {
        for seed in Self.seeds {
            let course = Self.buildings(seed: seed, count: 400)
            for building in course {
                let level = building.level
                if level < Rules.lowFrom { #expect(building.obstacles.isEmpty) }
                if level < Rules.highFrom { #expect(!building.obstacles.contains { $0.kind.isHigh }) }
                if level < Rules.shedFrom { #expect(!building.blocks.contains { $0.surface == .shed }) }
                if level < Rules.slopeFrom { #expect(!building.blocks.contains { $0.surface == .slope }) }
                if level < Rules.awningFrom { #expect(!building.ledges.contains { $0.kind == .awning }) }
                if level < Rules.tallShedFrom {
                    let sheds = zip(building.blocks, building.blocks.dropFirst()).filter { $1.surface == .shed }
                    #expect(sheds.allSatisfy { $1.top - $0.end <= Rules.comfortableShed })
                }
            }
            #expect(course.contains { $0.blocks.contains { $0.surface == .shed } })
            #expect(course.contains { $0.blocks.contains { $0.surface == .slope } })
            #expect(course.contains { $0.ledges.contains { $0.kind == .awning } })
            #expect(course.contains { $0.ledges.contains { $0.kind == .grille } })
        }
    }

    /// No impossible combinations: the demo bot, looking 1.5 s ahead, runs
    /// 5000 m from the start and 5000 m at top speed on every seed.
    @Test func botRunsFiveKilometers() {
        for (seed, level) in Self.seeds.map({ ($0, 1) }) + Self.seeds.prefix(3).map({ ($0, 400) }) {
            var session = Rules.Session(seed: seed, level: level)
            var bot = RooftopBot()
            let start = session.runner.x
            while !session.isOver, session.runner.x - start < 5000, session.clock < 1200 {
                bot.drive(&session, dt: Rules.step)
                _ = session.advance(by: Rules.step)
            }
            #expect(!session.isOver, "seed \(seed) from level \(level): fell at \(Int(session.runner.x - start)) m")
            #expect(session.runner.x - start >= 5000)
        }
    }

    /// Gaps open up with the pace and the pace climbs on the shared curve:
    /// gentle through level 40, top speed only at 400.
    @Test func paceFollowsTheDifficultyCurve() {
        #expect(Rules.targetSpeed(level: 1) == Rules.startSpeed)
        #expect(Rules.targetSpeed(level: 40) < 7)
        #expect(abs(Rules.targetSpeed(level: 400) - Rules.topSpeed) < 1e-9)
        #expect(Rules.reach(speed: Rules.topSpeed, rise: 0) > Rules.reach(speed: Rules.startSpeed, rise: 0))
        #expect(Rules.reach(speed: Rules.topSpeed, rise: Rules.fullJumpApex + 0.1) == 0)
    }

    // MARK: - Physics

    private static func apex(holding: Bool) -> Double {
        var session = Self.session([Self.roof(-10, 200)])
        session.press()
        if !holding {
            _ = session.advance(by: Rules.step)
            session.release()
        }
        var top = 0.0
        for _ in 0..<120 {
            _ = session.advance(by: Rules.step)
            top = max(top, session.runner.y)
        }
        return top
    }

    /// Holding gives up to 0.22 s more rise: the difference between hopping a
    /// water tank and getting onto a rooftop shed.
    @Test func holdingJumpsHigherThanATap() {
        let tap = Self.apex(holding: false), held = Self.apex(holding: true)
        #expect(tap > Rules.ObstacleKind.tank.top + 0.3)
        #expect(held - tap > 1.5)
        #expect(held < Rules.fullJumpApex + 0.1)
    }

    private static func clingSession() -> Rules.Session {
        var tall = Rules.Building(level: 40, blocks: [Rules.Block(x0: -20, x1: 10, top: 0),
                                                      Rules.Block(x0: 10, x1: 30, top: 3.4, surface: .shed)])
        tall.obstacles = []
        var session = Self.session([tall], x: 8, speed: 6)
        session.press()
        session.release()
        return session
    }

    /// A tap inside the 0.35 s on the wall kicks up and over a shed too tall
    /// to jump; a tap after it has slid off does nothing.
    @Test func kickWorksOnlyWhileClinging() {
        var late = Self.clingSession()
        var events = Self.run(&late, seconds: 0.4)
        #expect(events.contains(.clung))
        events = Self.run(&late, seconds: Rules.clingTime + 0.05)
        late.press()
        events += Self.run(&late, seconds: 1)
        #expect(!events.contains(.kicked))
        #expect(late.runner.y < 2)

        var inTime = Self.clingSession()
        _ = Self.run(&inTime, seconds: 0.4)
        #expect(inTime.runner.isClinging)
        inTime.press()
        events = Self.run(&inTime, seconds: 1)
        #expect(events.contains(.kicked))
        #expect(inTime.runner.isGrounded && inTime.runner.y == 3.4)
    }

    /// Running into junk doesn't end the run, but it costs speed, which is
    /// what makes the next alley dangerous.
    @Test func stumblingSlowsButDoesNotEndTheRun() {
        var building = Self.roof(-10, 200)
        building.obstacles = [Rules.Obstacle(id: 7, kind: .aircon, x0: 4, base: 0)]
        var session = Self.session([building], speed: 8)
        var events: [Rules.Event] = []
        while !events.contains(.stumbled(7)), session.clock < 2 {
            events += session.advance(by: Rules.step)
        }
        #expect(events.contains(.stumbled(7)))
        #expect(session.runner.vx <= 8 * Rules.stumbleFactor + 0.01)
        _ = Self.run(&session, seconds: 2)
        #expect(!session.isOver)
        #expect(session.runner.x > 10)
        #expect(session.knocked == [7])
    }

    /// Dropping into an alley is the only way a run ends.
    @Test func fallingIntoAnAlleyEndsTheRun() {
        var session = Self.session([Self.roof(-10, 5), Self.roof(30, 60)], speed: 8)
        let events = Self.run(&session, seconds: 3)
        #expect(events.contains(.fell))
        #expect(session.isOver)
        let meters = session.meters
        session.press()
        _ = Self.run(&session, seconds: 1)
        #expect(session.meters == meters)
    }

    /// A tap a moment after running off the edge still jumps (coyote time);
    /// a tap well after it doesn't.
    @Test func coyoteTimeForgivesALateTap() {
        for (delay, jumps) in [(0.05, true), (0.25, false)] {
            var session = Self.session([Self.roof(-10, 2), Self.roof(12, 40, top: -6)], speed: 6)
            while session.runner.isGrounded {
                _ = session.advance(by: Rules.step)
            }
            _ = Self.run(&session, seconds: delay)
            session.press()
            let events = Self.run(&session, seconds: 0.2)
            #expect(events.contains(.jumped) == jumps, "tap \(delay) s after the edge")
        }
    }

    /// A tap just before landing is kept and jumps on touchdown.
    @Test func tapJustBeforeLandingIsBuffered() {
        var session = Self.session([Self.roof(-10, 200)], speed: 6)
        session.press()
        session.release()
        var events = Self.run(&session, seconds: 0.2)
        while session.runner.vy > -Rules.jumpSpeed + 0.8 {
            events += session.advance(by: Rules.step)
        }
        session.press()
        session.release()
        events = Self.run(&session, seconds: 0.25)
        #expect(events.filter { $0 == .jumped }.count == 1)
        #expect(events.contains(.landed))
    }

    /// The touch that starts a swipe down must not hop first: a hop would put
    /// the runner's head into the laundry she meant to slide under.
    @Test func swipeDownRightAfterTouchingSlidesWithoutJumping() {
        var session = Self.session([Self.roof(-10, 200)])
        session.press()
        _ = session.advance(by: 0.02)
        session.swipeDown()
        let events = Self.run(&session, seconds: 0.2)
        #expect(!events.contains(.jumped))
        #expect(session.runner.isSliding && session.runner.isGrounded)
    }

    /// An awning throws the runner higher than any jump, which is how it
    /// helps onto a tall shed.
    @Test func awningBouncesHigherThanAJump() {
        var building = Self.roof(-10, 200)
        building.ledges = [Rules.Ledge(x0: -1, x1: 3, y: Rules.awningLift, kind: .awning)]
        var session = Self.session([building], speed: 0.5)
        session.press()
        var events: [Rules.Event] = []
        var top = 0.0
        for _ in 0..<240 {
            events += session.advance(by: Rules.step)
            if events.contains(.bounced) { top = max(top, session.runner.y) }
        }
        #expect(events.contains(.bounced))
        #expect(top > Rules.fullJumpApex)
    }

    /// The camera pulls back with speed so the next 1.2 s of rooftop is
    /// always on screen.
    @Test func cameraAlwaysShowsTheNextMoment() {
        for tenth in 0...Int(Rules.speedCap * 10) {
            #expect(Rules.secondsAhead(speed: Double(tenth) / 10) >= 1.2)
        }
        #expect(Rules.zoom(speed: Rules.startSpeed) == 1)
        #expect(abs(Rules.zoom(speed: Rules.speedCap) - Rules.farthestZoom) < 1e-9)
    }

    /// On a 402 pt wide phone the runner is drawn at least 44 pt tall at the
    /// start and 36 pt at full speed, so timing can be judged by eye, while the
    /// next 1.2 s of rooftop still fits ahead of her.
    @Test func runnerStaysReadableWithoutHidingWhatIsAhead() {
        let screenWidth = 402.0
        func figure(_ speed: Double) -> Double {
            Rules.figureHeight * Rules.pointsPerMeter(screenWidth: screenWidth, zoom: Rules.zoom(speed: speed))
        }
        #expect(figure(Rules.startSpeed) >= 44)
        for tenth in 0...Int(Rules.speedCap * 10) {
            let speed = Double(tenth) / 10
            #expect(figure(speed) >= 36, "\(speed) m/s")
            #expect(Rules.secondsAhead(speed: speed) >= 1.2, "\(speed) m/s")
        }
    }

    /// The record is meters from the start of the course; its meaning can't
    /// change after release.
    @Test func recordIsMetersRun() {
        var session = Rules.Session(seed: 5)
        #expect(session.meters == 2)
        _ = Self.run(&session, seconds: 2)
        #expect(session.meters == Int(session.runner.x))
        #expect(session.meters > 10)
    }
}
