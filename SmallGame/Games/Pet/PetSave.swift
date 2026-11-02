import Foundation

/// Capsule Pals' save: the pet being raised, when time was last settled,
/// the book of forms seen and the arena's best. The book's size is the
/// game's record and also goes to `ScoreStore`.
nonisolated struct PetSave: GameSave, Equatable {
    static let schema = 1
    static var initial: PetSave { PetSave(pet: .none, settledAt: 0, dex: [], arenaBest: 0, raised: 0) }

    var pet: PetState
    /// Seconds since 1970 the pet was last advanced to; 0 before any pet.
    var settledAt: Double
    /// Form ids, in the order first seen. The egg never counts.
    var dex: [String]
    /// The most opponents any pet has beaten.
    var arenaBest: Int
    /// Pets sent back to the mountains.
    var raised: Int

    var record: Int { dex.count }

    /// Adds a form to the book; true when it's new.
    mutating func discover(_ form: String) -> Bool {
        guard PetContent.dex.contains(form), !dex.contains(form) else { return false }
        dex.append(form)
        return true
    }

    /// The pet is the newer device's; the book is both devices' and the
    /// arena's best the higher, so neither device's collection is lost.
    static func merge(newer: PetSave, older: PetSave) -> PetSave {
        var merged = newer
        merged.dex = newer.dex + older.dex.filter { !newer.dex.contains($0) }
        merged.arenaBest = max(newer.arenaBest, older.arenaBest)
        merged.raised = max(newer.raised, older.raised)
        return merged
    }

    /// Forms this version doesn't know leave the book. The pet itself is
    /// never dropped: an unknown form becomes the closest one this version
    /// has, and numbers an edited save could break are pulled into range.
    mutating func dropUnknownContent() {
        var seen = Set<String>()
        dex = dex.filter { PetContent.dex.contains($0) && seen.insert($0).inserted }
        arenaBest = max(0, arenaBest, pet.wins)
        guard pet.exists else { return }
        pet.stats = Dictionary(uniqueKeysWithValues: PetContent.Stat.allCases.map {
            ($0.rawValue, max(0, pet.stats[$0.rawValue] ?? 0))
        })
        pet.form = PetContent.closestForm(to: pet.form, best: pet.bestStat)
        for gauge in [\PetState.hunger, \PetState.mood] {
            pet[keyPath: gauge].level = min(max(pet[keyPath: gauge].level, 0), PetTuning.hearts)
        }
        pet.poop = min(max(pet.poop, 0), PetTuning.maxPoops)
        pet.weight = max(pet.weight, PetTuning.baseWeight(pet.stage))
        pet.mistakes = max(0, pet.mistakes)
        pet.stageMistakes = max(0, pet.stageMistakes)
    }
}

nonisolated extension PetRules {
    /// What a settlement did: the events, and how long the gap was.
    struct Settled {
        var events: [Event] = []
        var forgiven = 0
        var away: TimeInterval = 0
        /// Forms the book gained.
        var discovered: [String] = []
    }

    /// Brings the save up to `now`: every open-app tick, every return from
    /// the background, the first look after a week. A clock set back
    /// re-anchors at `now` and counts as no time at all.
    static func settle(_ save: inout PetSave, now: Date, calendar: Calendar) -> Settled {
        let from = Date(timeIntervalSince1970: save.settledAt)
        defer { save.settledAt = now.timeIntervalSince1970 }
        guard save.pet.exists, save.settledAt > 0, now > from else { return Settled() }
        let result = advance(save.pet, from: from, to: now, calendar: calendar)
        save.pet = result.state
        var settled = Settled(events: result.events, forgiven: result.forgiven, away: now.timeIntervalSince(from))
        for event in result.events {
            switch event {
            case .hatched where save.discover(PetContent.baby): settled.discovered.append(PetContent.baby)
            case let .evolved(_, form) where save.discover(form): settled.discovered.append(form)
            default: break
            }
        }
        return settled
    }

    /// Turns the capsule machine: a new egg, if there's no pet.
    static func spin(_ save: inout PetSave, now: Date) {
        guard !save.pet.exists else { return }
        save.pet = .egg(born: now)
        save.settledAt = now.timeIntervalSince1970
    }

    /// Teens and legends can go back to the mountains; the book stays.
    static func canRelease(_ pet: PetState) -> Bool { pet.stage >= .teen }

    static func release(_ save: inout PetSave) {
        guard canRelease(save.pet) else { return }
        save.pet = .none
        save.raised += 1
    }

    /// A bout fought: it costs a heart of fullness, a win cheers it up and
    /// may be the one that makes it a legend. Returns the evolution, if any.
    static func fought(_ save: inout PetSave, won: Bool) -> Event? {
        save.pet.hunger.spend()
        save.pet.weight = max(PetTuning.baseWeight(save.pet.stage), save.pet.weight - 1)
        guard won else { return nil }
        save.pet.wins += 1
        save.pet.stageWins += 1
        save.pet.mood.fill()
        save.arenaBest = max(save.arenaBest, save.pet.wins)
        guard let next = nextForm(save.pet) else { return nil }
        let event = evolve(&save.pet, to: next)
        _ = save.discover(next)
        return event
    }
}
