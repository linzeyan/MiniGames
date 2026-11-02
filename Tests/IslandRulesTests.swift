import Foundation
import Testing
@testable import SmallGame

/// Plays the dice it's given, one face per draw, so a test walks exactly
/// where it means to.
private struct ScriptedDice: RandomNumberGenerator {
    var faces: [Int]

    mutating func next() -> UInt64 {
        UInt64(faces.isEmpty ? 0 : faces.removeFirst() - 1)
    }
}

struct IslandRulesTests {
    private typealias Rules = IslandRules
    private typealias Game = IslandRules.Game
    private typealias Player = IslandRules.Player

    /// Seat 0 a person, the rest computers, every one a student with 1500.
    private func game(players: Int = 2, map: Int = 0, characters: [IslandContent.Character] = []) -> Game {
        var rng = SeededRandom(seed: 1)
        let seats = (0..<players).map { seat in
            Player(character: seat < characters.count ? characters[seat] : .student, isHuman: seat == 0, level: 3,
                   cash: 1500)
        }
        return Game(map: map, players: seats, using: &rng)
    }

    /// Faces that add up to `steps` (3…18) on three dice.
    private func dice(_ steps: Int) -> ScriptedDice {
        let first = min(6, steps - 2)
        let second = min(6, steps - first - 1)
        return ScriptedDice(faces: [first, second, steps - first - second])
    }

    private func land(atTile tile: Int) -> Int {
        guard case .land(let land) = Rules.tiles[tile] else { fatalError("tile \(tile) is not a land") }
        return land
    }

    // MARK: - Board and content

    /// 28 tiles: four corners, a chance tile on each side, twenty lands in
    /// five groups of four — what every map's table of names fills.
    @Test func ringHasCornersChancesAndFiveGroupsOfFour() {
        #expect(Rules.tiles.count == 28)
        #expect(Rules.corners.map { Rules.tiles[$0] } == [.start, .rest, .typhoon, .rail])
        #expect(Rules.tiles.filter { $0 == .chance }.count == 4)
        #expect(Rules.tileOfLand.count == 20)
        #expect(Set((0..<20).map(Rules.group)) == [0, 1, 2, 3, 4])
        for map in IslandContent.maps {
            #expect(map.lands.count == 20, "\(map.id)")
        }
        let ids = IslandContent.maps.flatMap(\.lands)
        #expect(Set(ids).count == ids.count)
        #expect(IslandContent.Card.allCases.count == 16)
    }

    /// Each map is 10% dearer than the last; within a map land prices only
    /// climb along the ring.
    @Test func pricesClimbAlongTheRingAndFromMapToMap() {
        for map in 0..<5 {
            let prices = (0..<20).map { IslandContent.price(land: $0, map: map) }
            #expect(prices == prices.sorted(), "map \(map)")
        }
        let north = IslandContent.price(land: 19, map: 0)
        let central = IslandContent.price(land: 19, map: 1)
        #expect(abs(Double(central) / Double(north) - 1.1) < 0.02)
    }

    /// Maps and characters open up one per cycle cleared, in the plan's order.
    @Test func unlocksFollowCyclesCleared() {
        #expect((0..<5).filter { IslandContent.isUnlocked(map: $0, cycle: 0) } == [0])
        #expect((0..<5).filter { IslandContent.isUnlocked(map: $0, cycle: 2) } == [0, 1, 2])
        #expect(IslandContent.Character.allCases.filter { IslandContent.isUnlocked($0, cycle: 0) } == [.student])
        #expect(IslandContent.Character.allCases.filter { IslandContent.isUnlocked($0, cycle: 5) }.count == 6)
        #expect(IslandContent.Character.keeper.unlockCycle == 5)
    }

    @Test func startingCashShrinksWithEachCycleToAFloor() {
        #expect(Rules.startingCash(cycle: 0) == 1500)
        #expect(Rules.startingCash(cycle: 3) == 1200)
        #expect(Rules.startingCash(cycle: 7) == 800)
        #expect(Rules.startingCash(cycle: 40) == 800)
    }

    // MARK: - Walking

    /// Passing Start pays the salary and counts a lap; the salesperson gets
    /// the bonus on top.
    @Test func passingStartPaysAndCountsALap() {
        var table = game(characters: [.student, .sales])
        table.players[0].position = 20
        var rng = dice(10)
        _ = table.roll(using: &rng)
        #expect(table.players[0].position == 2)
        #expect(table.players[0].laps == 1)
        #expect(table.players[0].cash == 1700)

        table.players[1].position = 25
        table.phase = .roll
        table.turn = 1
        var other = dice(5)
        _ = table.roll(using: &other)
        #expect(table.players[1].cash == 1800)
    }

    /// The 8th lap ends the game on the spot, whoever is richest wins.
    @Test func eighthLapEndsTheGame() {
        var table = game()
        table.players[0].laps = 7
        table.players[0].position = 26
        table.players[1].cash = 5000
        var rng = dice(4)
        let events = table.roll(using: &rng)
        #expect(table.isOver)
        #expect(events.last == .over)
        #expect(table.winner == 1)
    }

