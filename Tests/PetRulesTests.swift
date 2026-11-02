import Foundation
import Testing
@testable import SmallGame

/// Capsule Pals' clock and care: time drains the needs the same way however
/// it's chopped up, an absence can't ruin a pet, and the care given decides
/// what it grows into.
struct PetRulesTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Taipei")!
        return calendar
    }()

    /// A day at local `hour`:`minute`, 2026-11-02 being day 0.
    static func at(day: Int = 0, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 2 + day, hour: hour, minute: minute))!
    }

    /// A pet in `form`, needs full, nothing else going on.
    static func pet(_ form: String = PetContent.baby) -> PetState {
        var pet = PetState.egg(born: at(8))
        pet.form = form
        pet.hunger = PetGauge(level: 4, clock: 0, empty: 0)
        pet.mood = PetGauge(level: 4, clock: 0, empty: 0)
        pet.weight = PetTuning.baseWeight(pet.stage)
        return pet
    }

    private func advance(_ pet: PetState, _ from: Date, _ to: Date) -> PetRules.Advance {
        PetRules.advance(pet, from: from, to: to, calendar: Self.calendar)
    }

    @Test func theEggHatchesAfterAMinuteIntoTheBook() {
        var save = PetSave.initial
        PetRules.spin(&save, now: Self.at(9))
        let early = PetRules.settle(&save, now: Self.at(9).addingTimeInterval(59), calendar: Self.calendar)
        #expect(early.events.isEmpty && save.pet.form == PetContent.egg)
        let hatched = PetRules.settle(&save, now: Self.at(9, 1), calendar: Self.calendar)
        #expect(hatched.events == [.hatched])
        #expect(save.pet.form == PetContent.baby)
        #expect(save.dex == [PetContent.baby] && hatched.discovered == [PetContent.baby])
        #expect(save.pet.hunger.level == PetTuning.hatchHearts)
    }

    /// A heart of fullness an hour, of cheer every 75 minutes; an empty
    /// heart left 15 minutes is one mistake, not one a minute.
    @Test func needsDrainOnTheirOwnClocks() {
        var pet = Self.pet(PetContent.child(.calm))
        pet = advance(pet, Self.at(8), Self.at(8, 4)).state
        #expect(pet.hunger.level == 4 && pet.mood.level == 4)
        let hours = advance(pet, Self.at(8, 4), Self.at(13, 4))
        #expect(hours.state.hunger.level == 0 && hours.state.mood.level == 0)
        // Fullness emptied at 12:00 and sat 15 minutes; cheer only at 13:00.
        #expect(hours.events.filter { $0 == .mistake(.hunger) }.count == 1)
        #expect(!hours.events.contains(.mistake(.mood)))
    }

    /// While the app is open the scene settles every second; the result is
    /// exactly one settlement over the same span.
    @Test func secondBySecondMatchesOneSettlement() {
        let start = Self.pet(PetContent.child(.wild))
        var ticked = start
        var time = Self.at(10)
        for _ in 0..<240 {
            ticked = advance(ticked, time, time.addingTimeInterval(1)).state
            time.addTimeInterval(1)
        }
        #expect(ticked == advance(start, Self.at(10), time).state)
    }

    @Test func thePoopsMakeItSickAndMedicineCures() {
        var pet = Self.pet(PetContent.teen(.owl))
        let day = advance(pet, Self.at(8), Self.at(17, 1))
        pet = day.state
        #expect(day.events.filter { $0 == .pooped }.count == 3)
        #expect(day.events.contains(.fellSick) && pet.sick)
        #expect(PetRules.medicine(&pet) == .done && !pet.sick)
        #expect(PetRules.clean(&pet) == .done && pet.poop == 0)
        #expect(PetRules.clean(&pet) == .refused(.clean))
    }

    @Test func sicknessLeftSixHoursIsAMistake() {
        var pet = Self.pet(PetContent.teen(.bear))
        pet.sick = true
        pet.sickFor = PetTuning.sickMistake - 60
        let result = advance(pet, Self.at(8), Self.at(8, 2))
        #expect(result.events == [.mistake(.sick)])
    }

    /// From 22:00 to 07:00 it sleeps: needs wait, the lamp is the only
    /// chore, and it comes back on by itself in the morning. (A teen, so no
    /// growing up muddles the night's events.)
    @Test func itSleepsTheNightAndTheLampMatters() {
        let pet = Self.pet(PetContent.teen(.bear))
        let night = advance(pet, Self.at(21, 59), Self.at(day: 1, 6, 59))
        #expect(night.state.hunger.level == 4)
        #expect(night.events == [.fellAsleep, .mistake(.lights)])

        var dark = advance(pet, Self.at(21, 59), Self.at(22, 10)).state
        #expect(PetRules.lights(&dark, daytime: .night) == .done && dark.lightsOff)
        let morning = advance(dark, Self.at(22, 10), Self.at(day: 1, 7, 30))
        #expect(!morning.events.contains(.mistake(.lights)))
        #expect(morning.events.last == .wokeUp && !morning.state.lightsOff)
        var awake = morning.state
        #expect(PetRules.lights(&awake, daytime: .day) == .refused(.awake))
    }

    /// A week away: needs bottom out, at most two mistakes, and it's still
    /// there, grown up a stage or two.
    @Test func aWeekAwayCostsAtMostTwoMistakes() {
        let result = advance(Self.pet(), Self.at(9), Self.at(day: 7, 9))
        #expect(result.state.exists)
        #expect(result.state.mistakes == 2)
        #expect(result.forgiven > 0)
        #expect(result.state.hunger.level == 0)
        #expect(result.state.stage == .teen)
    }

    /// Five minutes is still "here": nothing is waived.
    @Test func shortGapsAreNotAbsences() {
        var pet = Self.pet(PetContent.child(.calm))
        pet.hunger = PetGauge(level: 0, clock: 0, empty: PetTuning.emptyGrace(.child) - 1)
        pet.mood = PetGauge(level: 0, clock: 0, empty: PetTuning.emptyGrace(.child) - 1)
        pet.sick = true
        pet.sickFor = PetTuning.sickMistake - 60
        let result = advance(pet, Self.at(10), Self.at(10, 5))
        #expect(result.state.mistakes == 3 && result.forgiven == 0)
    }

    /// A clock set back is zero seconds, and settling re-anchors to it.
    @Test func aClockSetBackChangesNothing() {
        var save = PetSave.initial
        save.pet = Self.pet()
        save.settledAt = Self.at(12).timeIntervalSince1970
        let before = save.pet
        let settled = PetRules.settle(&save, now: Self.at(9), calendar: Self.calendar)
        #expect(settled.events.isEmpty && save.pet == before)
        #expect(save.settledAt == Self.at(9).timeIntervalSince1970)
    }

    /// The half hour after hatching decides the temper: a baby looked after
    /// grows calm, one left alone (hungry and bored within minutes) wild.
    @Test func aBabyLookedAfterGrowsCalmOneLeftAloneWild() {
        func hatched() -> PetSave {
            var save = PetSave.initial
            PetRules.spin(&save, now: Self.at(9))
            _ = PetRules.settle(&save, now: Self.at(9, 1), calendar: Self.calendar)
            return save
        }
        var alone = hatched()
        _ = PetRules.settle(&alone, now: Self.at(9, 40), calendar: Self.calendar)
        #expect(alone.pet.form == PetContent.child(.wild))

        var kept = hatched()
        for minute in [5, 12, 19, 26] {
            _ = PetRules.settle(&kept, now: Self.at(9, minute), calendar: Self.calendar)
            while PetRules.feed(&kept.pet, daytime: .day) == .done, !kept.pet.hunger.isFull {}
            while !kept.pet.mood.isFull { _ = PetRules.play(&kept.pet, rightGuesses: 3, daytime: .day) }
        }
        _ = PetRules.settle(&kept, now: Self.at(9, 40), calendar: Self.calendar)
        #expect(kept.pet.form == PetContent.child(.calm))
        #expect(kept.dex == [PetContent.baby, PetContent.child(.calm)])
    }

    /// The ability trained most picks the line; ties go to the one trained
    /// last, then to the temper; a neglected child becomes a yard chicken.
    @Test func aChildGrowsIntoTheLineItTrained() {
        func teen(_ child: PetState) -> String { advance(child, Self.at(8), Self.at(14)).state.form }
        var child = Self.pet(PetContent.child(.calm))
        #expect(teen(child) == PetContent.teen(.owl))
        child.stats["power"] = 5
        #expect(teen(child) == PetContent.teen(.bear))
        child.stats["speed"] = 5
        child.lastTrained = "speed"
        #expect(teen(child) == PetContent.teen(.cat))
        child.stageMistakes = PetTuning.chickenMistakes
        #expect(teen(child) == PetContent.teen(.chicken))
        #expect(teen(Self.pet(PetContent.child(.wild))) == PetContent.teen(.cat))
    }

    /// A legend takes a day as a teen, five wins and few mistakes; the win
    /// that completes it evolves it on the spot.
    @Test func aTeenBecomesALegendByTheArena() {
        var save = PetSave.initial
        save.pet = Self.pet(PetContent.teen(.pangolin))
        save.pet.stageAge = PetTuning.teenDays
        save.pet.stageWins = PetTuning.legendWins - 1
        #expect(PetRules.nextForm(save.pet) == nil)
        let event = PetRules.fought(&save, won: true)
        #expect(event == .evolved(from: PetContent.teen(.pangolin), to: PetContent.legend(.pangolin)))
        #expect(save.dex.contains(PetContent.legend(.pangolin)))
        #expect(save.pet.stageWins == 0 && save.arenaBest == 1)

        var careless = Self.pet(PetContent.teen(.cat))
        careless.stageAge = PetTuning.teenDays
        careless.stageWins = PetTuning.legendWins
        careless.stageMistakes = PetTuning.legendMistakes + 1
        #expect(PetRules.nextForm(careless) == nil)
    }

    @Test func careIsRefusedForAReason() {
        var egg = PetState.egg(born: Self.at(8))
        #expect(PetRules.feed(&egg, daytime: .day) == .refused(.egg))
        var pet = Self.pet()
        #expect(PetRules.feed(&pet, daytime: .night) == .refused(.asleep))
        #expect(PetRules.refusal(.fight, pet, daytime: .day) == .tooYoung)
        #expect(PetRules.medicine(&pet) == .refused(.notSick))
        pet.hunger = .drained
        #expect(PetRules.train(&pet, .power, points: 3, daytime: .day) == .refused(.hungry))
    }

    /// Feeding a full pet piles on weight, and a fat pet falls sick.
    @Test func overfeedingMakesItFatThenSick() {
        var pet = Self.pet(PetContent.child(.calm))
        for _ in 0..<3 {
            #expect(PetRules.feed(&pet, daytime: .day) == .overfed)
        }
        #expect(PetRules.feed(&pet, daytime: .day) == .gotSick)
        #expect(pet.sick && pet.weight == PetTuning.baseWeight(.child) + 8)
    }

    @Test func trainingCostsAHeartAndPaysOneToThreePoints() {
        #expect(PetRules.trainPoints(offset: 0.05) == 3)
        #expect(PetRules.trainPoints(offset: -0.2) == 2)
        #expect(PetRules.trainPoints(offset: 0.9) == 1)
        var pet = Self.pet(PetContent.child(.wild))
        #expect(PetRules.train(&pet, .wit, points: 3, daytime: .day) == .done)
        #expect(pet.stat(.wit) == 3 && pet.hunger.level == 3 && pet.lastTrained == "wit")
    }

    @Test func threeRightGuessesCheerItUp() {
        var pet = Self.pet(PetContent.child(.wild))
        pet.mood.level = 2
        _ = PetRules.play(&pet, rightGuesses: 2, daytime: .day)
        #expect(pet.mood.level == 2)
        _ = PetRules.play(&pet, rightGuesses: 3, daytime: .day)
        #expect(pet.mood.level == 3)
    }

    @Test func onlyGrownPetsGoBackToTheMountains() {
        var save = PetSave.initial
        save.pet = Self.pet(PetContent.child(.calm))
        PetRules.release(&save)
        #expect(save.pet.exists)
        save.pet = Self.pet(PetContent.legend(.owl))
        save.dex = [PetContent.baby]
        PetRules.release(&save)
        #expect(!save.pet.exists && save.raised == 1 && save.dex == [PetContent.baby])
    }
}
