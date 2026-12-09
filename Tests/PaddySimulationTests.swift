import Testing
@testable import SmallGame

/// The difficulty promise played out: a plain player who puts a slingshot
/// on every plot and upgrades whenever it can holds the first 40 waves on
/// every map, yet no fixed board holds forever.
struct PaddySimulationTests {
    /// Plays the slingshot bot until wave `wave` begins or the barn falls.
    private func play(_ map: PaddyRules.Map, until wave: Int) -> PaddyRules.Game {
        var game = PaddyRules.Game(map: map)
        let bot = PaddyRules.Bot()
        while !game.isOver, game.wave < wave {
            bot.act(on: &game)
            game.step()
        }
        return game
    }

    @Test(arguments: PaddyRules.maps.map(\.id))
    func theSlingshotBotHoldsFortyWaves(map id: String) throws {
        let map = try #require(PaddyRules.map(id: id))
        let game = play(map, until: 41)
        #expect(!game.isOver)
        #expect(game.wave == 41)
        #expect(game.barn > PaddyRules.barnHP / 2, "\(id): barn \(game.barn) after 40 waves")
    }

    /// Past wave 200 the critters outgrow a fully upgraded board.
    @Test(arguments: PaddyRules.maps.map(\.id))
    func theSlingshotBotFallsInTheEnd(map id: String) throws {
        let map = try #require(PaddyRules.map(id: id))
        let game = play(map, until: 600)
        #expect(game.isOver)
        #expect(game.wave > 100, "\(id): fell at wave \(game.wave)")
        #expect(game.towers.values.allSatisfy { $0.level == PaddyRules.maxLevel })
    }

    /// The demo bot plays its mixed towers through the boss waves, so the
    /// on-screen demo shows a run rather than a quick loss.
    @Test func theDemoBotReachesWaveFifty() {
        for map in PaddyRules.maps {
            var game = PaddyRules.Game(map: map)
            while !game.isOver, game.wave < 50 {
                PaddyRules.Bot.demo.act(on: &game)
                game.step()
            }
            #expect(!game.isOver, "\(map.id): demo fell at wave \(game.wave)")
        }
    }
}
