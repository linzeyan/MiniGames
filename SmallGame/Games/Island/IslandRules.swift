import Foundation

/// Pure rules for "Island Tycoon": a ring of 28 tiles round an 8×8 board —
/// four corners, twenty lands in five color groups, four chance tiles. Roll
/// three dice, walk, buy what nobody owns, upgrade what you own, pay rent
/// on the rest. The game ends after 20 rounds, when someone finishes their
/// 8th lap, or when one player is left; the richest wins. No trading,
/// auctions or mortgages.
///
/// `Game` is a turn state machine: `roll` and `decide` change it and return
/// the `Event`s that happened, in order, for the scene to animate. The scene
/// never reaches into the state between them.
nonisolated enum IslandRules {
    typealias Character = IslandContent.Character
    typealias Card = IslandContent.Card

    static let tileCount = 28
    static let landCount = 20
    static let maxRounds = 20
    static let lapsToWin = 8
    static let diceCount = 3
    static let maxPlayers = 8
    static let salary = 200
    static let salesBonus = 100
    static let maxLevel = 3
    /// Rent as a share of the land's price, by level (index 0 unused).
    /// Steeper than the plan's 10/25/50%: with three dice the salary for
    /// seven-odd laps dwarfed every rent, and no strategy beat another.
    static let rentShare = [0, 0.20, 0.60, 1.20]
    static let upgradeShare = 0.5
    static let engineerDiscount = 0.75
    static let grandmaBonus = 1.1
    static let computerCash = 1500

    /// A person's starting cash after `cycle` cycles cleared: the more
    /// you've won, the leaner you start. Computers always start on 1500.
    static func startingCash(cycle: Int) -> Int {
        max(1500 - 100 * cycle, 800)
    }

    /// A new table: the people first, with the characters they picked,
    /// then the computers, dealt characters round the whole cast (the
    /// locked ones too: meeting them is how you learn what they do) and
    /// playing at the level the cycle earns.
    static func newGame(_ setup: IslandSave.Setup, cycle: Int, using rng: inout some RandomNumberGenerator) -> Game {
        let setup = setup.clamped
        let map = IslandContent.mapIndex(of: setup.map) ?? 0
        var players = (0..<setup.humans).map { seat in
            Player(character: Character(rawValue: setup.characters[seat]) ?? .student, isHuman: true, level: 0,
                   cash: startingCash(cycle: cycle))
        }
        let cast = Character.allCases.shuffled(using: &rng)
        for seat in 0..<setup.computers {
            players.append(Player(character: cast[seat % cast.count], isHuman: false,
                                  level: IslandAI.level(forCycle: cycle), cash: computerCash))
        }
        return Game(map: map, players: players, using: &rng)
    }

    /// The record after a finished game: one more cycle cleared when a
    /// person came first at a table with a computer on it; nil otherwise.
    static func record(after game: Game, cycle: Int) -> Int? {
        guard let winner = game.winner, game.players[winner].isHuman,
              game.players.contains(where: { !$0.isHuman }) else { return nil }
        return cycle + 1
    }

    // MARK: - The ring

    enum Tile: Equatable {
        case start
        case rest
        case typhoon
        case rail
        case chance
        case land(Int)
    }

    static let corners = [0, 7, 14, 21]

    /// Start at 0, then clockwise: one chance tile on each side, the lands
    /// filling the rest in order.
    static let tiles: [Tile] = {
        var tiles: [Tile] = []
        var land = 0
        for index in 0..<tileCount {
            switch index {
            case 0: tiles.append(.start)
            case 7: tiles.append(.rest)
            case 14: tiles.append(.typhoon)
            case 21: tiles.append(.rail)
            case 3, 11, 17, 25: tiles.append(.chance)
            default:
                tiles.append(.land(land))
                land += 1
            }
        }
        return tiles
    }()

    static let tileOfLand: [Int] = tiles.indices.compactMap { index in
        if case .land = tiles[index] { return index }
        return nil
    }

    static func group(of land: Int) -> Int { land / 4 }

    static func lands(inGroup group: Int) -> Range<Int> { group * 4..<group * 4 + 4 }

    static func nextCorner(after tile: Int) -> Int {
        corners.first { $0 > tile } ?? 0
    }

    // MARK: - State

    nonisolated struct Player: Equatable {
        var character: Character
        var isHuman: Bool
        /// The computer's strategy, 0…3 (see `IslandAI`); unused for people.
        var level: Int
        var cash: Int
        var position = 0
        var laps = 0
        /// Turns still to sit out (the typhoon, a jam, a typhoon day off).
        var waits = 0
        /// The cabbie's reroll, once a lap.
        var rerollUsed = false
        /// The temple keeper's blessing, once a lap.
        var blessingUsed = false
        var isOut = false
        /// Order of going bankrupt; later ranks higher.
        var outOrder: Int?
    }

    nonisolated struct Holding: Equatable {
        var owner: Int
        var level: Int
        /// Paid on upgrades, counted in the owner's assets.
        var spent: Int
    }

    enum Phase: String {
        case roll
        /// The cabbie may roll again before moving.
        case reroll
        case buy
        case upgrade
        case over
    }

    nonisolated enum Event: Equatable {
        case rolled(player: Int, dice: [Int])
        case rerolled(player: Int, dice: [Int])
        /// Walked `steps` tiles from `from`, one tile at a time (negative:
        /// backwards).
        case walked(player: Int, from: Int, steps: Int)
        /// Rode the train (or a card) straight to `to`.
        case jumped(player: Int, to: Int)
        case salary(player: Int, amount: Int)
        case bought(player: Int, land: Int, price: Int)
        case upgraded(player: Int, land: Int, level: Int, cost: Int)
        case rent(payer: Int, owner: Int, land: Int, amount: Int)
        case card(player: Int, card: Card)
        /// Cash from or to the bank.
        case cash(player: Int, amount: Int)
        case paid(from: Int, to: Int, amount: Int)
        case waits(player: Int)
        case blessed(player: Int)
        case sat(player: Int)
        case sold(player: Int, land: Int, amount: Int)
        case bankrupt(player: Int)
        case round(Int)
        case over
    }
}