    /// The high-speed rail goes straight on to the next corner — Start —
    /// and that's a lap with its salary.
    @Test func railRidesToStart() {
        var table = game()
        table.players[0].position = 15
        var rng = dice(6)
        let events = table.roll(using: &rng)
        #expect(events.contains(.jumped(player: 0, to: 0)))
        #expect(table.players[0].position == 0)
        #expect(table.players[0].laps == 1)
        #expect(table.players[0].cash == 1700)
    }

    /// The typhoon keeps you in for a turn; the temple keeper's blessing
    /// turns it away once a lap.
    @Test func typhoonSitsYouOutUnlessBlessed() {
        var table = game(players: 3, characters: [.student, .keeper])
        table.players[0].position = 10
        var rng = dice(4)
        _ = table.roll(using: &rng)
        #expect(table.players[0].waits == 1)

        table.players[1].position = 10
        var keeper = dice(4)
        _ = table.roll(using: &keeper)
        #expect(table.players[1].waits == 0)
        #expect(table.players[1].blessingUsed)

        var third = dice(7)
        let events = table.roll(using: &third)
        // Round over: seat 0 sits its turn out, seat 1 is up.
        #expect(events.contains(.sat(player: 0)))
        #expect(table.turn == 1)
    }

    // MARK: - Lands

    /// An unowned land asks whether to buy; yes pays the price and plants
    /// the flag at level 1.
    @Test func buyingALand() {
        var table = game()
        var rng = dice(4)
        _ = table.roll(using: &rng)
        #expect(table.phase == .buy)
        let land = land(atTile: 4)
        #expect(table.decisionLand == land)
        let events = table.decide(true, using: &rng)
        #expect(events.first == .bought(player: 0, land: land, price: table.price(of: land)))
        #expect(table.holdings[land] == Rules.Holding(owner: 0, level: 1, spent: 0))
        #expect(table.players[0].cash == 1500 - table.price(of: land))
        #expect(table.turn == 1)
    }

    /// Rent is 20/60/120% of the price by level, doubled for a full group,
    /// and grandma collects 10% more.
    @Test func rentByLevelGroupAndGrandma() {
        var table = game(characters: [.student, .grandma])
        let price = table.price(of: 4)
        table.holdings[4] = Rules.Holding(owner: 0, level: 1, spent: 0)
        #expect(table.rent(of: 4) == Int((Double(price) * 0.2).rounded()))
        table.holdings[4]?.level = 3
        #expect(table.rent(of: 4) == Int((Double(price) * 1.2).rounded()))
        for land in 5...7 {
            table.holdings[land] = Rules.Holding(owner: 0, level: 1, spent: 0)
        }
        #expect(table.rent(of: 4) == Int((Double(price) * 2.4).rounded()))
        table.holdings[4]?.owner = 1
        #expect(table.rent(of: 4) == Int((Double(price) * 1.2 * 1.1).rounded()))
    }

    /// Landing on someone else's land moves the rent from you to them.
    @Test func rentChangesHands() {
        var table = game()
        let land = land(atTile: 4)
        table.holdings[land] = Rules.Holding(owner: 1, level: 2, spent: 0)
        let rent = table.rent(of: land)
        var rng = dice(4)
        let events = table.roll(using: &rng)
        #expect(events.contains(.rent(payer: 0, owner: 1, land: land, amount: rent)))
        #expect(table.players[0].cash == 1500 - rent)
        #expect(table.players[1].cash == 1500 + rent)
    }

    /// Landing on your own land offers the next level for half its price;
    /// the engineer pays a quarter less; Lv3 is the top.
    @Test func upgradingYourOwnLand() {
        var table = game(characters: [.engineer])
        let land = land(atTile: 4)
        let price = table.price(of: land)
        table.holdings[land] = Rules.Holding(owner: 0, level: 2, spent: 0)
        var rng = dice(4)
        _ = table.roll(using: &rng)
        #expect(table.phase == .upgrade)
        let cost = Int((Double(price) * 0.375).rounded())
        _ = table.decide(true, using: &rng)
        #expect(table.holdings[land] == Rules.Holding(owner: 0, level: 3, spent: cost))
        #expect(table.assets(of: 0) == 1500 + price)

        table.turn = 0
        table.players[0].position = 0
        var again = dice(4)
        _ = table.roll(using: &again)
        #expect(table.phase == .roll)
    }

    /// Short of cash, a player sells to the bank — lands outside a full
    /// group, cheapest first — and only goes out when nothing is left.
    @Test func sellingBeforeGoingBroke() {
        var table = game(players: 3)
        let land = land(atTile: 8)
        table.holdings[land] = Rules.Holding(owner: 1, level: 3, spent: 0)
        for owned in [0, 1, 2, 3, 19] {
            table.holdings[owned] = Rules.Holding(owner: 0, level: 1, spent: 0)
        }
        let rent = table.rent(of: land)
        table.players[0].cash = rent - 50
        var rng = dice(8)
        let events = table.roll(using: &rng)
        // The full group 0–3 stays; the dear land 19 outside it goes.
        #expect(events.contains(.sold(player: 0, land: 19, amount: table.price(of: 19))))
        #expect(!table.players[0].isOut)
        #expect((0...3).allSatisfy { table.holdings[$0]?.owner == 0 })
    }

