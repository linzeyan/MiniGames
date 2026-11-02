import Foundation
import Testing
@testable import SmallGame

/// The numbers Capsule Pals is tuned by: owner bots (PetBot) raising a pet
/// on a fake clock. Retuning a need, a stage or the arena moves these;
/// games/pet.md has the measured values.
struct PetSimulationTests {
    private static func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        PetRulesTests.at(day: day, hour, minute)
    }

    /// Stays for the hatching half hour, then looks in every two hours from
    /// 08:00 to 22:00: feeds and cheers to full, trains twice, fights twice.
    private static let goodVisits = ([at(0, 8), at(0, 8, 1), at(0, 8, 8), at(0, 8, 15), at(0, 8, 22)]
        + (0..<10).flatMap { day in stride(from: 8, through: 22, by: 2).map { at(day, $0) } }).sorted()
    /// Morning, lunch and evening; turns the capsule and goes to work.
    private static let busyVisits = (0..<10).flatMap { day in [at(day, 8), at(day, 12, 30), at(day, 19, 30)] }

    private struct Raised {
        var save: PetSave
        var hoursToLegend: Double?
        var teen: PetState?
    }

    private static func raise(_ visits: [Date], trainings: Int, fights: Int, favorite: PetContent.Stat,
                              until end: Date, seed: UInt64 = 1) -> Raised {
        var raised = Raised(save: .initial)
        var rng = SeededRandom(seed: seed)
        let plan = PetBot.Plan(trainings: trainings, fights: fights, favorite: favorite)
        for time in visits where time <= end {
            PetBot.visit(&raised.save, at: time, calendar: PetRulesTests.calendar, plan: plan, rng: &rng)
            if raised.teen == nil, raised.save.pet.stage == .teen { raised.teen = raised.save.pet }
            if raised.hoursToLegend == nil, raised.save.pet.stage == .legend {
                raised.hoursToLegend = time.timeIntervalSince(visits[0]) / 3600
            }
        }
        return raised
    }

    private static func good(_ favorite: PetContent.Stat, days: Int = 3) -> Raised {
        raise(goodVisits, trainings: 2, fights: 2, favorite: favorite, until: at(days, 8))
    }

    private static func busy(_ favorite: PetContent.Stat, days: Int = 3) -> Raised {
        raise(busyVisits, trainings: 1, fights: 1, favorite: favorite, until: at(days, 8))
    }

    /// A good owner raises a legend of the line it trained within three
    /// days, without a mistake to its name. Measured 2026-11-04: a legend
    /// 32 h after the capsule, 0 mistakes, 42 opponents beaten, on all four
    /// lines.
    @Test func aGoodOwnerRaisesALegendInThreeDays() {
        for stat in PetContent.Stat.allCases {
            let raised = Self.good(stat)
            #expect(raised.save.pet.form == PetContent.legend(stat.line), "\(stat)")
            #expect((raised.hoursToLegend ?? .infinity) <= 72, "\(stat) \(raised.hoursToLegend ?? -1) h")
            #expect(raised.save.pet.mistakes <= 2, "\(stat) \(raised.save.pet.mistakes) mistakes")
        }
    }

    /// Three look-ins a day still raise a teen, and it never gets stuck
    /// without one: by day seven it's at least a teen, still there.
    /// Measured: a wild child (left alone after hatching), a teen of its
    /// line the same afternoon, a legend at 48 h on 7 of 8 seeds, about 1.5
    /// mistakes a day.
    @Test func aBusyOwnerStillRaisesATeen() {
        for stat in PetContent.Stat.allCases {
            let threeDays = Self.busy(stat)
            #expect(threeDays.teen != nil, "\(stat)")
            #expect(threeDays.save.pet.stage >= .teen, "\(stat) \(threeDays.save.pet.form)")
            let week = Self.busy(stat, days: 7)
            #expect(week.save.pet.exists && week.save.pet.stage >= .teen, "\(stat) \(week.save.pet.form)")
        }
    }

    /// The yard chicken is the neglected child's line: looking in every two
    /// hours without ever feeding or cheering it raises one.
    @Test func neglectRaisesAYardChicken() {
        var save = PetSave.initial
        for time in Self.goodVisits where time <= Self.at(1, 8) {
            _ = PetRules.settle(&save, now: time, calendar: PetRulesTests.calendar)
            PetRules.spin(&save, now: time)
        }
        #expect(save.pet.form == PetContent.teen(.chicken))
    }

    /// Away a week right after it grew up: back to a pet that's still
    /// there, needs at zero, two mistakes more and no more.
    @Test func aWeekAwayLeavesThePetWithTwoMoreMistakes() {
        var raised = Self.good(.wit, days: 1)
        let before = raised.save.pet.mistakes
        let settled = PetRules.settle(&raised.save, now: Self.at(8, 8), calendar: PetRulesTests.calendar)
        #expect(raised.save.pet.exists)
        #expect(raised.save.pet.mistakes == before + PetTuning.awayMistakes)
        #expect(settled.forgiven > 0)
        #expect(raised.save.pet.hunger.level == 0 && raised.save.pet.mood.level == 0)
    }

    /// The share of `bouts` bouts per opponent a pet wins with random moves.
    private static func winRate(_ pet: PetState, against numbers: ClosedRange<Int>, bouts: Int = 10) -> Double {
        var won = 0
        for number in numbers {
            for bout in 1...bouts where PetArena.autoplay(pet, number: number, seed: UInt64(bout * 7919 + number)) {
                won += 1
            }
        }
        return Double(won) / Double(numbers.count * bouts)
    }

    /// The user's rule, the arena's way: a pet looked after normally beats
    /// the first 40 opponents nine times in ten tapping at random — the teen
    /// just grown, from a good owner or a busy one. Measured 2026-11-04:
    /// 0.98–1.00 (good), 0.98 (busy).
    @Test func aCaredForTeenBeatsTheFirstFortyAtRandom() {
        for stat in PetContent.Stat.allCases {
            for raised in [Self.good(stat, days: 1), Self.busy(stat, days: 1)] {
                guard let teen = raised.teen else {
                    Issue.record("\(stat): no teen")
                    continue
                }
                let rate = Self.winRate(teen, against: 1...40)
                #expect(rate >= 0.9, "\(stat) \(rate)")
            }
        }
    }

    /// Past 40 the ladder climbs slowly, past 200 in steps of 25: the same
    /// fresh teen wins far less often by 100 and hardly ever by 200.
    /// Measured: 0.22–0.67 over 41–100, 0.00–0.11 over 101–200.
    @Test func theLadderGetsHarderAlongTheCurve() {
        #expect(PetArena.level(40) < 6)
        #expect(PetArena.level(201) == PetArena.level(224))
        #expect(PetArena.level(225) > PetArena.level(224))
        guard let teen = Self.good(.power, days: 1).teen else {
            Issue.record("no teen")
            return
        }
        let early = Self.winRate(teen, against: 1...40)
        let middle = Self.winRate(teen, against: 41...100, bouts: 4)
        let late = Self.winRate(teen, against: 180...200)
        #expect(middle < early - 0.2, "\(early) → \(middle)")
        #expect(late < 0.15, "\(late)")
    }
}
