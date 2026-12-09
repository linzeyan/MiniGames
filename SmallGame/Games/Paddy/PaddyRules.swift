import Foundation

/// Pure rules for "Paddy Patrol": the towers and critters, the economy and
/// how the endless waves ramp up. Distances are in map cells and time in
/// seconds, stepped at a fixed 10 Hz by `PaddyRules.Game`.
nonisolated enum PaddyRules {
    static let tick = 0.1
    static let barnHP = 20
    static let startingCoins = 150
    static let firstCountdown = 20.0
    static let waveGap = 14.0
    static let earlyBonusPerSecond = 2
    static let refundShare = 0.7
    static let maxSlow = 0.6
    static let unlockWave = 20
    static let bossEvery = 10
    static let gooseRespawn = 6.0
    static let gooseHold = 2
    static let sparkTime = 2.0
    static let sparkRadius = 1.0
    static let sparkDamage = 4.0
    static let monkeyTheft = 15

    static func ticks(_ seconds: Double) -> Int {
        Int((seconds / tick).rounded())
    }

    enum Tower: String, CaseIterable, Codable {
        case slingshot, firecracker, scarecrow, goose
    }

    static let maxLevel = 3

    struct TowerStats: Equatable {
        /// Price of reaching this level: the build at level 1, else the upgrade.
        let cost: Int
        let damage: Double
        let interval: Double
        let range: Double
        var splash = 0.0
        var slow = 0.0
        /// Damage a second to anything flying in range.
        var birdDamage = 0.0
        var geese = 0
        var gooseHP = 0.0
        var sparks = false
    }

    static func stats(_ tower: Tower, level: Int) -> TowerStats {
        let index = min(max(level, 1), maxLevel) - 1
        switch tower {
        case .slingshot:
            return TowerStats(cost: [50, 60, 100][index], damage: [4, 7, 7][index],
                              interval: [1.0, 0.9, 0.4][index], range: [2.6, 2.9, 3.2][index])
        case .firecracker:
            return TowerStats(cost: [80, 90, 150][index], damage: [7, 12, 18][index],
                              interval: [2.4, 2.2, 2.0][index], range: [2.2, 2.4, 2.6][index],
                              splash: 1.1, sparks: index == 2)
        case .scarecrow:
            return TowerStats(cost: [60, 70, 110][index], damage: 0, interval: 0,
                              range: [1.6, 1.8, 2.0][index], slow: [0.3, 0.4, 0.5][index],
                              birdDamage: [1, 2, 6][index])
        case .goose:
            return TowerStats(cost: [70, 80, 130][index], damage: [3, 5, 6][index], interval: 1.0,
                              range: 1.6, geese: [1, 1, 2][index], gooseHP: [30, 45, 60][index])
        }
    }

    /// Coins sunk into a tower built and upgraded to `level`.
    static func spent(_ tower: Tower, level: Int) -> Int {
        (1...min(max(level, 1), maxLevel)).reduce(0) { $0 + stats(tower, level: $1).cost }
    }

    static func refund(spent: Int) -> Int {
        Int((Double(spent) * refundShare).rounded(.down))
    }

    enum Critter: String, CaseIterable {
        case rat, sparrow, snail, monkey, boar

        var hp: Double {
            switch self {
            case .rat: 12
            case .sparrow: 6
            case .snail: 28
            case .monkey: 20
            case .boar: 160
            }
        }

        /// Cells per second.
        var speed: Double {
            switch self {
            case .rat: 1.0
            case .sparrow: 1.5
            case .snail: 0.55
            case .monkey: 1.3
            case .boar: 0.6
            }
        }

        var reward: Int {
            switch self {
            case .rat: 4
            case .sparrow: 2
            case .snail: 7
            case .monkey: 6
            case .boar: 60
            }
        }

        /// Barn hit points lost when it gets through.
        var leak: Int {
            switch self {
            case .rat, .sparrow, .monkey: 1
            case .snail: 2
            case .boar: 5
            }
        }

        /// Goose hit points chewed a second while held.
        var bite: Double {
            switch self {
            case .rat: 2
            case .snail: 1
            case .sparrow, .monkey: 0
            case .boar: 0
            }
        }

        var flies: Bool { self == .sparrow }
        /// Hops over geese without being held.
        var jumps: Bool { self == .monkey }
        var isBoss: Bool { self == .boar }
    }

    /// Damage multiplier of `tower` on `critter`: the snail's shell shrugs
    /// off pebbles and cracks under a blast.
    static func resistance(_ tower: Tower, against critter: Critter) -> Double {
        guard critter == .snail else { return 1 }
        switch tower {
        case .slingshot: return 0.5
        case .firecracker: return 1.5
        case .scarecrow, .goose: return 1
        }
    }

    /// Slows from every scarecrow reaching a critter add up, to a cap.
    static func slow(_ slows: [Double]) -> Double {
        min(maxSlow, slows.reduce(0, +))
    }

    // MARK: - Waves (one wave is one level of `DifficultyCurve`)

    /// Grows with the curve and, past its end, keeps growing 1% a wave, so
    /// a board maxed out at one strength falls in the end.
    static func hpScale(wave: Int) -> Double {
        let beyond = 0.01 * Double(max(0, wave - 400))
        return DifficultyCurve.value(at: wave, from: 1, to: 14) * (1 + beyond)
    }

    static func critterCount(wave: Int) -> Int {
        Int(DifficultyCurve.value(at: wave, from: 6, to: 36))
    }

    /// Seconds between critters filing in.
    static func spawnGap(wave: Int) -> Double {
        DifficultyCurve.value(at: wave, from: 1.4, to: 0.6)
    }

    static func isBossWave(_ wave: Int) -> Bool {
        wave > 0 && wave % bossEvery == 0
    }

    /// Which critter for a uniform roll in [0, 1): rats first, sparrows
    /// from wave 5, snails from 20, monkeys from 40 (boars come alone, on
    /// the boss waves).
    static func critter(roll: Double, wave: Int) -> Critter {
        let progress = DifficultyCurve.progress(level: wave)
        let sparrows = wave >= 5 ? 0.15 + 0.1 * progress : 0
        let snails = wave >= 20 ? 0.12 + 0.15 * progress : 0
        let monkeys = wave >= 40 ? 0.1 + 0.15 * progress : 0
        if roll < monkeys { return .monkey }
        if roll < monkeys + snails { return .snail }
        if roll < monkeys + snails + sparrows { return .sparrow }
        return .rat
    }

    struct Spawn: Equatable {
        let critter: Critter
        /// Ticks after the wave starts.
        let at: Int
    }

    /// Everything wave `wave` sends, in order. Seeded by the wave alone, so
    /// a run resumed from its save meets the same wave it left.
    static func plan(wave: Int) -> [Spawn] {
        var rng = SeededRandom(seed: UInt64(max(1, wave)) &* 0x9E37_79B9_7F4A_7C15)
        let gap = ticks(spawnGap(wave: wave))
        var spawns: [Spawn] = []
        var at = 0
        for _ in 0..<critterCount(wave: wave) {
            let critter = critter(roll: rng.unit(), wave: wave)
            if critter == .sparrow {
                for member in 0..<3 {
                    spawns.append(Spawn(critter: .sparrow, at: at + member * 3))
                }
            } else {
                spawns.append(Spawn(critter: critter, at: at))
            }
            at += gap
        }
        if isBossWave(wave) {
            spawns.append(Spawn(critter: .boar, at: at + gap))
        }
        return spawns
    }
}
