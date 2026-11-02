import CoreGraphics
import Testing
@testable import SmallGame

struct RaidRulesTests {
    private typealias Rules = RaidRules
    private let screen = CGSize(width: 402, height: 874)

    /// Every power-up of your own color must be a real upgrade, on every gun.
    @Test func eachPowerLevelHitsHarder() {
        for gun in Rules.Gun.allCases {
            for power in 2...Rules.maxPower {
                #expect(Rules.dps(gun, power: power) > Rules.dps(gun, power: power - 1))
            }
        }
        for power in 2...Rules.maxPower {
            #expect(Rules.spreadAngles(power: power).count >= Rules.spreadAngles(power: power - 1).count)
            #expect(Rules.jetWidth(power: power) > Rules.jetWidth(power: power - 1))
        }
    }

    /// A lopsided fan would make the gun pull to one side; one pellet always
    /// flies dead ahead.
    @Test func pelletFanIsCentered() {
        for power in 1...Rules.maxPower {
            let angles = Rules.spreadAngles(power: power)
            #expect(abs(angles.reduce(0, +)) < 0.0001)
            #expect(angles.contains { abs($0) < 0.0001 })
        }
    }

    /// Catching your own color powers up to the cap, then pays points instead.
    @Test func ownColorPowersUpThenPays() {
        var loadout = Rules.Loadout()
        for level in 2...Rules.maxPower {
            #expect(loadout.collect(.spread) == .poweredUp)
            #expect(loadout.power == level)
        }
        #expect(loadout.collect(.spread) == .fullPower)
        #expect(loadout.power == Rules.maxPower)
    }

    /// Switching guns must never cost power, or players would dodge every
    /// power-up that isn't their color.
    @Test func otherColorSwitchesGunAndKeepsPower() {
        var loadout = Rules.Loadout()
        _ = loadout.collect(.spread)
        #expect(loadout.collect(.jet) == .switched)
        #expect(loadout.gun == .jet)
        #expect(loadout.power == 2)
    }

    @Test func losingAPlaneCostsOneLevelButNeverTheGun() {
        var loadout = Rules.Loadout()
        _ = loadout.collect(.homing)
        _ = loadout.collect(.homing)
        loadout.loseLevel()
        #expect(loadout.gun == .homing)
        #expect(loadout.power == 1)
        loadout.loseLevel()
        #expect(loadout.power == 1)
    }

    /// A drifting power-up shows every color within one cycle, so waiting for
    /// the color you want always pays off.
    @Test func powerUpCyclesThroughEveryColor() {
        #expect(Rules.itemColor(age: 0) == .spread)
        let shown = stride(from: 0.0, to: Rules.itemColorPeriod * 3, by: 0.1).map { Rules.itemColor(age: $0) }
        #expect(Set(shown) == Set(Rules.Gun.allCases))
        #expect(Rules.itemColor(age: Rules.itemColorPeriod * 3) == .spread)
    }

    /// Quick kills pay up to double, decaying to the plain value and never below.
    @Test func flashShotRewardsQuickKills() {
        #expect(Rules.flashMultiplier(onScreenFor: 0) == 2)
        #expect(Rules.flashMultiplier(onScreenFor: 0.5) == 2)
        #expect(Rules.flashMultiplier(onScreenFor: 10) == 1)
        for tenth in 1...40 {
            let seconds = Double(tenth) / 10
            #expect(Rules.flashMultiplier(onScreenFor: seconds) <= Rules.flashMultiplier(onScreenFor: seconds - 0.1))
        }
        #expect(Rules.points(300, multiplier: 1.83) == 550)
    }

    /// Toys must enter from off screen: one appearing on top of the plane is
    /// an unfair hit.
    @Test func everyWaveEntersFromOffScreen() {
        let view = CGRect(origin: .zero, size: screen).insetBy(dx: -20, dy: -20)
        for wave in Rules.Wave.allCases {
            for roll in stride(from: 0.0, to: 1.0, by: 0.05) {
                let launches = Rules.formation(wave, roll: roll, width: screen.width)
                #expect(!launches.isEmpty)
                for launch in launches {
                    #expect(!view.contains(Rules.position(on: launch.path, at: 0, in: screen)))
                    #expect(launch.delay >= 0)
                }
            }
        }
    }

