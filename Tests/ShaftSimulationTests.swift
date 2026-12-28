import CoreGraphics
import Testing
@testable import SmallGame

/// A headless copy of `ShaftScene.update` (scroll, spawning, belts, springs,
/// crumbling, spikes, the ceiling) played by a bot that steps off toward the
/// nearest platform below without spikes, with a human's reaction and aim.
/// It exists to prove the bigger hero left the difficulty where it was: the
/// same seeds go about as deep with the old 26 x 34 hero on 88 pt platforms
/// and the 90 pt ceiling as with the shipped sizes.
struct ShaftSimulationTests {
    struct Geometry {
        var player: CGSize
        var platform: CGSize
        var ceilingLine: Double
    }

    static let original = Geometry(player: CGSize(width: 26, height: 34), platform: CGSize(width: 88, height: 16),
                                   ceilingLine: 90)
    static let shipped = Geometry(player: ShaftRules.playerSize, platform: ShaftRules.platformSize,
                                  ceilingLine: ShaftRules.ceilingLine)

    struct Platform {
        var x: Double
        var y: Double
        let kind: PlatformKind
        let index: Int
        let belt: Double
        var goneAt: Double = .infinity
    }

    struct Descent {
        static let width = 402.0
        static let height = 874.0
        static let dt = 1.0 / 60
        static let gap = 95.0
        let geometry: Geometry
        let playerWidth: Double
        let top: Double
        let span: Double
        var generator: ShaftRules.PlatformGenerator
        var bot: SeededRandom
        var platforms: [Platform] = []
        var spawned = 0
        var feet: Double
        var px = width / 2
        var vy = 0.0
        var current: Int? = 0
        var hp = ShaftRules.maxHP
        var depth = 0
        var time = 0.0
        var lastHurt = -1.0
        var leaveAt = 0.3
        var target: Int?
        var aim = 0.0

        init(seed: UInt64, geometry: Geometry) {
            self.geometry = geometry
            playerWidth = Double(geometry.player.width)
            top = Double(geometry.platform.height) / 2
            span = (Double(geometry.platform.width) + playerWidth) / 2
            feet = Self.height * 0.62 + top
            generator = ShaftRules.PlatformGenerator(seed: seed)
            bot = SeededRandom(seed: seed &* 31 &+ 7)
            make(.normal, 0.5, Self.height * 0.62)
            var y = Self.height * 0.62 - Self.gap
            while y > -16 {
                let next = generator.next(depth: spawned)
                make(next.kind, next.xRatio, y)
                y -= Self.gap
            }
        }

        mutating func gauss() -> Double { (0..<4).map { _ in bot.unit() }.reduce(0, +) / 2 - 1 }

        mutating func make(_ kind: PlatformKind, _ ratio: Double, _ y: Double) {
            let belt = kind == .conveyor ? (bot.unit() < 0.5 ? 1.0 : -1.0) : 0
            platforms.append(Platform(x: Self.width * ratio, y: y, kind: kind, index: spawned, belt: belt))
            spawned += 1
        }

        /// Whether a fall onto `platform` leaves time to steer over it.
        func reachable(_ platform: Platform) -> Bool {
            let drop = max(0, feet - platform.y - top)
            return abs(platform.x - px) - span <= 240 * (2 * drop / 1400).squareRoot() + 10
        }

        /// The highest platform below it can reach; spikes last, and no
        /// spring high up that would throw it into the ceiling.
        func best() -> Int? {
            let below = platforms.filter { $0.y + top < feet - 1 && $0.y > -10 }
            let rank = { (platform: Platform) -> Double in
                let springsUp = platform.kind == .spring && platform.y > Self.height * 0.4
                return (reachable(platform) ? 0 : 2000) + (platform.kind == .spike ? 1000 : 0)
                    + (springsUp ? 500 : 0) - platform.y
            }
            return below.min { rank($0) < rank($1) }?.index
        }

        /// The bot: after a reaction, and once its platform has carried it up
        /// to the middle, walk off toward the highest platform below it can
        /// reach, avoiding spikes.
        mutating func think() -> Double {
            guard time >= leaveAt else { return 0 }
            // Ride a platform up to the middle of the screen before stepping
            // down, except snow, which is about to crumble.
            if let standing = current, let here = platforms.first(where: { $0.index == standing }),
               here.kind != .fragile, feet < Self.height * 0.5 {
                return 0
            }
            if let goal = platforms.first(where: { $0.index == target }), goal.y + top > feet + 1 {
                target = nil
            }
            if target == nil || !platforms.contains(where: { $0.index == target }) {
                target = best()
                aim = 10 * gauss()
            }
            guard let goal = platforms.first(where: { $0.index == target }) else { return 0 }
            var goalX = goal.x + aim
            if let standing = current, let here = platforms.first(where: { $0.index == standing }),
               abs(goalX - here.x) < span {
                // Step off the edge nearer the goal, or the other one if the
                // wall is in the way.
                var side: Double = goalX >= here.x ? 1 : -1
                let edge = here.x + side * (span + 10)
                if edge < playerWidth / 2 || edge > Self.width - playerWidth / 2 { side = -side }
                goalX = here.x + side * (span + 10)
            }
            return abs(goalX - px) > 6 ? (goalX > px ? 1 : -1) : 0
        }

