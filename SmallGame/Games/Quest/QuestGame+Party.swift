import Foundation

/// The party's numbers, read off the save: what level, stars and gear make
/// of each hero, and how full their ultimates are.
nonisolated extension QuestRules.Game {
    typealias Hero = QuestRules.Hero
    typealias Slot = QuestRules.Slot
    typealias Unit = QuestRules.Unit

    /// 0...1, how full a hero's ultimate is.
    func charge(_ hero: Hero) -> Double {
        min(1, Double(energy[hero] ?? 0) / Double(QuestRules.ticks(hero.stats.charge)))
    }

    func isReady(_ hero: Hero) -> Bool {
        charge(hero) >= 1 && isWaveOn && heroes.contains { $0.hero == hero && $0.isAlive }
    }

    /// Level, stars and gear on a hero's base stats.
    func stats(_ hero: Hero) -> (hp: Double, attack: Double) {
        let state = save.hero(hero) ?? .fresh
        let scale = QuestRules.levelScale(state.level) * QuestRules.starScale(state.stars)
        let weapon = state.gear[Slot.weapon.rawValue].map(QuestRules.bonus) ?? 0
        let armor = state.gear[Slot.armor.rawValue].map(QuestRules.bonus) ?? 0
        return (hero.stats.hp * scale * (1 + armor), hero.stats.attack * scale * (1 + weapon))
    }

    func hasPassive(_ hero: Hero) -> Bool {
        (save.hero(hero)?.stars ?? 0) >= QuestRules.passiveStar
    }

    /// The share of a blow a hero takes: the captain shrugs off a
    /// quarter from his third star, and half again while he taunts.
    func damageScale(for hero: Hero) -> Double {
        guard hero == .sports else { return 1 }
        let tough = hasPassive(.sports) ? QuestRules.toughPassive : 1
        return tough * (tauntTicks > 0 ? QuestRules.tauntGuard : 1)
    }

    /// The class president's aura while she stands.
    var attackScale: Double {
        guard heroes.contains(where: { $0.hero == .monitor && $0.isAlive }) else { return 1 }
        return 1 + (hasPassive(.monitor) ? QuestRules.auraPassive : QuestRules.aura)
    }

    /// A fresh, full-health unit for the hero, in its place in the formation.
    func unit(for hero: Hero) -> Unit {
        let (hp, attack) = stats(hero)
        let base = hero.stats
        return Unit(id: (Hero.allCases.firstIndex(of: hero) ?? 0) + 1, kind: .hero(hero), x: base.x,
                    lane: Self.lanes[hero] ?? 0, hp: hp, maxHP: hp, attack: attack, interval: base.interval,
                    range: base.range, speed: 0, cooldown: base.interval / 2)
    }

    /// Up and down the corridor so the five don't stand in one line.
    private static let lanes: [Hero: Double] = [.sports: 0, .monitor: 0.7, .discipline: -0.7,
                                                 .arts: 0.35, .hygiene: -0.35]
}
