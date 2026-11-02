import Foundation

/// Beetle Brigade's save: the run in progress and what outlasts it. The best
/// stage also goes to `ScoreStore` as the game's record.
nonisolated struct BeetlesSave: GameSave, Equatable {
    /// One evolution line, saved under its `BeetlesRules.Line` raw value.
    nonisolated struct LineState: Codable, Equatable {
        var tier: Int
        var level: Int
        /// Its share of the hatch pool: 1, or 3 once favored.
        var weight: Int
    }

    static let schema = 1
    nonisolated static var initial: BeetlesSave {
        BeetlesSave(stage: 1, bestStage: 1, runBest: 1, honey: 0,
                    lines: Dictionary(uniqueKeysWithValues: BeetlesRules.Line.allCases.map {
                        ($0.rawValue, LineState(tier: 1, level: 0, weight: 1))
                    }),
                    sap: 0, dex: [], hatchLevel: 0, savedAt: 0, farming: false, emergences: 0)
    }

    var stage: Int
    /// Across emergences: the record.
    var bestStage: Int
    /// This run's best, which the sap and the evolution gates go by: the
    /// stage itself drops back one when a boss gets away.
    var runBest: Int
    var honey: Double
    var lines: [String: LineState]
    var sap: Int
    /// Species ids ever hatched.
    var dex: Set<String>
    var hatchLevel: Int
    /// Seconds since 1970 at the last save; offline earnings count from it.
    var savedAt: Double
    /// Looping the stage below a boss that got away, until challenged again.
    var farming: Bool
    var emergences: Int

    func line(_ line: BeetlesRules.Line) -> LineState {
        lines[line.rawValue] ?? LineState(tier: 1, level: 0, weight: 1)
    }

    /// Devices merge by the newer run, but the dex is a union and the sap and
    /// the record a maximum, so neither device's lasting progress is lost.
    static func merge(newer: BeetlesSave, older: BeetlesSave) -> BeetlesSave {
        var merged = newer
        merged.dex = newer.dex.union(older.dex)
        merged.sap = max(newer.sap, older.sap)
        merged.bestStage = max(newer.bestStage, older.bestStage)
        return merged
    }

    /// Lines and species this version doesn't know drop out; numbers an
    /// edited save could break are pulled back into range.
    mutating func dropUnknownContent() {
        lines = lines.filter { BeetlesRules.Line(rawValue: $0.key) != nil }
        for line in BeetlesRules.Line.allCases {
            var state = self.line(line)
            state.tier = min(max(state.tier, 1), BeetlesRules.tiers)
            state.level = max(state.level, 0)
            state.weight = min(max(state.weight, 1), BeetlesRules.favoredWeight)
            lines[line.rawValue] = state
        }
        dex = dex.intersection(BeetlesRules.allSpecies)
        stage = max(stage, 1)
        runBest = max(runBest, stage)
        bestStage = max(bestStage, runBest)
        hatchLevel = min(max(hatchLevel, 0), BeetlesRules.maxHatchLevel)
        sap = max(sap, 0)
        if !honey.isFinite || honey < 0 { honey = 0 }
    }
}

nonisolated extension BeetlesRules {
    /// What the beetles gathered while the app was closed.
    nonisolated struct Offline: Equatable {
        /// Seconds counted, after the cap.
        let seconds: TimeInterval
        let honey: Double
    }

    /// Half of what farming the current stage earns a second, for the time
    /// since the save, at most `offlineCap`. A clock set back earns nothing.
    static func offline(_ save: BeetlesSave, now: Date) -> Offline {
        let away = now.timeIntervalSince1970 - save.savedAt
        guard save.savedAt > 0, away > 0 else { return Offline(seconds: 0, honey: 0) }
        let seconds = min(away, offlineCap)
        return Offline(seconds: seconds, honey: farmRate(save) * offlineShare * seconds)
    }

    /// Seconds of fight `farmRate` measures.
    static let farmSample = 60.0

    /// Honey a second from farming the stage the save is on (the one below,
    /// if that's a boss), measured by running the fight itself: a full
    /// trunk, the free hatch point a second, no taps, a fixed seed.
    static func farmRate(_ save: BeetlesSave) -> Double {
        var farm = save
        if isBossStage(farm.stage) {
            farm.stage = max(1, farm.stage - 1)
        }
        farm.farming = true
        var game = Game(save: farm, seed: 1)
        game.fillField()
        let ticks = Int(farmSample / tick)
        for _ in 0..<ticks {
            game.step()
        }
        return game.honeyEarned / farmSample
    }
}
