import CoreGraphics

/// Pure rules for "Toy Dogfight", a Raiden III-style vertical shooter: the
/// three guns and their power levels, the color-cycling power-up, flash-kill
/// scoring, the toy roster with its waves and flight paths, the difficulty
/// by level, and the blimp boss's bullet geometry. Positions are points in
/// a portrait scene; toys come down the screen at the plane.
enum RaidRules {
    static let lives = 3
    static let startBombs = 3
    /// Raiden III's cap.
    static let maxBombs = 7
    static let maxPower = 5
    /// The wreck stays on screen this long before the next plane flies in.
    static let respawnDelay: Double = 1
    /// Immunity after a respawn: long enough to fly clear of whatever hit.
    static let respawnGrace: Double = 2.5
    /// Immunity after a hit the Unbreakable Plane shrugs off.
    static let shrugGrace: Double = 0.6
    /// How long a bomb keeps erasing bullets and the plane stays immune.
    static let bombDuration: Double = 2
    static let bombDamage: Double = 30
    /// Seconds of waves before each blimp.
    static let loopLength: Double = 60
    /// From the warning banner to the blimp flying in.
    static let bossWarning: Double = 3
    /// A power-up shows each gun's color this long before moving on.
    static let itemColorPeriod: Double = 1.5
    static let coinScore = 500
    /// A power-up of your own color at full power pays points instead.
    static let fullPowerScore = 1000

    enum Gun: CaseIterable {
        /// Red: a fan of BB pellets.
        case spread
        /// Blue: a water jet straight ahead, through everything in its column.
        case jet
        /// Green: paper darts that home in on the nearest toy.
        case homing
    }

    enum Item {
        case power, bomb, coin
    }

    /// The plane's gun and its power. Raiden's crystal rule: catching the
    /// color you carry powers it up; any other color swaps guns and keeps the
    /// level, so a swap is never a step back.
    struct Loadout: Equatable {
        private(set) var gun = Gun.spread
        private(set) var power = 1

        enum Catch {
            case poweredUp, switched, fullPower
        }

        mutating func collect(_ color: Gun) -> Catch {
            guard color == gun else {
                gun = color
                return .switched
            }
            guard power < maxPower else { return .fullPower }
            power += 1
            return .poweredUp
        }

        /// A lost plane costs one level, never the gun itself.
        mutating func loseLevel() {
            power = max(1, power - 1)
        }
    }

    /// The color a power-up shows `age` seconds after it dropped.
    static func itemColor(age: Double) -> Gun {
        let guns = Gun.allCases
        return guns[Int(max(0, age) / itemColorPeriod) % guns.count]
    }

    // MARK: - Guns by power (1...maxPower)

    static let pelletDamage: Double = 1
    static let pelletSpeed: CGFloat = 900

    /// Pellet headings off straight ahead, in radians: more pellets and a
    /// wider fan with power.
    static func spreadAngles(power: Int) -> [CGFloat] {
        let ways = [3, 5, 5, 7, 7][slot(power)]
        let half = CGFloat(9 + 3 * slot(power)) * .pi / 180
        return (0..<ways).map { -half + 2 * half * CGFloat($0) / CGFloat(ways - 1) }
    }

    static func spreadInterval(power: Int) -> Double {
        [0.15, 0.15, 0.13, 0.13, 0.11][slot(power)]
    }

    static func jetWidth(power: Int) -> CGFloat {
        14 + 6 * CGFloat(slot(power))
    }

    static func jetDPS(power: Int) -> Double {
        30 + 8 * Double(slot(power))
    }

    static let dartDamage: Double = 3
    static let dartSpeed: CGFloat = 520
    /// Radians per second a dart can turn toward its mark.
    static let dartTurn: CGFloat = 7
    static let dartLife: Double = 2.5

    static func dartCount(power: Int) -> Int {
        [2, 2, 3, 4, 4][slot(power)]
    }

