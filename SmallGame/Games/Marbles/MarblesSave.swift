import Foundation

/// Marble Pyramid's save: levels cleared on each line (flat, pyramid and
/// triangle, at 60° and at 90°) and the line last played. The record in
/// `ScoreStore` is the six lines' sum.
nonisolated struct MarblesSave: GameSave, Equatable {
    static let schema = 3
    static let initial = MarblesSave(flat: 0, pyramid: 0, triangle: 0, squareFlat: 0, squarePyramid: 0,
                                     squareTriangle: 0, mode: MarblesRules.Line.flat.rawValue)

    /// The 60° lines; schema 1 had only the first two.
    var flat: Int
    var pyramid: Int
    var triangle: Int
    var squareFlat: Int
    var squarePyramid: Int
    var squareTriangle: Int
    /// A `MarblesRules.Line` raw value.
    var mode: String

    var record: Int { flat + pyramid + triangle + squareFlat + squarePyramid + squareTriangle }

    var lastLine: MarblesRules.Line { MarblesRules.Line(rawValue: mode) ?? .flat }

    func cleared(_ line: MarblesRules.Line, lattice: MarblesRules.Lattice) -> Int {
        switch (lattice, line) {
        case (.triangular, .flat): flat
        case (.triangular, .pyramid): pyramid
        case (.triangular, .triangle): triangle
        case (.square, .flat): squareFlat
        case (.square, .pyramid): squarePyramid
        case (.square, .triangle): squareTriangle
        }
    }

    /// Level `level` of `line` is done; a replayed earlier level changes nothing.
    mutating func clear(_ level: Int, of line: MarblesRules.Line, lattice: MarblesRules.Lattice) {
        switch (lattice, line) {
        case (.triangular, .flat): flat = max(flat, level)
        case (.triangular, .pyramid): pyramid = max(pyramid, level)
        case (.triangular, .triangle): triangle = max(triangle, level)
        case (.square, .flat): squareFlat = max(squareFlat, level)
        case (.square, .pyramid): squarePyramid = max(squarePyramid, level)
        case (.square, .triangle): squareTriangle = max(squareTriangle, level)
        }
    }

    /// Schema 1 → 2: the 90° lines start at nothing cleared. 2 → 3 adds the
    /// triangle lines, which `initial` fills.
    static func migrate(_ json: inout [String: Any], from schema: Int) {
        guard schema == 1 else { return }
        json["squareFlat"] = 0
        json["squarePyramid"] = 0
    }

    /// Each line's progress the larger; the line last played the newer device's.
    static func merge(newer: MarblesSave, older: MarblesSave) -> MarblesSave {
        MarblesSave(flat: max(newer.flat, older.flat), pyramid: max(newer.pyramid, older.pyramid),
                    triangle: max(newer.triangle, older.triangle),
                    squareFlat: max(newer.squareFlat, older.squareFlat),
                    squarePyramid: max(newer.squarePyramid, older.squarePyramid),
                    squareTriangle: max(newer.squareTriangle, older.squareTriangle), mode: newer.mode)
    }

    mutating func dropUnknownContent() {
        flat = max(flat, 0)
        pyramid = max(pyramid, 0)
        triangle = max(triangle, 0)
        squareFlat = max(squareFlat, 0)
        squarePyramid = max(squarePyramid, 0)
        squareTriangle = max(squareTriangle, 0)
        mode = lastLine.rawValue
    }
}
