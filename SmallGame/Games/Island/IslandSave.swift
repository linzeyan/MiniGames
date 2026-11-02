import Foundation

/// Island Tycoon's save: the last table set up, and the game in progress if
/// there is one — every player, every land's owner and level, the round and
/// the chance deck's order, never a seed. Cycles cleared live in
/// `ScoreStore` as the game's record, and the unlocks are worked out from
/// that, so nothing here can lose them.
nonisolated struct IslandSave: GameSave, Equatable {
    static let schema = 1
    static var initial: IslandSave { IslandSave(setup: .standard, game: nil) }

    var setup: Setup
    var game: SavedGame?

    /// Who's at the table and where.
    nonisolated struct Setup: Codable, Equatable {
        var humans: Int
        var computers: Int
        /// One character id per person, in seat order.
        var characters: [String]
        var map: String

        static let standard = Setup(humans: 1, computers: 3, characters: [IslandContent.Character.student.rawValue],
                                    map: IslandContent.maps[0].id)

        /// Within the table's limits — one or two people, at least one
        /// computer, eight seats — and one character per person.
        var clamped: Setup {
            var setup = self
            setup.humans = min(max(humans, 1), 2)
            setup.computers = min(max(computers, 1), IslandRules.maxPlayers - setup.humans)
            while setup.characters.count < setup.humans {
                setup.characters.append(IslandContent.Character.student.rawValue)
            }
            return setup
        }
    }

    nonisolated struct SavedPlayer: Codable, Equatable {
        var character: String
        var human: Bool
        var level: Int
        var cash: Int
        var position: Int
        var laps: Int
        var waits: Int
        var rerollUsed: Bool
        var blessingUsed: Bool
        var out: Bool
        var outOrder: Int?
    }

    nonisolated struct SavedLand: Codable, Equatable {
        var owner: Int
        var level: Int
        var spent: Int
    }

    nonisolated struct SavedGame: Codable, Equatable {
        var map: String
        var round: Int
        var turn: Int
        /// `roll`, `reroll`, `buy` or `upgrade`: a question left open is
        /// still open when the game comes back, so quitting can't undo a roll.
        var phase: String
        var dice: [Int]
        var players: [SavedPlayer]
        /// Owned lands only, by land id.
        var lands: [String: SavedLand]
        /// Chance card ids, top first.
        var deck: [String]
        var outCount: Int
    }

    /// Unknown ids drop out: a removed character becomes the student, a
    /// removed card leaves the deck (a new one joins its bottom), a removed
    /// land is no longer owned, and a game on a removed map is dropped.
    mutating func dropUnknownContent() {
        let characters = Set(IslandContent.Character.allCases.map(\.rawValue))
        let student = IslandContent.Character.student.rawValue
        setup.characters = setup.characters.map { characters.contains($0) ? $0 : student }
        if IslandContent.mapIndex(of: setup.map) == nil { setup.map = IslandContent.maps[0].id }
        guard var game else { return }
        guard let map = IslandContent.mapIndex(of: game.map) else {
            self.game = nil
            return
        }
        let lands = Set(IslandContent.maps[map].lands)
        game.lands = game.lands.filter { lands.contains($0.key) }
        for index in game.players.indices where !characters.contains(game.players[index].character) {
            game.players[index].character = student
        }
        let cards = IslandContent.Card.allCases.map(\.rawValue)
        game.deck = game.deck.filter(cards.contains)
        game.deck += cards.filter { !game.deck.contains($0) }
        self.game = game
    }
}

nonisolated extension IslandSave.SavedGame {
    init(_ game: IslandRules.Game) {
        let lands = IslandContent.maps[game.map].lands
        map = IslandContent.maps[game.map].id
        round = game.round
        turn = game.turn
        phase = game.phase.rawValue
        dice = game.dice
        players = game.players.map { player in
            IslandSave.SavedPlayer(character: player.character.rawValue, human: player.isHuman, level: player.level,
                                   cash: player.cash, position: player.position, laps: player.laps,
                                   waits: player.waits, rerollUsed: player.rerollUsed,
                                   blessingUsed: player.blessingUsed, out: player.isOut, outOrder: player.outOrder)
        }
        var owned: [String: IslandSave.SavedLand] = [:]
        for (land, holding) in game.holdings.enumerated() {
            if let holding {
                owned[lands[land]] = IslandSave.SavedLand(owner: holding.owner, level: holding.level,
                                                          spent: holding.spent)
            }
        }
        self.lands = owned
        deck = game.deck.map(\.rawValue)
        outCount = game.outCount
    }

    /// The game to play on, or nil when the save doesn't hold together (a
    /// hand-edited or truncated save would otherwise index out of range on
    /// every launch). Expects `dropUnknownContent` to have run.
    func restored() -> IslandRules.Game? {
        guard let map = IslandContent.mapIndex(of: map),
              (2...IslandRules.maxPlayers).contains(players.count),
              players.indices.contains(turn), !players[turn].out,
              (1...IslandRules.maxRounds).contains(round),
              let phase = IslandRules.Phase(rawValue: phase), phase != .over,
              dice.allSatisfy((1...6).contains),
              phase != .reroll || dice.count == IslandRules.diceCount
        else { return nil }
        var restoredPlayers: [IslandRules.Player] = []
        for saved in players {
            guard let character = IslandContent.Character(rawValue: saved.character),
                  (0..<IslandRules.tileCount).contains(saved.position), saved.cash >= 0,
                  IslandAI.levels.contains(saved.level), saved.laps >= 0, saved.waits >= 0 else { return nil }
            var player = IslandRules.Player(character: character, isHuman: saved.human, level: saved.level,
                                            cash: saved.cash)
            player.position = saved.position
            player.laps = saved.laps
            player.waits = saved.waits
            player.rerollUsed = saved.rerollUsed
            player.blessingUsed = saved.blessingUsed
            player.isOut = saved.out
            player.outOrder = saved.outOrder
            restoredPlayers.append(player)
        }
        let landIDs = IslandContent.maps[map].lands
        var holdings: [IslandRules.Holding?] = Array(repeating: nil, count: IslandRules.landCount)
        for (id, saved) in lands {
            guard let land = landIDs.firstIndex(of: id), players.indices.contains(saved.owner),
                  !players[saved.owner].out, (1...IslandRules.maxLevel).contains(saved.level) else { return nil }
            holdings[land] = IslandRules.Holding(owner: saved.owner, level: saved.level, spent: saved.spent)
        }
        let deck = self.deck.compactMap(IslandContent.Card.init(rawValue:))
        guard deck.count == IslandContent.Card.allCases.count else { return nil }
        let game = IslandRules.Game(map: map, players: restoredPlayers, holdings: holdings, round: round, turn: turn,
                                    deck: deck, phase: phase, dice: dice, outCount: outCount)
        // A buy or an upgrade has to be about the land underfoot.
        if phase == .buy || phase == .upgrade, game.decisionLand == nil { return nil }
        return game
    }
}
