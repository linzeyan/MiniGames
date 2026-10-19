import Testing
@testable import SmallGame

struct GameIDTests {
    /// Raw values are persisted as UserDefaults keys; changing them would
    /// silently drop players' saved high scores.
    @Test func rawValuesAreStable() {
        #expect(GameID.tower.rawValue == "tower")
        #expect(GameID.shaft.rawValue == "shaft")
        #expect(GameID.fishing.rawValue == "fishing")
        #expect(GameID.snowball.rawValue == "snowball")
        #expect(GameID.defense.rawValue == "defense")
        #expect(GameID.swarm.rawValue == "swarm")
        #expect(GameID.raid.rawValue == "raid")
        #expect(GameID.lab.rawValue == "lab")
        #expect(GameID.train.rawValue == "train")
        #expect(GameID.sweets.rawValue == "sweets")
        #expect(GameID.fruit.rawValue == "fruit")
        #expect(GameID.dash.rawValue == "dash")
        #expect(GameID.boxes.rawValue == "boxes")
        #expect(GameID.words.rawValue == "words")
        #expect(GameID.idioms.rawValue == "idioms")
        #expect(GameID.allCases.count == 15)
    }
}
