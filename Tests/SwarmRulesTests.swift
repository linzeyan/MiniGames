import CoreGraphics
import Testing
@testable import SmallGame

struct SwarmRulesTests {
    private typealias Rules = SwarmRules

    /// A maxed weapon on offer would be a wasted level-up.
    @Test func offersSkipMaxedWeaponsAndNeverRepeat() {
        var rng = SeededRandom(seed: 7)
        let levels: [Rules.Weapon: Int] = [.marbles: Rules.maxLevel, .tops: 2]
        for _ in 0..<50 {
            let offers = Rules.offers(levels: levels, sneakers: 0, elapsed: 600, using: &rng)
            #expect(offers.count == 3)
            #expect(Set(offers).count == 3)
            #expect(!offers.contains(.weapon(.marbles)))
        }
    }

    /// With everything maxed there is still something to take.
    @Test func aFullyMaxedBuildIsStillOfferedTheBun() {
        var rng = SeededRandom(seed: 1)
        let maxed = Dictionary(uniqueKeysWithValues: Rules.Weapon.allCases.map { ($0, Rules.maxLevel) })
        let offers = Rules.offers(levels: maxed, sneakers: Rules.maxSneakers, elapsed: 600, using: &rng)
        #expect(offers == [.bun])
    }

    /// A resting thumb must not move the kid.
    @Test func stickIgnoresJitterInsideTheDeadZone() {
        var stick = Rules.Stick(anchor: CGPoint(x: 100, y: 100))
        #expect(stick.update(touch: CGPoint(x: 104, y: 103)) == .zero)
    }

    /// Direction follows the thumb in two dimensions, capped at full speed.
    @Test func stickPointsWhereTheThumbGoes() {
        var stick = Rules.Stick(anchor: CGPoint(x: 100, y: 100))
        let move = stick.update(touch: CGPoint(x: 100 - 300, y: 100))
        #expect(abs(move.dx + 1) < 0.001 && abs(move.dy) < 0.001)
        let half = stick.update(touch: CGPoint(x: stick.anchor.x, y: stick.anchor.y + 27))
        #expect(half.dy > 0 && half.dy < 1)
    }

    /// Past full throw the center follows the thumb, so reversing responds at
    /// once instead of after the thumb travels back past the start point.
    @Test func stickCenterFollowsAFarThumb() {
        var stick = Rules.Stick(anchor: CGPoint(x: 100, y: 100))
        _ = stick.update(touch: CGPoint(x: 400, y: 100))
        #expect(abs(stick.anchor.x - (400 - RelativeSteering.fullThrow)) < 0.001)
        let back = stick.update(touch: CGPoint(x: 400 - RelativeSteering.fullThrow - 30, y: 100))
        #expect(back.dx < 0)
    }

    @Test func digitalStickIsAlwaysFullSpeed() {
        var stick = Rules.Stick(anchor: .zero, isDigital: true)
        let move = stick.update(touch: CGPoint(x: 0, y: -10))
        #expect(abs(move.dy + 1) < 0.001)
    }

    /// Each weapon level must be a real upgrade, never a sidegrade.
    @Test func weaponLevelsOnlyGetStronger() {
        for level in 2...Rules.maxLevel {
            #expect(Rules.marbleInterval(level: level) < Rules.marbleInterval(level: level - 1))
            #expect(Rules.marbleCount(level: level) >= Rules.marbleCount(level: level - 1))
            #expect(Rules.topCount(level: level) > Rules.topCount(level: level - 1))
            #expect(Rules.swatterReach(level: level) > Rules.swatterReach(level: level - 1))
            #expect(Rules.swatterInterval(level: level) < Rules.swatterInterval(level: level - 1))
        }
        #expect(Rules.speed(sneakers: 1) > Rules.speed(sneakers: 0))
    }

    /// The opening picks are marbles, sneakers and the bun only (the user:
    /// "not too many kinds of upgrades at first"); tops and the swatter
    /// join later, and once open they stay on offer.
    @Test func upgradeKindsUnlockOverTime() {
        var rng = SeededRandom(seed: 3)
        var early = Set<Rules.Upgrade>()
        for _ in 0..<50 {
            early.formUnion(Rules.offers(levels: [.marbles: 1], sneakers: 0, elapsed: 30, using: &rng))
        }
        #expect(early == [.weapon(.marbles), .sneakers, .bun])
        #expect(Rules.weapons(elapsed: Rules.topsFrom) == [.marbles, .tops])
        #expect(Rules.weapons(elapsed: Rules.swatterFrom) == Rules.Weapon.allCases)
        #expect(Rules.weapons(elapsed: 3600) == Rules.Weapon.allCases)
    }