    static func dartInterval(power: Int) -> Double {
        [0.32, 0.26, 0.26, 0.26, 0.2][slot(power)]
    }

    /// Damage per second if every shot lands — what holds each level to a
    /// real upgrade. The guns trade reach for focus, not raw strength.
    static func dps(_ gun: Gun, power: Int) -> Double {
        switch gun {
        case .spread: Double(spreadAngles(power: power).count) * pelletDamage / spreadInterval(power: power)
        case .jet: jetDPS(power: power)
        case .homing: Double(dartCount(power: power)) * dartDamage / dartInterval(power: power)
        }
    }

    /// Turns `heading` toward `target` by at most `limit`, the short way round.
    static func steer(_ heading: CGFloat, toward target: CGFloat, limit: CGFloat) -> CGFloat {
        let turn = (target - heading).remainder(dividingBy: 2 * .pi)
        return heading + min(limit, max(-limit, turn))
    }

    private static func slot(_ power: Int) -> Int {
        min(max(power, 1), maxPower) - 1
    }

    // MARK: - Scoring

    /// Raiden III's flash shot: a toy downed within half a second of showing
    /// up is worth double, falling to its plain value by two and a half.
    static func flashMultiplier(onScreenFor seconds: Double) -> Double {
        min(2, max(1, 2 - (seconds - 0.5) / 2))
    }

    /// Points rounded to tens, the way arcade scores read.
    static func points(_ base: Int, multiplier: Double) -> Int {
        Int((Double(base) * multiplier / 10).rounded()) * 10
    }

    // MARK: - Toys

    enum Toy: CaseIterable {
        case copter, crane, kite
        /// Raiden's item carrier: never shoots, pops to drop a power-up.
        case balloon
        /// The boss: one per loop, never part of a wave.
        case blimp

        var hp: Double {
            switch self {
            case .copter, .balloon: 2
            case .crane: 8
            case .kite: 40
            case .blimp: 900
            }
        }

        var score: Int {
            switch self {
            case .copter, .balloon: 100
            case .crane: 300
            case .kite: 1000
            case .blimp: 20000
            }
        }
    }

    /// Balloons bring the power-ups on a fixed beat, the first a few seconds
    /// into every loop: left to kites alone, the first power-up came half a
    /// minute in, and the three guns went unseen.
    static let carrierFirst: Double = 4
    static let carrierGap: Double = 15

    /// A balloon in a lane picked by `roll` (0..<1).
    static func carrier(roll: Double, width: CGFloat) -> Launch {
        Launch(toy: .balloon, path: .float(x: width * CGFloat(0.2 + 0.6 * roll)), delay: 0)
    }

    /// Kites carry the loot: every fourth one a bomb, the rest a power-up.
    static func kiteDrop(kitesDowned: Int) -> Item {
        kitesDowned % 4 == 0 ? .bomb : .power
    }

    enum Wave: CaseIterable {
        case copterLine, copterVee, cranes, kite
    }

    /// One toy of a wave: what it is, how it flies, and when it sets off.
    struct Launch: Equatable {
        let toy: Toy
        let path: Path
        let delay: Double
    }

    /// The run has no levels, so five seconds of it, boss fights included,
    /// count as one on the shared `DifficultyCurve`: the first 40 cover the
    /// first two blimps or so, the stepped climb starts about 17 minutes in.
    /// Loops still pace the run (a blimp every minute); they no longer set
    /// how hard it is, which used to jump at every new loop.
    static let secondsPerLevel: Double = 5

    static func level(at seconds: Double) -> Int {
        1 + Int(max(0, seconds) / secondsPerLevel)
    }

    /// Seconds between waves: slower than the old 3.2 s opening, the old
    /// floor of 1 s at the top.
    static func waveInterval(level: Int) -> Double {
        DifficultyCurve.value(at: level, from: 3.6, to: 1)
    }

