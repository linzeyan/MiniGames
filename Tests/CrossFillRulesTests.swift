import Foundation
import Testing
@testable import SmallGame

/// A game's word list and difficulty curve, for the engine tests to run
/// against: every engine test runs on each game's list.
enum CrossFillFixture: CaseIterable {
    case words
    case idioms

    var lexicon: CrossFillRules.Lexicon {
        switch self {
        case .words: WordsRules.lexicon
        case .idioms: IdiomsRules.lexicon
        }
    }

    func spec(level: Int) -> CrossFillRules.Spec {
        switch self {
        case .words: WordsRules.Tuning.spec(level: level)
        case .idioms: IdiomsRules.Tuning.spec(level: level)
        }
    }

    /// Loops a game's boards of six entries or more close, on average, at
    /// least: crossings beyond the one-fewer-than-entries any connected
    /// board has. English words share letters enough to close about one;
    /// four-character idioms almost never do, so their boards are trees.
    /// Smaller boards — the first hundred-odd levels — are too few words to
    /// close loops, so they would only dilute the average.
    var loopsPerBoard: Double {
        switch self {
        case .words: 1
        case .idioms: 0
        }
    }

    /// The first 200 levels, every tenth up the steps to 400, then samples
    /// further up.
    var levels: [Int] {
        Array(1...200) + Array(stride(from: 210, through: 400, by: 10)) + [500, 750, 1000, 2026]
    }

    /// Each level's puzzle and how long it took to build, made once per run:
    /// several tests look at the same boards.
    var generated: [(level: Int, puzzle: CrossFillRules.Puzzle, time: Duration)] {
        if let cached = Self.cache[self] { return cached }
        let lexicon = lexicon // loaded before the clock starts
        let clock = ContinuousClock()
        let boards = levels.map { level in
            let start = clock.now
            let puzzle = CrossFillRules.puzzle(spec(level: level), lexicon: lexicon)
            return (level, puzzle, clock.now - start)
        }
        Self.cache[self] = boards
        return boards
    }

    private static var cache: [CrossFillFixture: [(level: Int, puzzle: CrossFillRules.Puzzle, time: Duration)]] = [:]
}

struct CrossFillRulesTests {
    private typealias Rules = CrossFillRules
    private typealias Cell = CrossFillRules.Cell

