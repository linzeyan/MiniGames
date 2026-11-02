import Foundation

/// Puppet Stage's rules outside a battle: the route map, a run through it,
/// events, temples and shops, and the progress kept between runs.
nonisolated enum PuppetsRules {
    /// Paper numbers, tuned against the simulation tests in
    /// `PuppetsSimulationTests` (see games/puppets.md).
    enum Tuning {
        static let startHp = 20
        static let qi = 3
        static let retreats = 1
        static let tableSize = 4
        static let openingHand = 3
        static let handLimit = 5
        static let startingCards = 4
        static let startUnlocked = 5
        static let acts = 3
        /// Layers per act; the last is the boss.
        static let layers = 6
        /// Battle 50%, event 25%, temple 10%, shop 15%.
        static let nodeWeights: [(PuppetsNode.Kind, Int)] = [(.battle, 50), (.event, 25), (.temple, 10), (.shop, 15)]
        static let deckSize = [12, 14, 16]
        static let monsterValues = [2...5, 3...7, 4...9]
        static let weaponValues = [2...5, 3...7, 4...9]
        static let potionValues = [2...5, 3...6, 3...7]
        static let silverValues = [1...3, 2...4, 2...5]
        static let potionCount = [2, 2, 3]
        static let bossValue = [9, 11, 13]
        /// Monster (and boss) values times this, from the first layer of the
        /// first play to level 400 on the shared curve.
        static let monsterScale = (easiest: 0.4, hardest: 1.4)
        static let shopOffers = 3
        static let shopPotions = 2
        static let potionPrice = 4
        static let potionHeal = 5
        /// A temple restores this share of the most blood.
        static let templeHeal = 0.5
        /// Cards a deck keeps at a temple: removing the last few would leave
        /// nothing to play.
        static let minimumDeck = 2
    }

    // MARK: - Starting a run

    /// The run the player chose: a play (its hero comes with it), or the
    /// endless play with any hero; `cards` are the four starting skills.
    static func newRun(play: String, hero: String, cards: [String], seed: Int, round: Int = 1) -> PuppetsRun {
        var rng = SeededRandom(seed: UInt64(seed) &* 0x2545_F491 &+ 7)
        return PuppetsRun(play: play, hero: hero, round: round,
                          acts: makeActs(play: play, round: round, rng: &rng),
                          act: 0, layer: -1, node: 0,
                          hp: Tuning.startHp, maxHp: Tuning.startHp, silver: 0, fame: 0,
                          deck: cards, seed: seed)
    }

    /// Three acts of route map. A play's acts are its own; the endless play
    /// draws each act from a random play.
    static func makeActs(play: String, round: Int, rng: inout SeededRandom) -> [PuppetsAct] {
        var usedEvents: Set<String> = []
        return (0..<Tuning.acts).map { act in
            let source = play == PuppetsContent.endless
                ? PuppetsContent.plays[Int(rng.next() % UInt64(PuppetsContent.plays.count))]
                : PuppetsContent.play(play) ?? PuppetsContent.plays[0]
            return makeAct(act, of: source, firstLevel: level(play: play, round: round, act: act, layer: 0),
                           usedEvents: &usedEvents, rng: &rng)
        }
    }

    /// Where a map layer sits on the shared difficulty curve. The plays open
    /// one after another and the endless rounds follow them, so the levels
    /// run through the campaign: Grandaunt Tiger is 1–18, Liao 19–36, the
    /// Martial Meet 37–54, endless round 1 from 55, each round 18 more.
    static func level(play: String, round: Int, act: Int, layer: Int) -> Int {
        let perPlay = Tuning.acts * Tuning.layers
        let order = play == PuppetsContent.endless
            ? PuppetsContent.plays.count + max(1, round) - 1
            : PuppetsContent.plays.firstIndex { $0.id == play } ?? 0
        return order * perPlay + act * Tuning.layers + layer + 1
    }

    static func monsterScale(level: Int) -> Double {
        DifficultyCurve.value(at: level, from: Tuning.monsterScale.easiest, to: Tuning.monsterScale.hardest)
    }

    private static func makeAct(_ act: Int, of play: PuppetsContent.Play, firstLevel: Int,
                                usedEvents: inout Set<String>, rng: inout SeededRandom) -> PuppetsAct {
        let cast = play.acts[act]
        let counts = (0..<Tuning.layers - 1).map { _ in 2 + Int(rng.next() % 2) }
        var kinds = counts.enumerated().map { layer, count in
            (0..<count).map { _ in layer == 0 ? PuppetsNode.Kind.battle : rollKind(&rng) }
        }
        // Every act has a temple and a shop somewhere after its first layer.
        for needed in [PuppetsNode.Kind.temple, .shop] where !kinds.joined().contains(needed) {
            let spots = (1..<kinds.count).flatMap { layer in
                kinds[layer].indices.filter { ![.temple, .shop].contains(kinds[layer][$0]) }.map { (layer, $0) }
            }
            let spot = spots[Int(rng.next() % UInt64(spots.count))]
            kinds[spot.0][spot.1] = needed
        }
        let events = (PuppetsContent.sharedEvents.map(\.id) + play.events).filter { !usedEvents.contains($0) }
        var shuffledEvents = events.shuffled(using: &rng)
        var layers: [[PuppetsNode]] = kinds.enumerated().map { layer, row in
            row.map { kind in
                switch kind {
                case .battle, .boss:
                    return PuppetsNode(kind: .battle, cards: deck(act: act, of: play, level: firstLevel + layer,
                                                                 boss: false, rng: &rng))
                case .event:
                    let event = shuffledEvents.popLast() ?? PuppetsContent.sharedEvents[0].id
                    usedEvents.insert(event)
                    return PuppetsNode(kind: .event, event: event)
                case .temple:
                    return PuppetsNode(kind: .temple)
                case .shop:
                    let offers = PuppetsContent.sharedSkills.shuffled(using: &rng).prefix(Tuning.shopOffers).map(\.id)
                    return PuppetsNode(kind: .shop, offers: Array(offers), potions: Tuning.shopPotions)
                }
            }
        }
        layers.append([PuppetsNode(kind: .boss, cards: deck(act: act, of: play, level: firstLevel + layers.count,
                                                            boss: true, rng: &rng))])
        for layer in 0..<layers.count - 1 {
            let links = link(layers[layer].count, to: layers[layer + 1].count, rng: &rng)
            for index in layers[layer].indices {
                layers[layer][index].links = links[index]
            }
        }
        return PuppetsAct(play: play.id, layers: layers)
    }

    private static func rollKind(_ rng: inout SeededRandom) -> PuppetsNode.Kind {
        let total = Tuning.nodeWeights.reduce(0) { $0 + $1.1 }
        var roll = Int(rng.next() % UInt64(total))
        for (kind, weight) in Tuning.nodeWeights {
            if roll < weight { return kind }
            roll -= weight
        }
        return .battle
    }

    /// Paths from a layer of `from` nodes up to one of `to`: every node is
    /// reached and leads on, and no two paths cross, so the map reads at a
    /// glance. A random extra branch here and there makes the choices.
    static func link(_ from: Int, to: Int, rng: inout SeededRandom) -> [[Int]] {
        var edges: Set<[Int]> = []
        for index in 0..<from {
            edges.insert([index, min(to - 1, (2 * index + 1) * to / (2 * from))])
        }
        for target in 0..<to {
            edges.insert([min(from - 1, (2 * target + 1) * from / (2 * to)), target])
        }
        for index in 0..<from where rng.next() % 2 == 0 {
            for target in [index, index + 1] where target < to && !edges.contains([index, target]) {
                let crosses = edges.contains { ($0[0] < index && $0[1] > target) || ($0[0] > index && $0[1] < target) }
                if !crosses {
                    edges.insert([index, target])
                    break
                }
            }
        }
        return (0..<from).map { index in edges.filter { $0[0] == index }.map { $0[1] }.sorted() }
    }

    /// A battle's deck: about half monsters, a quarter weapons, a couple of
    /// potions, the rest silver, shuffled. A boss deck swaps one monster for
    /// the boss and keeps it among the last four cards, so the fight builds
    /// up to it. Monsters are scaled by `level` on the difficulty curve.
    static func deck(act: Int, of play: PuppetsContent.Play, level: Int, boss: Bool,
                     rng: inout SeededRandom) -> [FieldCard] {
        let cast = play.acts[act]
        let size = Tuning.deckSize[act]
        let monsters = size / 2
        let weapons = (size + 2) / 4
        let potions = Tuning.potionCount[act]
        let silver = size - monsters - weapons - potions
        let grow = monsterScale(level: level)
        // Never below 1: a zero monster would be a card that does nothing.
        func scaled(_ value: Int) -> Int { max(1, Int((Double(value) * grow).rounded())) }
        func roll(_ range: ClosedRange<Int>) -> Int {
            range.lowerBound + Int(rng.next() % UInt64(range.count))
        }
        var cards: [FieldCard] = []
        for index in 0..<(boss ? monsters - 1 : monsters) {
            let id = cast.monsters[index % cast.monsters.count]
            cards.append(FieldCard(kind: .monster, id: id, value: scaled(roll(Tuning.monsterValues[act]))))
        }
        for _ in 0..<weapons {
            let value = roll(Tuning.weaponValues[act])
            cards.append(FieldCard(kind: .weapon, id: PuppetsContent.weapon(for: value), value: value))
        }
        for _ in 0..<potions {
            let value = roll(Tuning.potionValues[act])
            cards.append(FieldCard(kind: .potion, id: PuppetsContent.potion(for: value), value: value))
        }
        for _ in 0..<silver {
            let value = roll(Tuning.silverValues[act])
            cards.append(FieldCard(kind: .silver, id: PuppetsContent.silverCoins, value: value))
        }
        cards.shuffle(using: &rng)
        if boss {
            let at = cards.count - Int(rng.next() % 4)
            cards.insert(FieldCard(kind: .monster, id: cast.boss, value: scaled(Tuning.bossValue[act])), at: at)
        }
        return cards
    }

    // MARK: - Progress between runs

    /// The starting cards a hero may pick: the first few always, one more
    /// for every clear.
    static func isUnlocked(_ card: String, progress: PuppetsSave) -> Bool {
        guard let hero = PuppetsContent.heroes.first(where: { $0.starters.contains(card) }) else { return false }
        return hero.starters.prefix(Tuning.startUnlocked).contains(card) || progress.unlockedCards.contains(card)
    }

    /// Whether a play may be chosen: the first always, each next once the
    /// one before is cleared, the endless play once all three are.
    static func isOpen(_ play: String, progress: PuppetsSave) -> Bool {
        if play == PuppetsContent.endless {
            return PuppetsContent.plays.allSatisfy { progress.cleared.contains($0.id) }
        }
        guard let entry = PuppetsContent.play(play) else { return false }
        return entry.after.map(progress.cleared.contains) ?? true
    }

    /// A clear opens the hero's next locked starting card; the card it
    /// opened, if any was left.
    @discardableResult
    static func unlockNext(for hero: String, in progress: inout PuppetsSave) -> String? {
        guard let entry = PuppetsContent.hero(hero),
              let card = entry.starters.first(where: { !isUnlocked($0, progress: progress) }) else { return nil }
        progress.unlockedCards.append(card)
        return card
    }
}

/// One stop on the route map.
nonisolated struct PuppetsNode: Codable, Equatable {
    enum Kind: String, Codable {
        case battle, event, temple, shop, boss
    }

    var kind: Kind
    /// A battle's or a boss's whole deck, in order: the map keeps the
    /// content itself, so a changed generator can't swap it under a save.
    var cards: [FieldCard]?
    var event: String?
    /// A shop's cards still for sale, and its potions.
    var offers: [String]?
    var potions: Int?
    /// The nodes of the next layer this one leads to.
    var links: [Int] = []
}

nonisolated struct PuppetsAct: Codable, Equatable {
    /// The play this act's cast and events come from (an endless act's own).
    var play: String
    /// Bottom to top; the last layer is the boss alone.
    var layers: [[PuppetsNode]]
}
