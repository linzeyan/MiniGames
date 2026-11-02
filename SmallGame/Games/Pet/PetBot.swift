import Foundation

/// An owner who looks in now and then and does what a caring player would:
/// tidy up, cure, feed and cheer it to full, train, fight. The balance
/// tests run whole weeks of these visits on a fake clock; the demo plays
/// the same choices on screen.
nonisolated enum PetBot {
    enum Step: Equatable {
        case spin
        case care(PetRules.Action)
        case train(PetContent.Stat)
    }

    /// How much one visit does beyond the chores.
    struct Plan {
        var trainings: Int
        var fights: Int
        /// The ability it trains, which picks the teen line.
        var favorite: PetContent.Stat
    }

    /// What this visit has done so far.
    struct Visit {
        var plays = 0
        var trainings = 0
        var fights = 0

        mutating func count(_ step: Step) {
            switch step {
            case .train: trainings += 1
            case .care(.play): plays += 1
            case .care(.fight): fights += 1
            default: break
            }
        }
    }

    static let maxPlays = 6

    /// The next thing to do, or nil when this visit is done.
    static func next(_ pet: PetState, daytime: PetRules.Daytime, visit: Visit, plan: Plan) -> Step? {
        guard pet.exists else { return .spin }
        guard pet.stage != .egg else { return nil }
        func can(_ action: PetRules.Action) -> Bool { PetRules.refusal(action, pet, daytime: daytime) == nil }
        if can(.clean) { return .care(.clean) }
        if can(.medicine) { return .care(.medicine) }
        if daytime != .day, !pet.lightsOff { return .care(.lights) }
        if daytime.isAsleep { return nil }
        if !pet.hunger.isFull { return .care(.feed) }
        if !pet.mood.isFull, visit.plays < maxPlays { return .care(.play) }
        if visit.trainings < plan.trainings, can(.train) { return .train(plan.favorite) }
        if visit.fights < plan.fights, can(.fight) { return .care(.fight) }
        return nil
    }

    /// Plays one step straight through the rules, the mini-games' results
    /// drawn from `rng` (a guess is right half the time; the training needle
    /// stops anywhere). Returns what the step set off.
    @discardableResult
    static func perform(_ step: Step, on save: inout PetSave, now: Date, daytime: PetRules.Daytime,
                        rng: inout SeededRandom) -> [PetRules.Event] {
        switch step {
        case .spin:
            PetRules.spin(&save, now: now)
        case .train(let stat):
            let points = PetRules.trainPoints(offset: rng.unit() * 2 - 1)
            _ = PetRules.train(&save.pet, stat, points: points, daytime: daytime)
        case .care(let action):
            return care(action, on: &save, daytime: daytime, rng: &rng)
        }
        return []
    }

    private static func care(_ action: PetRules.Action, on save: inout PetSave, daytime: PetRules.Daytime,
                             rng: inout SeededRandom) -> [PetRules.Event] {
        switch action {
        case .feed: _ = PetRules.feed(&save.pet, daytime: daytime)
        case .snack: _ = PetRules.snack(&save.pet, daytime: daytime)
        case .clean: _ = PetRules.clean(&save.pet)
        case .medicine: _ = PetRules.medicine(&save.pet)
        case .lights: _ = PetRules.lights(&save.pet, daytime: daytime)
        case .play:
            let right = (0..<PetRules.playRounds).filter { _ in rng.unit() < 0.5 }.count
            _ = PetRules.play(&save.pet, rightGuesses: right, daytime: daytime)
        case .train:
            break
        case .fight:
            let won = PetArena.autoplay(save.pet, number: save.pet.wins + 1, seed: rng.next())
            return PetRules.fought(&save, won: won).map { [$0] } ?? []
        }
        return []
    }

    /// One whole visit at `now`: settle, then act until there's nothing left.
    static func visit(_ save: inout PetSave, at now: Date, calendar: Calendar, plan: Plan,
                      rng: inout SeededRandom) {
        _ = PetRules.settle(&save, now: now, calendar: calendar)
        let daytime = PetRules.daytime(at: now, calendar: calendar)
        var visit = Visit()
        for _ in 0..<60 {
            guard let step = next(save.pet, daytime: daytime, visit: visit, plan: plan) else { return }
            visit.count(step)
            perform(step, on: &save, now: now, daytime: daytime, rng: &rng)
            if step == .spin { return }
        }
    }
}
