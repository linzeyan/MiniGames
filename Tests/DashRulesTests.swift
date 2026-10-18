import CoreGraphics
import Testing
@testable import SmallGame

struct DashRulesTests {
    private typealias Rules = DashRules
    private typealias Runner = DashRules.Runner
    private static let seeds: [UInt64] = [1, 7, 42, 2024, 987_654_321]

    // MARK: - Row generator

    /// Spec acceptance: on any seed, over 3000 m, every row leaves a way
    /// through, and from wherever the player got through one row there's
    /// time to react and make every lane switch the next one needs, at the
    /// speed he'll be running by then. Recomputed here from the spec's
    /// formula rather than trusting the generator's own check.
    @Test func everyRowIsPassableAndReachableInTime() {
        for seed in Self.seeds {
            let rows = Self.rows(seed: seed, upTo: 3000)
            var previous: Rules.Row?
            for row in rows {
                let open = Rules.lanes.filter { row.obstacle(in: $0) != .scooter }
                #expect(!open.isEmpty, "seed \(seed): row at \(row.mark) m is a wall")
                if let previous {
                    let gap = row.mark - previous.mark
                    #expect(gap >= Rules.minRowGap, "seed \(seed): rows at \(row.mark) m too close")
                    let openBefore = Rules.lanes.filter { previous.obstacle(in: $0) != .scooter }
                    let worst = openBefore.map { from in open.map { abs($0 - from) }.min() ?? 9 }.max() ?? 0
                    let needed = Double(worst) * Rules.laneChangeTime + Rules.reactionTime
                    let seconds = gap / Rules.speed(atDistance: row.mark)
                    #expect(needed <= seconds, "seed \(seed): no time to reach row at \(row.mark) m")
                }
                previous = row
            }
            #expect(rows.count > 150)
        }
    }

    /// The first half minute eases the player in: one obstacle per row.
    /// After that, rows blocking two lanes do turn up.
    @Test func twoObstacleRowsOnlyAfterHalfAMinute() {
        let halfMinute = Rules.distance(at: Rules.doubleRowsAfter)
        for seed in Self.seeds {
            var doubles = 0
            for row in Self.rows(seed: seed, upTo: 3000) {
                let count = row.obstacles.compactMap { $0 }.count
                if row.mark < halfMinute {
                    #expect(count == 1, "seed \(seed): two obstacles at \(row.mark) m")
                } else if count == 2 {
                    doubles += 1
                }
            }
            #expect(doubles > 20)
        }
    }

    /// A run is dealt from its seed alone, so a reported run can be replayed.
    @Test func sameSeedDealsSameRows() {
        var first = Rules.RowGenerator(seed: 99)
        var second = Rules.RowGenerator(seed: 99)
        for _ in 0..<200 {
            #expect(first.next() == second.next())
        }
    }

    // MARK: - Tripping

    @Test func jumpingClearsConesOnly() {
        var runner = Runner()
        runner.perform(.jump)
        runner.advance(by: Rules.jumpTime / 2)
        #expect(!Rules.trips(.cone, lane: 0, ahead: 0, runner: runner))
        #expect(Rules.trips(.laundry, lane: 0, ahead: 0, runner: runner))
        #expect(Rules.trips(.scooter, lane: 0, ahead: 0, runner: runner))
    }

    @Test func slidingClearsLaundryOnly() {
        var runner = Runner()
        runner.perform(.slide)
        runner.advance(by: Rules.slideTime / 2)
        #expect(!Rules.trips(.laundry, lane: 0, ahead: 0, runner: runner))
        #expect(Rules.trips(.cone, lane: 0, ahead: 0, runner: runner))
        #expect(Rules.trips(.scooter, lane: 0, ahead: 0, runner: runner))
    }

    /// The scooter fills its lane: running into it trips, whatever the pose.
    @Test func scooterBlocksItsWholeLane() {
        #expect(Rules.trips(.scooter, lane: 0, ahead: 0, runner: Runner()))
        #expect(!Rules.trips(.scooter, lane: 1, ahead: 0, runner: Runner()))
        #expect(!Rules.trips(.scooter, lane: 0, ahead: 3, runner: Runner()))
        #expect(!Rules.trips(.scooter, lane: 0, ahead: -1.5, runner: Runner()))
    }

