import Foundation
import Testing
@testable import SmallGame

/// Marble Pyramid's save: six lines of progress (flat, pyramid and triangle,
/// at 60° and at 90°) that never go backwards, on one device or merged from two.
struct MarblesSaveTests {
    private static let fixtures = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "SaveFixtures")

    @Test func clearingOnlyMovesForward() {
        var save = MarblesSave.initial
        save.clear(12, of: .flat, lattice: .triangular)
        save.clear(3, of: .pyramid, lattice: .triangular)
        save.clear(5, of: .flat, lattice: .triangular)
        save.clear(7, of: .flat, lattice: .square)
        save.clear(2, of: .flat, lattice: .square)
        save.clear(4, of: .triangle, lattice: .square)
        save.clear(1, of: .triangle, lattice: .square)
        save.clear(6, of: .triangle, lattice: .triangular)
        #expect(save.flat == 12 && save.pyramid == 3)
        #expect(save.cleared(.flat, lattice: .square) == 7 && save.cleared(.pyramid, lattice: .square) == 0)
        #expect(save.cleared(.triangle, lattice: .square) == 4 && save.cleared(.triangle, lattice: .triangular) == 6)
        #expect(save.record == 32)
    }

    /// Each line the larger of the two devices; the board last played the newer one's.
    @Test func mergeKeepsBothDevicesProgress() {
        let newer = MarblesSave(flat: 4, pyramid: 20, triangle: 0, squareFlat: 1, squarePyramid: 9,
                                squareTriangle: 8, mode: "triangle")
        let older = MarblesSave(flat: 30, pyramid: 2, triangle: 5, squareFlat: 6, squarePyramid: 0,
                                squareTriangle: 3, mode: "flat")
        #expect(MarblesSave.merge(newer: newer, older: older)
            == MarblesSave(flat: 30, pyramid: 20, triangle: 5, squareFlat: 6, squarePyramid: 9,
                           squareTriangle: 8, mode: "triangle"))
    }

    @Test func anUnknownBoardFallsBackToFlat() throws {
        let json = #"{"schema":3,"data":{"flat":7,"pyramid":-2,"triangle":-4,"squareFlat":3,"squarePyramid":-1,"#
            + #""squareTriangle":2,"mode":"cube"}}"#
        let save = try SaveStore.read(Data(json.utf8), as: MarblesSave.self).save
        #expect(save == MarblesSave(flat: 7, pyramid: 0, triangle: 0, squareFlat: 3, squarePyramid: 0,
                                    squareTriangle: 2, mode: "flat"))
    }

    /// A real save the simulator wrote after the demo cleared levels on
    /// both boards, before the 90° layout: its 60° progress is kept as it
    /// was and the 90° lines start at nothing cleared.
    @Test func schema1FixtureKeepsBothLines() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "marbles/schema-1.json"))
        let save = try SaveStore.read(raw, as: MarblesSave.self).save
        #expect(save == MarblesFixture.schema1)
        #expect(save.record == 9 && save.lastLine == .pyramid)
    }

    /// A real save the simulator wrote after the demo cleared levels on all
    /// four lines before the triangle ones: those start at nothing cleared.
    @Test func schema2FixtureKeepsAllFourLines() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "marbles/schema-2.json"))
        let save = try SaveStore.read(raw, as: MarblesSave.self).save
        #expect(save == MarblesFixture.schema2)
        #expect(save.record == 660)
    }

    /// A real save the simulator wrote after the demo cleared levels on both triangle lines.
    @Test func schema3FixtureKeepsAllSixLines() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "marbles/schema-3.json"))
        let save = try SaveStore.read(raw, as: MarblesSave.self).save
        #expect(save == MarblesFixture.schema3)
        #expect(save.record == 769 && save.lastLine == .triangle)
    }
}

/// Key values of `SaveFixtures/marbles/schema-*.json`. Never edited, like the fixtures.
private enum MarblesFixture {
    static let schema1 = MarblesSave(flat: 4, pyramid: 5, triangle: 0, squareFlat: 0, squarePyramid: 0,
                                     squareTriangle: 0, mode: "pyramid")
    static let schema2 = MarblesSave(flat: 401, pyramid: 251, triangle: 0, squareFlat: 5, squarePyramid: 3,
                                     squareTriangle: 0, mode: "pyramid")
    static let schema3 = MarblesSave(flat: 401, pyramid: 251, triangle: 10, squareFlat: 5, squarePyramid: 77,
                                     squareTriangle: 25, mode: "triangle")
}
