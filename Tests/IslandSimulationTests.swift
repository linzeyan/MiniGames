import Foundation
import Testing
@testable import SmallGame

/// Whole games played by the computer: the numbers the rules were tuned to.
struct IslandSimulationTests {
    private typealias Rules = IslandRules
    private typealias Game = IslandRules.Game
    private typealias Player = IslandRules.Player

    /// Eight computers, 500 games: the 8-lap finish cuts some games short —
    /// but not most (10–40% end before round 20), nobody ever finishes with
    /// the whole table bankrupt, and the run fits a Debug test.
    @Test func eightComputersFiveHundredGames() {
        let clock = ContinuousClock()
        var early = 0
        var rounds = 0
        let elapsed = clock.measure {
            for seed in 1...500 {
                var rng = SeededRandom(seed: UInt64(seed) &* 7919)
                let seats = (0..<8).map { seat in
                    Player(character: IslandContent.Character.allCases[seat % 6], isHuman: false, level: 3,
                           cash: Rules.computerCash)
                }
                var table = Game(map: seed % 5, players: seats, using: &rng)
                IslandAI.playComputers(&table, using: &rng)
                #expect(table.isOver)
                #expect(!table.activePlayers.isEmpty, "seed \(seed)")
                if table.round < Rules.maxRounds { early += 1 }
                rounds += table.round
            }
        }
        print("island sim: \(early)/500 end before round 20, mean round \(Double(rounds) / 500), \(elapsed)")
        #expect((50...200).contains(early), "\(early)/500 ended before round 20")
        #expect(elapsed < .seconds(20))
    }

    /// The cycle-0 table really is easier: at a four-seat table of two
    /// level-0 and two level-3 computers, seats alternating, a level-0 one
    /// comes first in under 35% of 400 games (an even table would be 50%).
    /// One-on-one the gap is smaller, but level 3 still wins most.
    @Test func cycleZeroComputersLoseToCycleThree() {
        func winsForLevelZero(seats: Int, games: Int) -> Int {
            (1...games).filter { seed in
                let levels = (0..<seats).map { ($0 + seed) % 2 == 0 ? 0 : 3 }
                var rng = SeededRandom(seed: UInt64(seed) &* 104_729)
                let players = levels.map { Player(character: .student, isHuman: false, level: $0, cash: 1500) }
                var table = Game(map: seed % 5, players: players, using: &rng)
                IslandAI.playComputers(&table, using: &rng)
                return table.winner.map { levels[$0] == 0 } ?? false
            }.count
        }
        let table = winsForLevelZero(seats: 4, games: 400)
        let duel = winsForLevelZero(seats: 2, games: 400)
        print("island ladder: level 0 wins \(table)/400 at four seats, \(duel)/400 one-on-one")
        #expect(table < 140)
        #expect(duel < 180)
    }

    /// The same seed plays the same game, so a demo or a bug replays.
    @Test func sameSeedSameGame() {
        func play() -> Game {
            var rng = SeededRandom(seed: 99)
            var table = Rules.newGame(.standard, cycle: 1, using: &rng)
            for index in table.players.indices {
                table.players[index].isHuman = false
            }
            IslandAI.playComputers(&table, using: &rng)
            return table
        }
        #expect(play() == play())
    }
}
