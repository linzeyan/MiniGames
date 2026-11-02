import Foundation

/// The pet being raised: its form, needs, abilities and the clocks that run
/// them. Everything that changes with time is a count of seconds, so the
/// same state advances the same way whether the app was open or closed.
///
/// Saved inside `PetSave`; a field added here later comes from `initial`'s
/// pet (the save overlay reaches into this dictionary).
nonisolated struct PetState: Codable, Equatable {
    /// Form id; empty while there is no pet and the capsule machine waits.
    var form: String
    /// Seconds since 1970 when its capsule was turned.
    var born: Double
    /// Seconds lived, and seconds in the current form.
    var age: Double
    var stageAge: Double

    /// Hearts of fullness and of cheer.
    var hunger: PetGauge
    var mood: PetGauge

    var poop: Int
    var poopClock: Double
    var sick: Bool
    /// Seconds awake while sick and untreated.
    var sickFor: Double
    var lightsOff: Bool
    /// Seconds asleep tonight with the lights on.
    var litSleep: Double

    /// Kilograms.
    var weight: Int
    /// Ability points by `PetContent.Stat` raw value.
    var stats: [String: Int]
    /// The ability trained last: it breaks a tie for the teen line.
    var lastTrained: String

    /// Care mistakes over its life, and in the current form (which the next
    /// form is chosen by).
    var mistakes: Int
    var stageMistakes: Int
    /// Arena opponents beaten, all told and in the current form.
    var wins: Int
    var stageWins: Int

    static let none = PetState(form: "", born: 0, age: 0, stageAge: 0, hunger: .drained, mood: .drained,
                               poop: 0, poopClock: 0, sick: false, sickFor: 0, lightsOff: false, litSleep: 0,
                               weight: 0,
                               stats: Dictionary(uniqueKeysWithValues:
                                                    PetContent.Stat.allCases.map { ($0.rawValue, 0) }),
                               lastTrained: "", mistakes: 0, stageMistakes: 0, wins: 0, stageWins: 0)

    /// A fresh egg out of the capsule machine.
    static func egg(born: Date) -> PetState {
        var pet = PetState.none
        pet.form = PetContent.egg
        pet.born = born.timeIntervalSince1970
        return pet
    }

    var exists: Bool { !form.isEmpty }
    var stage: PetContent.Stage { PetContent.stage(of: form) }
    var line: PetContent.Line? { PetContent.form(form)?.line }

    func stat(_ stat: PetContent.Stat) -> Int { stats[stat.rawValue] ?? 0 }

    /// The ability trained most; ties go to the one trained last, then to
    /// what a child's temper leans to, then to the order of `Stat`.
    var bestStat: PetContent.Stat {
        let top = PetContent.Stat.allCases.map(stat).max() ?? 0
        let tied = PetContent.Stat.allCases.filter { stat($0) == top }
        if let last = PetContent.Stat(rawValue: lastTrained), tied.contains(last) { return last }
        if let leaning = PetContent.form(form)?.temper?.leaning, tied.contains(leaning) { return leaning }
        return tied.first ?? .power
    }

    var isFat: Bool { weight >= PetTuning.baseWeight(stage) + PetTuning.fatMargin }
}

/// Hearts that drain one at a time: a level 0…4, the seconds into losing
/// the next heart, and the seconds it has sat empty.
nonisolated struct PetGauge: Codable, Equatable {
    var level: Int
    var clock: Double
    var empty: Double

    static let drained = PetGauge(level: 0, clock: 0, empty: 0)

    var isFull: Bool { level >= PetTuning.hearts }

    /// Runs `dt` seconds with a heart lasting `heart`. Returns the care
    /// mistakes it just cost: one once it has sat empty for `grace`, and one
    /// more each `PetTuning.emptyRepeat` it stays empty after that.
    mutating func drain(_ dt: TimeInterval, heart: TimeInterval, grace: TimeInterval) -> Int {
        guard level == 0 else {
            clock += dt
            if clock >= heart {
                clock -= heart
                level -= 1
                if level == 0 {
                    empty = clock
                    clock = 0
                }
            }
            return 0
        }
        func calls(_ seconds: TimeInterval) -> Int {
            seconds < grace ? 0 : 1 + Int((seconds - grace) / PetTuning.emptyRepeat)
        }
        let before = empty
        empty += dt
        return calls(empty) - calls(before)
    }

    /// A heart spent (training, a bout); from empty the grace starts over.
    mutating func spend() {
        level = max(0, level - 1)
        if level == 0 {
            clock = 0
            empty = 0
        }
    }

    /// A heart back. Topped up, the gauge starts its first heart afresh, so
    /// "full" always lasts four whole hearts; below full the heart already
    /// draining keeps its progress (feeding can't stall the clock).
    mutating func fill(_ hearts: Int = 1) {
        level = min(PetTuning.hearts, level + hearts)
        empty = 0
        if isFull { clock = 0 }
    }
}
