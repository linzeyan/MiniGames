import Testing
@testable import SmallGame

struct CrossFillSessionTests {
    private typealias Rules = CrossFillRules
    private typealias Cell = CrossFillRules.Cell

    /// COT down the middle column, DOG across the middle row, crossing at O:
    ///
    ///     . C .
    ///     D O G
    ///     . T .
    ///
    /// C and D are given. Tiles: 0 T, 1 O, 2 G, plus any `extra` (decoys).
    private static func crossing(extra: [Character] = ["X"]) -> Rules.Puzzle {
        let cot = Rules.Slot(start: Cell(column: 1, row: 0), axis: .down, answer: Array("COT"))
        let dog = Rules.Slot(start: Cell(column: 0, row: 1), axis: .across, answer: Array("DOG"))
        var answers: [Cell: Character] = [:]
        for slot in [cot, dog] {
            for (cell, character) in zip(slot.cells, slot.answer) {
                answers[cell] = character
            }
        }
        return Rules.Puzzle(columns: 3, rows: 3, slots: [cot, dog], answers: answers,
                            given: [Cell(column: 1, row: 0), Cell(column: 0, row: 1)], bank: ["T", "O", "G"] + extra)
    }

    private static let middle = Cell(column: 1, row: 1)
    private static let bottom = Cell(column: 1, row: 2)
    private static let right = Cell(column: 2, row: 1)
    private static let cot = 0
    private static let dog = 1

    /// The game opens on the first blank; each tile moves the cursor along its
    /// word, and a finished word hands over to the next one with a blank.
    @Test func placingMovesTheCursorAlongThenOn() {
        var session = Rules.Session(puzzle: Self.crossing())
        #expect(session.cursor == Self.middle && session.axis == .down)
        _ = session.place(1)
        #expect(session.cursor == Self.bottom)
        let finished = session.place(0)
        #expect(finished?.judged == [Rules.Judgement(slot: Self.cot, isCorrect: true)])
        #expect(session.cursor == Self.right && session.axis == .across)
    }

    /// A placed tile can be taken back until its word locks: the tap returns
    /// it to the bank and leaves its cell selected for another try.
    @Test func tappingAPlacedTileSendsItBack() {
        var session = Rules.Session(puzzle: Self.crossing())
        _ = session.place(3)
        #expect(session.tap(Self.middle) == .returned(tile: 3))
        #expect(session.tileCells[3] == nil && session.character(at: Self.middle) == nil)
        #expect(session.cursor == Self.middle)
    }

    /// Tapping the selected crossing again turns the cursor to the other word,
    /// as crossword apps do.
    @Test func secondTapOnACrossingTurnsTheCursor() {
        var session = Rules.Session(puzzle: Self.crossing())
        #expect(session.tap(Self.middle) == .selected)
        #expect(session.axis == .across)
        _ = session.place(1)
        #expect(session.cursor == Self.right)
    }

    /// A crossing locks as soon as either of its words is right, even with the
    /// other unfinished; a wrong word doesn't lock, keeps its letters for the
    /// player to fix, and can be fixed tile by tile.
    @Test func rightLocksWrongKeepsItsLetters() {
        var session = Rules.Session(puzzle: Self.crossing())
        _ = session.tap(Self.middle)
        _ = session.place(1)
        let dog = session.place(2)
        #expect(dog?.judged == [Rules.Judgement(slot: Self.dog, isCorrect: true)])
        #expect(session.isLocked(Self.middle))
        #expect(session.tap(Self.middle) == .locked(slot: Self.dog))
        #expect(session.cursor == Self.bottom)
        let cot = session.place(3)
        #expect(cot?.judged == [Rules.Judgement(slot: Self.cot, isCorrect: false)])
        #expect(session.isWrong(Self.cot) && !session.locked.contains(Self.cot))
        #expect(session.character(at: Self.bottom) == "X")
        #expect(session.tap(Self.bottom) == .returned(tile: 3))
        _ = session.place(0)
        #expect(session.isCleared)
    }

    /// A hint puts the right tile in the selected blank, taken from the bank,
    /// and stays put; once no blank is left it fixes a wrong cell instead.
    @Test func hintFillsTheSelectedBlankThenFixesMistakes() {
        var session = Rules.Session(puzzle: Self.crossing())
        _ = session.place(3)
        let first = session.hint()
        #expect(first?.cell == Self.bottom && first?.tile == 0)
        #expect(session.tileCells[0] == Self.bottom)
        #expect(session.tap(Self.bottom) == .selected)
        #expect(session.character(at: Self.bottom) == "T")
        _ = session.hint()
        #expect(session.cursor == nil)
        let fix = session.hint()
        #expect(fix?.returned == [3] && fix?.cell == Self.middle && fix?.tile == 1)
        #expect(session.isCleared)
    }

    /// With no spare copy in the bank, a hint takes the tile back from the
    /// cell where it was put by mistake.
    @Test func hintTakesItsTileFromAWrongCell() {
        var session = Rules.Session(puzzle: Self.crossing(extra: []))
        _ = session.tap(Self.bottom)
        _ = session.place(1)
        #expect(session.cursor == Self.middle)
        let hint = session.hint()
        #expect(hint?.returned == [1] && hint?.tile == 1 && hint?.cell == Self.middle)
        #expect(session.character(at: Self.bottom) == nil)
    }

    /// Entries the generator had to deal complete start out locked.
    @Test func aFullyGivenEntryStartsLocked() {
        let puzzle = Self.crossing()
        let full = Rules.Puzzle(columns: 3, rows: 3, slots: puzzle.slots, answers: puzzle.answers,
                                given: puzzle.given.union([Self.middle, Self.right]), bank: ["T"])
        let session = Rules.Session(puzzle: full)
        #expect(session.locked == [Self.dog])
        #expect(session.cursor == Self.bottom)
    }
}