    /// Which wave to send for a uniform roll in [0, 1): copters only for the
    /// first 10 s of a run, cranes from then, kites from 25 s, both a growing
    /// share as the levels go by.
    static func wave(roll: Double, level: Int) -> Wave {
        let kite = level <= 5 ? 0 : DifficultyCurve.value(at: level, from: 0.1, to: 0.3)
        let cranes = level <= 2 ? 0 : DifficultyCurve.value(at: level, from: 0.25, to: 0.4)
        if roll < kite { return .kite }
        if roll < kite + cranes { return .cranes }
        return roll < (1 + kite + cranes) / 2 ? .copterLine : .copterVee
    }

    /// The toys a wave sends. `roll` (0..<1) picks the lane or the side.
    static func formation(_ wave: Wave, roll: Double, width: CGFloat) -> [Launch] {
        let lane = width * CGFloat(0.25 + 0.5 * roll)
        switch wave {
        case .copterLine:
            return (0..<5).map { Launch(toy: .copter, path: .weave(x: lane), delay: 0.32 * Double($0)) }
        case .copterVee:
            // The leader sets off first, each pair behind it a beat later.
            return [0, -1, 1, -2, 2].map { slot in
                Launch(toy: .copter, path: .dive(x: lane + 36 * CGFloat(slot)), delay: 0.18 * Double(abs(slot)))
            }
        case .cranes:
            return (0..<3).map { Launch(toy: .crane, path: .swoop(fromLeft: roll < 0.5), delay: 0.4 * Double($0)) }
        case .kite:
            return [Launch(toy: .kite, path: .perch(x: lane), delay: 0)]
        }
    }

    // MARK: - Flight paths

    enum Path: Equatable {
        /// Down the screen weaving side to side: copters in a line.
        case weave(x: CGFloat)
        /// Straight down and fast: copters in a V.
        case dive(x: CGFloat)
        /// In at one top corner, dipping across the screen and out the other.
        case swoop(fromLeft: Bool)
        /// Down to a perch high on the screen, a long linger, then drifting off.
        case perch(x: CGFloat)
        /// Slowly down, bobbing side to side: balloons, easy to catch under.
        case float(x: CGFloat)
    }

    static let swoopTime: Double = 3.6
    static let perchTime: Double = 8
    /// Above the top edge, where every path but the swoop starts.
    private static let entryMargin: CGFloat = 50
    private static let perchHeight: CGFloat = 0.72
    private static let perchDescent: CGFloat = 80
    private static let perchLeave: CGFloat = 60

    /// Where `path` has a toy `t` seconds after it set off. Every path starts
    /// off screen, so nothing pops in on top of the plane.
    static func position(on path: Path, at t: Double, in size: CGSize) -> CGPoint {
        let t = CGFloat(t)
        let entry = size.height + entryMargin
        switch path {
        case let .weave(x):
            return CGPoint(x: x + 44 * sin(2.4 * t), y: entry - 120 * t)
        case let .dive(x):
            return CGPoint(x: x, y: entry - 200 * t)
        case let .swoop(fromLeft):
            let along = min(1, t / CGFloat(swoopTime))
            let rest = 1 - along
            let (start, end): (CGFloat, CGFloat) = fromLeft ? (-40, size.width + 40) : (size.width + 40, -40)
            // Quadratic Bézier from one side to the other, dipping to ~57% of
            // the height mid-screen.
            let x = rest * rest * start + 2 * along * rest * size.width / 2 + along * along * end
            let y = (rest * rest + along * along) * size.height * 0.88 + 2 * along * rest * size.height * 0.25
            return CGPoint(x: x, y: y)
        case let .perch(x):
            let perchY = size.height * perchHeight
            let arrive = CGFloat(perchArrival(in: size))
            if t < arrive { return CGPoint(x: x, y: entry - perchDescent * t) }
            let sway = x + 24 * sin(1.5 * (t - arrive))
            let leave = arrive + CGFloat(perchTime)
            return CGPoint(x: sway, y: t < leave ? perchY : perchY - perchLeave * (t - leave))
        case let .float(x):
            return CGPoint(x: x + 18 * sin(1.6 * t), y: entry - 60 * t)
        }
    }

