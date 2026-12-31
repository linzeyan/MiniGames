import Foundation

/// Marble Pyramid's save: levels cleared on each line (flat, pyramid and
/// triangle at 60° and at 90°, and the stacked triangle at 90°) and the line
/// last played. The record in `ScoreStore` is the seven lines' sum.
nonisolated struct MarblesSave: GameSave, Equatable {
    static let schema = 4
    static let initial = MarblesSave(flat: 0, pyramid: 0, triangle: 0, squareFlat: 0, squarePyramid: 0,
                                     squareTriangle: 0, squareTriangleStack: 0,
                                     mode: MarblesRules.Line.flat.rawValue)

    /// The 60° lines; schema 1 had only the first two.
    var flat: Int
    var pyramid: Int
    var triangle: Int
    var squareFlat: Int
    var squarePyramid: Int
    var squareTriangle: Int
    var squareTriangleStack: Int
    /// A `MarblesRules.Line` raw value.
    var mode: String

    var record: Int { flat + pyramid + triangle + squareFlat + squarePyramid + squareTriangle + squareTriangleStack }

    var lastLine: MarblesRules.Line { MarblesRules.Line(rawValue: mode) ?? .flat }

    func cleared(_ line: MarblesRules.Line, lattice: MarblesRules.Lattice) -> Int {
        switch (lattice, line.on(lattice)) {
        case (.triangular, .flat): flat
        case (.triangular, .pyramid): pyramid
        case (.triangular, .triangle), (.triangular, .triangleStack): triangle
        case (.square, .flat): squareFlat
        case (.square, .pyramid): squarePyramid
        case (.square, .triangle): squareTriangle
        case (.square, .triangleStack): squareTriangleStack
        }
    }

    /// The seven lines with levels of their own.
    static let lines: [(line: MarblesRules.Line, lattice: MarblesRules.Lattice)] = [
        (.flat, .square), (.pyramid, .square), (.triangle, .square), (.triangleStack, .square),
        (.flat, .triangular), (.pyramid, .triangular), (.triangle, .triangular)
    ]

    @MainActor static func levelLine(_ line: MarblesRules.Line, lattice: MarblesRules.Lattice) -> LevelLine {
        LevelLine(game: .marbles, part: "\(lattice.rawValue).\(line.on(lattice).rawValue)")
    }

    /// `level` levels of `line` are done; fewer than before changes nothing.
    mutating func clear(_ level: Int, of line: MarblesRules.Line, lattice: MarblesRules.Lattice) {
        switch (lattice, line.on(lattice)) {
        case (.triangular, .flat): flat = max(flat, level)
        case (.triangular, .pyramid): pyramid = max(pyramid, level)
        case (.triangular, .triangle), (.triangular, .triangleStack): triangle = max(triangle, level)
        case (.square, .flat): squareFlat = max(squareFlat, level)
        case (.square, .pyramid): squarePyramid = max(squarePyramid, level)
        case (.square, .triangle): squareTriangle = max(squareTriangle, level)
        case (.square, .triangleStack): squareTriangleStack = max(squareTriangleStack, level)
        }
    }

    /// Schema 1 → 2: the 90° lines start at nothing cleared. 2 → 3 adds the
    /// triangle lines, which `initial` fills. 3 → 4: the 90° triangle line
    /// took turns, odd levels flat and even ones stacked; its N levels split
    /// into the flat line's odd ones and the stacked line's even ones.
    static func migrate(_ json: inout [String: Any], from schema: Int) {
        if schema == 1 {
            json["squareFlat"] = 0
            json["squarePyramid"] = 0
        }
        if schema == 3, let both = json["squareTriangle"] as? Int {
            json["squareTriangle"] = (both + 1) / 2
            json["squareTriangleStack"] = both / 2
        }
    }

    /// Each line's progress the larger; the line last played the newer device's.
    static func merge(newer: MarblesSave, older: MarblesSave) -> MarblesSave {
        MarblesSave(flat: max(newer.flat, older.flat), pyramid: max(newer.pyramid, older.pyramid),
                    triangle: max(newer.triangle, older.triangle),
                    squareFlat: max(newer.squareFlat, older.squareFlat),
                    squarePyramid: max(newer.squarePyramid, older.squarePyramid),
                    squareTriangle: max(newer.squareTriangle, older.squareTriangle),
                    squareTriangleStack: max(newer.squareTriangleStack, older.squareTriangleStack), mode: newer.mode)
    }

    mutating func dropUnknownContent() {
        flat = max(flat, 0)
        pyramid = max(pyramid, 0)
        triangle = max(triangle, 0)
        squareFlat = max(squareFlat, 0)
        squarePyramid = max(squarePyramid, 0)
        squareTriangle = max(squareTriangle, 0)
        squareTriangleStack = max(squareTriangleStack, 0)
        mode = lastLine.rawValue
    }
}
