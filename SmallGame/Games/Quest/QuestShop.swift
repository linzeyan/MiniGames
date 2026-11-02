import Foundation

/// What everything costs for this save, and buying it. A price of nil means
/// there's nothing left to buy.
nonisolated extension QuestSave {
    typealias Slot = QuestRules.Slot

    /// Nil for a hero who hasn't joined.
    func levelCost(_ hero: Hero) -> Double? {
        self.hero(hero).map { QuestRules.levelCost($0.level) }
    }

    /// Nil at the last star or before the hero has joined.
    func starCost(_ hero: Hero) -> Int? {
        guard let state = self.hero(hero), state.stars < QuestRules.maxStars else { return nil }
        return QuestRules.starCost(state.stars)
    }

    func canStarUp(_ hero: Hero) -> Bool {
        guard let cost = starCost(hero), let state = self.hero(hero) else { return false }
        return state.shards >= cost
    }

    mutating func levelUp(_ hero: Hero) -> Bool {
        guard let cost = levelCost(hero), coins >= cost else { return false }
        coins -= cost
        heroes[hero.rawValue]?.level += 1
        return true
    }

    mutating func starUp(_ hero: Hero) -> Bool {
        guard canStarUp(hero), let cost = starCost(hero) else { return false }
        heroes[hero.rawValue]?.shards -= cost
        heroes[hero.rawValue]?.stars += 1
        return true
    }

    // MARK: - Gear

    func gear(_ hero: Hero, _ slot: Slot) -> String? { self.hero(hero)?.gear[slot.rawValue] }

    /// Puts a piece from the bag on the hero; what was in that slot goes
    /// back to the bag.
    mutating func equip(_ id: String, on hero: Hero) -> Bool {
        guard let (gear, _) = QuestRules.parseGear(id), heroes[hero.rawValue] != nil,
              let count = bag[id], count > 0 else { return false }
        let slot = gear.slot.rawValue
        take(id)
        if let old = heroes[hero.rawValue]?.gear[slot] {
            bag[old, default: 0] += 1
        }
        heroes[hero.rawValue]?.gear[slot] = id
        return true
    }

    /// Which heroes get the best piece of each slot first: the strongest
    /// hitters get the weapons, the tank the armor.
    static let weaponOrder: [Hero] = [.arts, .sports, .monitor, .discipline, .hygiene]
    static let armorOrder: [Hero] = [.sports, .arts, .monitor, .discipline, .hygiene]

    /// Every party hero gets the best piece in the bag that beats what they
    /// wear, in `weaponOrder` / `armorOrder`. True when anything changed.
    mutating func equipBest() -> Bool {
        var changed = false
        for slot in Slot.allCases {
            for hero in slot == .weapon ? Self.weaponOrder : Self.armorOrder where partyHeroes.contains(hero) {
                let worn = gear(hero, slot).map(QuestRules.bonus) ?? 0
                let best = bag.filter { $0.value > 0 && QuestRules.parseGear($0.key)?.gear.slot == slot }
                    .keys.max { (QuestRules.bonus($0), $0) < (QuestRules.bonus($1), $1) }
                if let best, QuestRules.bonus(best) > worn, equip(best, on: hero) {
                    changed = true
                }
            }
        }
        return changed
    }

    /// Three of a kind in the bag become one a rarity up, as often as they
    /// can, lowest rarities first so new pieces can merge on. True when
    /// anything merged.
    mutating func mergeGear() -> Bool {
        var merged = false
        for rarity in 1..<QuestRules.rarities {
            for gear in QuestRules.Gear.allCases {
                let id = QuestRules.gearID(gear, rarity: rarity)
                let sets = (bag[id] ?? 0) / 3
                guard sets > 0 else { continue }
                for _ in 0..<sets * 3 { take(id) }
                bag[QuestRules.gearID(gear, rarity: rarity + 1), default: 0] += sets
                merged = true
            }
        }
        return merged
    }

    var canMerge: Bool {
        bag.contains { id, count in
            count >= 3 && (QuestRules.parseGear(id)?.rarity ?? QuestRules.rarities) < QuestRules.rarities
        }
    }

    private mutating func take(_ id: String) {
        let left = (bag[id] ?? 0) - 1
        bag[id] = left > 0 ? left : nil
    }

    // MARK: - The party

    /// Sends a joined hero out or sits them down; the party is never empty
    /// and never more than `partySize`.
    mutating func toggleParty(_ hero: Hero) -> Bool {
        guard heroes[hero.rawValue] != nil else { return false }
        if let index = party.firstIndex(of: hero.rawValue) {
            guard party.count > 1 else { return false }
            party.remove(at: index)
            return true
        }
        guard party.count < QuestRules.partySize else { return false }
        party.append(hero.rawValue)
        return true
    }
}
