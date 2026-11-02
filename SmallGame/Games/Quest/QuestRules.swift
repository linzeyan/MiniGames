import Foundation

/// Pure rules for "After-School Quest": the five class leaders, the school's
/// night spirits and legends, the stationery gear, and every curve and price.
/// The battle itself is `QuestRules.Game`, a fixed 10 Hz tick the scene only
/// draws, so offline earnings and the balance tests run the very same fight.
///
/// Positions run along the corridor, 0 at the left edge where the heroes
/// stand to `fieldEnd` on the right where the spirits come in; the scene maps
/// them onto the screen.
nonisolated enum QuestRules {
    static let tick = 0.1
    /// Whole ticks in `seconds`: timers count ticks so they never drift.
    static func ticks(_ seconds: Double) -> Int { Int((seconds / tick).rounded()) }
    static let fieldEnd = 100.0
    static let partySize = 4
    static let bossEvery = 10
    static let bossTime = 30.0
    /// Seconds between one wave falling and the next coming in.
    static let waveGap = 1.0
    static let offlineCap: TimeInterval = 8 * 3600
    static let offlineShare = 0.5
    static let offlineGearCap = 20
    static let maxStars = 5
    /// The star from which a hero's passive works.
    static let passiveStar = 3

    // MARK: - Heroes

    /// A class leader. Raw values are the save's keys and the sprites'
    /// stems, so they never change.
    enum Hero: String, CaseIterable, Codable {
        case sports, discipline, arts, hygiene, monitor

        /// Level 1, no stars, no gear.
        var stats: Stats {
            switch self {
            // The tank: stands in front, so the spirits reach him first.
            case .sports: Stats(hp: 90, attack: 2.4, interval: 1.0, range: 8, x: 36, charge: 12)
            // Every whistle blast freezes its target for a moment.
            case .discipline: Stats(hp: 45, attack: 1.8, interval: 1.4, range: 46, x: 26, charge: 15)
            // Chalk from the back row: the party's damage.
            case .arts: Stats(hp: 40, attack: 4.2, interval: 1.2, range: 62, x: 16, charge: 10)
            // Sweeps the most hurt friend back up, and pokes in between.
            case .hygiene: Stats(hp: 50, attack: 1.2, interval: 1.0, range: 46, x: 10, charge: 12)
            // Everyone hits harder while she's standing.
            case .monitor: Stats(hp: 55, attack: 1.8, interval: 1.0, range: 46, x: 31, charge: 15)
            }
        }

        /// The boss stage whose fall brings this hero along; 0 for the two
        /// who start.
        var joinsAfter: Int {
            switch self {
            case .sports, .arts: 0
            case .hygiene: 10
            case .discipline: 30
            case .monitor: 60
            }
        }
    }

    nonisolated struct Stats: Equatable {
        let hp: Double
        let attack: Double
        /// Seconds between attacks.
        let interval: Double
        let range: Double
        /// Where the hero stands; the tank furthest forward.
        let x: Double
        /// Seconds of fighting that fill the ultimate.
        let charge: Double
    }

    static let starters: [Hero] = Hero.allCases.filter { $0.joinsAfter == 0 }

    /// Each level hits and lasts 8% more than the one before.
    static func levelScale(_ level: Int) -> Double { pow(1.08, Double(level - 1)) }

    /// Each star adds a quarter of the hero's base, added rather than compounded.
    static func starScale(_ stars: Int) -> Double { 1 + 0.25 * Double(stars) }

    // Ultimates and the hero's own tricks.
    static let tauntTime = 3.0
    static let tauntGuard = 0.5
    static let stunHit = 0.5
    static let stunHitPassive = 1.0
    static let stunAll = 2.0
    static let blackboardScale = 5.0
    static let sweepInterval = 2.0
    /// A sweep heals this share of the friend's own max hp.
    static let sweepShare = 0.08
    static let sweepPassive = 1.5
    static let cheerAll = 0.3
    static let aura = 0.15
    static let auraPassive = 0.3
    static let rallyTime = 5.0
    static let rallySpeed = 2.0
    /// The sports captain's passive: blows land a quarter softer.
    static let toughPassive = 0.75
    /// The art leader's passive: chalk dust hits the spirit behind for half.
    static let splashPassive = 0.5

    // MARK: - Spirits

    enum Foe: String, CaseIterable {
        case dust, sock, plane, boot, chair, bento
        case homework, stairs, model, piano, portrait, shadow, statue, tank

        static let bosses: [Foe] = [.homework, .stairs, .model, .piano, .portrait, .shadow, .statue, .tank]

        var isBoss: Bool { Self.bosses.contains(self) }

        /// The stage from which a spirit turns up in waves.
        var from: Int {
            switch self {
            case .dust, .sock: 1
            case .plane: 3
            case .boot: 6
            case .chair: 12
            case .bento: 21
            default: .max
            }
        }

        /// Multipliers on the stage's hp / attack / drop.
        var hpScale: Double {
            switch self {
            case .dust: 0.6
            case .sock: 1
            case .plane: 0.6
            case .boot: 0.9
            case .chair: 1.4
            case .bento: 2.2
            default: 1
            }
        }

        var attackScale: Double {
            switch self {
            case .dust: 0.8
            case .sock: 1
            case .plane: 1.1
            case .boot: 1.2
            case .chair: 1.3
            case .bento: 0.8
            default: 2
            }
        }

        var dropScale: Double { isBoss ? 1 : hpScale }

        var speed: Double {
            switch self {
            case .dust: 14
            case .sock: 10
            case .plane: 13
            case .boot: 9
            case .chair: 8
            case .bento: 6
            case .shadow: 9
            default: 5
            }
        }

        /// Paper planes glide in from afar; boots splash from a step back.
        var range: Double {
            switch self {
            case .plane: 26
            case .boot: 18
            case .piano, .tank: 30
            default: isBoss ? 10 : 6
            }
        }

        var interval: Double { isBoss ? 1.2 : 1.3 }
    }

    static func isBossStage(_ stage: Int) -> Bool { stage % bossEvery == 0 }

    /// The ten-stage stretch a stage is in, from 0; areas and bosses cycle
    /// through eight.
    static func area(of stage: Int) -> Int { (max(1, stage) - 1) / bossEvery % Foe.bosses.count }

    /// The legend waiting at the end of the stage's area.
    static func boss(for stage: Int) -> Foe { Foe.bosses[area(of: stage)] }

    /// The shared difficulty curve as a share of "par": a party leveled one
    /// level a stage. Below 1 for the first forty stages, so a party that
    /// only levels walks through them; past 200 the steps make every boss a
    /// wall to farm for.
    static func foeStrength(stage: Int) -> Double {
        DifficultyCurve.value(at: stage, from: 0.35, to: 3.5)
    }

    /// Par grows at the heroes' 8% a level, one level a stage.
    static func par(_ stage: Int) -> Double { pow(1.08, Double(stage - 1)) }

    static func foeHP(stage: Int) -> Double { 24 * par(stage) * foeStrength(stage: stage) }
    static func foeAttack(stage: Int) -> Double { 2.4 * par(stage) * foeStrength(stage: stage) }

    /// Slots in a stage's wave: three, a few more late in each ten.
    static func waveSlots(stage: Int) -> Int { 3 + (stage % bossEvery) / 4 }

    /// Which spirit a slot is, from those the stage has reached.
    static func foe(roll: Double, stage: Int) -> Foe {
        let pool = Foe.allCases.filter { !$0.isBoss && $0.from <= stage }
        return pool[min(pool.count - 1, Int(roll * Double(pool.count)))]
    }

    /// Seven times an average spirit; a boss's blow also splashes the rest of
    /// the party.
    static func bossHP(stage: Int) -> Double { 7 * foeHP(stage: stage) }
    static let bossSplash = 0.4

    // MARK: - Coins and prices

    static func drop(stage: Int) -> Double { 2 * pow(1.1, Double(stage - 1)) }
    static func bossDrop(stage: Int) -> Double { 12 * drop(stage: stage) }

    /// Pocket money for the next level from `level`.
    static func levelCost(_ level: Int) -> Double { 5 * pow(1.11, Double(level - 1)) }

    /// Star stickers for the next star from `stars`.
    static func starCost(_ stars: Int) -> Int { 5 * (stars + 1) }

    /// Star stickers a boss drops, for one hero in the party.
    static func bossStars(stage: Int) -> Int { 3 + stage / 20 }

    // MARK: - Gear

    enum Slot: String, CaseIterable, Codable {
        /// Raises attack.
        case weapon
        /// Raises hp.
        case armor
    }

    /// One kind of stationery. Raw values are the gear ids' stems.
    enum Gear: String, CaseIterable {
        case ruler, compass, protractor, setsquare, stapler, marker
        case pencilcase, pad, eraser, dictionary, glue, sharpener

        var slot: Slot {
            switch self {
            case .ruler, .compass, .protractor, .setsquare, .stapler, .marker: .weapon
            default: .armor
            }
        }

        /// The bonus at the lowest rarity, on attack or hp.
        var base: Double {
            switch self {
            case .ruler, .pad: 0.10
            case .eraser, .marker: 0.12
            case .compass, .glue: 0.14
            case .protractor, .sharpener: 0.16
            case .setsquare, .dictionary: 0.18
            case .stapler, .pencilcase: 0.20
            }
        }
    }

    static let rarities = 4

    /// Three of a kind merge into one a rarity up, worth two of it.
    static func rarityScale(_ rarity: Int) -> Double { pow(2, Double(rarity - 1)) }

    /// `ruler_3`: the gear id the bag and the slots keep.
    static func gearID(_ gear: Gear, rarity: Int) -> String { gear.rawValue + "_" + String(rarity) }

    static let allGear: Set<String> = Set(Gear.allCases.flatMap { gear in
        (1...rarities).map { gearID(gear, rarity: $0) }
    })

    /// The kind and rarity a gear id names; nil for an id this version
    /// doesn't know.
    static func parseGear(_ id: String) -> (gear: Gear, rarity: Int)? {
        let parts = id.split(separator: "_")
        guard parts.count == 2, let gear = Gear(rawValue: String(parts[0])),
              let rarity = Int(parts[1]), (1...rarities).contains(rarity) else { return nil }
        return (gear, rarity)
    }

    /// Bonus a gear id gives on its slot's stat.
    static func bonus(_ id: String) -> Double {
        guard let (gear, rarity) = parseGear(id) else { return 0 }
        return gear.base * rarityScale(rarity)
    }

    /// Chance a cleared ordinary wave drops a piece; a boss always does.
    static let gearChance = 0.3

    /// A piece of gear from two rolls in [0, 1): a kind, and a rarity that
    /// later stages make better; a boss's piece is a rarity up.
    static func gear(kindRoll: Double, rarityRoll: Double, stage: Int, boss: Bool) -> String {
        let kind = Gear.allCases[min(Gear.allCases.count - 1, Int(kindRoll * Double(Gear.allCases.count)))]
        let level = Double(stage)
        let fine = min(0.5, 0.15 + level / 200)
        let rare = min(0.2, level / 1000)
        let legend = min(0.05, level / 4000)
        var rarity = 1 + (rarityRoll < fine ? 1 : 0) + (rarityRoll < rare ? 1 : 0) + (rarityRoll < legend ? 1 : 0)
        if boss { rarity = min(rarities, rarity + 1) }
        return gearID(kind, rarity: rarity)
    }
}
