import Foundation

/// Marble Pyramid's save: levels cleared on each line (flat and pyramid, at
/// 60° and at 90°) and the board last played. The record in `ScoreStore` is
/// the four lines' sum.
nonisolated struct MarblesSave: GameSave, Equatable {
    static let schema = 2
    static let initial = MarblesSave(flat: 0, pyramid: 0, squareFlat: 0, squarePyramid: 0,
                                     mode: MarblesRules.Mode.flat.rawValue)

    /// The 60° lines, the only ones schema 1 had.
    var flat: Int
    var pyramid: Int
    var squareFlat: Int
    var squarePyramid: Int
    /// A `MarblesRules.Mode` raw value.
    var mode: String

    var record: Int { flat + pyramid + squareFlat + squarePyramid }

    var lastMode: MarblesRules.Mode { MarblesRules.Mode(rawValue: mode) ?? .flat }

    func cleared(_ line: MarblesRules.Mode, lattice: MarblesRules.Lattice) -> Int {
        switch (lattice, line) {
        case (.triangular, .flat): flat
        case (.triangular, .pyramid): pyramid
        case (.square, .flat): squareFlat
        case (.square, .pyramid): squarePyramid
        }
    }

    /// Level `level` of `line` is done; a replayed earlier level changes nothing.
    mutating func clear(_ level: Int, of line: MarblesRules.Mode, lattice: MarblesRules.Lattice) {
        switch (lattice, line) {
        case (.triangular, .flat): flat = max(flat, level)
        case (.triangular, .pyramid): pyramid = max(pyramid, level)
        case (.square, .flat): squareFlat = max(squareFlat, level)
        case (.square, .pyramid): squarePyramid = max(squarePyramid, level)
        }
    }

    /// Schema 1 → 2: the 90° lines start at nothing cleared.
    static func migrate(_ json: inout [String: Any], from schema: Int) {
        guard schema == 1 else { return }
        json["squareFlat"] = 0
        json["squarePyramid"] = 0
    }

    /// Each line's progress the larger; the board last played the newer device's.
    static func merge(newer: MarblesSave, older: MarblesSave) -> MarblesSave {
        MarblesSave(flat: max(newer.flat, older.flat), pyramid: max(newer.pyramid, older.pyramid),
                    squareFlat: max(newer.squareFlat, older.squareFlat),
                    squarePyramid: max(newer.squarePyramid, older.squarePyramid), mode: newer.mode)
    }

    mutating func dropUnknownContent() {
        flat = max(flat, 0)
        pyramid = max(pyramid, 0)
        squareFlat = max(squareFlat, 0)
        squarePyramid = max(squarePyramid, 0)
        mode = lastMode.rawValue
    }
}
