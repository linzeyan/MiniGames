import Foundation

nonisolated extension BeetlesRules {
    /// The demo player: taps every tick, buys the cheapest upgrade it can
    /// afford, goes back for a boss after two waves of farming, and emerges
    /// the moment it may. The scene's `-beetles.demo` and the balance tests
    /// both play with it.
    nonisolated struct Bot {
        enum Purchase: Equatable {
            case level(Line)
            case evolve(Line)
            case hatch
        }

        /// The balance test turns emerging off to measure one run alone.
        var emerges = true
        /// Ticks between taps: 1 is the demo's ten taps a second; the
        /// balance test also plays a leisurely tapper, who must still clear
        /// the first forty stages.
        var tapEvery = 1
        static let farmBeforeRetry = 2

        /// One tick's worth of play, before `step`.
        func act(on game: inout Game) {
            if game.ticks % tapEvery == 0 { game.tap() }
            while let (purchase, cost) = cheapest(in: game), cost <= game.save.honey {
                buy(purchase, in: &game)
            }
            if game.canChallengeBoss, game.farmedWaves >= Self.farmBeforeRetry {
                game.challengeBoss()
            }
            if emerges, game.save.sapOnEmerging > 0 {
                game.emerge()
            }
        }

        func cheapest(in game: Game) -> (Purchase, Double)? {
            var options: [(Purchase, Double)] = Line.allCases.map { (.level($0), game.save.levelCost($0)) }
            for line in Line.allCases {
                if let cost = game.save.evolveCost(line), game.save.evolveLock(line) == nil {
                    options.append((.evolve(line), cost))
                }
            }
            if let cost = game.save.hatchUpgradeCost {
                options.append((.hatch, cost))
            }
            return options.min { $0.1 < $1.1 }
        }

        private func buy(_ purchase: Purchase, in game: inout Game) {
            switch purchase {
            case let .level(line): game.levelUp(line)
            case let .evolve(line): game.evolve(line)
            case .hatch: game.upgradeHatch()
            }
        }
    }

    /// Debug: a fresh run the bot has played until it reached `stage` (or two
    /// hours of play ran out), keeping the record, sap and dex of `save`.
    static func played(upTo stage: Int, keeping save: BeetlesSave) -> BeetlesSave {
        var fresh = BeetlesSave.initial
        fresh.sap = save.sap
        fresh.bestStage = save.bestStage
        fresh.dex = save.dex
        fresh.emergences = save.emergences
        var game = Game(save: fresh, seed: 1)
        let bot = Bot(emerges: false)
        for _ in 0..<Int(2 * 3600 / tick) where game.save.runBest < stage {
            bot.act(on: &game)
            game.step()
        }
        var played = game.save
        played.stage = stage
        played.runBest = max(played.runBest, stage)
        played.bestStage = max(played.bestStage, stage)
        played.farming = false
        return played
    }
}
