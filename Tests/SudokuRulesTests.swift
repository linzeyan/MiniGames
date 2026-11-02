import Foundation
import Testing
@testable import SmallGame

struct SudokuRulesTests {
    private typealias Rules = SudokuRules
    private typealias Session = SudokuRules.Session

    /// Levels 1–400 cover the whole curve, every tier and every step; the
    /// samples guard the endless flat part past it. Generated once and
    /// timed, since every generator test reads them.
    private static let checkedLevels = Array(1...400) + [500, 1000, 2026]
    private static let generated: [(level: Int, result: SudokuRules.Generated, milliseconds: Double)] =
        checkedLevels.map { level in
            let clock = ContinuousClock()
            let start = clock.now
            let result = Rules.generate(level: level)
            let elapsed = (clock.now - start).components
            return (level, result, (Double(elapsed.seconds) + Double(elapsed.attoseconds) * 1e-18) * 1000)
        }

    private static let fixtures = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "SaveFixtures")

    private func grid(_ text: String) -> [Int] { text.compactMap { $0.wholeNumberValue } }

    // MARK: - Generator

    /// Every level is a fair sudoku: its clues agree with a valid complete
    /// grid, clash nowhere, and allow that one solution only.
    @Test func everyLevelIsAUniquePuzzle() {
        for (level, result, _) in Self.generated {
            let puzzle = result.puzzle
            #expect(Rules.isValidSolution(puzzle.solution), "level \(level)")
            #expect((0..<81).allSatisfy { puzzle.givens[$0] == 0 || puzzle.givens[$0] == puzzle.solution[$0] },
                    "level \(level)")
            #expect(Rules.conflicts(in: puzzle.givens).isEmpty, "level \(level)")
            #expect(Rules.countSolutions(puzzle.givens) == 1, "level \(level)")
        }
    }

    /// The curve as a player meets it: levels 1–249 fall to singles alone;
    /// 250–324 can't, but locked candidates finish them; from 325 they need
    /// pairs or triples, and never anything harder. Clue counts stay in
    /// each tier's range.
    @Test func eachLevelNeedsItsTiersTechnique() {
        for (level, result, _) in Self.generated {
            let tier = Rules.tier(level: level)
            let givens = result.puzzle.givens
            #expect(tier.clues.contains(givens.filter { $0 != 0 }.count), "level \(level)")
            #expect(Rules.grade(givens, cap: tier.technique) == tier.technique, "level \(level)")
            if tier.technique > 1 {
                #expect(Rules.grade(givens, cap: tier.technique - 1) == nil, "level \(level)")
            }
        }
        #expect(Rules.tier(level: 1).technique == 1 && Rules.tier(level: 249).technique == 1)
        #expect(Rules.tier(level: 250).technique == 2 && Rules.tier(level: 324).technique == 2)
        #expect(Rules.tier(level: 325).technique == 3)
        #expect(Rules.tier(level: 400) == Rules.tier(level: 5000))
    }

    /// Levels 1–40 are for anyone: singles alone finish them and more than
    /// half the grid is printed — more clues than the old first level gave.
    /// Through 200 only the clues thin, a clue at a time; past it the grid
    /// changes on the curve's 25-level steps only.
    @Test func firstFortyLevelsAreSinglesWithMostOfTheGridGiven() {
        for (level, result, _) in Self.generated where level <= DifficultyCurve.easyUntil {
            #expect(Rules.tier(level: level).technique == 1, "level \(level)")
            #expect(result.technique == 1, "level \(level)")
            #expect(result.puzzle.givens.filter { $0 != 0 }.count >= 42, "level \(level)")
        }
        for level in 2...DifficultyCurve.rampUntil {
            let tier = Rules.tier(level: level)
            let before = Rules.tier(level: level - 1)
            #expect(tier.technique == 1, "level \(level)")
            #expect((0...1).contains(before.clues.lowerBound - tier.clues.lowerBound), "level \(level)")
        }
        for level in (DifficultyCurve.rampUntil + 1)...600 where (level - DifficultyCurve.rampUntil) % 25 != 0 {
            #expect(Rules.tier(level: level) == Rules.tier(level: level - 1), "level \(level)")
        }
        #expect(Rules.tier(level: 225).clues.upperBound < Rules.tier(level: 224).clues.upperBound)
    }

    /// The closest-draw fallback is a safety net, not a way levels get made.
    @Test func noEarlyLevelFallsBackToTheClosestDraw() {
        let fallbacks = Self.generated.filter { $0.level <= 400 && $0.result.isFallback }.map(\.level)
        #expect(fallbacks.isEmpty, "fell back: \(fallbacks)")
    }

    /// A level is generated as it opens, on the main thread: the slowest one
    /// must still open without a visible stall, even in a Debug build.
    @Test func slowestLevelGeneratesInUnder300Milliseconds() {
        let slowest = Self.generated.max { $0.milliseconds < $1.milliseconds }
        // Logged on a pass too, so the margin under the budget is on record.
        print("sudoku generator: slowest level \(slowest?.level ?? 0), \(slowest?.milliseconds ?? 0) ms")
        #expect((slowest?.milliseconds ?? 0) < 300, "level \(slowest?.level ?? 0): \(slowest?.milliseconds ?? 0) ms")
    }

    /// Level n is the same grid on every device, and a generator change
    /// that moves the first levels under players' feet fails here.
    @Test func firstLevelsArePinned() {
        let pinned = [
            "305902087000608000840100950504290738008704005900083461273816509601429800089000026",
            "795412800430009217000873950570198340009060178100730605000027036000300000023541089",
            "940720500560400700032901006017090485093510670820670910050000204000069050289140007"
        ]
        for (index, text) in pinned.enumerated() {
            #expect(Rules.puzzle(level: index + 1).givens == grid(text), "level \(index + 1)")
        }
    }

    /// The logic solver only makes forced moves: wherever it finishes, it
    /// lands on the generator's solution.
    @Test func logicSolverReachesTheSolution() {
        for (level, result, _) in Self.generated where level % 10 == 1 {
            let solved = Rules.LogicSolver.run(result.puzzle.givens, cap: Rules.maxTechnique, record: true)
            #expect(solved.values == result.puzzle.solution, "level \(level)")
            #expect(solved.order.count == result.puzzle.givens.filter { $0 == 0 }.count, "level \(level)")
        }
    }

    /// The grader stops at its cap: a level that needs locked candidates
    /// stalls under singles alone. A grid with two solutions never grades —
    /// with every 1 and 2 cleared, the two digits can always trade places.
    @Test func gradingStopsAtTheCapAndRefusesAmbiguousGrids() {
        let lockedCandidates = Rules.puzzle(level: 250).givens
        #expect(Rules.grade(lockedCandidates, cap: 1) == nil)
        #expect(Rules.grade(lockedCandidates, cap: 2) == 2)
        #expect(Rules.grade(lockedCandidates) == 2)
        let ambiguous = Rules.puzzle(level: 1).solution.map { $0 <= 2 ? 0 : $0 }
        #expect(Rules.countSolutions(ambiguous) == 2)
        #expect(Rules.grade(ambiguous) == nil)
        #expect(Rules.grade(Array(repeating: 0, count: 81)) == nil)
    }

    // MARK: - Session

    private func freshSession(level: Int = 1) -> Session {
        Session(level: level, puzzle: Rules.puzzle(level: level))
    }

    /// A clash marks both cells — the digit just written and the one it
    /// repeats — and clearing it clears the red. Judged by the rules alone,
    /// so a wrong digit that clashes with nothing shows nothing.
    @Test func conflictsMarkBothCellsAndClearWithTheClash() {
        var session = freshSession()
        let blank = (0..<81).first { session.givens[$0] == 0 } ?? 0
        let row = Rules.row(blank)
        let clue = (0..<9).map { row * 9 + $0 }.first { session.givens[$0] != 0 } ?? 0
        session.enter(session.givens[clue], at: blank)
        #expect(session.conflicts == [blank, clue])
        session.erase(at: blank)
        #expect(session.conflicts.isEmpty)
        session.undo()
        #expect(session.conflicts == [blank, clue])
        session.undo()
        #expect(session.conflicts.isEmpty)
    }

    /// Writing a digit pencils it out of every note in its row, column and
    /// box, and only there; the cell's own notes go too.
    @Test func enteringClearsThatNoteFromPeers() {
        var session = freshSession()
        let blanks = (0..<81).filter { session.givens[$0] == 0 }
        let target = blanks[0]
        let peer = blanks.first { Rules.peers[target].contains($0) } ?? 0
        let stranger = blanks.first { $0 != target && !Rules.peers[target].contains($0) } ?? 0
        let digit = session.solution[target]
        for cell in [target, peer, stranger] {
            session.toggleNote(digit, at: cell)
        }
        session.toggleNote(digit == 9 ? 1 : digit + 1, at: peer)
        session.enter(digit, at: target)
        #expect(session.notes[target] == 0)
        #expect(session.notes[peer] == Rules.bit(digit == 9 ? 1 : digit + 1))
        #expect(session.notes[stranger] == Rules.bit(digit))
    }

    /// One undo takes back a whole step: the digit and every note it
    /// cleared. Notes are steps of their own.
    @Test func undoRestoresTheNotesAStepCleared() {
        var session = freshSession()
        let blanks = (0..<81).filter { session.givens[$0] == 0 }
        let target = blanks[0]
        let peer = blanks.first { Rules.peers[target].contains($0) } ?? 0
        let digit = session.solution[target]
        session.toggleNote(digit, at: peer)
        session.toggleNote(digit, at: target)
        let noted = session
        session.enter(digit, at: target)
        #expect(session.notes[peer] == 0)
        #expect(session.undo() == target)
        #expect(session == noted)
        session.undo()
        session.undo()
        #expect(session == freshSession())
        #expect(!session.canUndo)
    }

    /// Clues can't be overwritten, erased or noted, and a move that changes
    /// nothing leaves nothing to undo.
    @Test func cluesAndNoOpsAreRefused() {
        var session = freshSession()
        let clue = (0..<81).first { session.givens[$0] != 0 } ?? 0
        let blank = (0..<81).first { session.givens[$0] == 0 } ?? 0
        let refused = [session.enter(1, at: clue), session.erase(at: clue), session.toggleNote(1, at: clue),
                       session.erase(at: blank)]
        #expect(refused == [false, false, false, false])
        let wrote = session.enter(5, at: blank)
        let again = [session.enter(5, at: blank), session.toggleNote(3, at: blank)]
        #expect(wrote)
        #expect(again == [false, false])
        #expect(session.history.count == 1)
    }

    /// A hint writes the right digit: into the selected square when it's
    /// blank or wrong, otherwise into the first square that is. Hinting
    /// every square solves the level.
    @Test func hintsFillTheAnswer() {
        var session = freshSession()
        let blanks = (0..<81).filter { session.givens[$0] == 0 }
        let wrong = session.solution[blanks[3]] == 9 ? 1 : session.solution[blanks[3]] + 1
        session.enter(wrong, at: blanks[3])
        #expect(session.hintCell(preferring: blanks[3]) == blanks[3])
        session.hint(at: blanks[3])
        #expect(session.digit(at: blanks[3]) == session.solution[blanks[3]])
        #expect(session.hintCell(preferring: blanks[3]) == blanks[0])
        #expect(session.hintCell(preferring: nil) == blanks[0])
        while let cell = session.hintCell(preferring: nil) {
            session.hint(at: cell)
        }
        #expect(session.isSolved)
        #expect(session.conflicts.isEmpty)
    }

    /// A key goes pale once its digit shows nine times, wrong ones included.
    @Test func digitCountsIncludeEveryCopy() {
        var session = freshSession()
        let solved = session.solution
        for cell in 0..<81 where session.givens[cell] == 0 {
            session.enter(solved[cell], at: cell)
        }
        #expect((1...9).allSatisfy { session.count(of: $0) == 9 })
    }

    // MARK: - Saving

    /// A level left half done comes back exactly as it was: digits, notes
    /// and the whole undo history, through the real save path.
    @Test func sessionSurvivesTheSaveStore() {
        let suite = #function
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let store = SaveStore(defaults: defaults, cloud: nil)
        var session = freshSession(level: 130)
        let blanks = (0..<81).filter { session.givens[$0] == 0 }
        session.toggleNote(4, at: blanks[0])
        session.toggleNote(7, at: blanks[0])
        session.enter(session.solution[blanks[1]], at: blanks[1])
        session.enter(9, at: blanks[2])
        store.save(SudokuSave(session: session), for: .sudoku)
        let loaded = store.load(SudokuSave.self, for: .sudoku).session
        #expect(loaded == session)
        #expect(loaded?.isWellFormed == true)
        var undone = loaded
        undone?.undo()
        #expect(undone?.digit(at: blanks[2]) == 0)
        store.clear(for: .sudoku)
        #expect(store.load(SudokuSave.self, for: .sudoku).session == nil)
    }

    /// Even an exhaustive game — every blank given all nine notes, then
    /// filled, then emptied and filled again — fits iCloud's per-save budget.
    @Test func aLongGameStaysUnder64KB() throws {
        var session = freshSession(level: 150)
        let blanks = (0..<81).filter { session.givens[$0] == 0 }
        for cell in blanks {
            for digit in 1...9 { session.toggleNote(digit, at: cell) }
        }
        for _ in 0..<2 {
            for cell in blanks { session.enter(session.solution[cell], at: cell) }
            for cell in blanks { session.erase(at: cell) }
        }
        let data = try JSONEncoder().encode(SudokuSave(session: session))
        #expect(data.count < 64 * 1024, "\(data.count) bytes for \(session.history.count) steps")
    }

    /// A save that's been tampered with or cut short isn't played: indexing
    /// it would crash the game on every launch.
    @Test func malformedSessionsAreRejected() throws {
        var json = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(freshSession())) as? [String: Any])
        json["entries"] = [1, 2, 3]
        let data = try JSONSerialization.data(withJSONObject: json)
        let session = try JSONDecoder().decode(Session.self, from: data)
        #expect(!session.isWellFormed)
        #expect(freshSession().isWellFormed)
    }

    /// The shipped schema-1 save, written by the app mid-level: it still
    /// loads with its level, its digits, its notes and its undo history.
    @Test func schema1FixtureKeepsItsBoard() throws {
        let raw = try Data(contentsOf: Self.fixtures.appending(path: "sudoku/schema-1.json"))
        let session = try #require(SaveStore.read(raw, as: SudokuSave.self).save.session)
        #expect(session.isWellFormed)
        #expect(session.level == SudokuFixture.level)
        for (cell, digit) in SudokuFixture.digits {
            #expect(session.digit(at: cell) == digit, "cell \(cell)")
        }
        for (cell, notes) in SudokuFixture.notes {
            #expect(session.notes[cell] == notes, "cell \(cell)")
        }
        #expect(session.history.count == SudokuFixture.steps)
    }
}

/// Key values of `SaveFixtures/sudoku/schema-1.json`, a level-140 save the
/// demo wrote on the simulator mid-level (its clashing 2 still in cell 0).
/// Never edited, like the fixture.
private enum SudokuFixture {
    static let level = 140
    /// Cell 1 and 2 are clues; 0, 4 and 73 were written in.
    static let digits: [Int: Int] = [0: 2, 1: 2, 2: 4, 4: 6, 73: 1, 80: 6]
    /// Bit d − 1 per digit: {2, 8}, {2, 3}, {2, 5, 8}.
    static let notes: [Int: Int] = [57: 130, 65: 6, 66: 146]
    static let steps = 22
}
