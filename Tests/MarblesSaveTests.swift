import Foundation
import Testing
@testable import SmallGame

/// Marble Pyramid's save: four lines of progress (flat and pyramid, at 60°
/// and at 90°) that never go backwards, on one device or merged from two.
struct MarblesSaveTests {
    private static let fixtures = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "SaveFixtures")

    @Test func clearingOnlyMovesForward() {
        var save = MarblesSave.initial
        save.clear(12, of: .flat, lattice: .triangular)
        save.clear(3, of: .pyramid, lattice: .triangular)
        save.clear(5, of: .flat, lattice: .triangular)
        save.clear(7, of: .flat, lattice: .square)
        save.clear(2, of: .flat, lattice: .square)
        #expect(save.flat == 12 && save.pyramid == 3)
        #expect(save.cleared(.flat, lattice: .square) == 7 && save.cleared(.pyramid, lattice: .square) == 0)
        #expect(save.record == 22)
    }

    /// Each line the larger of the two devices; the board last played the newer one's.
    @Test func mergeKeepsBothDevicesProgress() {
        let newer = MarblesSave(flat: 4, pyramid: 20, squareFlat: 1, squarePyramid: 9, mode: "pyramid")
        let older = MarblesSave(flat: 30, pyramid: 2, squareFlat: 6, squarePyramid: 0, mode: "flat")
        #expect(MarblesSave.merge(newer: newer, older: older)
            == MarblesSave(flat: 30, pyramid: 20, squareFlat: 6, squarePyramid: 9, mode: "pyramid"))
    }

    @Test func anUnknownBoardFallsBackToFlat() throws {
        let json = #"{"schema":2,"data":{"flat":7,"pyramid":-2,"squareFlat":3,"squarePyramid":-1,"mode":"cube"}}"#
        let save = try SaveStore.read(Data(json.utf8), as: MarblesSave.self).save
        #expect(save == MarblesSave(flat: 7, pyramid: 0, squareFlat: 3, squarePyramid: 0, mode: "flat"))
    }

    /// A real save the simulator wrote after the demo cleared levels on
    /// both boards, before the 90° layout: its 60° progress is kept as it
    /// was and the 90° lines start at nothing cleared.
    @Test func schema1FixtureKeepsBothLines() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "marbles/schema-1.json"))
        let save = try SaveStore.read(raw, as: MarblesSave.self).save
        #expect(save == MarblesFixture.schema1)
        #expect(save.record == 9 && save.lastMode == .pyramid)
    }

    /// A real save the simulator wrote after the demo cleared levels on all four lines.
    @Test func schema2FixtureKeepsAllFourLines() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "marbles/schema-2.json"))
        let save = try SaveStore.read(raw, as: MarblesSave.self).save
        #expect(save == MarblesFixture.schema2)
        #expect(save.record == 660)
    }
}

/// Key values of `SaveFixtures/marbles/schema-*.json`. Never edited, like the fixtures.
private enum MarblesFixture {
    static let schema1 = MarblesSave(flat: 4, pyramid: 5, squareFlat: 0, squarePyramid: 0, mode: "pyramid")
    static let schema2 = MarblesSave(flat: 401, pyramid: 251, squareFlat: 5, squarePyramid: 3, mode: "pyramid")
}
