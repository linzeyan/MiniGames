import Foundation

nonisolated extension CampGame {
    /// Advances play by `dt` seconds: the time of day, regrowth, the scout's
    /// walk and work, and at night the spirits.
    mutating func step(_ dt: Double) {
        guard dt > 0 else { return }
        let before = clock
        advanceClock(dt)
        if clock >= CampRules.cycle {
            dawn()
        } else {
            let duskAt = CampRules.dayLength - CampRules.duskWarning
            if before < duskAt, clock >= duskAt {
                events.append(.dusk)
                if cell != CampRules.home { goHome() }
            }
            if before < CampRules.dayLength, clock >= CampRules.dayLength {
                spawnPending = true
                events.append(.nightfall)
            }
        }
        if spawnPending, isNight {
            spawnSpirits()
        }
        regrow(dt)
        walk(dt)
        work(dt)
        if isNight {
            moveSpirits(dt)
            catchScout()
        }
        grace = max(0, grace - dt)
    }

    private mutating func dawn() {
        wrapDay()
        spirits = []
        caughtTonight = 0
        spawnPending = false
        events.append(.dawn)
    }

    // MARK: - The scout

    private mutating func walk(_ dt: Double) {
        var budget = CampRules.playerSpeed * dt
        while budget > 0, let next = path.first {
            let dx = Double(next.x) - x, dy = Double(next.y) - y
            let distance = (dx * dx + dy * dy).squareRoot()
            guard distance <= budget else {
                place(x: x + dx / distance * budget, y: y + dy / distance * budget)
                break
            }
            budget -= distance
            place(x: Double(next.x), y: Double(next.y))
            _ = popStep()
            arrive(at: next)
            if CampRules.isInCamp(next), carried > 0 {
                deposit()
                events.append(.deposited)
                if case let .home(resume?) = task, !isDusk, !isNight {
                    gatherNearest(resume)
                }
            }
        }
        guard path.isEmpty else { return }
        switch task {
        case .walk, .home: setTask(.idle)
        case .idle, .gather: break
        }
    }

    private mutating func work(_ dt: Double) {
        guard case let .gather(kind) = task, path.isEmpty else { return }
        guard let target, nodes[target].isReady, nodes[target].cell.neighbors.contains(cell) else {
            gatherNearest(kind)
            return
        }
        guard carried < capacity else {
            events.append(.full)
            goHome(resume: kind)
            return
        }
        addProgress(dt / CampRules.gatherTime(axe: levels[.axe, default: 0]))
        guard progress >= 1 else { return }
        if let (item, amount) = harvestTarget() {
            events.append(.gathered(item, amount, nodes[target].cell))
        }
        if carried >= capacity {
            events.append(.full)
            goHome(resume: kind)
        } else {
            gatherNearest(kind)
        }
    }

    // MARK: - Forest spirits

    /// Where a spirit may float: open ground outside every light and the fence.
    func spiritCanEnter(_ spot: Cell) -> Bool {
        isPassable(spot) && !isSafe(spot) && !isFence(spot)
    }

    /// A camp has no levels, so each night is one on the shared curve: a
    /// lone spirit through the first forty nights, growing to nine by night
    /// 400. Each spawns on open ground out of sight of the scout and out of
    /// chasing range.
    static func spiritCount(night: Int) -> Int {
        Int(DifficultyCurve.value(at: night, from: 1, to: 9))
    }

    /// Chasing pace as a share of the scout's: an early spirit can be
    /// outwalked with room to spare; at the curve's end barely.
    static func spiritChase(night: Int) -> Double {
        DifficultyCurve.value(at: night, from: 0.6, to: 0.9)
    }

    private mutating func spawnSpirits() {
        spawnPending = false
        let open = CampRules.reachable(from: CampRules.home, passable: isPassable)
        // Sorted: a Set's order changes from run to run, and the seeded
        // game has to replay exactly.
        let spots = open.filter { spot in
            spiritCanEnter(spot) && (abs(spot.x - cell.x) > view.width || abs(spot.y - cell.y) > view.height)
                && spot.distance(to: cell) > CampRules.chaseRange + 1
        }.sorted { $0.index < $1.index }
        guard !spots.isEmpty else { return }
        for _ in 0..<Self.spiritCount(night: day) {
            let spot = spots[Int(rng.next() % UInt64(spots.count))]
            spirits.append(Spirit(x: Double(spot.x), y: Double(spot.y), think: rng.unit() * 0.5))
        }
    }

    private mutating func moveSpirits(_ dt: Double) {
        for index in spirits.indices {
            var spirit = spirits[index]
            spirit.think -= dt
            if spirit.think <= 0 {
                spirit.think = 0.4
                plan(&spirit)
            }
            let speed = (spirit.isChasing ? Self.spiritChase(night: day) : CampRules.spiritWander)
                * CampRules.playerSpeed
            var budget = speed * dt
            while budget > 0, let next = spirit.path.first {
                let dx = Double(next.x) - spirit.x, dy = Double(next.y) - spirit.y
                let distance = (dx * dx + dy * dy).squareRoot()
                guard distance <= budget else {
                    spirit.x += dx / distance * budget
                    spirit.y += dy / distance * budget
                    break
                }
                budget -= distance
                spirit.x = Double(next.x)
                spirit.y = Double(next.y)
                spirit.path.removeFirst()
            }
            spirits[index] = spirit
        }
    }

    /// Chases a scout within range out in the dark; otherwise drifts a cell
    /// at a time, mostly toward him — drawn to the firelight it can't enter,
    /// so a night by the fire still has spirits hovering at the light's edge.
    private mutating func plan(_ spirit: inout Spirit) {
        let anchor = spirit.path.first ?? spirit.cell
        let away = ((spirit.x - x) * (spirit.x - x) + (spirit.y - y) * (spirit.y - y)).squareRoot()
        if away <= CampRules.chaseRange, grace <= 0, !isSafe(cell),
           let route = CampRules.path(from: anchor, to: [cell], passable: spiritCanEnter) {
            spirit.path = (spirit.path.first.map { [$0] } ?? []) + route
            spirit.isChasing = true
            return
        }
        spirit.isChasing = false
        guard spirit.path.isEmpty else { return }
        let options = anchor.neighbors.filter(spiritCanEnter)
        guard !options.isEmpty else { return }
        // Out in the dark the first step of a real route: a greedy step gets
        // stuck behind the first clump of trees. In the light there's no
        // route, so the nearest neighbour keeps it hovering at the edge.
        let route = spiritCanEnter(cell) ? CampRules.path(from: anchor, to: [cell], passable: spiritCanEnter) : nil
        let toward = route?.first ?? options.min { $0.distance(to: cell) < $1.distance(to: cell) }
        let pick = rng.unit() < 0.7 ? toward : options[Int(rng.next() % UInt64(options.count))]
        spirit.path = pick.map { [$0] } ?? []
        spirit.think = 0.2 + rng.unit() * 0.4
    }

    /// A spirit touching the scout out in the dark: the backpack spills (the
    /// tent keeps a share) and he's led back to camp.
    private mutating func catchScout() {
        guard grace <= 0, !isSafe(cell) else { return }
        let touched = spirits.contains { spirit in
            ((spirit.x - x) * (spirit.x - x) + (spirit.y - y) * (spirit.y - y)).squareRoot()
                < CampRules.catchDistance
        }
        guard touched else { return }
        let lost = dropCarrying()
        stopGathering()
        moveTo(CampRules.home)
        setTask(.idle)
        grace = 2
        caughtTonight += 1
        caughtTotal += 1
        for index in spirits.indices {
            spirits[index].path = []
            spirits[index].isChasing = false
        }
        events.append(.caught(lost: lost))
    }
}
