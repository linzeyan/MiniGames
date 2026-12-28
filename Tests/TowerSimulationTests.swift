import CoreGraphics
import Testing
@testable import SmallGame

/// A headless copy of `TowerScene.update` (platforms, auto-scroll, steering,
/// landing, camera, crumbling) played by a bot that charges for the next
/// platform with a human's error. It exists to prove the bigger hero left the
/// difficulty where it was: the same seeds climb about as high with the old
/// 26 x 34 hero on 92 pt platforms as with the shipped sizes.
struct TowerSimulationTests {
    struct Geometry {
        var player: CGSize
        var platform: CGSize
    }

    static let original = Geometry(player: CGSize(width: 26, height: 34), platform: CGSize(width: 92, height: 16))
    static let shipped = Geometry(player: TowerRules.playerSize, platform: TowerRules.platformSize)

    struct Platform {
        var x: Double
        var y: Double
        let kind: PlatformKind
        let index: Int
        var vx: Double
        var goneAt: Double = .infinity
    }

    struct Climb {
        static let width = 402.0
        static let height = 874.0
        static let dt = 1.0 / 60
        let playerWidth: Double
        let platformWidth: Double
        let top: Double
        var generator: TowerRules.PlatformGenerator
        var bot: SeededRandom
        var platforms = [Platform(x: width / 2, y: 60, kind: .normal, index: 0, vx: 0)]
        var groundWidth = width * 0.9
        var highestY = 60.0
        var lastX = width / 2
        var spawned = 1
        var feet: Double
        var px = width / 2
        var vy = 0.0
        var current: Int? = 0
        var floor = 0
        var time = 0.0
        var touchAt: Double?
        var holdFor = 0.0
        var waitUntil = 0.3
        var targetIndex = 1
        var aim = 0.0
        var steer = 0.0

        init(seed: UInt64, geometry: Geometry) {
            playerWidth = Double(geometry.player.width)
            platformWidth = Double(geometry.platform.width)
            top = Double(geometry.platform.height) / 2
            feet = 60 + top
            generator = TowerRules.PlatformGenerator(seed: seed)
            bot = SeededRandom(seed: seed &* 31 &+ 7)
            fill()
        }

        mutating func gauss() -> Double { (0..<4).map { _ in bot.unit() }.reduce(0, +) / 2 - 1 }

        mutating func fill() {
            while highestY < Self.height + 60 {
                let next = generator.next(floor: spawned, previousX: lastX, width: Self.width,
                                          platformWidth: platformWidth)
                let vx = next.kind == .conveyor ? (bot.unit() < 0.5 ? 70.0 : -70.0) : 0
                platforms.append(Platform(x: next.x, y: highestY + next.dy, kind: next.kind, index: spawned, vx: vx))
                spawned += 1
                highestY += next.dy
                lastX = next.x
            }
        }

        func span(_ platform: Platform) -> Double {
            ((platform.index == 0 ? groundWidth : platformWidth) + playerWidth) / 2
        }

        mutating func shift(_ dy: Double, player: Bool) {
            for index in platforms.indices { platforms[index].y += dy }
            highestY += dy
            if player { feet += dy }
        }

        /// The bot: on a platform, wait a reaction, charge for the next
        /// floor (short on snow), release; in the air, steer under it.
        mutating func think() {
            if let standing = current, let here = platforms.first(where: { $0.index == standing }) {
                steer = 0
                if touchAt == nil, time >= waitUntil {
                    let target = platforms.first { $0.index > standing } ?? here
                    targetIndex = target.index
                    let rise = max(0, target.y - here.y) + 24 + 10 * gauss()
                    let needed = (2 * TowerRules.gravity * rise).squareRoot()
                    let range = TowerRules.maxJumpVelocity - TowerRules.minJumpVelocity
                    var hold = (needed - TowerRules.minJumpVelocity) / range * TowerRules.fullChargeDuration
                    hold = max(0, hold * (1 + 0.08 * gauss()))
                    holdFor = here.kind == .fragile ? min(hold, 0.3) : hold
                    aim = 14 * gauss()
                    touchAt = time
                }
                if let start = touchAt, time - start >= holdFor {
                    vy = TowerRules.jumpVelocity(holdDuration: time - start)
                    current = nil
                    touchAt = nil
                }
            } else if let target = platforms.first(where: { $0.index == targetIndex }) {
                let flight = (vy + (vy * vy + 2 * TowerRules.gravity * max(0, feet - target.y)).squareRoot())
                    / TowerRules.gravity
                let goal = target.x + target.vx * min(max(0.1, flight), 1) + aim
                steer = abs(goal - px) > 6 ? (goal > px ? 1 : -1) : 0
            }
        }

