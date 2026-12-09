import Foundation

nonisolated extension PaddyRules {
    struct Hold: Equatable {
        let slot: Int
        let goose: Int
    }

    struct Goose: Equatable {
        var hp: Double
        /// Ticks until it waddles back out; 0 while it's on the path.
        var down = 0

        var isUp: Bool { down == 0 }
    }

    struct Placed: Equatable {
        let kind: Tower
        var level: Int
        var spent: Int
        var cooldown = 0
        var geese: [Goose] = []
        /// Where its geese stand: the nearest spot on each path running there.
        var rally: [Spot] = []

        var stats: TowerStats { PaddyRules.stats(kind, level: level) }

        /// One level up: geese on the path heal to the new level's health,
        /// and the third level sends a second goose.
        mutating func raise(paying cost: Int) {
            level += 1
            spent += cost
            let stats = self.stats
            for index in geese.indices where geese[index].isUp {
                geese[index].hp = stats.gooseHP
            }
            while geese.count < stats.geese {
                geese.append(Goose(hp: stats.gooseHP))
            }
        }
    }

    struct Foe: Equatable {
        let id: Int
        let critter: Critter
        let path: Int
        var distance: Double
        var hp: Double
        let maxHP: Double
        var slow = 0.0
        var heldBy: Hold?

        var spot: Spot { Spot(path: path, distance: distance) }
    }

    struct Spark: Equatable {
        let at: Point
        var left: Int
    }

    enum Event: Equatable {
        case waveStarted(Int)
        case spawned(id: Int)
        case shot(slot: Int, target: Int)
        case blast(slot: Int, at: Point)
        case killed(id: Int, reward: Int)
        case leaked(id: Int, stolen: Int)
        case gooseDown(slot: Int)
        case gooseBack(slot: Int)
        case knocked(slot: Int)
        case barnFell
    }
}

nonisolated extension PaddyRules.Game {
    var nextWave: Int { countdown == nil ? wave : wave + 1 }
    var secondsToNextWave: Double? { countdown.map { Double($0) * PaddyRules.tick } }

    func upgradeCost(at slot: Int) -> Int? {
        guard let tower = towers[slot], tower.level < PaddyRules.maxLevel else { return nil }
        return PaddyRules.stats(tower.kind, level: tower.level + 1).cost
    }

    func snapshot(wave: Int) -> PaddySave.Run {
        var built: [String: PaddySave.Built] = [:]
        for (slot, tower) in towers {
            built[map.slots[slot].id] = PaddySave.Built(kind: tower.kind.rawValue, level: tower.level,
                                                        spent: tower.spent)
        }
        return PaddySave.Run(map: map.id, wave: wave, coins: coins, barn: barn, towers: built)
    }

    func position(_ foe: PaddyRules.Foe) -> PaddyRules.Point {
        map.point(foe.spot)
    }

    /// The critter in range closest to the barn.
    func frontmost(within range: Double, of point: PaddyRules.Point) -> Int? {
        var best: (index: Int, left: Double)?
        for index in foes.indices where foes[index].hp > 0 {
            guard position(foes[index]).distance(to: point) <= range else { continue }
            let left = map.length(of: foes[index].path) - foes[index].distance
            if best.map({ left < $0.left }) ?? true {
                best = (index, left)
            }
        }
        return best?.index
    }
}