    /// Every path crosses the screen and ends off it, so no toy lingers
    /// forever and a squad can tell an escape from a kill.
    @Test func everyPathCrossesTheScreenAndLeaves() {
        let view = CGRect(origin: .zero, size: screen)
        let paths: [Rules.Path] = [.weave(x: 200), .dive(x: 100), .swoop(fromLeft: true),
                                   .swoop(fromLeft: false), .perch(x: 300), .float(x: 150)]
        for path in paths {
            let time = Rules.flightTime(path, in: screen)
            #expect(view.contains(Rules.position(on: path, at: time / 2, in: screen)))
            #expect(!view.contains(Rules.position(on: path, at: time, in: screen)))
        }
    }

    /// Kites shoot only while perched: high up and in full view, never from
    /// off screen or down by the plane.
    @Test func kitesPerchInViewHighUp() {
        let path = Rules.Path.perch(x: 200)
        var perched = 0
        for tenth in 0..<Int(Rules.flightTime(path, in: screen) * 10) {
            let time = Double(tenth) / 10
            guard Rules.isPerched(path, at: time, in: screen) else { continue }
            perched += 1
            let point = Rules.position(on: path, at: time, in: screen)
            #expect(CGRect(origin: .zero, size: screen).contains(point))
            #expect(point.y > screen.height / 2)
        }
        #expect(perched > 0)
    }

    /// The first ten seconds of a run are copters only; cranes and then
    /// kites join after, and from then on every wave can be any of them.
    @Test func waveMixOpensWithCopters() {
        for roll in stride(from: 0.0, to: 1.0, by: 0.05) {
            let wave = Rules.wave(roll: roll, level: Rules.level(at: 9))
            #expect(wave == .copterLine || wave == .copterVee)
        }
        #expect(Rules.wave(roll: 0, level: Rules.level(at: 25)) == .kite)
        #expect(Rules.wave(roll: 0.2, level: Rules.level(at: 70)) == .cranes)
    }

    /// No level is easier than the one before it, but bullets stay
    /// dodgeable, waves keep a floor, and every fan keeps a bullet aimed
    /// straight at the plane.
    @Test func levelsGetHarderWithinLimits() {
        for level in 2...600 {
            #expect(Rules.hpScale(level: level) >= Rules.hpScale(level: level - 1))
            #expect(Rules.bulletSpeed(level: level) >= Rules.bulletSpeed(level: level - 1))
            #expect(Rules.bulletSpeed(level: level) <= 270)
            #expect(Rules.ringCount(level: level) >= Rules.ringCount(level: level - 1))
            #expect(Rules.kiteShots(level: level) >= Rules.kiteShots(level: level - 1))
            #expect(Rules.craneShots(level: level) >= Rules.craneShots(level: level - 1))
            #expect(Rules.kiteShots(level: level) % 2 == 1 && Rules.craneShots(level: level) % 2 == 1)
            #expect(Rules.copterFireChance(level: level) >= Rules.copterFireChance(level: level - 1))
            #expect(Rules.waveInterval(level: level) <= Rules.waveInterval(level: level - 1))
            #expect(Rules.waveInterval(level: level) >= 1)
            #expect(Rules.kiteInterval(level: level) <= Rules.kiteInterval(level: level - 1))
        }
        #expect(Rules.hpScale(level: 400) > 4 * Rules.hpScale(level: 1))
    }

