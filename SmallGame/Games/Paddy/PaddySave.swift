import Foundation

/// Paddy Patrol's save: the run as it stood when its current wave began,
/// each map's best wave and the maps opened. The best wave over all maps
/// also goes to `ScoreStore` as the game's record.
nonisolated struct PaddySave: GameSave, Equatable {
    nonisolated struct Built: Codable, Equatable {
        /// A `PaddyRules.Tower` raw value.
        var kind: String
        var level: Int
        /// Coins sunk into it, which a sale refunds a share of.
        var spent: Int
    }

    nonisolated struct Run: Codable, Equatable {
        var map: String
        /// The wave the run picks up at.
        var wave: Int
        var coins: Int
        var barn: Int
        /// Keyed by plot id (`PaddyRules.Cell.id`).
        var towers: [String: Built]
    }

    static let schema = 1
    nonisolated static var initial: PaddySave {
        PaddySave(run: nil, bestWave: [:], unlocked: [PaddyRules.maps[0].id])
    }

    var run: Run?
    var bestWave: [String: Int]
    var unlocked: Set<String>

    var record: Int { bestWave.values.max() ?? 0 }

    func isUnlocked(_ map: String) -> Bool {
        unlocked.contains(map)
    }

    /// Wave `wave` began on `map`: the map's best, and the next map once
    /// this one reaches `unlockWave`.
    mutating func reached(wave: Int, on map: String) {
        bestWave[map] = max(bestWave[map] ?? 0, wave)
        openEarned()
    }

    private mutating func openEarned() {
        for (index, map) in PaddyRules.maps.enumerated().dropLast()
            where (bestWave[map.id] ?? 0) >= PaddyRules.unlockWave {
            unlocked.insert(PaddyRules.maps[index + 1].id)
        }
    }

    /// Best waves the maximum and maps a union, so neither device loses a
    /// map; the run in progress is the newer device's.
    static func merge(newer: PaddySave, older: PaddySave) -> PaddySave {
        var merged = newer
        merged.bestWave = newer.bestWave.merging(older.bestWave, uniquingKeysWith: max)
        merged.unlocked = newer.unlocked.union(older.unlocked)
        return merged
    }

    /// Maps, plots and towers this version doesn't know drop out; numbers
    /// an edited save could break are pulled back into range.
    mutating func dropUnknownContent() {
        let known = Set(PaddyRules.maps.map(\.id))
        bestWave = bestWave.filter { known.contains($0.key) && $0.value > 0 }
        unlocked = unlocked.intersection(known).union([PaddyRules.maps[0].id])
        openEarned()
        guard var run, let map = PaddyRules.map(id: run.map) else {
            run = nil
            return
        }
        let plots = Set(map.slots.map(\.id))
        run.towers = run.towers.filter { plots.contains($0.key) && PaddyRules.Tower(rawValue: $0.value.kind) != nil }
            .mapValues {
                Built(kind: $0.kind, level: min(max($0.level, 1), PaddyRules.maxLevel), spent: max($0.spent, 0))
            }
        run.wave = max(run.wave, 1)
        run.coins = max(run.coins, 0)
        run.barn = min(max(run.barn, 1), PaddyRules.barnHP)
        self.run = run
    }
}
