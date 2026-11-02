import Foundation

nonisolated extension BeetlesRules {
    /// One beetle or foe on the trunk.
    nonisolated struct Unit: Equatable {
        enum Kind: Equatable {
            case beetle(Line, tier: Int)
            case foe(Foe)
        }

        let id: Int
        let kind: Kind
        /// Along the trunk, 0 at the roots.
        var y: Double
        /// Across the trunk, −1...1: only where the scene draws it.
        let lane: Double
        var hp: Double
        let maxHP: Double
        /// Before level, sap and aura for a beetle (those apply live); final
        /// for a foe.
        let attack: Double
        let interval: Double
        let range: Double
        let speed: Double
        let rally: Double
        var cooldown: Double
        var healCooldown: Double = BeetlesRules.glowHealInterval

        var line: Line? {
            if case let .beetle(line, _) = kind { return line }
            return nil
        }

        var isBoss: Bool {
            if case let .foe(foe) = kind { return foe.isBoss }
            return false
        }
    }

    /// What happened during a tick, for the scene to draw and play.
    enum Event: Equatable {
        case hatched(id: Int, firstOfKind: Bool)
        case cheered
        case hit(attacker: Int, target: Int, ranged: Bool)
        case healed(id: Int)
        case died(id: Int, honey: Double)
        case waveStarted(boss: Bool)
        /// The stage `stage` was reached; `isRecord` when no run got this far.
        case stageReached(stage: Int, isRecord: Bool)
        case bossEscaped
    }
}