    /// When a toy on `path` has flown off screen for good.
    static func flightTime(_ path: Path, in size: CGSize) -> Double {
        let entry = Double(size.height + entryMargin)
        switch path {
        case .weave: return (entry + 50) / 120
        case .dive: return (entry + 50) / 200
        case .swoop: return swoopTime
        case .perch:
            return perchArrival(in: size) + perchTime + Double(size.height * perchHeight + 50) / Double(perchLeave)
        case .float: return (entry + 50) / 60
        }
    }

    /// Path time a kite reaches its perch.
    static func perchArrival(in size: CGSize) -> Double {
        Double(size.height * (1 - perchHeight) + entryMargin) / Double(perchDescent)
    }

    /// Kites only shoot from their perch.
    static func isPerched(_ path: Path, at t: Double, in size: CGSize) -> Bool {
        guard case .perch = path else { return false }
        let arrive = perchArrival(in: size)
        return t >= arrive && t < arrive + perchTime
    }

    // MARK: - Enemy fire

    /// Toys hold fire when they're nearly on top of the plane, or below it:
    /// a bullet from point-blank can't be dodged.
    static func mayFire(from toy: CGPoint, at plane: CGPoint) -> Bool {
        toy.y - plane.y > 140
    }

    /// Hardly a copter shoots at first, up to the old 60%.
    static func copterFireChance(level: Int) -> Double {
        DifficultyCurve.value(at: level, from: 0, to: 0.6)
    }

    /// Fans stay odd, so one bullet always flies straight at the plane:
    /// 1, then 3, then 5 for cranes; 1 up to 9 for kites (the old first loop
    /// already fired 3).
    static func craneShots(level: Int) -> Int {
        1 + 2 * Int(DifficultyCurve.value(at: level, from: 0, to: 2).rounded())
    }

    static func kiteShots(level: Int) -> Int {
        1 + 2 * Int(DifficultyCurve.value(at: level, from: 0, to: 4).rounded())
    }

    static func kiteInterval(level: Int) -> Double {
        DifficultyCurve.value(at: level, from: 2, to: 0.9)
    }

    /// Toys harden with the levels, so a maxed gun still meets resistance:
    /// softer than before at first, five times as tough at the top (the old
    /// curve kept climbing a half every loop).
    static func hpScale(level: Int) -> Double {
        DifficultyCurve.value(at: level, from: 0.8, to: 5)
    }

    /// Slower than the old 160 at first; capped where bullets stay
    /// dodgeable on glass.
    static func bulletSpeed(level: Int) -> CGFloat {
        CGFloat(DifficultyCurve.value(at: level, from: 130, to: 270))
    }

    // MARK: - Blimp

    /// Seconds the blimp takes to settle at its station; it holds fire meanwhile.
    static let bossEntry: Double = 3
    static let bossVolleyGap: Double = 1.3
    static let spiralGap: Double = 0.1
    static let spiralTurn: CGFloat = 0.27

    /// Phase two — a turning spiral — once the blimp is down to half.
    static func bossEnraged(hpFraction: Double) -> Bool {
        hpFraction <= 0.5
    }

    static func ringCount(level: Int) -> Int {
        Int(DifficultyCurve.value(at: level, from: 10, to: 28).rounded())
    }

    static let fanStep: CGFloat = 0.22

    /// `count` bullet headings centered on `aim`, `step` apart.
    static func fan(toward aim: CGFloat, count: Int, step: CGFloat = fanStep) -> [CGFloat] {
        (0..<count).map { aim + (CGFloat($0) - CGFloat(count - 1) / 2) * step }
    }

    /// `count` bullet headings evenly around a full circle, turned by `offset`.
    static func ring(count: Int, offset: CGFloat) -> [CGFloat] {
        (0..<count).map { offset + 2 * .pi * CGFloat($0) / CGFloat(count) }
    }
}
