import Foundation

/// The one difficulty shape every endless game follows, so "how hard is
/// level N" means the same thing across the collection:
/// - levels 1–40 barely move (0 → 0.1): anyone, even a first-time player,
///   clears them;
/// - 41–200 ramp gently (0.1 → 0.6);
/// - past 200 it climbs in steps, +0.05 every 25 levels, reaching 1 at 400.
///
/// Each game maps the 0…1 value onto its own knobs (colours, speed, clues)
/// with `value(at:from:to:)`. Games without levels count their own unit of
/// progress as a level (seconds survived, moves, floors) and say which.
nonisolated enum DifficultyCurve {
    static let easyUntil = 40
    static let rampUntil = 200
    static let stepLength = 25

    static func progress(level: Int) -> Double {
        let level = max(1, level)
        if level <= easyUntil {
            return 0.1 * Double(level - 1) / Double(easyUntil - 1)
        }
        if level <= rampUntil {
            return 0.1 + 0.5 * Double(level - easyUntil) / Double(rampUntil - easyUntil)
        }
        return min(1, 0.6 + 0.05 * Double((level - rampUntil) / stepLength))
    }

    /// The knob at `level`, from `easiest` (level 1) to `hardest` (level 400+).
    static func value(at level: Int, from easiest: Double, to hardest: Double) -> Double {
        easiest + (hardest - easiest) * progress(level: level)
    }
}
