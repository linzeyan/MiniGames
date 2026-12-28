import Foundation

nonisolated extension PaddyRules {
    /// One run on one map: the 10 Hz `step`, building, and calling waves.
    /// `checkpoint` is the run as it stood when the current wave began,
    /// which is what the save keeps.
    struct Game {
        let map: Map
        /// The last wave started; 0 before the first.
        private(set) var wave: Int
        private(set) var coins: Int
        private(set) var barn: Int
        private(set) var towers: [Int: Placed] = [:]
        private(set) var foes: [Foe] = []
        private(set) var sparks: [Spark] = []
        /// Ticks until the next wave; nil while this one is still filing in.
        private(set) var countdown: Int?
        private(set) var events: [Event] = []
        private(set) var isOver = false
        private(set) var checkpoint: PaddySave.Run
        private var pending: [Spawn] = []
        private var waveTicks = 0
        private var spawned = 0
        private var nextID = 1

        init(map: Map) {
            self.map = map
            wave = 0
            coins = PaddyRules.startingCoins
            barn = PaddyRules.barnHP
            countdown = PaddyRules.ticks(PaddyRules.firstCountdown)
            checkpoint = PaddySave.Run(map: map.id, wave: 1, coins: coins, barn: barn, towers: [:])
        }

        /// Picks a saved run back up, just before the wave it was saved at.
        init(run: PaddySave.Run, map: Map) {
            self.init(map: map)
            wave = max(1, run.wave) - 1
            coins = max(0, run.coins)
            barn = min(max(1, run.barn), PaddyRules.barnHP)
            for (index, cell) in map.slots.enumerated() {
                guard let built = run.towers[cell.id], let kind = Tower(rawValue: built.kind) else { continue }
                let level = min(max(built.level, 1), PaddyRules.maxLevel)
                towers[index] = place(kind, level: level, spent: max(0, built.spent), at: index)
            }
            checkpoint = snapshot(wave: wave + 1)
        }

        // MARK: - Building

        @discardableResult
        mutating func build(_ kind: Tower, at slot: Int) -> Bool {
            let cost = PaddyRules.stats(kind, level: 1).cost
            guard !isOver, map.slots.indices.contains(slot), towers[slot] == nil, coins >= cost else { return false }
            coins -= cost
            towers[slot] = place(kind, level: 1, spent: cost, at: slot)
            return true
        }

        @discardableResult
        mutating func upgrade(at slot: Int) -> Bool {
            guard !isOver, let cost = upgradeCost(at: slot), coins >= cost, var tower = towers[slot] else {
                return false
            }
            coins -= cost
            tower.raise(paying: cost)
            towers[slot] = tower
            return true
        }

        /// Takes the tower down for `refundShare` of all it cost.
        @discardableResult
        mutating func sell(at slot: Int) -> Int? {
            guard !isOver, let tower = towers[slot] else { return nil }
            release(slot: slot, goose: nil)
            towers[slot] = nil
            let refund = PaddyRules.refund(spent: tower.spent)
            coins += refund
            return refund
        }

        private func place(_ kind: Tower, level: Int, spent: Int, at slot: Int) -> Placed {
            var tower = Placed(kind: kind, level: level, spent: spent)
            let stats = tower.stats
            if stats.geese > 0 {
                tower.geese = Array(repeating: Goose(hp: stats.gooseHP), count: stats.geese)
                tower.rally = map.rally(near: map.slots[slot].center)
            }
            return tower
        }

        // MARK: - Waves

        /// Sends the next wave now, for the seconds left on the clock as coins.
        /// How much of the current wave has left the field edge, 0...1.
        var waveProgress: Double {
            let total = spawned + pending.count
            return total == 0 ? 1 : Double(spawned) / Double(total)
        }

        @discardableResult
        mutating func callWave() -> Int {
            guard !isOver, let countdown else { return 0 }
            let bonus = Int((Double(countdown) * PaddyRules.tick).rounded(.down)) * PaddyRules.earlyBonusPerSecond
            coins += bonus
            startWave()
            return bonus
        }

        private mutating func startWave() {
            wave += 1
            pending = PaddyRules.plan(wave: wave)
            waveTicks = 0
            spawned = 0
            countdown = nil
            checkpoint = snapshot(wave: wave)
            events.append(.waveStarted(wave))
        }

        // MARK: - The tick

        mutating func step() {
            events = []
            guard !isOver else { return }
            if let left = countdown {
                if left <= 1 {
                    startWave()
                } else {
                    countdown = left - 1
                }
            }
            spawnDue()
            slowFoes()
            moveFoes()
            fight()
            burnSparks()
            bury()
            if pending.isEmpty, countdown == nil {
                countdown = PaddyRules.ticks(PaddyRules.waveGap)
            }
            if barn <= 0 {
                barn = 0
                isOver = true
                events.append(.barnFell)
            }
        }

        private mutating func spawnDue() {
            guard !pending.isEmpty else { return }
            waveTicks += 1
            while let next = pending.first, next.at < waveTicks {
                pending.removeFirst()
                let hp = next.critter.hp * PaddyRules.hpScale(wave: wave)
                let path = spawned % map.paths.count
                foes.append(Foe(id: nextID, critter: next.critter, path: path,
                                distance: 0, hp: hp, maxHP: hp))
                events.append(.spawned(id: nextID))
                nextID += 1
                spawned += 1
            }
        }

        /// Puts a critter straight onto a path, outside any wave (tests).
        @discardableResult
        mutating func send(_ critter: Critter, path: Int = 0, at distance: Double = 0) -> Int {
            foes.append(Foe(id: nextID, critter: critter, path: path,
                            distance: distance, hp: critter.hp, maxHP: critter.hp))
            nextID += 1
            return nextID - 1
        }

        private mutating func slowFoes() {
            let scarecrows = towers.filter { $0.value.kind == .scarecrow }
            for index in foes.indices {
                let at = position(foes[index])
                let slows = scarecrows.compactMap { slot, tower -> Double? in
                    let stats = tower.stats
                    return map.slots[slot].center.distance(to: at) <= stats.range ? stats.slow : nil
                }
                foes[index].slow = PaddyRules.slow(slows)
            }
        }

        private mutating func moveFoes() {
            for index in foes.indices where foes[index].hp > 0 {
                if let hold = foes[index].heldBy, let geese = towers[hold.slot]?.geese,
                   geese.indices.contains(hold.goose), geese[hold.goose].isUp {
                    continue
                }
                foes[index].heldBy = nil
                let before = foes[index].distance
                let after = before + foes[index].critter.speed * (1 - foes[index].slow) * PaddyRules.tick
                foes[index].distance = after
                if !foes[index].critter.flies, !foes[index].critter.jumps {
                    meetGeese(index, from: before, to: after)
                }
                if foes[index].distance >= map.length(of: foes[index].path) {
                    leak(index)
                }
            }
            foes.removeAll { $0.hp <= 0 && $0.distance >= map.length(of: $0.path) }
        }

        /// The first goose standing between where the critter was and where
        /// it walked to holds it there, if it has room; a boar bowls it over.
        private mutating func meetGeese(_ index: Int, from before: Double, to after: Double) {
            let path = foes[index].path
            var meetings: [(distance: Double, slot: Int)] = []
            for (slot, tower) in towers where !tower.geese.isEmpty {
                if let spot = tower.rally.first(where: { $0.path == path }), spot.distance >= before,
                   spot.distance <= after {
                    meetings.append((spot.distance, slot))
                }
            }
            for meeting in meetings.sorted(by: { ($0.distance, $0.slot) < ($1.distance, $1.slot) }) {
                guard let tower = towers[meeting.slot] else { continue }
                for goose in tower.geese.indices where tower.geese[goose].isUp {
                    if foes[index].critter.isBoss {
                        knockDown(slot: meeting.slot, goose: goose, knocked: true)
                        continue
                    }
                    let holding = foes.filter { $0.heldBy == Hold(slot: meeting.slot, goose: goose) }.count
                    if holding < PaddyRules.gooseHold {
                        foes[index].heldBy = Hold(slot: meeting.slot, goose: goose)
                        foes[index].distance = meeting.distance
                        return
                    }
                }
            }
        }

        private mutating func leak(_ index: Int) {
            let critter = foes[index].critter
            barn -= critter.leak
            let stolen = critter == .monkey ? min(coins, PaddyRules.monkeyTheft) : 0
            coins -= stolen
            foes[index].hp = 0
            foes[index].heldBy = nil
            events.append(.leaked(id: foes[index].id, stolen: stolen))
        }

        private mutating func knockDown(slot: Int, goose: Int, knocked: Bool) {
            guard var tower = towers[slot] else { return }
            tower.geese[goose].hp = 0
            tower.geese[goose].down = PaddyRules.ticks(PaddyRules.gooseRespawn)
            towers[slot] = tower
            release(slot: slot, goose: goose)
            events.append(knocked ? .knocked(slot: slot) : .gooseDown(slot: slot))
        }

        private mutating func release(slot: Int, goose: Int?) {
            for index in foes.indices {
                if let hold = foes[index].heldBy, hold.slot == slot, goose == nil || hold.goose == goose {
                    foes[index].heldBy = nil
                }
            }
        }

        private mutating func fight() {
            for slot in towers.keys.sorted() {
                guard let tower = towers[slot] else { continue }
                switch tower.kind {
                case .slingshot, .firecracker:
                    shoot(from: slot)
                case .scarecrow:
                    scare(from: slot)
                case .goose:
                    tend(geeseAt: slot)
                }
            }
        }

        private mutating func shoot(from slot: Int) {
            guard var tower = towers[slot] else { return }
            tower.cooldown = max(0, tower.cooldown - 1)
            defer { towers[slot] = tower }
            let stats = tower.stats
            let origin = map.slots[slot].center
            guard tower.cooldown == 0, let target = frontmost(within: stats.range, of: origin) else { return }
            tower.cooldown = PaddyRules.ticks(stats.interval)
            if tower.kind == .slingshot {
                foes[target].hp -= stats.damage * PaddyRules.resistance(.slingshot, against: foes[target].critter)
                events.append(.shot(slot: slot, target: foes[target].id))
                return
            }
            let at = position(foes[target])
            for index in foes.indices
            where foes[index].hp > 0 && position(foes[index]).distance(to: at) <= stats.splash {
                foes[index].hp -= stats.damage * PaddyRules.resistance(.firecracker, against: foes[index].critter)
            }
            if stats.sparks {
                sparks.append(Spark(at: at, left: PaddyRules.ticks(PaddyRules.sparkTime)))
            }
            events.append(.blast(slot: slot, at: at))
        }

        private mutating func scare(from slot: Int) {
            guard let stats = towers[slot]?.stats else { return }
            let origin = map.slots[slot].center
            for index in foes.indices where foes[index].hp > 0 && foes[index].critter.flies
                && position(foes[index]).distance(to: origin) <= stats.range {
                foes[index].hp -= stats.birdDamage * PaddyRules.tick
            }
        }

        private mutating func tend(geeseAt slot: Int) {
            guard var tower = towers[slot] else { return }
            let stats = tower.stats
            tower.cooldown = max(0, tower.cooldown - 1)
            let bites = tower.cooldown == 0
            var bit = false
            var fallen: [Int] = []
            for goose in tower.geese.indices {
                if !tower.geese[goose].isUp {
                    tower.geese[goose].down -= 1
                    if tower.geese[goose].isUp {
                        tower.geese[goose].hp = stats.gooseHP
                        events.append(.gooseBack(slot: slot))
                    }
                    continue
                }
                let held = foes.indices.filter { foes[$0].hp > 0 && foes[$0].heldBy == Hold(slot: slot, goose: goose) }
                guard let first = held.first else { continue }
                tower.geese[goose].hp -= held.reduce(0) { $0 + foes[$1].critter.bite } * PaddyRules.tick
                if bites {
                    bit = true
                    foes[first].hp -= stats.damage * PaddyRules.resistance(.goose, against: foes[first].critter)
                    events.append(.shot(slot: slot, target: foes[first].id))
                }
                if tower.geese[goose].hp <= 0 {
                    fallen.append(goose)
                }
            }
            if bit {
                tower.cooldown = PaddyRules.ticks(stats.interval)
            }
            towers[slot] = tower
            for goose in fallen {
                knockDown(slot: slot, goose: goose, knocked: false)
            }
        }

        private mutating func burnSparks() {
            for spark in sparks.indices {
                sparks[spark].left -= 1
                for index in foes.indices where foes[index].hp > 0
                    && position(foes[index]).distance(to: sparks[spark].at) <= PaddyRules.sparkRadius {
                    foes[index].hp -= PaddyRules.sparkDamage * PaddyRules.tick
                }
            }
            sparks.removeAll { $0.left <= 0 }
        }

        private mutating func bury() {
            foes.removeAll { foe in
                guard foe.hp <= 0 else { return false }
                coins += foe.critter.reward
                events.append(.killed(id: foe.id, reward: foe.critter.reward))
                return true
            }
        }

        /// Debug: extra coins for screenshots.
        mutating func receive(_ amount: Int) {
            coins += max(0, amount)
        }
    }
}
