import Foundation

/// What the player does for the pet, and when it can't be done. Each care
/// action checks `refusal` first, so the scene can dim a button for the
/// same reason the rule would turn it down.
nonisolated extension PetRules {
    enum Action: String, CaseIterable {
        case feed, play, train, clean, medicine, lights, snack, fight
    }

    enum Refusal: String {
        case egg, asleep, sick, hungry, tooYoung, clean, notSick, awake
    }

    enum Outcome: Equatable {
        case done
        /// Fed while full: heavier, and sick if that made it fat.
        case overfed
        case gotSick
        case refused(Refusal)
    }

    static func refusal(_ action: Action, _ pet: PetState, daytime: Daytime) -> Refusal? {
        if pet.stage == .egg { return .egg }
        let asleep = daytime.isAsleep
        switch action {
        case .clean: return pet.poop == 0 ? .clean : nil
        case .medicine: return pet.sick ? nil : .notSick
        case .lights: return daytime == .day ? .awake : nil
        case .feed, .snack: return asleep ? .asleep : nil
        case .play: return asleep ? .asleep : pet.sick ? .sick : nil
        case .train, .fight:
            if asleep { return .asleep }
            if pet.sick { return .sick }
            if action == .fight, pet.stage < .child { return .tooYoung }
            return pet.hunger.level < 1 ? .hungry : nil
        }
    }

    static func feed(_ pet: inout PetState, daytime: Daytime) -> Outcome {
        if let refusal = refusal(.feed, pet, daytime: daytime) { return .refused(refusal) }
        guard pet.hunger.isFull else {
            pet.hunger.fill()
            return .done
        }
        pet.weight += PetTuning.overfeedWeight
        return gainedWeight(&pet) ? .gotSick : .overfed
    }

    /// A treat cheers it up a heart, but it shows on the scale.
    static func snack(_ pet: inout PetState, daytime: Daytime) -> Outcome {
        if let refusal = refusal(.snack, pet, daytime: daytime) { return .refused(refusal) }
        pet.mood.fill()
        pet.weight += 1
        return gainedWeight(&pet) ? .gotSick : .done
    }

    private static func gainedWeight(_ pet: inout PetState) -> Bool {
        guard pet.isFat, !pet.sick else { return false }
        pet.sick = true
        pet.sickFor = 0
        return true
    }

    static func clean(_ pet: inout PetState) -> Outcome {
        if let refusal = refusal(.clean, pet, daytime: .day) { return .refused(refusal) }
        pet.poop = 0
        return .done
    }

    /// Cures it; poop still on the floor makes it sick again only when the
    /// next one lands.
    static func medicine(_ pet: inout PetState) -> Outcome {
        if let refusal = refusal(.medicine, pet, daytime: .day) { return .refused(refusal) }
        pet.sick = false
        pet.sickFor = 0
        return .done
    }

    /// The lamp, from dusk on; it comes back on by itself at 07:00.
    static func lights(_ pet: inout PetState, daytime: Daytime) -> Outcome {
        if let refusal = refusal(.lights, pet, daytime: daytime) { return .refused(refusal) }
        pet.lightsOff.toggle()
        return .done
    }

    /// The guessing game: three right out of five cheers it up a heart.
    static let playRounds = 5
    static let playToWin = 3

    static func play(_ pet: inout PetState, rightGuesses: Int, daytime: Daytime) -> Outcome {
        if let refusal = refusal(.play, pet, daytime: daytime) { return .refused(refusal) }
        if rightGuesses >= playToWin { pet.mood.fill() }
        return .done
    }

    /// Points from the training meter: how close the needle stopped to the
    /// middle of the green, `offset` 0 (dead center) … 1 (the far end).
    static func trainPoints(offset: Double) -> Int {
        switch abs(offset) {
        case ..<0.12: 3
        case ..<0.32: 2
        default: 1
        }
    }

    /// Training costs a heart of fullness and works the weight off.
    static func train(_ pet: inout PetState, _ stat: PetContent.Stat, points: Int, daytime: Daytime) -> Outcome {
        if let refusal = refusal(.train, pet, daytime: daytime) { return .refused(refusal) }
        pet.hunger.spend()
        pet.stats[stat.rawValue, default: 0] += max(1, min(3, points))
        pet.lastTrained = stat.rawValue
        pet.weight = max(PetTuning.baseWeight(pet.stage), pet.weight - 1)
        return .done
    }
}
