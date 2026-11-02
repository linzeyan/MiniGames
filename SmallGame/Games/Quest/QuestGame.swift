import Foundation

nonisolated extension QuestRules {
    /// The fight and the progress it feeds: a 10 Hz `step`, the ultimates,
    /// and every purchase. `save` is always current, ready to be stored.
    nonisolated struct Game {
        private(set) var save: QuestSave
        /// The party in the corridor, fallen ones included until the next wave.
        private(set) var heroes: [Unit] = []
        private(set) var foes: [Unit] = []
        /// Game time in ticks: counted, not summed, so 300 ticks are 30
        /// seconds exactly and the boss clock never drifts a tick.
        private(set) var ticks = 0
        /// Ticks of charge per hero; full at `stats.charge` seconds.
        private(set) var energy: [Hero: Int] = [:]
        private(set) var tauntTicks = 0
        private(set) var rallyTicks = 0
        /// Counting down while a boss is out.
        private var bossTicks: Int?
        /// Waves cleared since the party was pushed back.
        private(set) var farmedWaves = 0
        /// Since the game began (offline earnings excluded): what `farmRate` measures.
        private(set) var coinsEarned: Double = 0
        private(set) var wavesCleared = 0
        /// This tick's events, cleared at the start of the next.
        private(set) var events: [Event] = []

        private var nextWave = QuestRules.ticks(QuestRules.waveGap)
        private var sweepTicks = QuestRules.ticks(QuestRules.sweepInterval)
        private var nextID = 100
        private var rng: SeededRandom

        init(save: QuestSave, seed: UInt64) {
            self.save = save
            rng = SeededRandom(seed: seed)
            deploy()
        }

        var time: Double { Double(ticks) * QuestRules.tick }
        var bossTimeLeft: Double? { bossTicks.map { Double($0) * QuestRules.tick } }
        var isWaveOn: Bool { !foes.isEmpty }
        var canChallenge: Bool { save.farming }

        /// Fresh, full-health units for the party, in formation.
        private mutating func deploy() {
            heroes = save.partyHeroes.map(unit(for:))
        }

        /// After a purchase: the party's numbers change at once, each hero
        /// keeping the share of health it had; the party itself is redrawn.
        private mutating func restat() {
            guard isWaveOn else {
                deploy()
                return
            }
            var units: [Unit] = []
            for hero in save.partyHeroes {
                var fresh = unit(for: hero)
                if let old = heroes.first(where: { $0.hero == hero }) {
                    fresh.hp = old.hp <= 0 ? old.hp : fresh.maxHP * old.hp / old.maxHP
                    fresh.cooldown = old.cooldown
                }
                units.append(fresh)
            }
            heroes = units
        }

        // MARK: - The tick

        mutating func step() {
            events = []
            ticks += 1
            tauntTicks = max(0, tauntTicks - 1)
            rallyTicks = max(0, rallyTicks - 1)
            if isWaveOn {
                for unit in heroes where unit.isAlive {
                    if let hero = unit.hero {
                        energy[hero] = min((energy[hero] ?? 0) + 1, QuestRules.ticks(hero.stats.charge))
                    }
                }
                if save.autoUltimate {
                    for hero in save.partyHeroes where isReady(hero) {
                        unleash(hero)
                    }
                }
            }
            if !isWaveOn, bossTicks == nil, ticks >= nextWave {
                sendWave()
            }
            fight(dt: QuestRules.tick)
            bury()
            if let left = bossTicks {
                bossTicks = left - 1
                if left - 1 <= 0, foes.contains(where: \.isBoss) {
                    pushBack(boss: true)
                }
            }
        }

        private mutating func fight(dt: Double) {
            let speedUp = rallyTicks > 0 ? QuestRules.rallySpeed : 1
            let scale = attackScale
            for index in heroes.indices where heroes[index].isAlive {
                heroes[index].cooldown = max(0, heroes[index].cooldown - dt * speedUp)
                if heroes[index].hero == .hygiene { sweep(from: index) }
                guard heroes[index].cooldown <= 0, let target = nearestFoe(within: heroes[index]) else { continue }
                heroes[index].cooldown += heroes[index].interval
                strike(from: index, at: target, damage: heroes[index].attack * scale)
            }
            guard let front = heroes.indices.filter({ heroes[$0].isAlive }).max(by: { heroes[$0].x < heroes[$1].x })
            else { return }
            let taunter = tauntTicks > 0 ? heroes.firstIndex { $0.hero == .sports && $0.isAlive } : nil
            let target = taunter ?? front
            for index in foes.indices where foes[index].isAlive {
                if foes[index].stunTicks > 0 {
                    foes[index].stunTicks -= 1
                    continue
                }
                foes[index].cooldown = max(0, foes[index].cooldown - dt)
                // Nobody walks through the hero in front.
                let stop = max(heroes[target].x + foes[index].range, heroes[front].x + 2)
                if foes[index].x > stop {
                    foes[index].x = max(stop, foes[index].x - foes[index].speed * dt)
                }
                guard foes[index].x - heroes[target].x <= foes[index].range + 0.01,
                      foes[index].cooldown <= 0 else { continue }
                foes[index].cooldown += foes[index].interval
                blow(from: index, at: target)
            }
        }

        /// The nearest spirit the hero can reach, if any.
        private func nearestFoe(within hero: Unit) -> Int? {
            let reachable = foes.indices.filter {
                foes[$0].isAlive && foes[$0].x - hero.x <= hero.range && foes[$0].x <= QuestRules.fieldEnd
            }
            return reachable.min { foes[$0].x < foes[$1].x }
        }

        private mutating func strike(from index: Int, at target: Int, damage: Double) {
            foes[target].hp -= damage
            let attacker = heroes[index]
            events.append(.hit(attacker: attacker.id, target: foes[target].id, ranged: attacker.range > 20))
            switch attacker.hero {
            case .discipline:
                let stun = hasPassive(.discipline) ? QuestRules.stunHitPassive : QuestRules.stunHit
                foes[target].stunTicks = max(foes[target].stunTicks, QuestRules.ticks(stun))
            case .arts where hasPassive(.arts):
                let behind = foes.indices.filter { $0 != target && foes[$0].isAlive }
                    .min { foes[$0].x < foes[$1].x }
                if let behind { foes[behind].hp -= damage * QuestRules.splashPassive }
            default:
                break
            }
        }

        /// A spirit's blow on its target; a boss's splashes onto the rest.
        private mutating func blow(from index: Int, at target: Int) {
            let foe = foes[index]
            for victim in heroes.indices where heroes[victim].isAlive {
                guard victim == target || foe.isBoss else { continue }
                let share = victim == target ? 1 : QuestRules.bossSplash
                heroes[victim].hp -= foe.attack * share * damageScale(for: heroes[victim].hero ?? .sports)
            }
            events.append(.hit(attacker: foe.id, target: heroes[target].id, ranged: foe.range > 20))
        }

        /// The cleaning leader sweeps the most hurt friend back up.
        private mutating func sweep(from index: Int) {
            sweepTicks -= 1
            guard sweepTicks <= 0 else { return }
            sweepTicks = QuestRules.ticks(QuestRules.sweepInterval)
            guard let hurt = heroes.indices.filter({ heroes[$0].isAlive && heroes[$0].hp < heroes[$0].maxHP })
                .min(by: { heroes[$0].hp / heroes[$0].maxHP < heroes[$1].hp / heroes[$1].maxHP }) else { return }
            let share = QuestRules.sweepShare * (hasPassive(.hygiene) ? QuestRules.sweepPassive : 1)
            heroes[hurt].hp = min(heroes[hurt].maxHP, heroes[hurt].hp + heroes[hurt].maxHP * share)
            events.append(.healed(id: heroes[hurt].id))
        }

        // MARK: - Ultimates

        /// A hero's ultimate, when it's full and a wave is on.
        @discardableResult
        mutating func unleash(_ hero: Hero) -> Bool {
            guard isReady(hero), let me = heroes.first(where: { $0.hero == hero }) else { return false }
            energy[hero] = 0
            switch hero {
            case .sports:
                tauntTicks = QuestRules.ticks(QuestRules.tauntTime)
            case .discipline:
                for index in foes.indices where foes[index].isAlive {
                    foes[index].stunTicks = max(foes[index].stunTicks, QuestRules.ticks(QuestRules.stunAll))
                    events.append(.stunned(id: foes[index].id))
                }
            case .arts:
                let damage = me.attack * attackScale * QuestRules.blackboardScale
                for index in foes.indices where foes[index].isAlive && foes[index].x <= QuestRules.fieldEnd {
                    foes[index].hp -= damage
                }
            case .hygiene:
                for index in heroes.indices where heroes[index].isAlive {
                    heroes[index].hp = min(heroes[index].maxHP,
                                           heroes[index].hp + heroes[index].maxHP * QuestRules.cheerAll)
                    events.append(.healed(id: heroes[index].id))
                }
            case .monitor:
                rallyTicks = QuestRules.ticks(QuestRules.rallyTime)
            }
            events.append(.ultimate(hero))
            return true
        }

        // MARK: - Waves

        private mutating func sendWave() {
            deploy()
            tauntTicks = 0
            rallyTicks = 0
            let stage = save.stage
            if QuestRules.isBossStage(stage) {
                addFoe(QuestRules.boss(for: stage), hp: QuestRules.bossHP(stage: stage), at: 82, lane: 0)
                bossTicks = QuestRules.ticks(QuestRules.bossTime)
                events.append(.waveStarted(boss: true))
                return
            }
            for slot in 0..<QuestRules.waveSlots(stage: stage) {
                let foe = QuestRules.foe(roll: rng.unit(), stage: stage)
                addFoe(foe, hp: QuestRules.foeHP(stage: stage) * foe.hpScale,
                       at: QuestRules.fieldEnd - 6 + Double(slot) * 9, lane: rng.unit() * 1.6 - 0.8)
            }
            events.append(.waveStarted(boss: false))
        }

        private mutating func addFoe(_ foe: Foe, hp: Double, at x: Double, lane: Double) {
            foes.append(Unit(id: nextID, kind: .foe(foe), x: x, lane: lane, hp: hp, maxHP: hp,
                             attack: QuestRules.foeAttack(stage: save.stage) * foe.attackScale,
                             interval: foe.interval, range: foe.range, speed: foe.speed,
                             cooldown: foe.interval / 2))
            nextID += 1
        }

        /// Pays for fallen spirits, notes fallen heroes, and settles the wave.
        private mutating func bury() {
            for index in heroes.indices where heroes[index].hp <= 0 && heroes[index].hp > -.infinity {
                heroes[index].hp = -.infinity
                events.append(.fell(id: heroes[index].id))
            }
            if isWaveOn, !heroes.contains(where: \.isAlive) {
                pushBack(boss: foes.contains(where: \.isBoss))
                return
            }
            guard foes.contains(where: { !$0.isAlive }) else { return }
            let stage = save.stage
            var bossDown = false
            foes.removeAll { unit in
                guard !unit.isAlive, let foe = unit.foe else { return false }
                let coins = foe.isBoss ? QuestRules.bossDrop(stage: stage)
                    : QuestRules.drop(stage: stage) * foe.dropScale
                save.coins += coins
                coinsEarned += coins
                bossDown = bossDown || foe.isBoss
                events.append(.defeated(id: unit.id, coins: coins))
                return true
            }
            if foes.isEmpty {
                waveCleared(bossDown: bossDown)
            }
        }

        private mutating func waveCleared(bossDown: Bool) {
            bossTicks = nil
            wavesCleared += 1
            nextWave = ticks + QuestRules.ticks(QuestRules.waveGap)
            if bossDown || rng.unit() < QuestRules.gearChance {
                let id = QuestRules.gear(kindRoll: rng.unit(), rarityRoll: rng.unit(), stage: save.stage,
                                         boss: bossDown)
                save.bag[id, default: 0] += 1
                events.append(.gear(id))
            }
            if bossDown {
                let party = save.partyHeroes
                let hero = party[min(party.count - 1, Int(rng.unit() * Double(party.count)))]
                let count = QuestRules.bossStars(stage: save.stage)
                save.heroes[hero.rawValue]?.shards += count
                events.append(.stars(hero, count: count))
            }
            if save.farming && !bossDown {
                farmedWaves += 1
                return
            }
            save.farming = false
            reach(save.stage + 1)
        }

        private mutating func reach(_ stage: Int) {
            save.stage = stage
            let isRecord = stage > save.bestStage
            save.bestStage = max(save.bestStage, stage)
            events.append(.stageReached(stage: stage, isRecord: isRecord))
            for hero in Hero.allCases where hero.joinsAfter > 0 && hero.joinsAfter < stage
                && save.heroes[hero.rawValue] == nil {
                join(hero)
            }
        }

        /// A new friend joins at the party's average level, so it isn't
        /// knocked down at once, and takes a free place in the party.
        private mutating func join(_ hero: Hero) {
            let levels = save.partyHeroes.compactMap { save.hero($0)?.level }
            var state = QuestSave.HeroState.fresh
            state.level = max(1, levels.reduce(0, +) / max(1, levels.count))
            save.heroes[hero.rawValue] = state
            if save.party.count < QuestRules.partySize {
                save.party.append(hero.rawValue)
            }
            events.append(.joined(hero))
        }

        /// The boss got away or the party fell: back to the stage below, to
        /// farm until challenged again. On stage 1 the wave just starts over.
        private mutating func pushBack(boss: Bool) {
            foes = []
            bossTicks = nil
            nextWave = ticks + QuestRules.ticks(QuestRules.waveGap)
            if save.stage > 1 {
                save.stage -= 1
                save.farming = true
            }
            farmedWaves = 0
            events.append(.pushedBack(boss: boss))
        }

        // MARK: - Spending

        /// Back up to the stage the party was pushed back from.
        mutating func challenge() {
            guard save.farming else { return }
            save.farming = false
            foes = []
            bossTicks = nil
            save.stage += 1
            nextWave = ticks
        }

        // Prices live on the save (`QuestShop.swift`); buying goes through
        // here so the fight's own copy is the one that changes.
        @discardableResult
        mutating func levelUp(_ hero: Hero) -> Bool { change { $0.levelUp(hero) } }
        @discardableResult
        mutating func starUp(_ hero: Hero) -> Bool { change { $0.starUp(hero) } }
        @discardableResult
        mutating func equip(_ gear: String, on hero: Hero) -> Bool { change { $0.equip(gear, on: hero) } }
        @discardableResult
        mutating func equipBest() -> Bool { change { $0.equipBest() } }
        @discardableResult
        mutating func mergeGear() -> Bool { change { $0.mergeGear() } }
        @discardableResult
        mutating func toggleParty(_ hero: Hero) -> Bool { change { $0.toggleParty(hero) } }

        mutating func setAutoUltimate(_ on: Bool) {
            save.autoUltimate = on
        }

        private mutating func change(_ purchase: (inout QuestSave) -> Bool) -> Bool {
            guard purchase(&save) else { return false }
            restat()
            return true
        }

        /// Adds what was gathered outside the fight (offline earnings).
        mutating func receive(coins: Double, gear: [String]) {
            save.coins += max(0, coins)
            for id in gear where QuestRules.allGear.contains(id) {
                save.bag[id, default: 0] += 1
            }
        }

        mutating func stamp(_ date: Date) {
            save.savedAt = date.timeIntervalSince1970
        }
    }
}
