import Foundation

/// Marble Pyramid's save: levels cleared on each line and the board last
/// played. The record in `ScoreStore` is the two lines' sum.
nonisolated struct MarblesSave: GameSave, Equatable {
    static let schema = 1
    static let initial = MarblesSave(flat: 0, pyramid: 0, mode: MarblesRules.Mode.flat.rawValue)

    var flat: Int
    var pyramid: Int
    /// A `MarblesRules.Mode` raw value.
    var mode: String

    var record: Int { flat + pyramid }

    var lastMode: MarblesRules.Mode { MarblesRules.Mode(rawValue: mode) ?? .flat }

    func cleared(_ line: MarblesRules.Mode) -> Int {
        line == .flat ? flat : pyramid
    }

    /// Level `level` of `line` is done; a replayed earlier level changes nothing.
    mutating func clear(_ level: Int, of line: MarblesRules.Mode) {
        switch line {
        case .flat: flat = max(flat, level)
        case .pyramid: pyramid = max(pyramid, level)
        }
    }

    /// Each line's progress the larger; the board last played the newer device's.
    static func merge(newer: MarblesSave, older: MarblesSave) -> MarblesSave {
        MarblesSave(flat: max(newer.flat, older.flat), pyramid: max(newer.pyramid, older.pyramid), mode: newer.mode)
    }

    mutating func dropUnknownContent() {
        flat = max(flat, 0)
        pyramid = max(pyramid, 0)
        mode = lastMode.rawValue
    }
}
