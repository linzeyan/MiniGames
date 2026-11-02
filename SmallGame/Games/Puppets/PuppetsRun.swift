import Foundation

/// A run in progress: the whole route map, where the hero stands, and what
/// they carry. Saved after every node, so a run left halfway picks up there
/// (a battle left halfway starts over).
nonisolated struct PuppetsRun: Codable, Equatable {
    enum Step: Equatable {
        case onward
        /// The act's boss fell; the next act's map opens.
        case actCleared
        /// The third boss fell.
        case playCleared
    }

    var play: String
    var hero: String
    /// The endless play's round; 1 for a play.
    var round: Int
    var acts: [PuppetsAct]
    var act: Int
    /// The layer of the last node finished in this act; −1 at its start.
    var layer: Int
    var node: Int
    var hp: Int
    var maxHp: Int
    var silver: Int
    var fame: Int
    var deck: [String]
    var seed: Int

    var isEndless: Bool { play == PuppetsContent.endless }

    var layers: [[PuppetsNode]] { acts[act].layers }

    /// The nodes of the next layer the hero can walk to.
    var choices: [Int] {
        guard layer + 1 < layers.count else { return [] }
        return layer < 0 ? Array(layers[0].indices) : layers[layer][node].links
    }

    func node(_ index: Int) -> PuppetsNode { layers[layer + 1][index] }

    /// The battle at a node of the next layer, as it starts every time it's
    /// entered.
    func battle(at index: Int) -> PuppetsBattle? {
        guard choices.contains(index), let cards = node(index).cards else { return nil }
        return PuppetsBattle(cards: cards, hp: hp, maxHp: maxHp, silver: silver, deck: deck,
                             seed: seed &+ act * 101 &+ (layer + 1) * 7 &+ index)
    }

    /// Steps onto a node of the next layer, done with it.
    mutating func advance(to index: Int) -> Step {
        guard choices.contains(index) else { return .onward }
        layer += 1
        node = index
        guard layer == layers.count - 1 else { return .onward }
        if act + 1 < acts.count {
            act += 1
            layer = -1
            node = 0
            return .actCleared
        }
        return .playCleared
    }

    /// A battle's end: blood and silver carry over; won, the hero moves on.
    mutating func finish(_ battle: PuppetsBattle, at index: Int) -> Step? {
        hp = max(0, battle.hp)
        silver = battle.silver
        fame += battle.fameGained
        return battle.outcome == .won ? advance(to: index) : nil
    }

    // MARK: Events, temples, shops

    func canChoose(_ option: PuppetsContent.Option) -> Bool {
        fame >= option.fameNeeded && option.outcomes.allSatisfy { outcome in
            if case .silver(let amount) = outcome { return silver + amount >= 0 }
            return true
        }
    }

    /// Takes an event's option. An event never kills: blood stops at 1.
    mutating func choose(_ option: Int, at index: Int) -> Step? {
        guard choices.contains(index), let id = node(index).event, let event = PuppetsContent.event(id),
              event.options.indices.contains(option), canChoose(event.options[option]) else { return nil }
        for outcome in event.options[option].outcomes {
            switch outcome {
            case .hp(let amount): hp = min(maxHp, max(1, hp + amount))
            case .maxHp(let amount):
                maxHp = max(1, maxHp + amount)
                hp = min(maxHp, max(1, hp + max(0, amount)))
            case .silver(let amount): silver += amount
            case .fame(let amount): fame = max(0, fame + amount)
            case .card(let card): deck.append(card)
            }
        }
        return advance(to: index)
    }

    var prayerHeal: Int { min(maxHp - hp, max(1, Int(Double(maxHp) * PuppetsRules.Tuning.templeHeal))) }

    /// The temple's first blessing: back to health, half of it.
    mutating func pray(at index: Int) -> Step? {
        guard choices.contains(index), node(index).kind == .temple else { return nil }
        hp += prayerHeal
        return advance(to: index)
    }

    var canRemoveCard: Bool { deck.count > PuppetsRules.Tuning.minimumDeck }

    /// The temple's other blessing: one card fewer to draw.
    mutating func removeCard(_ card: Int, at index: Int) -> Step? {
        guard choices.contains(index), node(index).kind == .temple, canRemoveCard,
              deck.indices.contains(card) else { return nil }
        deck.remove(at: card)
        return advance(to: index)
    }

    /// Buys a shop's card; it's off the shelf for good, also after a reload.
    @discardableResult
    mutating func buy(_ offer: Int, at index: Int) -> Bool {
        guard choices.contains(index), let offers = node(index).offers, offers.indices.contains(offer),
              let skill = PuppetsContent.skill(offers[offer]), silver >= skill.price else { return false }
        silver -= skill.price
        deck.append(skill.id)
        acts[act].layers[layer + 1][index].offers?.remove(at: offer)
        return true
    }

    var canBuyPotion: Bool { silver >= PuppetsRules.Tuning.potionPrice && hp < maxHp }

    @discardableResult
    mutating func buyPotion(at index: Int) -> Bool {
        guard choices.contains(index), let stock = node(index).potions, stock > 0, canBuyPotion else { return false }
        silver -= PuppetsRules.Tuning.potionPrice
        hp = min(maxHp, hp + PuppetsRules.Tuning.potionHeal)
        acts[act].layers[layer + 1][index].potions = stock - 1
        return true
    }

    /// Walks out of a shop, done with it.
    mutating func leaveShop(at index: Int) -> Step? {
        guard choices.contains(index), node(index).kind == .shop else { return nil }
        return advance(to: index)
    }

    /// The endless play goes on: a fresh map one round stronger, blood and
    /// cards kept.
    mutating func nextRound() {
        round += 1
        var rng = SeededRandom(seed: UInt64(seed &+ round * 7919) &* 0x2545_F491 &+ 7)
        acts = PuppetsRules.makeActs(play: play, round: round, rng: &rng)
        act = 0
        layer = -1
        node = 0
    }

    /// Sound enough to play: indices in range and blood left. An edited or
    /// cut-short save could otherwise index out of range on every launch.
    var isWellFormed: Bool {
        guard acts.count == PuppetsRules.Tuning.acts, acts.indices.contains(act), hp > 0, maxHp > 0,
              acts.allSatisfy({ act in
                  act.layers.count == PuppetsRules.Tuning.layers && act.layers.allSatisfy { !$0.isEmpty }
              }),
              layer >= -1, layer < layers.count - 1 else { return false }
        if layer >= 0, !layers[layer].indices.contains(node) { return false }
        return acts.allSatisfy { act in
            act.layers.indices.allSatisfy { layer in
                act.layers[layer].allSatisfy { node in
                    node.links.allSatisfy { layer + 1 < act.layers.count && act.layers[layer + 1].indices.contains($0) }
                }
            }
        }
    }
}