    /// Whoever can't pay even after selling everything is out; the creditor
    /// gets only what there was, and the last player standing ends it.
    @Test func bankruptcyEndsTheGameForTwo() {
        var table = game()
        let land = land(atTile: 4)
        table.holdings[land] = Rules.Holding(owner: 1, level: 3, spent: 0)
        table.players[0].cash = 10
        var rng = dice(4)
        let events = table.roll(using: &rng)
        #expect(events.contains(.rent(payer: 0, owner: 1, land: land, amount: 10)))
        #expect(events.contains(.bankrupt(player: 0)))
        #expect(table.players[1].cash == 1510)
        #expect(table.isOver)
        #expect(table.standings == [1, 0])
    }

    /// The game also ends after round 20, at the last seat's turn.
    @Test func twentyRoundsEndTheGame() {
        var table = game()
        table.round = 20
        table.turn = 1
        var rng = dice(7)
        let events = table.roll(using: &rng)
        #expect(events.last == .over)
        #expect(table.round == 20)
        #expect(table.isOver)
    }

    /// The cabbie may roll once more per lap; the second roll is the one walked.
    @Test func cabbieRerollsOncePerLap() {
        var table = game(characters: [.taxi])
        var rng = ScriptedDice(faces: [1, 1, 2, 3, 3, 4])
        _ = table.roll(using: &rng)
        #expect(table.phase == .reroll)
        let events = table.decide(true, using: &rng)
        #expect(events.first == .rerolled(player: 0, dice: [3, 3, 4]))
        #expect(table.players[0].position == 10)
        table.turn = 0
        table.phase = .roll
        var next = dice(3)
        _ = table.roll(using: &next)
        #expect(table.phase != .reroll)
    }

    // MARK: - Chance

    /// The deck turns over: the drawn card goes to the bottom, so every card
    /// comes round once in sixteen draws.
    @Test func chanceDeckCyclesItsCards() {
        var table = game()
        var drawn: [IslandContent.Card] = []
        for _ in 0..<16 {
            table.turn = 0
            table.phase = .roll
            table.players[0].position = 0
            table.players[0].waits = 0
            var rng = dice(3)
            for event in table.roll(using: &rng) {
                if case .card(_, let card) = event { drawn.append(card) }
            }
        }
        #expect(drawn.count == 16)
        #expect(Set(drawn).count == 16)
    }

    /// A bad card is turned away by the keeper's blessing; a good one isn't.
    @Test func keeperIsBlessedAgainstABadCard() {
        var table = game(characters: [.keeper])
        table.deck = [.speeding] + table.deck.filter { $0 != .speeding }
        var rng = dice(3)
        let events = table.roll(using: &rng)
        #expect(events.contains(.blessed(player: 0)))
        #expect(table.players[0].cash == 1500)
    }

    /// "Everyone gives you 50" moves money from every other player.
    @Test func birthdayCollectsFromEveryone() {
        var table = game(players: 4)
        table.deck = [.birthday] + table.deck.filter { $0 != .birthday }
        var rng = dice(3)
        _ = table.roll(using: &rng)
        #expect(table.players[0].cash == 1650)
        #expect(table.players[1...].allSatisfy { $0.cash == 1450 })
    }

    // MARK: - Record

    /// Only a person coming first against the computer clears a cycle.
    @Test func recordOnlyForAPersonWinningAgainstTheComputer() {
        var table = game()
        table.players[0].cash = 9000
        table.phase = .over
        #expect(Rules.record(after: table, cycle: 2) == 3)
        table.players[1].cash = 9999
        #expect(Rules.record(after: table, cycle: 2) == nil)
        table.players[1].isHuman = true
        table.players[0].cash = 99999
        #expect(Rules.record(after: table, cycle: 2) == nil)
    }

    /// A new table seats the people first with the characters they picked,
    /// the computers after, at the level and cash the cycle gives.
    @Test func newGameFollowsTheSetup() {
        var rng = SeededRandom(seed: 3)
        let setup = IslandSave.Setup(humans: 2, computers: 3, characters: ["char.grandma", "char.taxi"],
                                     map: "map.south")
        let table = Rules.newGame(setup, cycle: 2, using: &rng)
        #expect(table.players.count == 5)
        #expect(table.players.prefix(2).map(\.character) == [.grandma, .taxi])
        #expect(table.players.prefix(2).allSatisfy { $0.isHuman && $0.cash == 1300 })
        #expect(table.players.suffix(3).allSatisfy { !$0.isHuman && $0.level == 2 && $0.cash == 1500 })
        #expect(table.map == 2)
    }
}