        mutating func movePlatforms() {
            let margin = platformWidth / 2 + 4
            for index in platforms.indices where platforms[index].vx != 0 {
                platforms[index].x += platforms[index].vx * Self.dt
                if platforms[index].x < margin || platforms[index].x > Self.width - margin {
                    platforms[index].vx = -platforms[index].vx
                    platforms[index].x = min(max(platforms[index].x, margin), Self.width - margin)
                }
                if current == platforms[index].index { px += platforms[index].vx * Self.dt }
            }
        }

        mutating func fallOrLand() {
            if let standing = current, let here = platforms.first(where: { $0.index == standing }),
               abs(px - here.x) <= span(here) {
                feet = here.y + top
                return
            }
            current = nil
            let before = feet
            vy = max(vy - TowerRules.gravity * Self.dt, -1000)
            feet += vy * Self.dt
            guard vy < 0, let landing = platforms.first(where: {
                before >= $0.y + top && feet <= $0.y + top && abs(px - $0.x) < span($0)
            }) else { return }
            feet = landing.y + top
            vy = 0
            current = landing.index
            floor = max(floor, landing.index)
            waitUntil = time + 0.14 + 0.04 * abs(gauss())
            if landing.kind == .fragile, let index = platforms.firstIndex(where: { $0.index == landing.index }) {
                platforms[index].goneAt = time + 0.5
            }
        }

        /// One frame in `TowerScene.update`'s order; false once fallen off.
        mutating func step() -> Bool {
            time += Self.dt
            platforms.removeAll { time >= $0.goneAt }
            if let held = current, !platforms.contains(where: { $0.index == held }) { current = nil }
            think()
            movePlatforms()
            if time > 3 { // TowerScene's grace before the floor starts dropping
                shift(-TowerRules.autoScrollSpeed(floor: floor) * Self.dt, player: current != nil)
            }
            px = min(max(px + steer * TowerRules.moveSpeed * Self.dt, playerWidth / 2), Self.width - playerWidth / 2)
            fallOrLand()
            let line = Self.height * 0.62 - TowerRules.cameraFeetDrop
            if feet > line {
                shift(line - feet, player: false)
                feet = line
            }
            fill()
            platforms.removeAll { $0.y < -30 }
            if platforms.first?.index != 0 { groundWidth = platformWidth }
            return feet >= -TowerRules.fallMargin
        }
    }

    /// Floors climbed before falling off, capped at `maxFloor` or 20 minutes.
    static func climb(seed: UInt64, geometry: Geometry, maxFloor: Int = 500) -> Int {
        var run = Climb(seed: seed, geometry: geometry)
        while run.time < 1200, run.floor < maxFloor, run.step() {}
        return run.floor
    }

    static func floors(_ geometry: Geometry) -> [Int] {
        (1...40).map { climb(seed: UInt64($0) &* 7919, geometry: geometry) }
    }

    /// Wave 6 (user, 2026-12-27): the hero and its hitbox grow, the spacing
    /// is retuned, and difficulty stays put. Mean and median floors over 40
    /// seeds must stay within 10% of the original sizes'.
    @Test func biggerHeroClimbsAsHighAsTheOriginal() {
        let before = Self.floors(Self.original)
        let after = Self.floors(Self.shipped)
        let mean = { (runs: [Int]) in Double(runs.reduce(0, +)) / Double(runs.count) }
        let median = { (runs: [Int]) in Double(runs.sorted()[runs.count / 2]) }
        print("tower sim floors before mean \(mean(before)) median \(median(before)) \(before.sorted())")
        print("tower sim floors after  mean \(mean(after)) median \(median(after)) \(after.sorted())")
        #expect(abs(mean(after) - mean(before)) <= 0.1 * mean(before))
        #expect(abs(median(after) - median(before)) <= 0.1 * median(before) + 2)
    }
}