    /// Mid-switch he belongs to the nearer lane: cutting in beside an
    /// obstacle trips him as surely as running into its front.
    @Test func halfwayThroughASwitchCountsAsTheNewLane() {
        var runner = Runner()
        runner.perform(.right)
        runner.advance(by: Rules.laneChangeTime * 0.4)
        #expect(Rules.trips(.scooter, lane: 0, ahead: 0, runner: runner))
        runner.advance(by: Rules.laneChangeTime * 0.2)
        #expect(Rules.trips(.scooter, lane: 1, ahead: 0, runner: runner))
        #expect(!Rules.trips(.scooter, lane: 0, ahead: 0, runner: runner))
    }

    // MARK: - Moves and the swipe buffer

    /// Swiping down in the air drops him at once into a slide, so a laundry
    /// pole right after a cone is still clearable.
    @Test func downInTheAirLandsAtOnce() {
        var runner = Runner()
        runner.perform(.jump)
        runner.advance(by: 0.2)
        #expect(runner.height > 0.5)
        runner.perform(.slide)
        #expect(runner.height == 0)
        #expect(!runner.isAirborne)
        #expect(runner.isSliding)
        #expect(runner.buffered == nil)
    }

    /// The mirror case: up mid-slide jumps at once, or a cone right after a
    /// laundry pole would be unclearable while the slide plays out.
    @Test func upMidSlideJumpsAtOnce() {
        var runner = Runner()
        runner.perform(.slide)
        runner.advance(by: 0.1)
        runner.perform(.jump)
        #expect(runner.isAirborne)
        #expect(!runner.isSliding)
    }

    /// A jump swiped in the air waits and fires on landing: two cones in a
    /// row take two quick swipes, not a perfectly timed second one.
    @Test func aJumpInTheAirWaitsForTheLanding() {
        var runner = Runner()
        runner.perform(.jump)
        runner.advance(by: 0.3)
        runner.perform(.jump)
        #expect(runner.buffered == .jump)
        runner.advance(by: Rules.jumpTime - 0.3)
        #expect(runner.isAirborne)
        #expect(runner.buffered == nil)
        runner.advance(by: 0.1)
        #expect(runner.height > 0)
    }

    /// Two swipes the same way cross two lanes in two switch times — the
    /// figure the generator's reachability check budgets for.
    @Test func twoSwipesCrossTwoLanesBackToBack() {
        var runner = Runner()
        runner.perform(.left)
        runner.advance(by: 1)
        runner.perform(.right)
        runner.perform(.right)
        var elapsed = 0.0
        while runner.isChangingLanes || runner.buffered != nil {
            runner.advance(by: 0.01)
            elapsed += 0.01
        }
        #expect(runner.lane == 1)
        #expect(abs(elapsed - 2 * Rules.laneChangeTime) < 0.015)
    }

    /// One swipe waits; a third while one is waiting is dropped, so a
    /// flurry of swipes can't queue up moves the player has forgotten.
    @Test func onlyOneSwipeWaits() {
        var runner = Runner()
        runner.perform(.left)
        runner.perform(.right)
        runner.perform(.left)
        #expect(runner.buffered == .right)
        for _ in 0..<100 {
            runner.advance(by: 0.01)
        }
        #expect(runner.lane == 0)
    }

    @Test func swipingIntoTheWallDoesNothing() {
        var runner = Runner()
        runner.perform(.right)
        runner.advance(by: 1)
        runner.perform(.right)
        #expect(!runner.isChangingLanes)
        #expect(runner.buffered == nil)
        #expect(runner.lane == 1)
    }

    // MARK: - Recyclables