    /// Forty levels (five seconds each, 3 min 20 s) are the novice zone:
    /// slow bugs, a calm spawn rate, every ant and mosquito still a one-marble
    /// kill, no beetles yet and only the odd mosquito.
    @Test func theFirstFortyLevelsStayANovicesGame() {
        let fortieth = Double(40 - 1) * Rules.secondsPerLevel
        #expect(Rules.level(elapsed: fortieth) == 40)
        for second in stride(from: 0.0, through: fortieth, by: 1) {
            #expect(Rules.paceScale(elapsed: second) <= 0.66)
            #expect(Rules.spawnInterval(elapsed: second) >= 1.6)
            #expect(Rules.hpScale(elapsed: second) == 1)
        }
        let mix = stride(from: 0.0, to: 1.0, by: 0.01).map { Rules.bug(roll: $0, elapsed: fortieth) }
        #expect(!mix.contains(.beetle))
        #expect(mix.filter { $0 == .mosquito }.count <= 5)
        // And easier than the old opening: ants at 55 pt/s, a bug every 1.5 s.
        #expect(Rules.Bug.ant.speed * Rules.paceScale(elapsed: 0) < 55)
        #expect(Rules.spawnInterval(elapsed: 0) > 1.5)
    }

    /// Past level 200 (about 17 minutes) the swarm thickens in steps: flat
    /// for 25 levels, then a jump.
    @Test func pastLevelTwoHundredTheSwarmThickensInSteps() {
        func seconds(_ level: Int) -> Double { Double(level - 1) * Rules.secondsPerLevel }
        #expect(Rules.spawnInterval(elapsed: seconds(201)) == Rules.spawnInterval(elapsed: seconds(224)))
        #expect(Rules.spawnInterval(elapsed: seconds(225)) < Rules.spawnInterval(elapsed: seconds(224)))
        #expect(Rules.paceScale(elapsed: seconds(225)) > Rules.paceScale(elapsed: seconds(224)))
        #expect(Rules.bug(roll: 0, elapsed: seconds(400)) == .beetle)
        #expect(Rules.bug(roll: 0.3, elapsed: seconds(400)) == .mosquito)
        #expect(Rules.bug(roll: 0.99, elapsed: seconds(400)) == .ant)
    }

    /// Bugs must enter from off screen on every side: one popping in next
    /// to the kid would be an unfair hit.
    @Test func bugsEnterFromJustOffScreenAllAround() {
        let size = CGSize(width: 400, height: 800)
        var sides = Set<String>()
        for roll in stride(from: 0.0, to: 1.0, by: 0.01) {
            let point = Rules.edgePoint(roll: roll, size: size, margin: 30)
            #expect(point.x >= -30 && point.x <= 430 && point.y >= -30 && point.y <= 830)
            #expect(point.x < 0 || point.x > 400 || point.y < 0 || point.y > 800)
            if point.x == -30 { sides.insert("left") }
            if point.x == 430 { sides.insert("right") }
            if point.y == -30 { sides.insert("bottom") }
            if point.y == 830 { sides.insert("top") }
        }
        #expect(sides == ["left", "right", "bottom", "top"])
    }

    /// Pressure and the level curve only rise; spawning keeps a floor, and
    /// past the curve's end the bugs keep hardening so a run always ends.
    @Test func pressureAndLevelCurveRise() {
        for second in stride(from: 1.0, through: 3000, by: 1) {
            #expect(Rules.spawnInterval(elapsed: second) <= Rules.spawnInterval(elapsed: second - 1))
            #expect(Rules.spawnInterval(elapsed: second) >= 0.2 - 1e-9)
            #expect(Rules.hpScale(elapsed: second) >= Rules.hpScale(elapsed: second - 1))
            #expect(Rules.paceScale(elapsed: second) >= Rules.paceScale(elapsed: second - 1))
        }
        #expect(Rules.hpScale(elapsed: 3000) > Rules.hpScale(elapsed: 2000))
        for level in 2...30 {
            #expect(Rules.xpToNext(level: level) > Rules.xpToNext(level: level - 1))
        }
    }
}
