import Foundation
import Testing
@testable import SmallGame

/// Pipe Fixer's save: levels cleared and the rush best never go backwards,
/// two devices keep the better of each, and a mode a later version removed
/// can't break the save.
struct PipesSaveTests {
    private static let fixtures = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "SaveFixtures")

    private func store(_ suite: String) -> SaveStore {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SaveStore(defaults: defaults, cloud: nil)
    }

    /// A real save the simulator wrote after the demo cleared level 1 and
    /// played a rush: the progress, the best and the last mode load as they were.
    @Test func schema1FixtureKeepsProgressAndBest() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "pipes/schema-1.json"))
        let save = try SaveStore.read(raw, as: PipesSave.self).save
        #expect(save.puzzleCleared == 1)
        #expect(save.rushBest == 110)
        #expect(save.lastMode == .rush)
    }

    @Test func aSaveSurvivesTheSaveStore() {
        let store = store(#function)
        var save = PipesSave.initial
        save.clear(57)
        save.submitRush(1240)
        save.mode = PipesRules.Mode.rush.rawValue
        store.save(save, for: .pipes)
        #expect(store.load(PipesSave.self, for: .pipes) == save)
    }

    /// Replaying an earlier level (a pinned `-pipes.level`, or a player going
    /// back) must not lower the menu's record.
    @Test func clearingOnlyMovesForward() {
        var save = PipesSave.initial
        save.clear(40)
        save.clear(12)
        #expect(save.puzzleCleared == 40)
    }

    /// Only a better score counts as a new best; the end panel's "new best"
    /// line depends on the answer.
    @Test func onlyABetterRushIsANewBest() {
        var save = PipesSave.initial
        let first = save.submitRush(300)
        let tie = save.submitRush(300)
        let worse = save.submitRush(120)
        #expect(first && !tie && !worse)
        #expect(save.rushBest == 300)
    }

    /// Progress from either device is kept; the mode is the newer device's.
    @Test func mergeKeepsTheBetterOfEach() {
        let newer = PipesSave(puzzleCleared: 20, rushBest: 900, mode: "puzzle")
        let older = PipesSave(puzzleCleared: 85, rushBest: 400, mode: "rush")
        let merged = PipesSave.merge(newer: newer, older: older)
        #expect(merged == PipesSave(puzzleCleared: 85, rushBest: 900, mode: "puzzle"))
    }

    @Test func anUnknownModeFallsBackToThePuzzle() throws {
        let json = #"{"schema":1,"data":{"mode":"flood","puzzleCleared":33,"rushBest":-5}}"#
        let save = try SaveStore.read(Data(json.utf8), as: PipesSave.self).save
        #expect(save.mode == "puzzle")
        #expect(save.puzzleCleared == 33)
        #expect(save.rushBest == 0)
    }
}