        /// Lands like `ShaftScene.land`; false when spikes end the run.
        mutating func land(_ landing: Platform) -> Bool {
            feet = landing.y + top
            vy = 0
            hp = ShaftRules.hpAfterLanding(hp, on: landing.kind)
            depth = max(depth, landing.index)
            target = nil
            leaveAt = time + 0.15 + 0.05 * abs(gauss())
            switch landing.kind {
            case .spring:
                vy = 780
                return true
            case .spike where hp <= 0:
                return false
            case .fragile:
                if let index = platforms.firstIndex(where: { $0.index == landing.index }) {
                    platforms[index].goneAt = time + 0.45
                }
            default:
                break
            }
            current = landing.index
            return true
        }

        mutating func fallOrLand(rise: Double) -> Bool {
            if let standing = current, let here = platforms.first(where: { $0.index == standing }),
               abs(px - here.x) <= span {
                feet = here.y + top
                return true
            }
            current = nil
            let before = feet
            vy = max(vy - 1400 * Self.dt, -900)
            feet += vy * Self.dt
            guard vy < 0, let landing = platforms.first(where: {
                before >= $0.y + top - rise && feet <= $0.y + top && abs(px - $0.x) < span
            }) else { return true }
            return land(landing)
        }

        /// One frame in `ShaftScene.update`'s order; false once the run ends.
        mutating func step() -> Bool {
            time += Self.dt
            platforms.removeAll { time >= $0.goneAt }
            let speed = 85 * ShaftRules.scrollMultiplier(depth: depth)
            for index in platforms.indices { platforms[index].y += speed * Self.dt }
            if let lowest = platforms.map(\.y).min(), lowest > -16 + Self.gap {
                let next = generator.next(depth: spawned)
                make(next.kind, next.xRatio, lowest - Self.gap)
            }
            platforms.removeAll { $0.y > Self.height - ShaftRules.platformCeiling }
            if let standing = current, !platforms.contains(where: { $0.index == standing }) { current = nil }
            var dx = think() * 240 * Self.dt
            if let standing = current, let here = platforms.first(where: { $0.index == standing }),
               here.kind == .conveyor {
                dx += here.belt * 95 * Self.dt
            }
            px = min(max(px + dx, playerWidth / 2), Self.width - playerWidth / 2)
            guard fallOrLand(rise: speed * Self.dt) else { return false }
            let head = feet + Double(geometry.player.height)
            if head >= Self.height - geometry.ceilingLine, time - lastHurt > 0.8 {
                lastHurt = time
                hp = max(0, hp - ShaftRules.ceilingDamage)
                current = nil
                vy = -350
                if hp <= 0 { return false }
            }
            return feet >= -ShaftRules.fallMargin
        }
    }

    /// Floors descended before dying, capped at `maxFloor` or 20 minutes.
    static func descend(seed: UInt64, geometry: Geometry, maxFloor: Int = 500) -> Int {
        var run = Descent(seed: seed, geometry: geometry)
        while run.time < 1200, run.depth < maxFloor, run.step() {}
        return run.depth
    }

    static func floors(_ geometry: Geometry) -> [Int] {
        (1...40).map { descend(seed: UInt64($0) &* 7919, geometry: geometry) }
    }

    /// Wave 6 (user, 2026-12-27): the hero and its hitbox grow, the spacing
    /// is retuned, and difficulty stays put. Mean and median floors over 40
    /// seeds must stay within 10% of the original sizes'.
    @Test func biggerHeroGoesAsDeepAsTheOriginal() {
        let before = Self.floors(Self.original)
        let after = Self.floors(Self.shipped)
        let mean = { (runs: [Int]) in Double(runs.reduce(0, +)) / Double(runs.count) }
        let median = { (runs: [Int]) in Double(runs.sorted()[runs.count / 2]) }
        print("shaft sim floors before mean \(mean(before)) median \(median(before)) \(before.sorted())")
        print("shaft sim floors after  mean \(mean(after)) median \(median(after)) \(after.sorted())")
        #expect(abs(mean(after) - mean(before)) <= 0.1 * mean(before))
        #expect(abs(median(after) - median(before)) <= 0.1 * median(before) + 2)
    }
}
