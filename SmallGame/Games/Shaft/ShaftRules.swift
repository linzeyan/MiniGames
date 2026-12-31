import Foundation

/// Platform behaviours shared by shaft (and reused by tower for the
/// fragile/normal subset).
enum PlatformKind: CaseIterable {
    case normal
    case spike
    case spring
    case conveyor
    case fragile
}

/// Pure gameplay rules for "Down We Go" — no SpriteKit types so the whole
/// difficulty/health model is unit-testable. A floor is a level on the
/// shared `DifficultyCurve`.
enum ShaftRules {
    // Synced with the original NS-SHAFT 1.2 life model: 12 max, spikes -4.
    static let maxHP = 12
    static let ceilingDamage = 4
    static let spikeDamage = 4

    /// Points. The hero grew from 26 x 34 to carry the screen; the platform
    /// narrowed by the same amount so the landing span, half of (platform +
    /// hero) width, stays 57 pt (docs/games/shaft.md, "Scale").
    static let playerSize = CGSize(width: 47, height: 61)
    static let platformSize = CGSize(width: 67, height: 16)
    /// The ceiling hurts when the hero's head reaches this far below the
    /// screen's top: 90 for the old 34 pt hero, so the feet meet it at the
    /// same height as before.
    static let ceilingLine: Double = 90 - (61 - 34)
    /// Platforms vanish into the ceiling this far below the top, as before.
    static let platformCeiling: Double = 80
    /// The run ends when the feet drop this far below the screen's bottom.
    static let fallMargin: Double = 34

    /// The fastest the hero falls; under the Feather Parasol he drifts down.
    static func fallSpeed(parasol: Bool) -> Double {
        parasol ? 260 : 900
    }

    static func hpAfterLanding(_ hp: Int, on kind: PlatformKind) -> Int {
        switch kind {
        case .normal, .conveyor, .fragile:
            return min(maxHP, hp + 1)
        case .spike:
            return max(0, hp - spikeDamage)
        case .spring:
            return hp
        }
    }

    /// Slower than the old 1.0x start; 2.2x at the top, between the old
    /// curve's 2.0x at floor 400 and its 2.5x cap — still humanly playable.
    static func scrollMultiplier(depth: Int) -> Double {
        DifficultyCurve.value(at: depth, from: 0.8, to: 2.2)
    }

    /// Platform mix per depth. Early floors are forgiving, with fewer spikes
    /// than the old opening; belts and crumbling platforms phase in from
    /// nothing (rounding keeps them out of the first dozen floors), to the
    /// old late-game mix with a few more spikes.
    static func weights(depth: Int) -> [PlatformKind: Int] {
        func weight(_ easiest: Double, _ hardest: Double) -> Int {
            Int(DifficultyCurve.value(at: depth, from: easiest, to: hardest).rounded())
        }
        return [.normal: weight(59, 45), .spike: weight(6, 20), .spring: 10,
                .conveyor: weight(0, 10), .fragile: weight(0, 15)]
    }

    struct PlatformGenerator {
        private var rng: SeededRandom

        init(seed: UInt64) {
            rng = SeededRandom(seed: seed)
        }

        /// Next platform's kind and horizontal center as a 0...1 width ratio.
        /// The ratio band keeps platforms fully on-screen.
        mutating func next(depth: Int) -> (kind: PlatformKind, xRatio: Double) {
            let weights = ShaftRules.weights(depth: depth)
            let total = weights.values.reduce(0, +)
            var roll = Int(rng.unit() * Double(total))
            var kind: PlatformKind = .normal
            for candidate in PlatformKind.allCases {
                let weight = weights[candidate] ?? 0
                if roll < weight {
                    kind = candidate
                    break
                }
                roll -= weight
            }
            let xRatio = 0.15 + rng.unit() * 0.7
            return (kind, xRatio)
        }
    }
}