    /// The core promise: the only runs of letters on a board are its entries,
    /// so the board never spells a word the player wasn't asked for, and every
    /// entry is from the list, within the level's lengths and tiers. Boards
    /// hang together, fit the screen's 9×9, and give each entry a start;
    /// they hold no more long entries than allowed, and no two entries close
    /// enough to be variants of one another.
    @Test(arguments: CrossFillFixture.allCases)
    func everyRunOnEveryBoardIsAListedEntry(fixture: CrossFillFixture) {
        for (level, puzzle, _) in fixture.generated {
            let spec = fixture.spec(level: level)
            let answers = puzzle.slots.map(\.answer)
            #expect(Rules.runs(puzzle).map { String($0) }.sorted() == answers.map { String($0) }.sorted(),
                    "level \(level)")
            #expect(Set(answers).count == answers.count, "level \(level) repeats an entry")
            for answer in answers {
                let tier = fixture.lexicon.entry(answer)?.tier ?? .max
                #expect(tier <= spec.maxTier, "level \(level): \(String(answer))")
                #expect(spec.lengths.contains(answer.count), "level \(level): \(String(answer))")
            }
            #expect(puzzle.slots.count <= spec.entries)
            #expect(puzzle.columns <= spec.maxSide && puzzle.rows <= spec.maxSide, "level \(level)")
            #expect(isConnected(puzzle), "level \(level)")
            for slot in puzzle.slots {
                #expect(slot.cells.contains(where: puzzle.given.contains), "level \(level): \(String(slot.answer))")
            }
            if let usual = spec.usualLength {
                #expect(answers.filter { $0.count != usual }.count <= spec.maxLong, "level \(level)")
            }
            if let maxShared = spec.maxShared {
                for (index, answer) in answers.enumerated() {
                    for other in answers[(index + 1)...] {
                        #expect(Set(answer).intersection(other).count <= maxShared,
                                "level \(level): \(String(answer)) \(String(other))")
                    }
                }
            }
        }
    }

    /// The bank is exactly the blanks' characters plus the level's decoys:
    /// nothing missing, nothing extra beyond the decoys, never past the
    /// tiles the bank can show.
    @Test(arguments: CrossFillFixture.allCases)
    func bankHoldsTheBlanksPlusDecoys(fixture: CrossFillFixture) {
        for (level, puzzle, _) in fixture.generated {
            let spec = fixture.spec(level: level)
            var bank = puzzle.bank
            for cell in puzzle.cells where !puzzle.given.contains(cell) {
                if let index = bank.firstIndex(of: puzzle.answers[cell] ?? " ") {
                    bank.remove(at: index)
                } else {
                    Issue.record("level \(level): no tile for \(cell)")
                }
            }
            #expect(bank.count == spec.decoys, "level \(level)")
            #expect(puzzle.bank.count <= spec.maxTiles, "level \(level)")
        }
    }

    /// Every level has one fill and one only — counting any listed entry of
    /// any tier — so a stuck player can always reason it out, and the answer
    /// the game checks against is the only one there is.
    @Test(arguments: CrossFillFixture.allCases)
    func everyLevelHasExactlyOneFill(fixture: CrossFillFixture) {
        for (level, puzzle, _) in fixture.generated {
            let fills = Rules.solutions(of: puzzle, in: fixture.lexicon, limit: 2)
            #expect(fills == [puzzle.answers], "level \(level)")
        }
    }

    /// Boards reach the level's entry count and cross as much as the list
    /// allows: a sparse board plays like separate words.
    @Test(arguments: CrossFillFixture.allCases)
    func boardsFillUpAndCross(fixture: CrossFillFixture) {
        let boards = fixture.generated
        let full = boards.filter { $0.puzzle.slots.count == fixture.spec(level: $0.level).entries }
        #expect(Double(full.count) >= 0.95 * Double(boards.count))
        let big = boards.filter { $0.puzzle.slots.count >= 6 }
        let loops = big.map { board in
            let crossings = board.puzzle.slots.reduce(0) { $0 + $1.answer.count } - board.puzzle.answers.count
            return crossings - (board.puzzle.slots.count - 1)
        }
        #expect(big.count >= 30)
        #expect(Double(loops.reduce(0, +)) >= fixture.loopsPerBoard * Double(big.count))
    }

    /// A level is built while the scene loads; the slowest must not stall it,
    /// even unoptimized.
    @Test(arguments: CrossFillFixture.allCases)
    func everyLevelBuildsQuickly(fixture: CrossFillFixture) {
        let slowest = fixture.generated.max { $0.time < $1.time }
        #expect((slowest?.time ?? .zero) < .milliseconds(100), "level \(slowest?.level ?? 0)")
    }

    /// The same level is the same board on every device and every replay.
    @Test(arguments: CrossFillFixture.allCases)
    func levelsAreFixedByTheirNumber(fixture: CrossFillFixture) {
        let seven = Rules.puzzle(fixture.spec(level: 7), lexicon: fixture.lexicon)
        #expect(seven == fixture.generated.first { $0.level == 7 }?.puzzle)
        #expect(seven != Rules.puzzle(fixture.spec(level: 8), lexicon: fixture.lexicon))
    }

    /// Played the way the demo plays it — one deliberate mistake, fixed —
    /// every sampled level clears, so the session never strands a player.
    @Test(arguments: CrossFillFixture.allCases)
    func everySampledLevelCanBePlayedToTheEnd(fixture: CrossFillFixture) {
        for (level, puzzle, _) in fixture.generated where level % 25 == 1 || level > 200 {
            var session = Rules.Session(puzzle: puzzle)
            var mistakes = 0
            for _ in 0..<(puzzle.answers.count * 4) {
                guard let action = session.demoAction() else { break }
                var move: Rules.Move?
                switch action {
                case .tap(let cell): _ = session.tap(cell)
                case .place(let tile): move = session.place(tile)
                case .hint: move = session.hint()
                }
                mistakes += move?.judged.filter { !$0.isCorrect }.count ?? 0
            }
            #expect(session.isCleared, "level \(level)")
            #expect(mistakes <= 2, "level \(level)") // one wrong tile can fill two crossing entries
        }
    }

    /// The solver counts every way to fill from the bank, not just the
    /// intended one: two listed words fit, so the board is ambiguous. A listed
    /// word the bank can't spell (CAN, no N) doesn't count.
    @Test func solverFindsEveryFill() {
        let lexicon = Rules.Lexicon(["CAT", "BAT", "CAN"].map { Rules.Entry(text: Array($0), tier: 1) })
        let slot = Rules.Slot(start: Cell(column: 0, row: 0), axis: .across, answer: Array("CAT"))
        let answers = Dictionary(uniqueKeysWithValues: zip(slot.cells, slot.answer))
        let given: Set<Cell> = [Cell(column: 1, row: 0)]
        let ambiguous = Rules.Puzzle(columns: 3, rows: 1, slots: [slot], answers: answers, given: given,
                                     bank: ["C", "T", "B"])
        #expect(Rules.solutions(of: ambiguous, in: lexicon, limit: 5).count == 2)
        let unique = Rules.Puzzle(columns: 3, rows: 1, slots: [slot], answers: answers, given: given,
                                  bank: ["C", "T"])
        #expect(Rules.solutions(of: unique, in: lexicon, limit: 5) == [answers])
    }

    private func isConnected(_ puzzle: Rules.Puzzle) -> Bool {
        guard let first = puzzle.cells.first else { return true }
        var seen: Set<Cell> = [first]
        var queue = [first]
        while let cell = queue.popLast() {
            for next in [Cell(column: cell.column + 1, row: cell.row), Cell(column: cell.column - 1, row: cell.row),
                         Cell(column: cell.column, row: cell.row + 1), Cell(column: cell.column, row: cell.row - 1)]
            where puzzle.answers[next] != nil && seen.insert(next).inserted {
                queue.append(next)
            }
        }
        return seen.count == puzzle.answers.count
    }
}
