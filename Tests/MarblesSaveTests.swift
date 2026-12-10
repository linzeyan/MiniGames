import Foundation
import Testing
@testable import SmallGame

/// Marble Pyramid's save: two lines of progress that never go backwards,
/// on one device or merged from two.
struct MarblesSaveTests {
    private static let fixtures = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "SaveFixtures")

    @Test func clearingOnlyMovesForward() {
        var save = MarblesSave.initial
        save.clear(12, of: .flat)
        save.clear(3, of: .pyramid)
        save.clear(5, of: .flat)
        #expect(save.flat == 12 && save.pyramid == 3)
        #expect(save.record == 15)
    }

    /// Each line the larger of the two devices; the board last played the newer one's.
    @Test func mergeKeepsBothDevicesProgress() {
        let newer = MarblesSave(flat: 4, pyramid: 20, mode: "pyramid")
        let older = MarblesSave(flat: 30, pyramid: 2, mode: "flat")
        #expect(MarblesSave.merge(newer: newer, older: older) == MarblesSave(flat: 30, pyramid: 20, mode: "pyramid"))
    }

    @Test func anUnknownBoardFallsBackToFlat() throws {
        let json = #"{"schema":1,"data":{"flat":7,"pyramid":-2,"mode":"cube"}}"#
        let save = try SaveStore.read(Data(json.utf8), as: MarblesSave.self).save
        #expect(save == MarblesSave(flat: 7, pyramid: 0, mode: "flat"))
    }

    /// A real save the simulator wrote after the demo cleared levels on
    /// both boards.
    @Test func schema1FixtureKeepsBothLines() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "marbles/schema-1.json"))
        let save = try SaveStore.read(raw, as: MarblesSave.self).save
        #expect(save == MarblesFixture.save)
        #expect(save.record == 9 && save.lastMode == .pyramid)
    }
}

/// Key values of `SaveFixtures/marbles/schema-1.json`. Never edited, like the fixture.
private enum MarblesFixture {
    static let save = MarblesSave(flat: 4, pyramid: 5, mode: "pyramid")
}
