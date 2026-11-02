import Foundation

/// Pure rules for "Beetle Brigade": the five lines of five beetles, the foes,
/// and every curve and price. The battle itself is `BeetlesRules.Game`, a
/// fixed 10 Hz tick the scene only draws, so offline earnings and the balance
/// tests run the very same fight.
///
/// Distances are along the trunk, 0 at the roots and `fieldTop` where the
/// foes come in; the scene maps them onto the screen.
nonisolated enum BeetlesRules {
    static let tick = 0.1
    /// Whole ticks in `seconds`: timers count ticks so they never drift.
    static func ticks(_ seconds: Double) -> Int { Int((seconds / tick).rounded()) }
    static let fieldTop = 100.0
    /// The highest a beetle climbs: still on screen, below where foes come in.
    static let climbLimit = 90.0
    /// Beetles on the trunk at once; tapping past it cheers them instead.
    static let fieldCap = 30
    static let cheerTime = 1.0
    static let cheerSpeed = 1.5
    /// One hatch point a second comes on its own, so the trunk never empties
    /// while the player only watches — and so offline earnings have a
    /// tap-free fight to measure.
    static let autoHatchInterval = 1.0
    static let baseHatchCost = 5
    static let bossEvery = 10
    static let bossTime = 30.0
    /// Seconds between one wave dying and the next coming in.
    static let waveGap = 1.0
    static let rebirthStage = 40
    static let offlineCap: TimeInterval = 8 * 3600
    static let offlineShare = 0.5
    static let tiers = 5

    // MARK: - Beetles

    /// An evolution line. Raw values are the save's keys and the species ids'
    /// stems, so they never change.
    enum Line: String, CaseIterable, Codable {
        case rhino, stag, scarab, longhorn, glow

        /// Base fighter at tier 1, level 0.
        var stats: Stats {
            switch self {
            // Tank: the foes go for the nearest rhino first.
            case .rhino: Stats(hp: 40, attack: 0.36, interval: 1.0, range: 5, speed: 11, rally: 48)
            case .stag: Stats(hp: 16, attack: 1.08, interval: 1.0, range: 5, speed: 11, rally: 45)
            // Quick and many: a hatch brings two.
            case .scarab: Stats(hp: 9, attack: 0.3, interval: 0.5, range: 5, speed: 16, rally: 44)
            // Spits acid from behind the line.
            case .longhorn: Stats(hp: 10, attack: 0.72, interval: 1.2, range: 24, speed: 10, rally: 34)
            // Weak shot, but heals and lifts everyone's attack.
            case .glow: Stats(hp: 10, attack: 0.18, interval: 1.0, range: 20, speed: 10, rally: 32)
            }
        }

        /// How many beetles one hatch brings.
        var brood: Int { self == .scarab ? 2 : 1 }
    }

    nonisolated struct Stats: Equatable {
        let hp: Double
        let attack: Double
        /// Seconds between attacks.
        let interval: Double
        let range: Double
        let speed: Double
        /// Where it waits between waves; tanks in front, the ranged behind.
        let rally: Double
    }

    /// `beetle.rhino_3`: the id the dex and the sprite are keyed on.
    static func species(_ line: Line, tier: Int) -> String { "beetle.\(line.rawValue)_\(tier)" }

    static let allSpecies: Set<String> = Set(Line.allCases.flatMap { line in
        (1...tiers).map { species(line, tier: $0) }
    })

    /// The line a uniform roll in [0, 1) hatches, each line's share its
    /// weight (in `Line.allCases` order) over the total.
    static func hatchLine(roll: Double, weights: [Int]) -> Line {
        var left = roll * Double(weights.reduce(0, +))
        for (line, weight) in zip(Line.allCases, weights) {
            if left < Double(weight) { return line }
            left -= Double(weight)
        }
        return Line.allCases[Line.allCases.count - 1]
    }

    /// Each tier hits and lasts this much more than the one before.
    static func tierScale(_ tier: Int) -> Double { pow(2.6, Double(tier - 1)) }

    static func levelScale(_ level: Int) -> Double { pow(1.08, Double(level)) }

    /// 1 + 10% a drop of sap, added rather than compounded.
    static func sapScale(_ sap: Int) -> Double { 1 + 0.1 * Double(sap) }

    /// Each glow beetle on the trunk adds to everyone's attack, its tier
    /// adding more; capped so a trunk of glows isn't the answer.
    static func glowAura(tiers: [Int]) -> Double {
        1 + min(0.6, tiers.reduce(0) { $0 + 0.03 + 0.01 * Double($1) })
    }

    /// A glow beetle's heal, every `glowHealInterval`, on the most hurt beetle.
    static let glowHealInterval = 2.0
    static let glowHealShare = 0.25

    // MARK: - Foes

    enum Foe: String, CaseIterable {
        case spider, mantis, centipede, ant
        case hornet, frog, king

        var isBoss: Bool { [.hornet, .frog, .king].contains(self) }

        /// Multipliers on the stage's hp / attack / drop, and its own pace.
        var hpScale: Double {
            switch self {
            case .spider: 1
            case .mantis: 0.8
            case .centipede: 2.2
            case .ant: 0.4
            case .hornet, .frog, .king: 1
            }
        }

        var attackScale: Double {
            switch self {
            case .spider: 1
            case .mantis: 1.8
            case .centipede: 0.8
            case .ant: 0.5
            case .hornet, .frog, .king: 3
            }
        }

        var dropScale: Double {
            switch self {
            case .spider: 1
            case .mantis: 1.2
            case .centipede: 2
            case .ant: 0.4
            case .hornet, .frog, .king: 1
            }
        }

        var speed: Double {
            switch self {
            case .spider: 8
            case .mantis: 9
            case .centipede: 6
            case .ant: 11
            case .hornet: 7
            case .frog, .king: 5
            }
        }

        /// The frog's tongue reaches farthest.
        var range: Double {
            switch self {
            case .spider, .mantis, .centipede, .ant: 5
            case .hornet, .king: 8
            case .frog: 12
            }
        }

        var interval: Double { isBoss ? 1.0 : 1.2 }

        /// How many come in one slot of a wave: ants come in pairs.
        var pack: Int { self == .ant ? 2 : 1 }
    }

    static func isBossStage(_ stage: Int) -> Bool { stage % bossEvery == 0 }

    /// Hornet, frog, stag king, by turns.
    static func boss(for stage: Int) -> Foe {
        [Foe.hornet, .frog, .king][(stage / bossEvery - 1) % 3]
    }

    /// The shared difficulty curve as a share of the foes' full strength.
    /// The economy (drops, prices) keeps its own exponential pace; only the
    /// foes are scaled, so the first forty stages leave the trunk ahead of
    /// them and the walls only close in, in steps, past stage 200.
    static func foeStrength(stage: Int) -> Double {
        DifficultyCurve.value(at: stage, from: 0.2, to: 1.2)
    }

    static func foeHP(stage: Int) -> Double { 8 * pow(1.16, Double(stage)) * foeStrength(stage: stage) }
    static func foeAttack(stage: Int) -> Double { pow(1.14, Double(stage)) * foeStrength(stage: stage) }
    static func drop(stage: Int) -> Double { 1.5 * pow(1.15, Double(stage)) }

    /// Slots in a stage's wave: six, a few more late in each ten.
    static func waveSlots(stage: Int) -> Int { 6 + (stage % bossEvery) / 3 }

    /// Which foes a slot may be, by stage: ants and spiders first, mantises
    /// from stage 3, centipedes from 6.
    static func foe(roll: Double, stage: Int) -> Foe {
        let pool: [Foe] = stage >= 6 ? [.spider, .ant, .mantis, .centipede]
            : stage >= 3 ? [.spider, .ant, .mantis] : [.spider, .ant]
        return pool[min(pool.count - 1, Int(roll * Double(pool.count)))]
    }

    /// Six times the hp of the stage's wave, were it an ordinary one: the
    /// average slot is worth one spider.
    static func bossHP(stage: Int) -> Double { 6 * Double(waveSlots(stage: stage)) * foeHP(stage: stage) }
    static func bossDrop(stage: Int) -> Double { 10 * Double(waveSlots(stage: stage)) * drop(stage: stage) }

    // MARK: - Prices

    static func levelCost(_ level: Int) -> Double { 10 * pow(1.13, Double(level)) }

    /// Evolving to tier `tier` (2...5).
    static func evolveCost(toTier tier: Int) -> Double { 200 * pow(30, Double(tier - 2)) }

    /// The stage this run must have reached before a line can take tier `tier`.
    static func evolveStage(toTier tier: Int) -> Int { 10 * (tier - 1) }

    /// The hatch upgrade takes the taps a beetle needs from 5 down to 1.
    static let maxHatchLevel = baseHatchCost - 1
    static func hatchCost(level: Int) -> Int { max(1, baseHatchCost - level) }
    static func hatchUpgradeCost(level: Int) -> Double { 50 * pow(6, Double(level)) }

    /// Raising a line's weight in the hatch pool from 1 to 3; each line
    /// favored makes the next one dearer.
    static let favoredWeight = 3
    static func favorCost(alreadyFavored: Int) -> Double { 150 * pow(5, Double(alreadyFavored)) }

    /// Sap for emerging with this run's best stage.
    static func sapGain(runBest: Int) -> Int {
        runBest < rebirthStage ? 0 : Int(pow(Double(runBest) / 10, 1.6))
    }
}
