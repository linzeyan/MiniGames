import Foundation

/// Pure gameplay rules for "Gone Fishing": the species economy table.
enum FishingRules {
    static let sessionDuration: TimeInterval = 90
    /// How full the water is and how wide the hook reaches; one value the
    /// scene plays with, so the balance test can compare others.
    struct Tuning: Equatable {
        /// Fish in the water at once outside a frenzy.
        var fishCount = 12
        /// Extra fish a frenzy brings in.
        var frenzyBurst = 8
        /// Half the width and height of the box around the hook that catches.
        var reachX: Double = 19
        var reachY: Double = 16.5
    }

    static let tuning = Tuning()

    /// Whoppers: how much bigger every fish is, and from how much further
    /// off the hook takes it.
    static func fishScale(whoppers: Bool) -> Double {
        whoppers ? 2.2 : 1
    }
    static let comboBonus = 5

    /// Combo spans hauls now, not just one reel-in: land another fish within
    /// this window and the chain keeps growing, otherwise it starts over.
    static let comboWindow: TimeInterval = 5
    /// The combo readout is a flash of feedback, not persistent chrome — it
    /// fades so it never sits under the pause button.
    static let comboDisplayDuration: TimeInterval = 0.5

    // Like the original arcade game, good play extends the clock: every
    // full 100 points banked grants bonus seconds.
    static let timeBonusThreshold = 100
    static let timeBonusSeconds: TimeInterval = 10

    static func timeBonus(from oldScore: Int, to newScore: Int) -> TimeInterval {
        guard newScore > oldScore else { return 0 }
        let crossed = newScore / timeBonusThreshold - oldScore / timeBonusThreshold
        return Double(crossed) * timeBonusSeconds
    }

    // Frenzy moments: every so often a school of fish floods the water.
    static let frenzyInterval: TimeInterval = 25
    static let frenzyDuration: TimeInterval = 6

    struct FishSpecies: Equatable {
        let nameKey: String
        /// 0 = water surface, 1 = bottom.
        let depthRange: ClosedRange<Double>
        let points: Int
        let swimSpeed: Double
        let spawnWeight: Int
        /// The species' own picture.
        let sprite: String
        var isJunk: Bool { points < 0 }
    }

