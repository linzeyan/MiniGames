import Foundation
import Testing
@testable import SmallGame

/// Marble Pyramid's save: seven lines of progress (flat, pyramid and triangle
/// at 60° and at 90°, the stacked triangle at 90°) that never go backwards,
/// on one device or merged from two.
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
        save.clear(9, of: .triangleStack, lattice: .square)
        #expect(save.flat == 12 && save.pyramid == 3)
        #expect(save.cleared(.flat, lattice: .square) == 7 && save.cleared(.pyramid, lattice: .square) == 0)
        #expect(save.cleared(.triangle, lattice: .square) == 4 && save.cleared(.triangle, lattice: .triangular) == 6)
        #expect(save.cleared(.triangleStack, lattice: .square) == 9 && save.squareTriangle == 4)
        #expect(save.record == 41)
    }

    /// Each line the larger of the two devices; the board last played the newer one's.
    @Test func mergeKeepsBothDevicesProgress() {
        let newer = MarblesSave(flat: 4, pyramid: 20, triangle: 0, squareFlat: 1, squarePyramid: 9,
                                squareTriangle: 8, squareTriangleStack: 2, mode: "triangleStack")
        let older = MarblesSave(flat: 30, pyramid: 2, triangle: 5, squareFlat: 6, squarePyramid: 0,
                                squareTriangle: 3, squareTriangleStack: 11, mode: "flat")
        #expect(MarblesSave.merge(newer: newer, older: older)
            == MarblesSave(flat: 30, pyramid: 20, triangle: 5, squareFlat: 6, squarePyramid: 9,
                           squareTriangle: 8, squareTriangleStack: 11, mode: "triangleStack"))
    }

    @Test func anUnknownBoardFallsBackToFlat() throws {
        let json = #"{"schema":4,"data":{"flat":7,"pyramid":-2,"triangle":-4,"squareFlat":3,"squarePyramid":-1,"#
            + #""squareTriangle":2,"squareTriangleStack":-3,"mode":"cube"}}"#
        let save = try SaveStore.read(Data(json.utf8), as: MarblesSave.self).save
        #expect(save == MarblesSave(flat: 7, pyramid: 0, triangle: 0, squareFlat: 3, squarePyramid: 0,
                                    squareTriangle: 2, squareTriangleStack: 0, mode: "flat"))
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

    /// A real save the simulator wrote after the demo cleared levels on both
    /// triangle lines, when the 90° one took turns: its 25 levels were 13 odd
    /// flat ones and 12 even stacked ones, and each half keeps its count.
    @Test func schema3FixtureSplitsTheTriangleLineInTwo() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "marbles/schema-3.json"))
        let save = try SaveStore.read(raw, as: MarblesSave.self).save
        #expect(save == MarblesFixture.schema3)
        #expect(save.record == 769 && save.lastLine == .triangle)
    }

    /// A real save the simulator wrote after the schema-3 one above was
    /// split and the demo cleared more levels on both 90° triangle lines.
    @Test func schema4FixtureKeepsAllSevenLines() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "marbles/schema-4.json"))
        let save = try SaveStore.read(raw, as: MarblesSave.self).save
        #expect(save == MarblesFixture.schema4)
        #expect(save.record == 787 && save.lastLine == .triangleStack)
    }
}

/// Key values of `SaveFixtures/marbles/schema-*.json`. Never edited, like the fixtures.
private enum MarblesFixture {
    static let schema1 = MarblesSave(flat: 4, pyramid: 5, triangle: 0, squareFlat: 0, squarePyramid: 0,
                                     squareTriangle: 0, squareTriangleStack: 0, mode: "pyramid")
    static let schema2 = MarblesSave(flat: 401, pyramid: 251, triangle: 0, squareFlat: 5, squarePyramid: 3,
                                     squareTriangle: 0, squareTriangleStack: 0, mode: "pyramid")
    static let schema3 = MarblesSave(flat: 401, pyramid: 251, triangle: 10, squareFlat: 5, squarePyramid: 77,
                                     squareTriangle: 13, squareTriangleStack: 12, mode: "triangle")
    static let schema4 = MarblesSave(flat: 401, pyramid: 251, triangle: 10, squareFlat: 5, squarePyramid: 77,
                                     squareTriangle: 24, squareTriangleStack: 19, mode: "triangleStack")
}
