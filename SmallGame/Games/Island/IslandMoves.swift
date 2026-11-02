import Foundation

/// The moves: a roll and the answer to a question, each playing the turn on
/// until it ends or asks something; everything else here is what they set
/// off.
nonisolated extension IslandRules.Game {
    /// Rolls the dice for the player whose turn it is and plays the
    /// turn out until it's done or needs a decision.
    mutating func roll(using rng: inout some RandomNumberGenerator) -> [Event] {
        guard phase == .roll else { return [] }
        dice = Self.throwDice(using: &rng)
        var events: [Event] = [.rolled(player: turn, dice: dice)]
        if current.character == .taxi, !current.rerollUsed {
            phase = .reroll
            return events
        }
        events += walk(dice.reduce(0, +), using: &rng)
        return events
    }

    /// Answers the open question: reroll (cabbie), buy, or upgrade.
    mutating func decide(_ yes: Bool, using rng: inout some RandomNumberGenerator) -> [Event] {
        var events: [Event] = []
        switch phase {
        case .reroll:
            phase = .roll
            if yes {
                players[turn].rerollUsed = true
                dice = Self.throwDice(using: &rng)
                events.append(.rerolled(player: turn, dice: dice))
            }
            return events + walk(dice.reduce(0, +), using: &rng)
        case .buy:
            if yes, let land = decisionLand, holdings[land] == nil, current.cash >= price(of: land) {
                let price = price(of: land)
                players[turn].cash -= price
                holdings[land] = Holding(owner: turn, level: 1, spent: 0)
                events.append(.bought(player: turn, land: land, price: price))
            }
        case .upgrade:
            if yes, let land = decisionLand, let holding = holdings[land], holding.owner == turn,
               holding.level < IslandRules.maxLevel {
                let cost = upgradeCost(of: land, for: turn)
                if current.cash >= cost {
                    players[turn].cash -= cost
                    holdings[land]?.level += 1
                    holdings[land]?.spent += cost
                    events.append(.upgraded(player: turn, land: land, level: holding.level + 1, cost: cost))
                }
            }
        case .roll, .over:
            return []
        }
        return events + endTurn()
    }

    /// One draw per die, so a test can script the faces. The modulo's
    /// bias over 2⁶⁴ values is far below anything a player could feel.
    private static func throwDice(using rng: inout some RandomNumberGenerator) -> [Int] {
        (0..<IslandRules.diceCount).map { _ in Int(rng.next() % 6) + 1 }
    }

    /// Steps along the ring, paid at every Start passed; then whatever
    /// the tile does.
    private mutating func walk(_ steps: Int, using rng: inout some RandomNumberGenerator,
                               depth: Int = 0) -> [Event] {
        let from = current.position
        var events: [Event] = [.walked(player: turn, from: from, steps: steps)]
        let raw = from + steps
        players[turn].position = (raw % IslandRules.tileCount + IslandRules.tileCount) % IslandRules.tileCount
        if steps > 0 {
            events += passStart(times: raw / IslandRules.tileCount)
        }
        if isOver { return events }
        return events + land(using: &rng, depth: depth)
    }

    private mutating func jump(to tile: Int, using rng: inout some RandomNumberGenerator,
                               depth: Int) -> [Event] {
        let from = current.position
        var events: [Event] = [.jumped(player: turn, to: tile)]
        players[turn].position = tile
        if tile <= from { events += passStart(times: 1) }
        if isOver { return events }
        return events + land(using: &rng, depth: depth)
    }

    /// Pay day, a new lap (the cabbie's reroll and the keeper's blessing
    /// come back), and the end of the game on the 8th.
    private mutating func passStart(times: Int) -> [Event] {
        guard times > 0 else { return [] }
        var events: [Event] = []
        for _ in 0..<times {
            let pay = IslandRules.salary + (current.character == .sales ? IslandRules.salesBonus : 0)
            players[turn].cash += pay
            players[turn].laps += 1
            events.append(.salary(player: turn, amount: pay))
        }
        players[turn].rerollUsed = false
        players[turn].blessingUsed = false
        if current.laps >= IslandRules.lapsToWin {
            phase = .over
            events.append(.over)
        }
        return events
    }

    /// What the tile under the current player does. Cards can move them
    /// on to another tile; `depth` stops a chain of those.
    private mutating func land(using rng: inout some RandomNumberGenerator, depth: Int) -> [Event] {
        switch IslandRules.tiles[current.position] {
        case .start, .rest:
            return endTurn()
        case .typhoon:
            return wait(turn) + endTurn()
        case .rail:
            return jump(to: IslandRules.nextCorner(after: current.position), using: &rng, depth: depth + 1)
        case .chance:
            return depth > 2 ? endTurn() : draw(using: &rng, depth: depth)
        case .land(let land):
            guard let holding = holdings[land] else {
                if current.cash >= price(of: land) {
                    phase = .buy
                    return []
                }
                return endTurn()
            }
            if holding.owner == turn {
                if holding.level < IslandRules.maxLevel, current.cash >= upgradeCost(of: land, for: turn) {
                    phase = .upgrade
                    return []
                }
                return endTurn()
            }
            let payer = turn
            let (paid, tail) = charge(payer, rent(of: land), to: holding.owner)
            return [.rent(payer: payer, owner: holding.owner, land: land, amount: paid)] + tail
                + (isOver ? [] : endTurn())
        }
    }

    /// The typhoon, a jam: sit out the next turn, unless the keeper's
    /// blessing turns it away.
    private mutating func wait(_ player: Int) -> [Event] {
        if players[player].character == .keeper, !players[player].blessingUsed {
            players[player].blessingUsed = true
            return [.blessed(player: player)]
        }
        players[player].waits = 1
        return [.waits(player: player)]
    }

    private mutating func draw(using rng: inout some RandomNumberGenerator, depth: Int) -> [Event] {
        let card = deck.removeFirst()
        deck.append(card)
        let events: [Event] = [.card(player: turn, card: card)]
        if card.isBad, current.character == .keeper, !current.blessingUsed {
            players[turn].blessingUsed = true
            return events + [.blessed(player: turn)] + endTurn()
        }
        switch card.effect {
        case .forward(let steps):
            return events + walk(steps, using: &rng, depth: depth + 1)
        case .back(let steps):
            return events + walk(-steps, using: &rng, depth: depth + 1)
        case .toStart:
            return events + jump(to: 0, using: &rng, depth: depth + 1)
        case .nextCorner:
            return events + jump(to: IslandRules.nextCorner(after: current.position), using: &rng,
                                 depth: depth + 1)
        default:
            let settled = events + settle(card.effect)
            return settled + (isOver ? [] : endTurn())
        }
    }

    /// A card that leaves the drawer where they stand: cash in or out,
    /// waiting, money between players.
    private mutating func settle(_ effect: IslandContent.Effect) -> [Event] {
        let drawer = turn
        var events: [Event] = []
        switch effect {
        case .gain(let amount):
            players[drawer].cash += amount
            events.append(.cash(player: drawer, amount: amount))
        case .pay(let amount):
            let (paid, tail) = charge(drawer, amount, to: nil)
            events += [.cash(player: drawer, amount: -paid)] + tail
        case .wait:
            events += wait(drawer)
        case .everyoneWaits:
            for player in activePlayers {
                events += wait(player)
            }
        case .collectFromEach(let amount):
            for player in activePlayers where player != drawer && !isOver {
                let (paid, tail) = charge(player, amount, to: drawer)
                events += [.paid(from: player, to: drawer, amount: paid)] + tail
            }
        case .payEach(let amount):
            for player in activePlayers where player != drawer && !isOver && !players[drawer].isOut {
                let (paid, tail) = charge(drawer, amount, to: player)
                events += [.paid(from: drawer, to: player, amount: paid)] + tail
            }
        case .perUpgrade(let amount):
            let upgrades = holdings.reduce(0) { sum, holding in
                guard let holding, holding.owner == drawer else { return sum }
                return sum + holding.level - 1
            }
            if upgrades > 0 {
                let (paid, tail) = charge(drawer, amount * upgrades, to: nil)
                events += [.cash(player: drawer, amount: -paid)] + tail
            }
        case .forward, .back, .toStart, .nextCorner:
            break
        }
        return events
    }

    /// Takes `amount` from `player`, selling lands back to the bank to
    /// cover it; whoever can't cover it even then is out, and the
    /// creditor gets only what there was. Returns the sum paid and what
    /// happened after the payment: sales, bankruptcy, the end.
    private mutating func charge(_ player: Int, _ amount: Int, to creditor: Int?) -> (Int, [Event]) {
        players[player].cash -= amount
        var sales: [Event] = []
        while players[player].cash < 0, let land = landToSell(for: player) {
            let value = price(of: land)
            holdings[land] = nil
            players[player].cash += value
            sales.append(.sold(player: player, land: land, amount: value))
        }
        var paid = amount
        var tail: [Event] = []
        if players[player].cash < 0 {
            paid += players[player].cash
            players[player].cash = 0
            players[player].isOut = true
            outCount += 1
            players[player].outOrder = outCount
            tail.append(.bankrupt(player: player))
            if activePlayers.count <= 1 {
                phase = .over
                tail.append(.over)
            }
        }
        if let creditor { players[creditor].cash += paid }
        return (paid, sales + tail)
    }

    /// Sold first: a land outside a full group, the cheapest; a full
    /// group only when nothing else is left.
    private func landToSell(for player: Int) -> Int? {
        let owned = holdings.indices.filter { holdings[$0]?.owner == player }
        return owned.min { lhs, rhs in
            let (left, right) = (ownsGroup(player, of: lhs), ownsGroup(player, of: rhs))
            return left != right ? !left : price(of: lhs) < price(of: rhs)
        }
    }

    /// On to the next player still in, sitting out whoever must wait; a
    /// new round after the last seat, and the end after round 20.
    private mutating func endTurn() -> [Event] {
        guard !isOver else { return [] }
        phase = .roll
        var events: [Event] = []
        while true {
            turn += 1
            if turn >= players.count {
                turn = 0
                round += 1
                if round > IslandRules.maxRounds {
                    round = IslandRules.maxRounds
                    phase = .over
                    return events + [.over]
                }
                events.append(.round(round))
            }
            guard !players[turn].isOut else { continue }
            if players[turn].waits > 0 {
                players[turn].waits -= 1
                events.append(.sat(player: turn))
                continue
            }
            return events
        }
    }
}
