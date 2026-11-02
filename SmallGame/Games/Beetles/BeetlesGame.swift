import Foundation

nonisolated extension BeetlesRules {
    /// The fight and the progress it feeds: tap to hatch, a 10 Hz `step`,
    /// and every purchase. `save` is always current, ready to be stored.
    nonisolated struct Game {
        private(set) var save: BeetlesSave
        private(set) var beetles: [Unit] = []
        private(set) var foes: [Unit] = []
        /// Game time in ticks: counted, not summed, so 300 ticks are 30
        /// seconds exactly and the boss clock never drifts a tick.
        private(set) var ticks = 0
        private(set) var hatchProgress = 0
        private var cheerTicks = 0
        /// Counting down while a boss is on the trunk.
        private var bossTicks: Int?
        /// Waves cleared since the run fell back from a boss.
        private(set) var farmedWaves = 0
        /// Honey from kills since the game began (offline earnings excluded).
        private(set) var honeyEarned: Double = 0
        /// This tick's events, cleared at the start of the next.
        private(set) var events: [Event] = []

        private var nextWave = BeetlesRules.ticks(BeetlesRules.waveGap)
        private var nextAutoHatch = BeetlesRules.ticks(BeetlesRules.autoHatchInterval)
        private var nextID = 1
        private var rng: SeededRandom

        init(save: BeetlesSave, seed: UInt64) {
            self.save = save
            rng = SeededRandom(seed: seed)
        }

        var isFieldFull: Bool { beetles.count >= BeetlesRules.fieldCap }
        var isCheering: Bool { cheerTicks > 0 }
        var time: Double { Double(ticks) * BeetlesRules.tick }
        var bossTimeLeft: Double? { bossTicks.map { Double($0) * BeetlesRules.tick } }

        // MARK: - Hatching

        /// One tap: a step toward the next hatch, or, with the trunk full,
        /// a second of cheering.
        mutating func tap() {
            if isFieldFull {
                cheerTicks = BeetlesRules.ticks(BeetlesRules.cheerTime)
                events.append(.cheered)
                return
            }
            addHatchPoint()
        }

        private mutating func addHatchPoint() {
            hatchProgress += 1
            guard hatchProgress >= save.hatchCost else { return }
            hatchProgress -= save.hatchCost
            hatch()
        }

        /// A beetle from the hatch pool, weighted by line; a scarab hatch
        /// brings two if there's room.
        private mutating func hatch() {
            let line = BeetlesRules.hatchLine(roll: rng.unit(), weights: Line.allCases.map { save.line($0).weight })
            for _ in 0..<line.brood where !isFieldFull {
                spawn(line)
            }
        }

        private mutating func spawn(_ line: Line) {
            let state = save.line(line)
            let stats = line.stats
            let scale = BeetlesRules.tierScale(state.tier)
            let hp = stats.hp * scale * BeetlesRules.levelScale(state.level)
            let species = BeetlesRules.species(line, tier: state.tier)
            let isNew = save.dex.insert(species).inserted
            beetles.append(Unit(id: nextID, kind: .beetle(line, tier: state.tier), y: rng.unit() * 3,
                                lane: rng.unit() * 2 - 1, hp: hp, maxHP: hp, attack: stats.attack * scale,
                                interval: stats.interval, range: stats.range, speed: stats.speed,
                                rally: stats.rally + rng.unit() * 4, cooldown: rng.unit() * stats.interval))
            events.append(.hatched(id: nextID, firstOfKind: isNew))
            nextID += 1
        }

        // MARK: - The tick

        mutating func step() {
            events = []
            ticks += 1
            cheerTicks = max(0, cheerTicks - 1)
            if ticks >= nextAutoHatch {
                nextAutoHatch += BeetlesRules.ticks(BeetlesRules.autoHatchInterval)
                if !isFieldFull { addHatchPoint() }
            }
            if foes.isEmpty, bossTicks == nil, ticks >= nextWave {
                sendWave()
            }
            moveAndFight(dt: BeetlesRules.tick)
            bury()
            if let left = bossTicks {
                bossTicks = left - 1
                if left - 1 <= 0, foes.contains(where: \.isBoss) {
                    bossEscaped()
                }
            }
        }

        private mutating func moveAndFight(dt: Double) {
            let speedUp = isCheering ? BeetlesRules.cheerSpeed : 1
            let attackScale = beetleAttackScale
            let frontFoe = foes.indices.min { foes[$0].y < foes[$1].y }
            for index in beetles.indices {
                beetles[index].cooldown -= dt * speedUp
                if beetles[index].line == .glow {
                    heal(from: index, dt: dt)
                }
                guard let target = frontFoe else {
                    let rally = beetles[index].rally
                    let gap = rally - beetles[index].y
                    beetles[index].y += max(-beetles[index].speed * dt, min(beetles[index].speed * dt, gap))
                    continue
                }
                let gap = foes[target].y - beetles[index].y
                if gap > beetles[index].range {
                    // Foes still filing in above the screen are waited for at its top.
                    let reach = min(gap - beetles[index].range, BeetlesRules.climbLimit - beetles[index].y)
                    beetles[index].y += max(0, min(beetles[index].speed * dt, reach))
                } else if beetles[index].cooldown <= 0 {
                    beetles[index].cooldown += beetles[index].interval
                    let damage = beetles[index].attack * attackScale[beetles[index].line ?? .stag, default: 1]
                    foes[target].hp -= damage
                    events.append(.hit(attacker: beetles[index].id, target: foes[target].id,
                                       ranged: beetles[index].range > 10))
                }
            }
            let front = beetles.indices.filter { beetles[$0].hp > 0 }.max { beetles[$0].y < beetles[$1].y }
            for index in foes.indices where foes[index].hp > 0 {
                foes[index].cooldown -= dt
                guard let front, let target = target(for: foes[index]) else {
                    foes[index].y = max(0, foes[index].y - foes[index].speed * dt)
                    continue
                }
                // Heading for a rhino, a foe still can't walk through the
                // beetle in front: it stops there and bites that one instead.
                let gap = foes[index].y - beetles[target].y
                if gap > foes[index].range {
                    let floor = beetles[front].y + 1
                    foes[index].y = max(min(foes[index].y, floor),
                                        foes[index].y - min(foes[index].speed * dt, gap - foes[index].range))
                }
                let reached = foes[index].y - beetles[target].y <= foes[index].range ? target
                    : foes[index].y - beetles[front].y <= foes[index].range ? front : nil
                if let reached, foes[index].cooldown <= 0 {
                    foes[index].cooldown += foes[index].interval
                    strike(from: index, at: reached)
                }
            }
        }

        /// Level and sap per line, times the glow aura.
        private var beetleAttackScale: [Line: Double] {
            let glowTiers = beetles.compactMap { unit -> Int? in
                if case let .beetle(.glow, tier) = unit.kind { return tier }
                return nil
            }
            let common = BeetlesRules.sapScale(save.sap) * BeetlesRules.glowAura(tiers: glowTiers)
            var scales: [Line: Double] = [:]
            for line in Line.allCases {
                scales[line] = common * BeetlesRules.levelScale(save.line(line).level)
            }
            return scales
        }

        private mutating func heal(from index: Int, dt: Double) {
            beetles[index].healCooldown -= dt
            guard beetles[index].healCooldown <= 0 else { return }
            beetles[index].healCooldown += BeetlesRules.glowHealInterval
            guard let hurt = beetles.indices.min(by: {
                beetles[$0].hp / beetles[$0].maxHP < beetles[$1].hp / beetles[$1].maxHP
            }), beetles[hurt].hp < beetles[hurt].maxHP, beetles[hurt].hp > 0 else { return }
            beetles[hurt].hp = min(beetles[hurt].maxHP,
                                   beetles[hurt].hp + beetles[index].maxHP * BeetlesRules.glowHealShare)
            events.append(.healed(id: beetles[hurt].id))
        }

        /// The nearest rhino within reach draws the attack; otherwise the
        /// beetle out in front.
        private func target(for foe: Unit) -> Int? {
            var front: Int?
            var rhino: Int?
            for index in beetles.indices where beetles[index].hp > 0 {
                if front.map({ beetles[index].y > beetles[$0].y }) ?? true { front = index }
                if beetles[index].line == .rhino, foe.y - beetles[index].y <= foe.range + 4,
                   rhino.map({ beetles[index].y > beetles[$0].y }) ?? true {
                    rhino = index
                }
            }
            return rhino ?? front
        }

        /// A boss's blow lands on everyone close to its target.
        private mutating func strike(from index: Int, at target: Int) {
            let foe = foes[index]
            let center = beetles[target].y
            for victim in beetles.indices where beetles[victim].hp > 0
                && (victim == target || (foe.isBoss && abs(beetles[victim].y - center) < 4)) {
                beetles[victim].hp -= foe.attack
            }
            events.append(.hit(attacker: foe.id, target: beetles[target].id, ranged: foe.range > 10))
        }

        /// Removes the dead, pays for foes, and ends the wave when the last
        /// one falls.
        private mutating func bury() {
            beetles.removeAll { unit in
                guard unit.hp <= 0 else { return false }
                events.append(.died(id: unit.id, honey: 0))
                return true
            }
            guard foes.contains(where: { $0.hp <= 0 }) else { return }
            let stage = save.stage
            var bossDown = false
            foes.removeAll { unit in
                guard unit.hp <= 0, case let .foe(foe) = unit.kind else { return false }
                let honey = foe.isBoss ? BeetlesRules.bossDrop(stage: stage)
                    : BeetlesRules.drop(stage: stage) * foe.dropScale
                save.honey += honey
                honeyEarned += honey
                bossDown = bossDown || foe.isBoss
                events.append(.died(id: unit.id, honey: honey))
                return true
            }
            if foes.isEmpty {
                waveCleared(bossDown: bossDown)
            }
        }

        private mutating func waveCleared(bossDown: Bool) {
            bossTicks = nil
            nextWave = ticks + BeetlesRules.ticks(BeetlesRules.waveGap)
            if save.farming && !bossDown {
                farmedWaves += 1
                return
            }
            save.farming = false
            reach(save.stage + 1)
        }

        private mutating func reach(_ stage: Int) {
            save.stage = stage
            save.runBest = max(save.runBest, stage)
            let isRecord = stage > save.bestStage
            save.bestStage = max(save.bestStage, stage)
            events.append(.stageReached(stage: stage, isRecord: isRecord))
        }

        private mutating func bossEscaped() {
            foes = []
            bossTicks = nil
            save.stage = max(1, save.stage - 1)
            save.farming = true
            farmedWaves = 0
            nextWave = ticks + BeetlesRules.ticks(BeetlesRules.waveGap)
            events.append(.bossEscaped)
        }

        // MARK: - Waves

        private mutating func sendWave() {
            let stage = save.stage
            if BeetlesRules.isBossStage(stage) {
                let boss = BeetlesRules.boss(for: stage)
                addFoe(boss, hp: BeetlesRules.bossHP(stage: stage), at: BeetlesRules.fieldTop - 8, lane: 0)
                bossTicks = BeetlesRules.ticks(BeetlesRules.bossTime)
                events.append(.waveStarted(boss: true))
                return
            }
            for slot in 0..<BeetlesRules.waveSlots(stage: stage) {
                let foe = BeetlesRules.foe(roll: rng.unit(), stage: stage)
                for member in 0..<foe.pack {
                    addFoe(foe, hp: BeetlesRules.foeHP(stage: stage) * foe.hpScale,
                           at: BeetlesRules.fieldTop + Double(slot) * 7 + Double(member) * 3,
                           lane: rng.unit() * 2 - 1)
                }
            }
            events.append(.waveStarted(boss: false))
        }

        private mutating func addFoe(_ foe: Foe, hp: Double, at y: Double, lane: Double) {
            foes.append(Unit(id: nextID, kind: .foe(foe), y: y, lane: lane, hp: hp, maxHP: hp,
                             attack: BeetlesRules.foeAttack(stage: save.stage) * foe.attackScale,
                             interval: foe.interval, range: foe.range, speed: foe.speed, rally: 0,
                             cooldown: foe.interval / 2))
            nextID += 1
        }

        // MARK: - Spending

        /// Back up to the boss stage the run fell from.
        mutating func challengeBoss() {
            guard save.farming else { return }
            save.farming = false
            foes = []
            save.stage += 1
            nextWave = ticks
        }

        var canChallengeBoss: Bool { save.farming }

        // Prices live on the save (`BeetlesShop.swift`); buying goes through
        // here so the fight's own copy is the one that changes.
        @discardableResult
        mutating func levelUp(_ line: Line) -> Bool { save.levelUp(line) }
        @discardableResult
        mutating func evolve(_ line: Line) -> Bool { save.evolve(line) }
        @discardableResult
        mutating func favor(_ line: Line) -> Bool { save.favor(line) }
        @discardableResult
        mutating func upgradeHatch() -> Bool { save.upgradeHatch() }

        /// "Emerging": the run starts over from stage 1 for sap; the dex,
        /// the record and the sap stay.
        @discardableResult
        mutating func emerge() -> Bool {
            let gain = save.sapOnEmerging
            guard gain > 0 else { return false }
            var fresh = BeetlesSave.initial
            fresh.sap = save.sap + gain
            fresh.bestStage = save.bestStage
            fresh.dex = save.dex
            fresh.emergences = save.emergences + 1
            fresh.savedAt = save.savedAt
            save = fresh
            beetles = []
            foes = []
            hatchProgress = 0
            bossTicks = nil
            farmedWaves = 0
            nextWave = ticks + BeetlesRules.ticks(BeetlesRules.waveGap)
            return true
        }

        /// Adds honey from outside the fight (offline earnings).
        mutating func receive(_ honey: Double) {
            save.honey += max(0, honey)
        }

        mutating func stamp(_ date: Date) {
            save.savedAt = date.timeIntervalSince1970
        }

        /// Debug: fills the trunk at once, as if hatched by many taps.
        mutating func fillField() {
            while !isFieldFull {
                hatch()
            }
        }
    }
}
