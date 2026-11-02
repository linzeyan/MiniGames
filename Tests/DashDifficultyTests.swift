import Testing
@testable import SmallGame

/// How hard a dash gets, level by level (five seconds each) — the user's
/// rule that anyone gets through the first 40 and the steps begin past 200.
struct DashDifficultyTests {
    private typealias Rules = DashRules

    /// The easy levels (the first 3 min 20 s) never wall off two lanes at
    /// once; by level 200 such rows are common.
    @Test func twoObstacleRowsOnlyAfterTheEasyLevels() {
        let easyEnds = Rules.distance(at: Double(DifficultyCurve.easyUntil) * Rules.secondsPerLevel)
        let level200 = Rules.distance(at: 199 * Rules.secondsPerLevel)
        for seed in DashRulesTests.seeds {
            for row in DashRulesTests.rows(seed: seed, upTo: easyEnds) {
                #expect(row.obstacles.compactMap { $0 }.count == 1, "seed \(seed): two obstacles at \(row.mark) m")
            }
            let late = DashRulesTests.rows(seed: seed, from: level200, upTo: level200 + 3000)
            #expect(late.filter { $0.obstacles.compactMap { $0 }.count == 2 }.count > 20)
        }
    }

    /// The user's rule: anyone gets through the first 40 levels. A runner
    /// who never jumps or slides, only steps out of a scooter's lane and
    /// trips over every cone and laundry pole in his way, still has the truck
    /// in sight at level 40 on every seed — yet he does lose it by level 300,
    /// so the curve does bite.
    @Test func aClumsyRunnerLastsTheFirstFortyLevels() {
        for seed in DashRulesTests.seeds {
            let lostAt = Self.clumsyRun(seed: seed, until: 300)
            #expect(lostAt != nil, "seed \(seed): the truck never got away")
            #expect((lostAt ?? .max) > DifficultyCurve.easyUntil, "seed \(seed): lost at level \(lostAt ?? 0)")
        }
    }

    /// Level 40 is still the novice's alley: slower than the old 9 m/s start,
    /// rows farther apart than the old 8–18 m, a trip cheaper than the old 0.25.
    @Test func levelFortyIsStillEasierThanTheOldOpening() {
        #expect(Rules.speed(level: 40) < 9)
        #expect(Rules.rowGap(level: 40).lowerBound > 11)
        #expect(Rules.doubleChance(level: 40) == 0)
        #expect(Rules.Gap.penalty(level: 40) < 0.2)
    }

    /// Past level 200 the alley changes in steps: flat for 25 levels, then a
    /// jump in speed, density and the cost of a trip.
    @Test func pastTwoHundredItClimbsInSteps() {
        #expect(Rules.speed(level: 201) == Rules.speed(level: 224))
        #expect(Rules.speed(level: 225) > Rules.speed(level: 224) + 0.5)
        #expect(Rules.doubleChance(level: 225) > Rules.doubleChance(level: 224))
        #expect(Rules.rowGap(level: 225).upperBound < Rules.rowGap(level: 224).upperBound)
        #expect(Rules.Gap.penalty(level: 225) > Rules.Gap.penalty(level: 224))
        #expect(Rules.speed(level: 400) == Rules.topSpeed)
        #expect(Rules.rowGap(level: 400).lowerBound == Rules.minRowGap)
    }

    /// The user's ask: scoring brings the truck closer. A run of five
    /// recyclables closes a tenth of the gap, and picking up the last stretch
    /// catches the truck as surely as running it down.
    @Test func pickingUpRecyclablesClosesTheGap() {
        var gap = Rules.Gap()
        for _ in 0..<Rules.itemsPerRun {
            gap.pickUp()
        }
        #expect(abs(gap.value - (Rules.Gap.start - 0.1)) < 1e-9)
        while gap.value > 0 {
            gap.pickUp()
        }
        let caught = gap.advance(by: 0.01)
        #expect(caught)
        #expect(gap.value == Rules.Gap.afterCatch)
    }

    /// Five seconds to a level; the pace starts at the easiest and tops out
    /// at level 400, never past the speed the truck's distance is sized for.
    @Test func speedRampsAndCaps() {
        #expect(Rules.speed(at: 0) == Rules.easiestSpeed)
        #expect(Rules.level(at: 4.99) == 1)
        #expect(Rules.level(at: 5) == 2)
        #expect(Rules.speed(at: 600) > Rules.speed(at: 300))
        #expect(Rules.speed(at: 399 * Rules.secondsPerLevel) == Rules.topSpeed)
        #expect(Rules.speed(at: 10_000) == Rules.topSpeed)
    }

    /// Runs the clumsy runner through the rows of `seed` until `level` is
    /// over: never jumps or slides, steps aside only for a scooter, trips on
    /// whatever else is in his lane, and picks nothing up. The level the
    /// truck got away at, or nil if it never did.
    private static func clumsyRun(seed: UInt64, until level: Int) -> Int? {
        var generator = Rules.RowGenerator(seed: seed)
        var gap = Rules.Gap()
        var lane = 0
        var row = generator.next()
        var t = 0.0
        let dt = 0.05
        while Rules.level(at: t) <= level {
            t += dt
            _ = gap.advance(by: dt)
            while row.mark <= Rules.distance(at: t) {
                if row.obstacle(in: lane) == .scooter {
                    lane = row.openLanes.min { abs($0 - lane) < abs($1 - lane) } ?? lane
                }
                if row.obstacle(in: lane) != nil, gap.trip(at: Rules.level(at: t)), gap.isLost {
                    return Rules.level(at: t)
                }
                row = generator.next()
            }
        }
        return nil
    }
}
