import Foundation

/// The demo player, used by `-camp.demo YES` and the balance test: builds
/// the cheapest upgrade it can afford; otherwise gathers, from the nearest
/// node, the item that upgrade lacks most; puts its lanterns out round the
/// camp; and sits the night out by the fire (the game walks it home at dusk).
nonisolated struct CampBot {
    typealias Cell = CampRules.Cell

    static let thinkInterval: Double = 0.5
    /// Where the lanterns go, in order: lighting the ways out of camp.
    static let lanternSpots = [Cell(x: 20, y: 25), Cell(x: 15, y: 20), Cell(x: 25, y: 20),
                               Cell(x: 20, y: 15), Cell(x: 25, y: 25)]

    private var wait: Double = 0

    mutating func act(on game: inout CampGame, dt: Double) {
        wait -= dt
        guard wait <= 0 else { return }
        wait = Self.thinkInterval
        guard !game.isNight, !game.isDusk else { return }
        if let ready = Self.cheapest(in: game, where: { game.check($0) == .ready }) {
            game.upgrade(ready)
            return
        }
        placeLanterns(on: &game)
        guard game.task == .idle else { return }
        let open: (CampRules.Building) -> Bool = {
            switch game.check($0) {
            case .ready, .short: true
            case .maxed, .locked: false
            }
        }
        guard let goal = Self.cheapest(in: game, where: open) else { return }
        let cost = CampRules.cost(goal, from: game.levels[goal, default: 0])
        let shortfalls = cost.map { item, need in
            (item, need - game.storage[item, default: 0] - game.carrying[item, default: 0])
        }.filter { $0.1 > 0 }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.rawValue < $1.0.rawValue }
        for (item, _) in shortfalls {
            game.gatherNearest(Self.source(of: item))
            if game.task != .idle { return }
        }
        if game.carried > 0 {
            game.goHome()
        }
    }

    private func placeLanterns(on game: inout CampGame) {
        for spot in Self.lanternSpots where game.lanterns.count < game.lanternLimit {
            // The spot itself, or an open cell beside it.
            let around = [spot] + spot.neighbors
            guard !around.contains(where: game.lanterns.contains),
                  let open = around.first(where: game.isPassable) else { continue }
            game.toggleLantern(at: open)
        }
    }

    private static func source(of item: CampRules.Item) -> CampRules.NodeKind {
        CampRules.NodeKind.allCases.first { $0.item == item } ?? .tree
    }

    /// The building whose next level costs the fewest items in total; ties go
    /// to the earlier building in the list.
    private static func cheapest(in game: CampGame,
                                 where accept: (CampRules.Building) -> Bool) -> CampRules.Building? {
        CampRules.Building.allCases.filter(accept).min { first, second in
            total(first, game) < total(second, game)
        }
    }

    private static func total(_ building: CampRules.Building, _ game: CampGame) -> Int {
        CampRules.cost(building, from: game.levels[building, default: 0]).values.reduce(0, +)
    }
}
