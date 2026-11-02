import Foundation

/// The computer players' choices, one strategy per level; the level is the
/// cycles the person has cleared, capped at 3, so each win brings a smarter
/// table:
/// - 0: buys and upgrades on a 60% coin; rerolls on a whim.
/// - 1: collects color groups — always buys into a group no rival holds,
///   otherwise 80% — upgrades 80%, and rerolls away from a stiff rent or
///   the typhoon.
/// - 2: buys and upgrades whenever it keeps cash for the dearest rent on
///   the board; a buy that completes a group goes ahead regardless.
/// - 3: also blocks a group a rival is one land short of, and upgrades a
///   full group (the high rents) even into its reserve.
nonisolated enum IslandAI {
    typealias Game = IslandRules.Game

    static let levels = 0...3
    static let carelessChance = 0.6
    static let collectorChance = 0.8
    /// A rent this high is worth the cabbie's reroll.
    static let rerollRent = 60

    static func level(forCycle cycle: Int) -> Int { min(max(cycle, 0), levels.upperBound) }

    /// Yes or no to the question `game.phase` asks the current player.
    static func decide(_ game: Game, using rng: inout some RandomNumberGenerator) -> Bool {
        let level = game.current.level
        switch game.phase {
        case .reroll: return wantsReroll(game, level: level, using: &rng)
        case .buy: return wantsToBuy(game, level: level, using: &rng)
        case .upgrade: return wantsToUpgrade(game, level: level, using: &rng)
        case .roll, .over: return false
        }
    }

    private static func wantsReroll(_ game: Game, level: Int, using rng: inout some RandomNumberGenerator) -> Bool {
        if level == 0 { return rng.nextUnit() < 0.5 }
        let target = (game.current.position + game.dice.reduce(0, +)) % IslandRules.tileCount
        switch IslandRules.tiles[target] {
        case .typhoon: return true
        case .land(let land):
            guard let holding = game.holdings[land], holding.owner != game.turn else { return false }
            return game.rent(of: land) >= rerollRent
        default: return false
        }
    }

    private static func wantsToBuy(_ game: Game, level: Int, using rng: inout some RandomNumberGenerator) -> Bool {
        guard let land = game.decisionLand else { return false }
        let group = IslandRules.lands(inGroup: IslandRules.group(of: land))
        let rivals = Set(group.compactMap { game.holdings[$0]?.owner }.filter { $0 != game.turn })
        switch level {
        case 0:
            return rng.nextUnit() < carelessChance
        case 1:
            return rivals.isEmpty || rng.nextUnit() < collectorChance
        default:
            let mine = group.filter { game.holdings[$0]?.owner == game.turn }.count
            if rivals.isEmpty, mine == 3 { return true }
            if level >= 3, rivals.count == 1, let rival = rivals.first,
               group.filter({ game.holdings[$0]?.owner == rival }).count == 3 {
                return true
            }
            return game.current.cash - game.price(of: land) >= reserve(game)
        }
    }

    private static func wantsToUpgrade(_ game: Game, level: Int,
                                       using rng: inout some RandomNumberGenerator) -> Bool {
        guard let land = game.decisionLand else { return false }
        switch level {
        case 0: return rng.nextUnit() < carelessChance
        case 1: return rng.nextUnit() < collectorChance
        default:
            if level >= 3, game.ownsGroup(game.turn, of: land) { return true }
            return game.current.cash - game.upgradeCost(of: land, for: game.turn) >= reserve(game)
        }
    }

    /// Enough to pay the dearest rent anyone else could charge.
    static func reserve(_ game: Game) -> Int {
        (0..<IslandRules.landCount).reduce(0) { dearest, land in
            guard let holding = game.holdings[land], holding.owner != game.turn else { return dearest }
            return max(dearest, game.rent(of: land))
        }
    }

    /// Plays every computer turn until a person is to move or the game is
    /// over; `onEvents` sees each step's events in order.
    static func playComputers(_ game: inout Game, using rng: inout some RandomNumberGenerator,
                              onEvents: ([IslandRules.Event]) -> Void = { _ in }) {
        while !game.isOver, !game.current.isHuman {
            onEvents(step(&game, using: &rng))
        }
    }

    /// One action by whoever is to move, as the computer would choose it.
    static func step(_ game: inout Game, using rng: inout some RandomNumberGenerator) -> [IslandRules.Event] {
        if game.phase == .roll { return game.roll(using: &rng) }
        let yes = decide(game, using: &rng)
        return game.decide(yes, using: &rng)
    }
}

extension RandomNumberGenerator {
    /// Uniform in [0, 1) from any generator, so the AI runs on the seeded one
    /// in tests and the system one alike.
    nonisolated mutating func nextUnit() -> Double {
        Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
    }
}
