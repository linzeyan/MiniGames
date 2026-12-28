import Foundation
import Testing
@testable import SmallGame

/// The art pass made the hero 1.6x and the far squad 1.15x with their hit
/// circles, and moved the squad down onto the snow. These runs replay the
/// scene's throws on the round-1 field and on today's, and hold the odds of a
/// throw landing to where they were.
struct SnowballSimulationTests {
    struct Geometry {
        let playerY: Double
        let enemyRows: [Double]
        let playerHitRadius: Double
        let enemyHitRadius: Double
        let enemyWidth: Double
        let throwLift: Double
        let errorScale: Double
        let patrolScale: Double
        let flightDivisor: Double

        /// Round 1 ran today's curve without the two scales.
        static let roundOne = Geometry(playerY: 110, enemyRows: [0.82, 0.72], playerHitRadius: 26, enemyHitRadius: 26,
                                       enemyWidth: 30, throwLift: 0, errorScale: 1 / SnowballRules.Field.errorScale,
                                       patrolScale: 1 / SnowballRules.Field.patrolScale, flightDivisor: 500)
        static let today = Geometry(playerY: SnowballRules.Field.playerY, enemyRows: SnowballRules.Field.enemyRows,
                                    playerHitRadius: SnowballRules.Field.playerHitRadius,
                                    enemyHitRadius: SnowballRules.Field.enemyHitRadius,
                                    enemyWidth: SnowballRules.Field.enemySize.width,
                                    throwLift: SnowballRules.Field.throwLift, errorScale: 1, patrolScale: 1,
                                    flightDivisor: 430)
    }

    static let field = (width: 402.0, height: 874.0)
    static let step = 1.0 / 60

    /// Share of enemy throws that hit a hero standing still at the center:
    /// the error radius against the hero's hit circle.
    static func standingHitRate(level: Int, on geometry: Geometry, count: Int = 3000) -> Double {
        var rng = SeededRandom(seed: 7)
        let error = SnowballRules.LevelConfig(level: level).errorRadius * geometry.errorScale
        var hits = 0
        for index in 0..<count {
            let fromY = geometry.enemyRows[index % 2] * field.height + geometry.throwLift
            let fromX = 40 + rng.unit() * (field.width - 80)
            let player = (x: field.width / 2, y: geometry.playerY)
            let aim = SnowballRules.aimVelocity(fromX: fromX, fromY: fromY,
                                                toX: player.x + (rng.unit() * 2 - 1) * error,
                                                toY: player.y + (rng.unit() * 2 - 1) * error * 0.5,
                                                flightTime: SnowballRules.Field.enemyFlightTime)
            var ball = (x: fromX, y: fromY, dy: aim.dy)
            while ball.y > -20 {
                ball.dy -= SnowballRules.gravity * step
                ball.x += aim.dx * step
                ball.y += ball.dy * step
                if hypot(ball.x - player.x, ball.y - player.y) < geometry.playerHitRadius {
                    hits += 1
                    break
                }
            }
        }
        return Double(hits) / Double(count)
    }

    /// Share of the hero's throws that hit an enemy patrolling at `speed`
    /// when aimed where it stands now, with a finger's 14 pt scatter: how
    /// forgiving the target is, before any skill at leading the shot.
    static func throwHitRate(speed: Double, on geometry: Geometry, count: Int = 3000) -> Double {
        var rng = SeededRandom(seed: 11)
        func scatter() -> Double {
            14 * (-2 * log(max(1e-12, rng.unit()))).squareRoot() * cos(2 * .pi * rng.unit())
        }
        var hits = 0
        for index in 0..<count {
            let rowY = geometry.enemyRows[index % 2] * field.height
            var enemyX = 60 + rng.unit() * (field.width - 120)
            var velocity = speed * geometry.patrolScale * (rng.unit() < 0.5 ? 1 : -1)
            let fromX = 60 + rng.unit() * (field.width - 120)
            let target = (x: enemyX + scatter(), y: rowY + scatter())
            let distance = hypot(target.x - fromX, target.y - geometry.playerY)
            let flight = min(1.1, max(0.45, distance / geometry.flightDivisor))
            var aim = SnowballRules.aimVelocity(fromX: fromX, fromY: geometry.playerY, toX: target.x, toY: target.y,
                                                flightTime: flight)
            let speedNow = hypot(aim.dx, aim.dy)
            if speedNow > SnowballRules.maxThrowSpeed {
                aim = (aim.dx * SnowballRules.maxThrowSpeed / speedNow, aim.dy * SnowballRules.maxThrowSpeed / speedNow)
            }
            var ball = (x: fromX, y: geometry.playerY, dy: aim.dy)
            let margin = geometry.enemyWidth / 2 + 8
            var time = 0.0
            while time < 2, ball.y > -20 {
                ball.dy -= SnowballRules.gravity * step
                ball.x += aim.dx * step
                ball.y += ball.dy * step
                enemyX += velocity * step
                if enemyX < margin || enemyX > field.width - margin { velocity = -velocity }
                time += step
                if hypot(ball.x - enemyX, ball.y - rowY) < geometry.enemyHitRadius {
                    hits += 1
                    break
                }
            }
        }
        return Double(hits) / Double(count)
    }

    @Test func aStandingHeroIsHitAsOftenAsInRoundOne() {
        for level in [1, 100, 200, 300] {
            let before = Self.standingHitRate(level: level, on: .roundOne)
            let after = Self.standingHitRate(level: level, on: .today)
            print("snowball standing hit rate L\(level): round 1 \(before) today \(after)")
            #expect(abs(after - before) < 0.05, "level \(level): \(before) → \(after)")
        }
    }

    @Test func theSquadIsAsEasyToHitAsInRoundOne() {
        for level in [1, 100, 200, 300, 400] {
            let speed = SnowballRules.LevelConfig(level: level).moveSpeed
            let before = Self.throwHitRate(speed: speed, on: .roundOne)
            let after = Self.throwHitRate(speed: speed, on: .today)
            print("snowball throw hit rate L\(level) (\(Int(speed)) pt/s today): round 1 \(before) today \(after)")
            #expect(abs(after - before) < 0.12, "level \(level): \(before) → \(after)")
        }
    }
}
