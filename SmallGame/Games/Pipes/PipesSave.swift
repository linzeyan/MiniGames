import Foundation

/// Pipe Fixer's save: puzzle levels cleared (also the menu's record in
/// `ScoreStore`), the rush's best score, and the mode last played.
nonisolated struct PipesSave: GameSave, Equatable {
    static let schema = 1
    static let initial = PipesSave(puzzleCleared: 0, rushBest: 0, mode: PipesRules.Mode.puzzle.rawValue)

    var puzzleCleared: Int
    var rushBest: Int
    /// A `PipesRules.Mode` raw value.
    var mode: String

    var lastMode: PipesRules.Mode { PipesRules.Mode(rawValue: mode) ?? .puzzle }

    /// `level` puzzle levels are done; fewer than before changes nothing.
    mutating func clear(_ level: Int) {
        puzzleCleared = max(puzzleCleared, level)
    }

    /// Returns whether `score` beat the best.
    @discardableResult
    mutating func submitRush(_ score: Int) -> Bool {
        guard score > rushBest else { return false }
        rushBest = score
        return true
    }

    /// Progress and best the larger; the mode last played the newer device's.
    static func merge(newer: PipesSave, older: PipesSave) -> PipesSave {
        PipesSave(puzzleCleared: max(newer.puzzleCleared, older.puzzleCleared),
                  rushBest: max(newer.rushBest, older.rushBest), mode: newer.mode)
    }

    mutating func dropUnknownContent() {
        puzzleCleared = max(puzzleCleared, 0)
        rushBest = max(rushBest, 0)
        mode = lastMode.rawValue
    }
}