    /// A run arcing over a cone is laid along the jump: one jump timed to
    /// clear the cone collects all five.
    @Test func oneJumpOverAConeCollectsTheWholeArc() throws {
        let row = try #require(Self.row { row in row.items.count == 5 && row.items[2].height > 1 })
        let lane = row.items[0].lane
        let speed = Rules.speed(atDistance: row.mark)
        var runner = Runner()
        while runner.lane != lane {
            runner.perform(lane < runner.lane ? .left : .right)
            runner.advance(by: 1)
        }
        var mark = row.mark - 15
        var collected = Set<Double>()
        var jumped = false
        let dt = 1.0 / 240
        while mark < row.mark + 10 {
            if !jumped, mark >= row.mark - speed * Rules.jumpTime / 2 {
                runner.perform(.jump)
                jumped = true
            }
            #expect(!Rules.trips(.cone, lane: lane, ahead: row.mark - mark, runner: runner))
            for item in row.items where Rules.picksUp(item, ahead: item.mark - mark, runner: runner) {
                collected.insert(item.mark)
            }
            runner.advance(by: dt)
            mark += speed * dt
        }
        #expect(collected.count == 5)
    }

    /// Recyclables lying in the road are picked up running or sliding, and
    /// missed by jumping over them.
    @Test func groundItemsAreTakenAtRunningHeight() {
        let item = Rules.Item(kind: .can, lane: 0, mark: 0, height: Rules.itemFloat)
        #expect(Rules.picksUp(item, ahead: 0, runner: Runner()))
        var sliding = Runner()
        sliding.perform(.slide)
        #expect(Rules.picksUp(item, ahead: 0.5, runner: sliding))
        var jumping = Runner()
        jumping.perform(.jump)
        jumping.advance(by: Rules.jumpTime / 2)
        #expect(!Rules.picksUp(item, ahead: 0, runner: jumping))
        #expect(!Rules.picksUp(item, ahead: 2, runner: Runner()))
    }

    // MARK: - Gap to the truck

    /// A trip lets the truck pull away by a quarter, and the stumble that
    /// follows can't be tripped into again.
    @Test func tripPullsTheTruckAwayOncePerStumble() {
        var gap = Rules.Gap()
        let first = gap.trip()
        #expect(first)
        #expect(gap.value == Rules.Gap.start + Rules.Gap.perTrip)
        let stumbling = gap.trip()
        #expect(!stumbling)
        #expect(gap.value == Rules.Gap.start + Rules.Gap.perTrip)
        let caught = gap.advance(by: Rules.Gap.stumbleTime)
        #expect(!caught)
        let second = gap.trip()
        #expect(second)
        #expect(abs(gap.value - (Rules.Gap.start + 2 * Rules.Gap.perTrip)) < 1e-9)
    }

    /// No closing in while stumbling; after that, 0.025 a second.
    @Test func cleanRunningClosesTheGap() {
        var gap = Rules.Gap()
        _ = gap.trip()
        _ = gap.advance(by: 0.5)
        #expect(gap.value == Rules.Gap.start + Rules.Gap.perTrip)
        _ = gap.advance(by: 0.5)
        _ = gap.advance(by: 2)
        #expect(abs(gap.value - (Rules.Gap.start + Rules.Gap.perTrip - 2 * Rules.Gap.recovery)) < 1e-9)
    }

    /// Catch the truck at 0: the bag goes in, and it drives off to 0.5.
    @Test func reachingTheTruckCatchesItAndItDrivesOn() {
        var gap = Rules.Gap()
        let seconds = Rules.Gap.start / Rules.Gap.recovery
        var caught = false
        var elapsed = 0.0
        while !caught, elapsed < seconds + 1 {
            caught = gap.advance(by: 0.01)
            elapsed += 0.01
        }
        #expect(caught)
        #expect(abs(elapsed - seconds) < 0.02)
        #expect(gap.value == Rules.Gap.afterCatch)
    }

    /// The truck gets away exactly at 1, not a trip before.
    @Test func theTruckGetsAwayAtOne() {
        var gap = Rules.Gap()
        while !gap.advance(by: 0.1) {}
        #expect(gap.value == 0.5)
        _ = gap.trip()
        _ = gap.advance(by: Rules.Gap.stumbleTime)
        #expect(!gap.isLost)
        _ = gap.trip()
        #expect(gap.value == 1)
        #expect(gap.isLost)
        let caughtAfter = gap.advance(by: 100)
        let trippedAfter = gap.trip()
        #expect(!caughtAfter)
        #expect(!trippedAfter)
    }

