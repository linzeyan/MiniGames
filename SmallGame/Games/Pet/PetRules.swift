import Foundation

/// Capsule Pals' rules: time passing (`advance`) and the care the player
/// gives. Pure Swift with time passed in, so the open app, a return from
/// the background and a week away all run through the same function, and
/// tests drive it with a fake clock.
nonisolated enum PetRules {
    enum Cause: String {
        case hunger, mood, sick, lights
    }

    enum Event: Equatable {
        case hatched
        case evolved(from: String, to: String)
        case pooped
        case fellSick
        case mistake(Cause)
        case fellAsleep
        case wokeUp
    }

    struct Advance {
        var state: PetState
        var events: [Event]
        /// Mistakes the absence cap let off.
        var forgiven: Int
    }

    /// The pet's day by the phone's own clock: asleep from 22:00 to 07:00,
    /// drowsy for the three hours before, when the lamp may already go off.
    enum Daytime {
        case day, dusk, night

        var isAsleep: Bool { self == .night }
    }

    static func daytime(at date: Date, calendar: Calendar) -> Daytime {
        let hour = calendar.component(.hour, from: date)
        if hour >= PetTuning.bedtime || hour < PetTuning.wakeUp { return .night }
        return hour >= PetTuning.dusk ? .dusk : .day
    }

    static func isAsleep(at date: Date, calendar: Calendar) -> Bool {
        daytime(at: date, calendar: calendar).isAsleep
    }

    /// The next bedtime or waking after `date`.
    static func nextFlip(after date: Date, calendar: Calendar) -> Date {
        [PetTuning.bedtime, PetTuning.wakeUp].compactMap { hour in
            calendar.nextDate(after: date, matching: DateComponents(hour: hour, minute: 0, second: 0),
                              matchingPolicy: .nextTime)
        }.min() ?? date.addingTimeInterval(24 * 3600)
    }

    /// Everything that happens to the pet between two moments: needs drain,
    /// poop lands, it falls sick, sleeps, grows. A gap over five minutes is
    /// an absence and adds at most two mistakes; a clock set back is zero
    /// seconds. Nothing here can end the pet.
    static func advance(_ state: PetState, from: Date, to: Date, calendar: Calendar) -> Advance {
        guard state.exists, to > from else { return Advance(state: state, events: [], forgiven: 0) }
        var run = Run(pet: state, budget: to.timeIntervalSince(from) > PetTuning.away ? PetTuning.awayMistakes : .max)
        var time = from
        var asleep = isAsleep(at: time, calendar: calendar)
        var flip = nextFlip(after: time, calendar: calendar)
        while time < to {
            let end = min(to, flip, time.addingTimeInterval(PetTuning.step))
            run.tick(end.timeIntervalSince(time), asleep: asleep)
            time = end
            if time >= flip {
                let now = isAsleep(at: time, calendar: calendar)
                if now != asleep {
                    asleep = now
                    run.turn(asleep: now)
                }
                flip = nextFlip(after: time, calendar: calendar)
            }
        }
        return Advance(state: run.pet, events: run.events, forgiven: run.forgiven)
    }

    /// The next form, entered fresh: the clock, the mistakes and the wins
    /// that chose it start again, and the weight carries over above the new
    /// stage's base.
    static func evolve(_ pet: inout PetState, to form: String) -> Event {
        let from = pet.form
        let extra = max(0, pet.weight - PetTuning.baseWeight(pet.stage))
        pet.form = form
        pet.stageAge = 0
        pet.stageMistakes = 0
        pet.stageWins = 0
        pet.weight = PetTuning.baseWeight(pet.stage) + extra
        return .evolved(from: from, to: form)
    }

    /// What a pet grows into now, if it's time: a baby by its mistakes, a
    /// child by its best ability (or a chicken, if neglected), a teen once
    /// it has been one a day, won five bouts and kept its mistakes low.
    static func nextForm(_ pet: PetState) -> String? {
        switch pet.stage {
        case .baby where pet.stageAge >= PetTuning.babyDays:
            return PetContent.child(pet.stageMistakes <= PetTuning.calmMistakes ? .calm : .wild)
        case .child where pet.stageAge >= PetTuning.childDays:
            return pet.stageMistakes >= PetTuning.chickenMistakes
                ? PetContent.teen(.chicken) : PetContent.teen(pet.bestStat.line)
        case .teen where pet.stageAge >= PetTuning.teenDays && pet.stageWins >= PetTuning.legendWins
            && pet.stageMistakes <= PetTuning.legendMistakes:
            return pet.line.map(PetContent.legend)
        default:
            return nil
        }
    }

    /// One settlement's worth of time, stepped through.
    private struct Run {
        var pet: PetState
        var budget: Int
        var events: [Event] = []
        var forgiven = 0

        mutating func tick(_ dt: TimeInterval, asleep: Bool) {
            pet.age += dt
            pet.stageAge += dt
            if pet.form == PetContent.egg {
                if pet.stageAge >= PetTuning.hatch { hatch() }
                return
            }
            if asleep { sleep(dt) } else { live(dt) }
            if let next = PetRules.nextForm(pet) {
                events.append(PetRules.evolve(&pet, to: next))
            }
        }

        /// Asleep, only the lamp matters: needs, poop and sickness wait for
        /// morning.
        private mutating func sleep(_ dt: TimeInterval) {
            guard !pet.lightsOff else { return }
            let before = pet.litSleep
            pet.litSleep += dt
            if before < PetTuning.lightsGrace, pet.litSleep >= PetTuning.lightsGrace { mistake(.lights) }
        }

        private mutating func live(_ dt: TimeInterval) {
            let stage = pet.stage, grace = PetTuning.emptyGrace(stage)
            for _ in 0..<pet.hunger.drain(dt, heart: PetTuning.hungerHeart(stage), grace: grace) { mistake(.hunger) }
            for _ in 0..<pet.mood.drain(dt, heart: PetTuning.moodHeart(stage), grace: grace) { mistake(.mood) }
            pet.poopClock += dt
            if pet.poopClock >= PetTuning.poopEvery {
                pet.poopClock -= PetTuning.poopEvery
                pet.poop = min(PetTuning.maxPoops, pet.poop + 1)
                events.append(.pooped)
                if pet.poop >= PetTuning.sickPoops, !pet.sick { fallSick() }
            }
            if pet.sick {
                let before = pet.sickFor
                pet.sickFor += dt
                if Int(before / PetTuning.sickMistake) < Int(pet.sickFor / PetTuning.sickMistake) { mistake(.sick) }
            }
        }

        private mutating func hatch() {
            pet.form = PetContent.baby
            pet.stageAge = 0
            pet.hunger = PetGauge(level: PetTuning.hatchHearts, clock: 0, empty: 0)
            pet.mood = PetGauge(level: PetTuning.hatchHearts, clock: 0, empty: 0)
            pet.weight = PetTuning.baseWeight(.baby)
            events.append(.hatched)
        }

        private mutating func fallSick() {
            pet.sick = true
            pet.sickFor = 0
            events.append(.fellSick)
        }

        mutating func turn(asleep: Bool) {
            guard pet.form != PetContent.egg else { return }
            pet.litSleep = 0
            if asleep {
                events.append(.fellAsleep)
            } else {
                pet.lightsOff = false
                events.append(.wokeUp)
            }
        }

        private mutating func mistake(_ cause: Cause) {
            guard budget > 0 else {
                forgiven += 1
                return
            }
            budget -= 1
            pet.mistakes += 1
            pet.stageMistakes += 1
            events.append(.mistake(cause))
        }
    }
}
