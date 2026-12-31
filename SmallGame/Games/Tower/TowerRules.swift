import Foundation

/// Pure gameplay rules for "Up We Go": charge-jump physics, difficulty
/// ramp, and a platform generator that guarantees reachability. A floor is
/// a level on the shared `DifficultyCurve`.
enum TowerRules {
    static let gravity: Double = 1500
    static let minJumpVelocity: Double = 520
    static let maxJumpVelocity: Double = 980
    static let fullChargeDuration: Double = 0.8
    static let moveSpeed: Double = 210

    /// Points. The hero grew from 26 x 34 to carry the screen; the platform
    /// narrowed by the same amount so the landing span, half of (platform +
    /// hero) width, stays 59 pt (docs/games/tower.md, "Scale").
    static let playerSize = CGSize(width: 47, height: 61)
    static let platformSize = CGSize(width: 71, height: 16)
    /// The run ends when the feet drop this far below the screen's bottom,
    /// and the camera keeps the feet this far under its line: both measured
    /// from the feet so a taller hero doesn't move either.
    static let fallMargin: Double = 34
    static let cameraFeetDrop: Double = 17

    /// Moon Shoes: at half the pull the same jump goes twice as high.
    static func gravity(moonShoes: Bool) -> Double {
        moonShoes ? gravity / 2 : gravity
    }

    static func jumpVelocity(holdDuration: Double) -> Double {
        let t = min(1, max(0, holdDuration / fullChargeDuration))
        return minJumpVelocity + (maxJumpVelocity - minJumpVelocity) * t
    }

    static func maxJumpHeight(velocity: Double) -> Double {
        velocity * velocity / (2 * gravity)
    }

    /// Horizontal distance coverable while rising `dy` with launch speed `vy`
    /// (first root of the ballistic equation; 0 when `dy` is unreachable).
    static func horizontalReach(vy: Double, dy: Double) -> Double {
        let disc = vy * vy - 2 * gravity * dy
        guard disc > 0 else { return 0 }
        let time = (vy - disc.squareRoot()) / gravity
        return moveSpeed * time
    }

    /// Downward auto-scroll pressure: gentler than the old 28 at first, a
    /// little past the old cap of 90 at the top.
    static func autoScrollSpeed(floor: Int) -> Double {
        DifficultyCurve.value(at: floor, from: 20, to: 95)
    }

    struct PlatformGenerator {
        /// Generated placements assume ~85% of a full charge with a 0.8
        /// safety factor, so a decent (not frame-perfect) jump always works.
        static let designVelocity = TowerRules.jumpVelocity(holdDuration: 0.85 * TowerRules.fullChargeDuration)
        static let safetyFactor = 0.8

        private var rng: SeededRandom

        init(seed: UInt64) {
            rng = SeededRandom(seed: seed)
        }

        /// Next platform placement relative to the previous one.
        /// `x` is absolute and clamped inside the playfield.
        mutating func next(floor: Int, previousX: Double, width: Double,
                           platformWidth: Double) -> (x: Double, dy: Double, kind: PlatformKind) {
            let maxHeight = TowerRules.maxJumpHeight(velocity: Self.designVelocity)
            // Gaps widen with height up to the tallest safe jump, from a
            // short hop (the old opening already reached 110).
            let dyMin = 70.0
            let dyMax = DifficultyCurve.value(at: floor, from: 95, to: maxHeight * Self.safetyFactor)
            let dy = dyMin + rng.unit() * (dyMax - dyMin)

            // Early platforms sit within half the reach, so a jump needs
            // little steering; the full reach only at the top.
            let spread = DifficultyCurve.value(at: floor, from: 0.5, to: 1)
            let reach = TowerRules.horizontalReach(vy: Self.designVelocity, dy: dy) * Self.safetyFactor
                + platformWidth / 2
            let margin = platformWidth / 2 + 8
            let dx = (rng.unit() * 2 - 1) * reach * spread
            let x = min(max(previousX + dx, margin), width - margin)

            // Moving and crumbling platforms phase in instead of switching
            // on at floors 25 and 15; a quarter each at the top.
            let moving = DifficultyCurve.value(at: floor, from: 0, to: 0.25)
            let fragile = DifficultyCurve.value(at: floor, from: 0, to: 0.25)
            let roll = rng.unit()
            let kind: PlatformKind = roll < moving
                ? .conveyor // repurposed as "moving" in the tower scene
                : roll < moving + fragile ? .fragile : .normal
            return (x, dy, kind)
        }
    }
}
