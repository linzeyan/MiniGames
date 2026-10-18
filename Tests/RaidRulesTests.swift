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

    /// The first ten seconds are copters only; kites and cranes join later,
    /// and later loops open with the full mix.
    @Test func waveMixOpensWithCopters() {
        for roll in stride(from: 0.0, to: 1.0, by: 0.05) {
            let wave = Rules.wave(roll: roll, loopTime: 9, loop: 1)
            #expect(wave == .copterLine || wave == .copterVee)
        }
        #expect(Rules.wave(roll: 0, loopTime: 50, loop: 1) == .kite)
        #expect(Rules.wave(roll: 0.5, loopTime: 0, loop: 3) == .cranes)
    }

    /// Each loop must be harder than the last, but bullets stay dodgeable and
    /// waves keep a floor.
    @Test func loopsGetHarderWithinLimits() {
        for loop in 2...10 {
            #expect(Rules.hpScale(loop: loop) > Rules.hpScale(loop: loop - 1))
            #expect(Rules.bulletSpeed(loop: loop) >= Rules.bulletSpeed(loop: loop - 1))
            #expect(Rules.bulletSpeed(loop: loop) <= 270)
            #expect(Rules.ringCount(loop: loop) >= Rules.ringCount(loop: loop - 1))
            #expect(Rules.kiteShots(loop: loop) >= Rules.kiteShots(loop: loop - 1))
            for second in stride(from: 0.0, through: Rules.loopLength, by: 5) {
                let interval = Rules.waveInterval(loopTime: second, loop: loop)
                #expect(interval <= Rules.waveInterval(loopTime: second, loop: loop - 1))
                #expect(interval >= 1)
            }
        }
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
