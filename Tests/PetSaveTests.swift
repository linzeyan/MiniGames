import Foundation
import Testing
@testable import SmallGame

/// Capsule Pals' save: a pet left at any point comes back exactly, two
/// devices never lose each other's book, and a form a later version drops
/// can't cost the player the pet.
struct PetSaveTests {
    private static let fixtures = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "SaveFixtures")

    private func store(_ suite: String) -> SaveStore {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SaveStore(defaults: defaults, cloud: nil)
    }

    /// A day and a half of the good owner, as the game would save it.
    private func raisedSave() -> PetSave {
        var save = PetSave.initial
        var rng = SeededRandom(seed: 5)
        let plan = PetBot.Plan(trainings: 2, fights: 2, favorite: .speed)
        for hour in stride(from: 8, through: 44, by: 2) {
            let time = PetRulesTests.at(day: hour / 24, hour % 24)
            PetBot.visit(&save, at: time, calendar: PetRulesTests.calendar, plan: plan, rng: &rng)
        }
        return save
    }

    @Test func aRaisedPetSurvivesTheSaveStore() {
        let store = store(#function)
        let save = raisedSave()
        #expect(save.pet.stage >= .teen && save.dex.count >= 3)
        store.save(save, for: .pet)
        #expect(store.load(PetSave.self, for: .pet) == save)
    }

    /// The book a union and the arena best a maximum; the pet itself is
    /// the newer device's.
    @Test func mergeKeepsBothDevicesBooks() {
        var newer = PetSave.initial
        newer.pet = PetRulesTests.pet(PetContent.child(.wild))
        newer.dex = [PetContent.baby, PetContent.child(.wild)]
        newer.arenaBest = 3
        var older = PetSave.initial
        older.pet = PetRulesTests.pet(PetContent.legend(.owl))
        older.dex = [PetContent.baby, PetContent.child(.calm), PetContent.teen(.owl), PetContent.legend(.owl)]
        older.arenaBest = 20
        older.raised = 2
        let merged = PetSave.merge(newer: newer, older: older)
        #expect(merged.pet.form == PetContent.child(.wild))
        #expect(merged.dex == [PetContent.baby, PetContent.child(.wild), PetContent.child(.calm),
                               PetContent.teen(.owl), PetContent.legend(.owl)])
        #expect(merged.arenaBest == 20 && merged.raised == 2)
    }

    /// A form a later version removed leaves the book; the pet in that form
    /// becomes the nearest form this version has, never nothing.
    @Test func unknownFormsDropButThePetStays() throws {
        let json = #"""
        {"schema":1,"data":{"settledAt":1800000000,"arenaBest":4,"raised":1,
        "dex":["pet.baby","pet.dragon_teen","pet.child_wild","pet.baby"],
        "pet":{"form":"pet.dragon_legend","born":1799000000,"age":90000,"stageAge":100,
        "hunger":{"level":9,"clock":10,"empty":0},"mood":{"level":-1,"clock":0,"empty":0},
        "poop":2,"poopClock":0,"sick":false,"sickFor":0,"lightsOff":false,"litSleep":0,"weight":3,
        "stats":{"power":2,"speed":7,"stamina":1,"wit":0,"luck":9},"lastTrained":"speed",
        "mistakes":1,"stageMistakes":0,"wins":6,"stageWins":0}}}
        """#
        let save = try SaveStore.read(Data(json.utf8), as: PetSave.self).save
        #expect(save.dex == [PetContent.baby, PetContent.child(.wild)])
        #expect(save.pet.form == PetContent.legend(.cat))
        #expect(save.pet.stats == ["power": 2, "speed": 7, "stamina": 1, "wit": 0])
        #expect(save.pet.hunger.level == 4 && save.pet.mood.level == 0)
        #expect(save.pet.weight == PetTuning.baseWeight(.legend))
        #expect(save.arenaBest == 6 && save.pet.wins == 6 && save.raised == 1)
    }

    /// A field this version adds to the pet comes from `initial`: an old
    /// save without it still loads.
    @Test func aPetMissingAFieldStillLoads() throws {
        let json = #"{"schema":1,"data":{"pet":{"form":"pet.owl_teen","hunger":{"level":2}},"dex":["pet.baby"]}}"#
        let save = try SaveStore.read(Data(json.utf8), as: PetSave.self).save
        #expect(save.pet.form == PetContent.teen(.owl))
        #expect(save.pet.hunger.level == 2 && save.pet.hunger.clock == 0)
        #expect(save.pet.stats["wit"] == 0)
    }

    /// The whole book and a long life still fit iCloud's per-save budget.
    @Test func aFullSaveStaysUnder64KB() throws {
        var save = raisedSave()
        save.dex = PetContent.dex
        save.pet.age = 1e9
        let data = try JSONEncoder().encode(save)
        #expect(data.count < 64 * 1024, "\(data.count) bytes")
    }

    /// A real save the simulator wrote (`-pet.dumpSave`) ten hours of demo
    /// time into a pet's life: the teen bear, its book, its first arena win
    /// and the moment it was last settled all load as they were.
    @Test func schema1FixtureKeepsThePet() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "pet/schema-1.json"))
        let save = try SaveStore.read(raw, as: PetSave.self).save
        #expect(save.record == PetFixture.dex.count)
        #expect(save.dex == PetFixture.dex)
        #expect(save.pet.form == PetContent.teen(.bear))
        #expect(save.pet.stats == PetFixture.stats)
        #expect(save.pet.hunger.level == 3 && save.pet.mood.level == 4)
        #expect(save.pet.wins == 1 && save.pet.stageWins == 1 && save.arenaBest == 1)
        #expect(save.pet.mistakes == 0 && save.pet.weight == 25 && save.raised == 0)
        #expect(save.settledAt == PetFixture.settledAt)
        #expect(abs(save.pet.age - PetFixture.age) < 1e-6)
    }
}

/// Key values of `SaveFixtures/pet/schema-1.json`. Never edited, like the
/// fixture.
private enum PetFixture {
    static let dex = ["pet.baby", "pet.child_calm", "pet.bear_teen"]
    static let stats = ["power": 4, "speed": 0, "stamina": 0, "wit": 0]
    static let settledAt = 1_793_777_295.9519105
    static let age = 35_582.332849502563
}
