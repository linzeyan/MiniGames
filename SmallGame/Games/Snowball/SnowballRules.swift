import Foundation

/// Pure gameplay rules for "Snowball Fight": slingshot ballistics and the
/// per-level difficulty table.
enum SnowballRules {
    static let gravity: Double = 900
    static let maxThrowSpeed: Double = 1150
    static let playerMaxHP = 5

    /// Snowman Heads: how much bigger the player's snowballs are.
    static func ballScale(snowmanHeads: Bool) -> Double {
        snowmanHeads ? 3 : 1
    }

    /// Flight time the player's throw aims for. Longer shots hang longer, so
    /// the arc stays readable instead of flattening into a rifle shot.
    static func playerFlightTime(distance: Double) -> Double {
        min(1.1, max(0.45, distance / 430))
    }

    /// Where the squads stand and how big a body is, in points. The hero is
    /// drawn 1.6x the round-1 size and the far squad 1.15x, each hit circle
    /// grown with its sprite; `errorScale`, `patrolScale` and the shorter
    /// flight divisor keep round 1's odds (SnowballSimulationTests).
    enum Field {
        static let playerY = 124.0
        static let playerSize = (width: 48.0, height: 64.0)
        static let enemySize = (width: 34.0, height: 46.0)
        static let enemyRows = [0.70, 0.60]
        static let playerHitRadius = 42.0
        static let enemyHitRadius = 30.0
        static let throwLift = 18.0
        static let walkSpeed = 300.0
        static let enemyFlightTime = 1.15
        static let errorScale = 1.6
        static let patrolScale = 1.3
    }

    /// Point-and-throw: the ball lands where the finger is. Replaces the
    /// slingshot pull, which needed a ~340pt drag for full power and threw
    /// away from the finger — both unusable one-handed on a phone.
    static func playerLaunchVelocity(fromX: Double, fromY: Double,
                                     toX: Double, toY: Double) -> (dx: Double, dy: Double) {
        let dx = toX - fromX
        let dy = toY - fromY
        let distance = (dx * dx + dy * dy).squareRoot()
        let aim = aimVelocity(fromX: fromX, fromY: fromY, toX: toX, toY: toY,
                              flightTime: playerFlightTime(distance: distance))
        let speed = (aim.dx * aim.dx + aim.dy * aim.dy).squareRoot()
        guard speed > maxThrowSpeed else { return aim }
        let scale = maxThrowSpeed / speed
        return (aim.dx * scale, aim.dy * scale)
    }

    /// Ballistic position after `t` seconds (used for the aim guide dots and
    /// tested against closed-form expectations).
    static func position(startX: Double, startY: Double,
                         vx: Double, vy: Double, t: Double) -> (x: Double, y: Double) {
        (startX + vx * t, startY + vy * t - gravity * t * t / 2)
    }

    /// Velocity that lands a projectile on `target` after `flightTime` —
    /// how enemies aim before their accuracy error is applied.
    static func aimVelocity(fromX: Double, fromY: Double,
                            toX: Double, toY: Double, flightTime: Double) -> (dx: Double, dy: Double) {
        let vx = (toX - fromX) / flightTime
        let vy = (toY - fromY + gravity * flightTime * flightTime / 2) / flightTime
        return (vx, vy)
    }

    /// Clearing a level gives back a heart. Five hearts for the whole run
    /// could never carry a beginner through 40 levels, however wild the
    /// enemies' aim; with this, a level that costs less than a heart is free.
    static let heartsPerClear = 1

    static func hpAfterClearing(_ hp: Int) -> Int {
        min(playerMaxHP, hp + heartsPerClear)
    }

    /// Difficulty per level on the shared `DifficultyCurve`: more enemies,
    /// more of them on the move, faster throws, tighter aim. The old curve
    /// reached its first plateau by level 8; this one barely moves for 40
    /// levels and steps up past 200.
    struct LevelConfig {
        let enemyCount: Int
        /// How many of the squad patrol instead of standing still.
        let movingCount: Int
        let moveSpeed: Double
        let throwInterval: Double
        let errorRadius: Double

        init(level: Int) {
            func value(_ easiest: Double, _ hardest: Double) -> Double {
                DifficultyCurve.value(at: level, from: easiest, to: hardest)
            }
            enemyCount = Int(value(2, 5).rounded())
            // A patroller joins at each fifth of the curve, until the whole
            // squad is dodging at the top.
            movingCount = min(enemyCount, Int(value(0, 5)))
            moveSpeed = value(30, 130) * Field.patrolScale
            // Floors stay above zero: harder must never become unplayable.
            throwInterval = value(4, 0.5)
            errorRadius = value(150, 4) * Field.errorScale
        }
    }
}