    /// Deep creatures are worth more (deeper = longer, riskier round trip);
    /// junk punishes careless hooks. Every species pays differently, and
    /// point value grows strictly with the depth band.
    static let species: [FishSpecies] = [
        FishSpecies(nameKey: "fish.anchovy", depthRange: 0.02...0.22, points: 5,
                    swimSpeed: 95, spawnWeight: 12, sprite: "fish_anchovy"),
        FishSpecies(nameKey: "fish.sardine", depthRange: 0.05...0.25, points: 8,
                    swimSpeed: 90, spawnWeight: 12, sprite: "fish_sardine"),
        FishSpecies(nameKey: "fish.herring", depthRange: 0.08...0.28, points: 12,
                    swimSpeed: 85, spawnWeight: 11, sprite: "fish_herring"),
        FishSpecies(nameKey: "fish.clownfish", depthRange: 0.11...0.31, points: 15,
                    swimSpeed: 80, spawnWeight: 10, sprite: "fish_clownfish"),
        FishSpecies(nameKey: "fish.mullet", depthRange: 0.14...0.34, points: 18,
                    swimSpeed: 75, spawnWeight: 10, sprite: "fish_mullet"),
        FishSpecies(nameKey: "fish.mackerel", depthRange: 0.17...0.37, points: 22,
                    swimSpeed: 70, spawnWeight: 9, sprite: "fish_mackerel"),
        FishSpecies(nameKey: "fish.jellyfish", depthRange: 0.2...0.4, points: 25,
                    swimSpeed: 20, spawnWeight: 9, sprite: "fish_jellyfish"),
        FishSpecies(nameKey: "fish.snapper", depthRange: 0.23...0.43, points: 28,
                    swimSpeed: 66, spawnWeight: 8, sprite: "fish_snapper"),
        FishSpecies(nameKey: "fish.flounder", depthRange: 0.26...0.46, points: 32,
                    swimSpeed: 60, spawnWeight: 8, sprite: "fish_flounder"),
        FishSpecies(nameKey: "fish.bass", depthRange: 0.29...0.49, points: 35,
                    swimSpeed: 58, spawnWeight: 7, sprite: "fish_bass"),
        FishSpecies(nameKey: "fish.carp", depthRange: 0.32...0.52, points: 38,
                    swimSpeed: 55, spawnWeight: 7, sprite: "fish_carp"),
        FishSpecies(nameKey: "fish.angelfish", depthRange: 0.35...0.55, points: 42,
                    swimSpeed: 52, spawnWeight: 6, sprite: "fish_angelfish"),
        FishSpecies(nameKey: "fish.cod", depthRange: 0.38...0.58, points: 45,
                    swimSpeed: 50, spawnWeight: 6, sprite: "fish_cod"),
        FishSpecies(nameKey: "fish.salmon", depthRange: 0.41...0.61, points: 50,
                    swimSpeed: 48, spawnWeight: 6, sprite: "fish_salmon"),
        FishSpecies(nameKey: "fish.tuna", depthRange: 0.44...0.64, points: 55,
                    swimSpeed: 46, spawnWeight: 5, sprite: "fish_tuna"),
        FishSpecies(nameKey: "fish.turtle", depthRange: 0.47...0.67, points: 60,
                    swimSpeed: 28, spawnWeight: 5, sprite: "fish_turtle"),
        FishSpecies(nameKey: "fish.puffer", depthRange: 0.5...0.7, points: 65,
                    swimSpeed: 42, spawnWeight: 5, sprite: "fish_puffer"),
        FishSpecies(nameKey: "fish.swordfish", depthRange: 0.53...0.73, points: 70,
                    swimSpeed: 40, spawnWeight: 4, sprite: "fish_swordfish"),
        FishSpecies(nameKey: "fish.ray", depthRange: 0.56...0.76, points: 75,
                    swimSpeed: 38, spawnWeight: 4, sprite: "fish_ray"),
        FishSpecies(nameKey: "fish.octopus", depthRange: 0.59...0.79, points: 80,
                    swimSpeed: 30, spawnWeight: 4, sprite: "octopus"),
        FishSpecies(nameKey: "fish.shark", depthRange: 0.62...0.82, points: 90,
                    swimSpeed: 50, spawnWeight: 4, sprite: "fish_shark"),
        FishSpecies(nameKey: "fish.golden", depthRange: 0.65...0.85, points: 120,
                    swimSpeed: 110, spawnWeight: 3, sprite: "fish_golden"),
        FishSpecies(nameKey: "junk.can", depthRange: 0.15...0.9, points: -10,
                    swimSpeed: 30, spawnWeight: 5, sprite: "junk_can"),
        FishSpecies(nameKey: "junk.boot", depthRange: 0.2...1.0, points: -15,
                    swimSpeed: 25, spawnWeight: 6, sprite: "junk_boot")
    ]

    /// A run's catch for the over card, keyed by sprite: the most valuable
    /// kind first.
    static func tally(_ catches: [String: Int]) -> [TallyItem] {
        species.reversed().compactMap { kind in
            catches[kind.sprite].map {
                TallyItem(sprite: kind.sprite, name: String(localized: String.LocalizationValue(kind.nameKey)),
                          count: $0)
            }
        }
    }

    static func randomSpecies(rng: inout SeededRandom) -> FishSpecies {
        let total = species.reduce(0) { $0 + $1.spawnWeight }
        var roll = Int(rng.unit() * Double(total))
        for candidate in species {
            if roll < candidate.spawnWeight { return candidate }
            roll -= candidate.spawnWeight
        }
        return species[0]
    }
}