    /// The truck is drawn farther the bigger the gap, gone over the horizon
    /// at 1, and never so near that the road it hides in the middle lane
    /// leaves too little to make two lane switches at top speed.
    @Test func truckDistanceFollowsTheGap() {
        for step in 1...100 {
            let gap = Double(step) / 100
            #expect(Rules.truckAhead(gap: gap) > Rules.truckAhead(gap: gap - 0.01))
        }
        #expect(Rules.truckAhead(gap: 1) == Rules.viewDistance)
        let inView = Rules.topSpeed * (2 * Rules.laneChangeTime + Rules.reactionTime)
        #expect(Rules.truckAhead(gap: 0) >= inView)
    }

    // MARK: - Projection

    /// Farther is smaller and nearer the horizon, every step of the way, and
    /// the road meets the vanishing point exactly at the view distance.
    @Test func projectionShrinksTowardTheHorizon() {
        let projection = Rules.Projection(size: CGSize(width: 393, height: 852))
        #expect(projection.scale(ahead: 0) == 1)
        #expect(abs(projection.point(lane: 0, ahead: 0).y - projection.groundY) < 0.001)
        let horizon = projection.point(lane: 1, ahead: Rules.viewDistance)
        #expect(abs(horizon.x - projection.vanishingPoint.x) < 0.001)
        #expect(abs(horizon.y - projection.vanishingPoint.y) < 0.001)
        var previous = projection.point(lane: 1, ahead: -3)
        var previousScale = projection.scale(ahead: -3)
        for step in -11...180 {
            let ahead = Double(step) / 4
            let point = projection.point(lane: 1, ahead: ahead)
            let scale = projection.scale(ahead: ahead)
            #expect(scale < previousScale)
            #expect(point.y > previous.y)
            #expect(point.x < previous.x)
            previous = point
            previousScale = scale
        }
    }

    @Test func horizonSitsAboveTheRunnerAtSixtyTwoPercent() {
        let size = CGSize(width: 402, height: 874)
        let projection = Rules.Projection(size: size)
        #expect(abs(projection.vanishingPoint.y - size.height * 0.62) < 0.001)
        #expect(projection.groundY < projection.vanishingPoint.y)
        // A lane at the runner is about a quarter of the screen: three fit.
        let lane = projection.point(lane: 1, ahead: 0).x - projection.point(lane: 0, ahead: 0).x
        #expect(lane * 3 < size.width)
    }

    // MARK: - Pace and score

    @Test func speedRampsAndCaps() {
        #expect(Rules.speed(at: 0) == Rules.startSpeed)
        #expect(Rules.speed(at: 60) > Rules.speed(at: 30))
        #expect(Rules.speed(at: 150) == Rules.topSpeed)
        #expect(Rules.speed(at: 10_000) == Rules.topSpeed)
    }

    /// The generator budgets time from meters; that only holds if its
    /// meters-to-speed curve is the clock's speed curve, integrated.
    @Test func speedByDistanceMatchesTheClock() {
        var meters = 0.0
        let dt = 0.001
        for tick in 1...200_000 {
            let t = Double(tick) * dt
            meters += Rules.speed(at: t - dt / 2) * dt
            if tick % 10_000 == 0 {
                #expect(abs(Rules.distance(at: t) - meters) < 0.01)
                #expect(abs(Rules.speed(atDistance: meters) - Rules.speed(at: t)) < 0.01)
            }
        }
    }

    @Test func scoreCountsMetersItemsAndCatches() {
        #expect(Rules.score(meters: 123.9, items: 3, catches: 2) == 123 + 30 + 1000)
    }

    private static func rows(seed: UInt64, upTo meters: Double) -> [Rules.Row] {
        var generator = Rules.RowGenerator(seed: seed)
        var rows: [Rules.Row] = []
        var row = generator.next()
        while row.mark <= meters {
            rows.append(row)
            row = generator.next()
        }
        return rows
    }

    /// The first row on any of the test seeds matching `match`.
    private static func row(where match: (Rules.Row) -> Bool) -> Rules.Row? {
        for seed in seeds {
            var generator = Rules.RowGenerator(seed: seed)
            for _ in 0..<300 {
                let row = generator.next()
                if match(row) { return row }
            }
        }
        return nil
    }
}
