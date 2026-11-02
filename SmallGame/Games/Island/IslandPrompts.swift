import SpriteKit

extension IslandPrompt {
    typealias Game = IslandRules.Game

    /// What the person whose turn it is gets asked: roll; go or reroll;
    /// buy; upgrade.
    static func question(for game: Game, names: [String], in rect: CGRect) -> IslandPrompt? {
        let people = game.players.filter(\.isHuman).count
        let cash = String(localized: "island.cash_now \(IslandStyle.money(game.current.cash))")
        switch game.phase {
        case .roll:
            let title = people == 1 ? String(localized: "island.your_turn")
                : String(localized: "island.turn_of \(names[game.turn])")
            return IslandPrompt(rect: rect, title: title, detail: cash, yes: String(localized: "island.roll"), no: nil)
        case .reroll:
            let steps = game.dice.reduce(0, +)
            let target = tileName((game.current.position + steps) % IslandRules.tileCount, map: game.map)
            return IslandPrompt(rect: rect, title: String(localized: "island.reroll.title \(steps) \(target)"),
                                detail: String(localized: "island.reroll.note"), yes: String(localized: "island.go"),
                                no: String(localized: "island.reroll"))
        case .buy:
            guard let land = game.decisionLand else { return nil }
            var owned = game
            owned.holdings[land] = IslandRules.Holding(owner: game.turn, level: 1, spent: 0)
            let rent = IslandStyle.money(owned.rent(of: land))
            let name = IslandStyle.name(ofLand: land, map: game.map)
            return IslandPrompt(rect: rect, title: String(localized: "island.buy.title \(name)"),
                                detail: String(localized: "island.buy.detail \(rent) \(cash)"),
                                yes: String(localized: "island.buy \(IslandStyle.money(game.price(of: land)))"),
                                no: String(localized: "island.pass"))
        case .upgrade:
            guard let land = game.decisionLand, let level = game.holdings[land]?.level else { return nil }
            var upgraded = game
            upgraded.holdings[land]?.level += 1
            let rents = "\(IslandStyle.money(game.rent(of: land))) → \(IslandStyle.money(upgraded.rent(of: land)))"
            let name = IslandStyle.name(ofLand: land, map: game.map)
            let cost = IslandStyle.money(game.upgradeCost(of: land, for: game.turn))
            return IslandPrompt(rect: rect, title: String(localized: "island.upgrade.title \(name) \(level + 1)"),
                                detail: String(localized: "island.upgrade.detail \(rents) \(cash)"),
                                yes: String(localized: "island.upgrade \(cost)"),
                                no: String(localized: "island.not_now"))
        case .over:
            return nil
        }
    }

    private static func tileName(_ tile: Int, map: Int) -> String {
        switch IslandRules.tiles[tile] {
        case .land(let land): IslandStyle.name(ofLand: land, map: map)
        case .chance: String(localized: "island.chance")
        case .start: String(localized: "island.corner.start")
        case .rest: String(localized: "island.corner.rest")
        case .typhoon: String(localized: "island.corner.typhoon")
        case .rail: String(localized: "island.corner.rail")
        }
    }
}