    /// The user's rule: anyone gets through the first 40 levels (200 s, the
    /// first couple of blimps). At level 40 the fire is still gentler than
    /// the old opening — slower bullets and waves, single shots from kites
    /// and cranes, a thinner ring, copters all but silent — and toys are
    /// softer than the old second loop, which began a minute in.
    @Test func levelFortyIsGentlerThanTheOldOpening() {
        #expect(Rules.bulletSpeed(level: 40) < 160)
        #expect(Rules.waveInterval(level: 40) > 3.2)
        #expect(Rules.hpScale(level: 1) < 1)
        #expect(Rules.hpScale(level: 40) < 1.5)
        #expect(Rules.kiteShots(level: 40) == 1)
        #expect(Rules.craneShots(level: 40) == 1)
        #expect(Rules.ringCount(level: 40) < 14)
        #expect(Rules.copterFireChance(level: 40) <= 0.1)
    }

    /// Past level 200 the fire thickens in steps: unchanged for 25 levels,
    /// then everything at once.
    @Test func pastTwoHundredItClimbsInSteps() {
        #expect(Rules.bulletSpeed(level: 201) == Rules.bulletSpeed(level: 224))
        #expect(Rules.hpScale(level: 201) == Rules.hpScale(level: 224))
        #expect(Rules.bulletSpeed(level: 225) > Rules.bulletSpeed(level: 224))
        #expect(Rules.hpScale(level: 225) > Rules.hpScale(level: 224))
        #expect(Rules.waveInterval(level: 225) < Rules.waveInterval(level: 224))
    }

    /// A bullet from point-blank can't be dodged, so toys near or below the
    /// plane hold fire.
    @Test func noPointBlankShots() {
        let plane = CGPoint(x: 200, y: 140)
        #expect(!Rules.mayFire(from: CGPoint(x: 200, y: 220), at: plane))
        #expect(!Rules.mayFire(from: CGPoint(x: 200, y: 100), at: plane))
        #expect(Rules.mayFire(from: CGPoint(x: 200, y: 600), at: plane))
    }

    /// Darts turn the short way round; otherwise one chasing a toy just across
    /// the ±180° line would swing the long way and miss.
    @Test func dartsTurnTheShortWayRound() {
        let heading = CGFloat.pi * 0.95
        #expect(Rules.steer(heading, toward: -.pi * 0.95, limit: 0.05) > heading)
        #expect(abs(Rules.steer(0, toward: 0.01, limit: 1) - 0.01) < 0.0001)
    }

    /// Aimed fans center on the plane; rings leave no lane wider than another.
    @Test func bulletPatternsAreEven() {
        let fan = Rules.fan(toward: 1, count: 5, step: 0.2)
        #expect(abs(fan[2] - 1) < 0.0001)
        #expect(abs(fan[0] + fan[4] - 2) < 0.0001)
        let ring = Rules.ring(count: 8, offset: 0.3)
        for (first, second) in zip(ring, ring.dropFirst()) {
            #expect(abs(second - first - .pi / 4) < 0.0001)
        }
    }

    /// Power-ups must come early and often, or the three guns go unseen: the
    /// first balloon arrives within seconds, several follow each loop, and
    /// each enters from off screen, never at the edge where it's hard to reach.
    @Test func balloonsBringPowerUpsEarlyAndOften() {
        #expect(Rules.carrierFirst <= 5)
        let perLoop = Int(((Rules.loopLength - Rules.carrierFirst) / Rules.carrierGap).rounded(.up))
        #expect(perLoop >= 3)
        let view = CGRect(origin: .zero, size: screen).insetBy(dx: -20, dy: -20)
        for roll in [0.0, 0.5, 0.999] {
            let launch = Rules.carrier(roll: roll, width: screen.width)
            #expect(launch.toy == .balloon)
            #expect(!view.contains(Rules.position(on: launch.path, at: 0, in: screen)))
            let start = Rules.position(on: launch.path, at: 0, in: screen)
            #expect(start.x > screen.width * 0.1 && start.x < screen.width * 0.9)
        }
    }

    @Test func everyFourthKiteDropsABomb() {
        let drops = (1...8).map { Rules.kiteDrop(kitesDowned: $0) }
        #expect(drops == [.power, .power, .power, .bomb, .power, .power, .power, .bomb])
    }
}
