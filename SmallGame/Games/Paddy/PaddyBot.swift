import Foundation

nonisolated extension PaddyRules {
    /// A plain player: fills every plot in order, then upgrades the lowest
    /// tower whenever the coins cover it. The balance tests play it with
    /// slingshots only; the demo cycles `kinds` and calls waves early.
    struct Bot {
        var kinds: [Tower] = [.slingshot]
        var callsEarly = false

        static let demo = Bot(kinds: [.slingshot, .goose, .firecracker, .scarecrow, .slingshot], callsEarly: true)

        func act(on game: inout Game) {
            if let slot = game.map.slots.indices.first(where: { game.towers[$0] == nil }) {
                game.build(kinds[slot % kinds.count], at: slot)
            } else if let slot = game.towers.keys.sorted().min(by: {
                (game.towers[$0]?.level ?? 0) < (game.towers[$1]?.level ?? 0)
            }) {
                game.upgrade(at: slot)
            }
            if callsEarly, game.foes.isEmpty, game.countdown != nil {
                game.callWave()
            }
        }
    }

    /// Debug: the run the demo bot has when wave `wave` begins on `map`
    /// (or the last wave it began, if the barn fell first).
    static func played(_ map: Map, upTo wave: Int) -> PaddySave.Run {
        var game = Game(map: map)
        let bot = Bot.demo
        while !game.isOver, game.wave < wave {
            bot.act(on: &game)
            game.step()
        }
        return game.checkpoint
    }
}
