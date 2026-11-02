import Foundation

nonisolated extension QuestRules {
    /// The demo player: levels the cheapest party hero it can afford, goes
    /// back to challenge after two waves of farming, and — unless the balance
    /// test turns them off — wears the best gear, merges, adds stars and lets
    /// the ultimates fire on their own. The scene's `-quest.demo` and the
    /// balance tests both play with it.
    nonisolated struct Bot {
        /// Off: the player who only ever levels up, the one the first forty
        /// stages must still let through.
        var usesGear = true
        var usesStars = true
        var usesUltimates = true
        static let farmBeforeRetry = 2

        /// One tick's worth of play, before `step`.
        func act(on game: inout Game) {
            if game.save.autoUltimate != usesUltimates {
                game.setAutoUltimate(usesUltimates)
            }
            if usesGear, game.ticks % 10 == 0 {
                game.mergeGear()
                game.equipBest()
            }
            if usesStars {
                for hero in game.save.joined where game.save.canStarUp(hero) {
                    game.starUp(hero)
                }
            }
            while let (hero, cost) = cheapest(in: game), cost <= game.save.coins {
                game.levelUp(hero)
            }
            if game.canChallenge, game.farmedWaves >= Self.farmBeforeRetry {
                game.challenge()
            }
        }

        func cheapest(in game: Game) -> (Hero, Double)? {
            game.save.partyHeroes.compactMap { hero in game.save.levelCost(hero).map { (hero, $0) } }
                .min { $0.1 < $1.1 }
        }
    }

    /// Debug: a fresh save the demo bot has played until it reached `stage`
    /// (or two hours of play ran out), keeping the record of `save`.
    static func played(upTo stage: Int, keeping save: QuestSave) -> QuestSave {
        var fresh = QuestSave.initial
        fresh.bestStage = save.bestStage
        var game = Game(save: fresh, seed: 1)
        let bot = Bot()
        for _ in 0..<ticks(2 * 3600) where game.save.stage < stage {
            bot.act(on: &game)
            game.step()
        }
        var played = game.save
        played.stage = max(played.stage, stage)
        played.bestStage = max(played.bestStage, played.stage)
        played.farming = false
        return played
    }
}
