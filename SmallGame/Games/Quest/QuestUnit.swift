import Foundation

nonisolated extension QuestRules {
    /// One hero or spirit in the corridor.
    nonisolated struct Unit: Equatable {
        enum Kind: Equatable {
            case hero(Hero)
            case foe(Foe)
        }

        let id: Int
        let kind: Kind
        /// Along the corridor, 0 at the heroes' end.
        var x: Double
        /// Up or down the corridor, −1...1: only where the scene draws it.
        let lane: Double
        var hp: Double
        let maxHP: Double
        /// Before the class president's aura and rally, which apply live.
        let attack: Double
        let interval: Double
        let range: Double
        let speed: Double
        var cooldown: Double
        /// Ticks left frozen by a whistle.
        var stunTicks = 0

        var hero: Hero? {
            if case let .hero(hero) = kind { return hero }
            return nil
        }

        var foe: Foe? {
            if case let .foe(foe) = kind { return foe }
            return nil
        }

        var isBoss: Bool { foe?.isBoss ?? false }
        var isAlive: Bool { hp > 0 }
    }

    /// What happened during a tick, for the scene to draw and play.
    enum Event: Equatable {
        case hit(attacker: Int, target: Int, ranged: Bool)
        case healed(id: Int)
        case stunned(id: Int)
        case fell(id: Int)
        /// A spirit gone, and the pocket money it left.
        case defeated(id: Int, coins: Double)
        case ultimate(Hero)
        case gear(String)
        case stars(Hero, count: Int)
        case joined(Hero)
        case waveStarted(boss: Bool)
        /// The stage `stage` was reached; `isRecord` when it's the furthest yet.
        case stageReached(stage: Int, isRecord: Bool)
        /// The boss got away, or the whole party fell: back a stage to farm.
        case pushedBack(boss: Bool)
    }
}
