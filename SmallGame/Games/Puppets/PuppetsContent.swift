import Foundation

/// Puppet Stage's content: the plays, their heroes and casts, the skill
/// cards and the events. Everything is named by a stable string id, the only
/// thing a save ever keeps (removing a card or a monster later just drops it
/// from old saves). The stories are public domain (Grandaunt Tiger, Liao
/// Tianding) or our own (the martial arts meet); every name, move and event
/// here is original.
nonisolated enum PuppetsContent {
    /// What a skill card does when it's played.
    enum Effect: Equatable {
        /// The next monster fought is n weaker.
        case weaken(Int)
        /// Every monster fought this turn is n weaker.
        case weakenTurn(Int)
        /// The next monster is n weaker, one more for every skill already
        /// played this turn.
        case combo(Int)
        /// This turn takes one card fewer.
        case skip
        case heal(Int)
        /// Absorbs the next n damage this battle.
        case shield(Int)
        case silver(Int)
        /// Every silver card this battle is worth n more.
        case silverBonus(Int)
        /// The weapon can strike any monster again.
        case sharpen
        /// The weapon in hand is n stronger until it's replaced.
        case hone(Int)
        /// One more retreat this battle.
        case avoid
        case qi(Int)
        case draw(Int)
        /// Every potion this turn heals, not just the first.
        case everyPotion
        /// Fells the weakest monster on the table if it's n or weaker.
        case slay(Int)
        case fame(Int)
    }

    struct Skill {
        let id: String
        /// Inner strength (內力) it takes.
        let cost: Int
        /// Silver it takes, for the thief's coin tricks.
        let silverCost: Int
        let effects: [Effect]
        /// In a shop; only the shared cards are sold.
        let price: Int
    }

    struct Hero {
        let id: String
        /// The eight starting cards in unlock order: the first
        /// `PuppetsRules.Tuning.startUnlocked` are open from the start.
        let starters: [String]
    }

    /// Who plays one act: the monsters shuffled into its battles and the boss
    /// at its end.
    struct Cast {
        let monsters: [String]
        let boss: String
    }

    struct Play {
        let id: String
        let hero: String
        let acts: [Cast]
        /// The play's own events, on top of the shared ones.
        let events: [String]
        /// Cleared before this one opens; nil for the first.
        let after: String?
    }

    enum Outcome: Equatable {
        case hp(Int)
        case maxHp(Int)
        case silver(Int)
        case fame(Int)
        case card(String)
    }

    struct Option {
        let outcomes: [Outcome]
        /// Only a hero this famous may choose it.
        let fameNeeded: Int

        init(_ outcomes: [Outcome], fame: Int = 0) {
            self.outcomes = outcomes
            fameNeeded = fame
        }
    }

    struct Event {
        let id: String
        let options: [Option]
    }

    // MARK: - Plays

    static let tiger = "play.tiger"
    static let liao = "play.liao"
    static let wulin = "play.wulin"
    /// Opens once all three are cleared: random acts, monsters stronger
    /// every round.
    static let endless = "play.endless"

    static let plays: [Play] = [
        Play(id: tiger, hero: "hero.sister",
             acts: [Cast(monsters: ["monster.fox", "monster.bat"], boss: "boss.imp"),
                    Cast(monsters: ["monster.fox", "monster.snake", "monster.bat"], boss: "boss.black_dog"),
                    Cast(monsters: ["monster.snake", "monster.bat", "monster.fox"], boss: "boss.tiger_aunt")],
             events: ["event.tiger_knock", "event.tiger_peanut", "event.tiger_tree", "event.tiger_oil"],
             after: nil),
        Play(id: liao, hero: "hero.liao",
             acts: [Cast(monsters: ["monster.ruffian", "monster.hound"], boss: "boss.croupier"),
                    Cast(monsters: ["monster.ruffian", "monster.thug", "monster.hound"], boss: "boss.bully"),
                    Cast(monsters: ["monster.thug", "monster.hound", "monster.ruffian"], boss: "boss.official")],
             events: ["event.liao_mansion", "event.liao_poor", "event.liao_teahouse", "event.liao_poster"],
             after: tiger),
        Play(id: wulin, hero: "hero.swallow",
             acts: [Cast(monsters: ["monster.blade", "monster.spear"], boss: "boss.monk"),
                    Cast(monsters: ["monster.spear", "monster.blade", "monster.thug"], boss: "boss.bell_blade"),
                    Cast(monsters: ["monster.blade", "monster.spear", "monster.thug"], boss: "boss.judge")],
             events: ["event.wulin_signup", "event.wulin_spar", "event.wulin_manual", "event.wulin_inn"],
             after: liao)
    ]

    static func play(_ id: String) -> Play? { plays.first { $0.id == id } }

    // MARK: - Heroes

    static let heroes: [Hero] = [
        // The elder sister who outwits Grandaunt Tiger: dodging and remedies.
        Hero(id: "hero.sister", starters: ["card.stove_ash", "card.herb_pouch", "card.hide_quilt",
                                            "card.climb_tree", "card.grass_jelly", "card.hot_oil",
                                            "card.play_dead", "card.rope_basket"]),
        // The gentleman thief: silver, tricks and getting away.
        Hero(id: "hero.liao", starters: ["card.light_fingers", "card.carry_pole", "card.give_poor",
                                          "card.rooftop", "card.rob_rich", "card.scatter_coins",
                                          "card.night_walk", "card.vanish"]),
        // Qing Yan, our own swordswoman: inner strength and chained moves.
        Hero(id: "hero.swallow", starters: ["card.swallow_dive", "card.spin_kick", "card.steady_breath",
                                             "card.light_step", "card.pressure_point", "card.chain_palm",
                                             "card.sword_wind", "card.return_breath"])
    ]

    static func hero(_ id: String) -> Hero? { heroes.first { $0.id == id } }

    // MARK: - Skill cards

    static let heroSkills: [Skill] = [
        Skill(id: "card.climb_tree", cost: 1, silverCost: 0, effects: [.avoid], price: 0),
        Skill(id: "card.stove_ash", cost: 1, silverCost: 0, effects: [.weaken(3)], price: 0),
        Skill(id: "card.herb_pouch", cost: 1, silverCost: 0, effects: [.heal(5)], price: 0),
        Skill(id: "card.hide_quilt", cost: 1, silverCost: 0, effects: [.skip], price: 0),
        Skill(id: "card.grass_jelly", cost: 0, silverCost: 0, effects: [.everyPotion, .heal(1)], price: 0),
        Skill(id: "card.hot_oil", cost: 2, silverCost: 0, effects: [.weakenTurn(2)], price: 0),
        Skill(id: "card.play_dead", cost: 1, silverCost: 0, effects: [.shield(4)], price: 0),
        Skill(id: "card.rope_basket", cost: 1, silverCost: 0, effects: [.slay(4)], price: 0),

        Skill(id: "card.light_fingers", cost: 0, silverCost: 0, effects: [.silver(3)], price: 0),
        Skill(id: "card.rob_rich", cost: 1, silverCost: 0, effects: [.silverBonus(2)], price: 0),
        Skill(id: "card.rooftop", cost: 1, silverCost: 0, effects: [.avoid], price: 0),
        Skill(id: "card.carry_pole", cost: 1, silverCost: 0, effects: [.hone(2)], price: 0),
        Skill(id: "card.give_poor", cost: 1, silverCost: 0, effects: [.heal(4), .fame(1)], price: 0),
        Skill(id: "card.scatter_coins", cost: 0, silverCost: 3, effects: [.slay(6)], price: 0),
        Skill(id: "card.night_walk", cost: 1, silverCost: 0, effects: [.skip], price: 0),
        Skill(id: "card.vanish", cost: 2, silverCost: 0, effects: [.slay(5), .draw(1)], price: 0),

        Skill(id: "card.swallow_dive", cost: 1, silverCost: 0, effects: [.combo(2)], price: 0),
        Skill(id: "card.spin_kick", cost: 1, silverCost: 0, effects: [.weaken(3)], price: 0),
        Skill(id: "card.steady_breath", cost: 0, silverCost: 0, effects: [.qi(1), .draw(1)], price: 0),
        Skill(id: "card.pressure_point", cost: 1, silverCost: 0, effects: [.slay(4)], price: 0),
        Skill(id: "card.light_step", cost: 1, silverCost: 0, effects: [.skip], price: 0),
        Skill(id: "card.chain_palm", cost: 2, silverCost: 0, effects: [.weakenTurn(2)], price: 0),
        Skill(id: "card.sword_wind", cost: 1, silverCost: 0, effects: [.sharpen, .hone(1)], price: 0),
        Skill(id: "card.return_breath", cost: 0, silverCost: 0, effects: [.heal(2), .qi(1)], price: 0)
    ]

    /// Sold in shops and given by events, to any hero.
    static let sharedSkills: [Skill] = [
        Skill(id: "card.slip_shell", cost: 1, silverCost: 0, effects: [.skip], price: 8),
        Skill(id: "card.second_wind", cost: 2, silverCost: 0, effects: [.heal(6)], price: 9),
        Skill(id: "card.whetstone", cost: 1, silverCost: 0, effects: [.sharpen], price: 6),
        Skill(id: "card.borrow_force", cost: 1, silverCost: 0, effects: [.hone(2)], price: 7),
        Skill(id: "card.iron_shirt", cost: 2, silverCost: 0, effects: [.shield(6)], price: 10),
        Skill(id: "card.leg_sweep", cost: 1, silverCost: 0, effects: [.weakenTurn(1)], price: 7),
        Skill(id: "card.feint", cost: 0, silverCost: 0, effects: [.weaken(2)], price: 6),
        Skill(id: "card.calm_spirit", cost: 0, silverCost: 0, effects: [.heal(2), .qi(1)], price: 6),
        Skill(id: "card.fire_attack", cost: 2, silverCost: 0, effects: [.weakenTurn(3)], price: 12),
        Skill(id: "card.help_yourself", cost: 1, silverCost: 0, effects: [.silver(4)], price: 4),
        Skill(id: "card.eyes_open", cost: 0, silverCost: 0, effects: [.draw(2)], price: 5),
        Skill(id: "card.east_west", cost: 2, silverCost: 0, effects: [.slay(5)], price: 11)
    ]

    static let skills: [String: Skill] =
        Dictionary(uniqueKeysWithValues: (heroSkills + sharedSkills).map { ($0.id, $0) })

    static func skill(_ id: String) -> Skill? { skills[id] }

    // MARK: - The cast

    static let monsters: Set<String> = Set(plays.flatMap { $0.acts.flatMap(\.monsters) })
    static let bosses: Set<String> = Set(plays.flatMap { $0.acts.map(\.boss) })

    /// A weapon's name goes with its strength: a bamboo staff up to a fine sword.
    static func weapon(for value: Int) -> String {
        switch value {
        case ..<4: "weapon.staff"
        case ..<6: "weapon.cleaver"
        case ..<8: "weapon.saber"
        default: "weapon.sword"
        }
    }

    static func potion(for value: Int) -> String { value <= 4 ? "potion.herb" : "potion.salve" }

    static let silverCoins = "silver.coins"

    static let props: Set<String> = ["weapon.staff", "weapon.cleaver", "weapon.saber", "weapon.sword",
                                     "potion.herb", "potion.salve", silverCoins]

    // MARK: - Events

    static let sharedEvents: [Event] = [
        Event(id: "event.fallen_elder", options: [Option([.fame(2), .hp(-2)]), Option([])]),
        Event(id: "event.grass_jelly_stall", options: [Option([.silver(-2), .hp(4)]), Option([])]),
        Event(id: "event.fortune_teller", options: [Option([.silver(-3), .maxHp(2), .fame(1)]), Option([])]),
        Event(id: "event.lost_child", options: [Option([.hp(-2), .fame(3)]), Option([.fame(1)])]),
        Event(id: "event.dice_stall", options: [Option([.silver(3), .fame(-1)]),
                                                Option([.silver(2), .fame(2)], fame: 4)]),
        Event(id: "event.old_master", options: [Option([.card("card.feint")], fame: 3), Option([.hp(3)])]),
        Event(id: "event.rain_pavilion", options: [Option([.hp(4)]), Option([.silver(2)])]),
        Event(id: "event.broken_bridge", options: [Option([.hp(-2)]), Option([.silver(-3)])]),
        Event(id: "event.temple_fair", options: [Option([.fame(2), .maxHp(1)]), Option([.hp(5)])]),
        Event(id: "event.wandering_monk", options: [Option([.silver(-2), .card("card.calm_spirit")]),
                                                    Option([.fame(1)])]),
        Event(id: "event.herb_picker", options: [Option([.silver(-3), .hp(6)]), Option([.hp(-1), .silver(2)])]),
        Event(id: "event.medicine_show", options: [Option([.silver(-4), .maxHp(3)]), Option([])])
    ]

    static let playEvents: [Event] = [
        Event(id: "event.tiger_knock", options: [Option([.hp(-1), .fame(2)]), Option([])]),
        Event(id: "event.tiger_peanut", options: [Option([.hp(-3), .fame(3)]), Option([.hp(2)])]),
        Event(id: "event.tiger_tree", options: [Option([.maxHp(2)]), Option([.silver(2)])]),
        Event(id: "event.tiger_oil", options: [Option([.hp(-1), .card("card.fire_attack")]), Option([.hp(2)])]),
        Event(id: "event.liao_mansion", options: [Option([.silver(5), .hp(-2)]), Option([])]),
        Event(id: "event.liao_poor", options: [Option([.silver(-3), .fame(3)]), Option([.hp(-1), .fame(1)])]),
        Event(id: "event.liao_teahouse", options: [Option([.silver(-2), .card("card.help_yourself")]),
                                                   Option([.hp(2)])]),
        Event(id: "event.liao_poster", options: [Option([.fame(2), .hp(-1)]), Option([])]),
        Event(id: "event.wulin_signup", options: [Option([.silver(-3), .fame(3)]), Option([.hp(-2)])]),
        Event(id: "event.wulin_spar", options: [Option([.hp(-2), .card("card.borrow_force")]),
                                                Option([.fame(2)])]),
        Event(id: "event.wulin_manual", options: [Option([.card("card.leg_sweep")]), Option([.fame(3)])]),
        Event(id: "event.wulin_inn", options: [Option([.silver(-3), .hp(8)]), Option([.hp(2)])])
    ]

    static let events: [String: Event] =
        Dictionary(uniqueKeysWithValues: (sharedEvents + playEvents).map { ($0.id, $0) })

    static func event(_ id: String) -> Event? { events[id] }
}
