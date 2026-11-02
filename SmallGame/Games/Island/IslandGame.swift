import Foundation

nonisolated extension IslandRules {
    /// One game: the table, who owns what, whose turn and what's asked of
    /// them. The moves that change it are in `IslandMoves.swift`.
    nonisolated struct Game: Equatable {
        /// For the moves, whose extension doesn't see `IslandRules`' names.
        typealias Event = IslandRules.Event
        typealias Holding = IslandRules.Holding

        let map: Int
        var players: [Player]
        var holdings: [Holding?]
        var round = 1
        var turn = 0
        var deck: [Card]
        var phase = Phase.roll
        var dice: [Int] = []
        var outCount = 0

        /// A fresh game: everyone on Start, the chance deck shuffled.
        init(map: Int, players: [Player], using rng: inout some RandomNumberGenerator) {
            self.map = map
            self.players = players
            holdings = Array(repeating: nil, count: IslandRules.landCount)
            deck = Card.allCases.shuffled(using: &rng)
        }

        /// A game picked back up from a save; `IslandSave` checks it first.
        init(map: Int, players: [Player], holdings: [Holding?], round: Int, turn: Int, deck: [Card],
             phase: Phase, dice: [Int], outCount: Int) {
            self.map = map
            self.players = players
            self.holdings = holdings
            self.round = round
            self.turn = turn
            self.deck = deck
            self.phase = phase
            self.dice = dice
            self.outCount = outCount
        }

        var current: Player { players[turn] }

        var isOver: Bool { phase == .over }

        func price(of land: Int) -> Int { IslandContent.price(land: land, map: map) }

        func upgradeCost(of land: Int, for player: Int) -> Int {
            let share = IslandRules.upgradeShare
                * (players[player].character == .engineer ? IslandRules.engineerDiscount : 1)
            return Int((Double(price(of: land)) * share).rounded())
        }

        func ownsGroup(_ player: Int, of land: Int) -> Bool {
            IslandRules.lands(inGroup: IslandRules.group(of: land)).allSatisfy { holdings[$0]?.owner == player }
        }

        /// What landing on `land` costs anyone but its owner; 0 when unowned.
        func rent(of land: Int) -> Int {
            guard let holding = holdings[land] else { return 0 }
            var rent = Double(price(of: land)) * IslandRules.rentShare[holding.level]
            if ownsGroup(holding.owner, of: land) { rent *= 2 }
            if players[holding.owner].character == .grandma { rent *= IslandRules.grandmaBonus }
            return Int(rent.rounded())
        }

        /// Cash plus what the lands cost: price and upgrades.
        func assets(of player: Int) -> Int {
            players[player].cash + holdings.indices.reduce(0) { sum, land in
                guard let holding = holdings[land], holding.owner == player else { return sum }
                return sum + price(of: land) + holding.spent
            }
        }

        var activePlayers: [Int] { players.indices.filter { !players[$0].isOut } }

        /// Best first: players still in by assets (ties to the earlier
        /// seat), then the bankrupt, last out first.
        var standings: [Int] {
            let active = activePlayers.sorted { lhs, rhs in
                let (left, right) = (assets(of: lhs), assets(of: rhs))
                return left != right ? left > right : lhs < rhs
            }
            let out = players.indices.filter { players[$0].isOut }
                .sorted { (players[$0].outOrder ?? 0) > (players[$1].outOrder ?? 0) }
            return active + out
        }

        var winner: Int? { isOver ? standings.first : nil }

        /// The land under the player whose turn it is, when that's what
        /// they're deciding about.
        var decisionLand: Int? {
            guard phase == .buy || phase == .upgrade, case .land(let land) = IslandRules.tiles[current.position]
            else { return nil }
            return land
        }
    }
}
