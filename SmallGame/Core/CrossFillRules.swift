import Foundation

/// Pure rules for the crossword-fill puzzles (Letter Cross, Idiom Cross):
/// entries cross on a grid, some cells come filled in, and a bank holds
/// exactly the missing characters plus a few decoys. Language-agnostic: an
/// entry is a run of `Character`s, a Latin letter and a Han character alike.
///
/// Level `n` is the same board for every player: built from its seed, then
/// proven to have exactly one fill before it's dealt.
enum CrossFillRules {
    struct Entry: Hashable {
        let text: [Character]
        /// Familiarity, 1 the most familiar. A level draws from tiers up to its
        /// spec's `maxTier`; the solver accepts every tier.
        let tier: Int
    }

    /// A grid position, row 0 at the top, so cells sort in reading order.
    struct Cell: Hashable, Comparable {
        let column: Int
        let row: Int

        static func < (lhs: Cell, rhs: Cell) -> Bool {
            (lhs.row, lhs.column) < (rhs.row, rhs.column)
        }
    }

    enum Axis: Hashable {
        case across
        case down

        var other: Axis { self == .across ? .down : .across }
    }

    /// One entry on the board.
    struct Slot: Hashable {
        let start: Cell
        let axis: Axis
        let answer: [Character]

        var cells: [Cell] {
            answer.indices.map { offset in
                axis == .across ? Cell(column: start.column + offset, row: start.row)
                    : Cell(column: start.column, row: start.row + offset)
            }
        }
    }

    struct Puzzle: Equatable {
        let columns: Int
        let rows: Int
        /// In reading order of their first cell, across before down.
        let slots: [Slot]
        let answers: [Cell: Character]
        let given: Set<Cell>
        /// The tiles to fill with: the missing characters plus decoys, shuffled.
        let bank: [Character]

        /// Every cell of the board, in reading order.
        var cells: [Cell] { answers.keys.sorted() }

        func slots(through cell: Cell) -> [Int] {
            slots.indices.filter { slots[$0].cells.contains(cell) }
        }
    }

    /// What a level asks of the generator; each game's tuning maps a level
    /// number to one.
    struct Spec {
        /// The games use the level number: the same seed is the same board.
        var seed: UInt64
        var entries: Int
        var lengths: ClosedRange<Int>
        var maxTier: Int
        /// Share of cells dealt filled in, before any uniqueness reveal.
        var givenFraction: Double
        /// Early levels fill in crossings first, so each given helps two entries.
        var givesCrossingsFirst: Bool
        var decoys: Int
        /// Columns and rows alike.
        var maxSide = 9
        /// What the bank shows at once; past it, more cells are given instead.
        var maxTiles = 32
        /// When set, entries of any other length are long ones — Idiom Cross's
        /// three-character idioms and sayings of up to nine beside its
        /// four-character idioms — and a board holds at most `maxLong`.
        var usualLength: Int?
        var maxLong = 1
        /// When set, no two entries on a board share more distinct
        /// characters: the dictionary's variant forms (同歸殊途 for 殊途同歸)
        /// would otherwise land beside the idiom they vary and give it away.
        var maxShared: Int?
        /// Pool entries the layout looks through per step for one that
        /// crosses the board. English words share letters so readily that a
        /// few hundred do; four-character idioms share a character so rarely
        /// that boards stop short unless the whole pool is searched.
        var scanLimit = 300
    }

    /// The entries a game plays with, coded for the generator and solver: each
    /// distinct character becomes a small integer, which compares far faster
    /// than a `Character` (a grapheme cluster) does in a debug build.
    struct Lexicon {
        let entries: [Entry]
        let characters: [Character]
        let codes: [Character: Int]
        let coded: [[Int]]
        /// Entry indices by length, in list order.
        let byLength: [Int: [Int]]
        private let index: [[Character]: Int]

        init(_ entries: [Entry]) {
            var codes: [Character: Int] = [:]
            var characters: [Character] = []
            var index: [[Character]: Int] = [:]
            var unique: [Entry] = []
            for entry in entries where index[entry.text] == nil {
                index[entry.text] = unique.count
                unique.append(entry)
                for character in entry.text where codes[character] == nil {
                    codes[character] = characters.count
                    characters.append(character)
                }
            }
            self.entries = unique
            self.characters = characters
            self.codes = codes
            self.index = index
            coded = unique.map { $0.text.map { codes[$0] ?? 0 } }
            var byLength: [Int: [Int]] = [:]
            for (number, entry) in unique.enumerated() {
                byLength[entry.text.count, default: []].append(number)
            }
            self.byLength = byLength
        }

        func entry(_ text: [Character]) -> Entry? {
            index[text].map { entries[$0] }
        }
    }

    // MARK: - Levels

    /// Layouts built per level; the one with the most crossings is dealt.
    static let layoutsPerLevel = 4

    /// Level `spec`'s puzzle: a layout, its givens and bank, then reveals until
    /// the solver finds only one fill.
    static func puzzle(_ spec: Spec, lexicon: Lexicon) -> Puzzle {
        var rng = SeededRandom(seed: spec.seed &* 0x9E37_79B9_7F4A_7C15)
        let pool = shuffled(lexicon.entries.indices.filter { number in
            let entry = lexicon.entries[number]
            return entry.tier <= spec.maxTier && spec.lengths.contains(entry.text.count)
        }, using: &rng)
        guard !pool.isEmpty else { preconditionFailure("no entries for the spec") }
        var best: Layout?
        for _ in 0..<layoutsPerLevel {
            let layout = Layout(pool: pool, spec: spec, lexicon: lexicon, rng: &rng)
            if best.map({ layout.isBetter(than: $0) }) ?? true {
                best = layout
            }
        }
        guard let best else { preconditionFailure("no layout") }
        var puzzle = deal(best.slots(lexicon), spec: spec, pool: pool, lexicon: lexicon, rng: &rng)
        while let cell = ambiguity(in: puzzle, lexicon: lexicon) {
            puzzle = reveal(cell, in: puzzle)
        }
        return puzzle
    }

    /// Givens and the bank. Every entry gets at least one given and keeps at
    /// least one blank; crossings go first on early levels. A bank that would
    /// overflow `maxTiles` is trimmed by giving more cells.
    private static func deal(_ slots: [Slot], spec: Spec, pool: [Int], lexicon: Lexicon,
                             rng: inout SeededRandom) -> Puzzle {
        var answers: [Cell: Character] = [:]
        var through: [Cell: [Int]] = [:]
        for (number, slot) in slots.enumerated() {
            for (cell, character) in zip(slot.cells, slot.answer) {
                answers[cell] = character
                through[cell, default: []].append(number)
            }
        }
        let cells = answers.keys.sorted()
        let crossings = cells.filter { through[$0]?.count == 2 }
        let order = spec.givesCrossingsFirst
            ? shuffled(crossings, using: &rng) + shuffled(cells.filter { through[$0]?.count == 1 }, using: &rng)
            : shuffled(cells, using: &rng)
        var blanks = slots.map(\.answer.count)
        var given: Set<Cell> = []
        func give(_ cell: Cell) {
            given.insert(cell)
            for number in through[cell] ?? [] {
                blanks[number] -= 1
            }
        }
        func canGive(_ cell: Cell) -> Bool {
            !given.contains(cell) && (through[cell] ?? []).allSatisfy { blanks[$0] > 1 }
        }
        for slot in slots where !slot.cells.contains(where: given.contains) {
            if let cell = order.first(where: { slot.cells.contains($0) && canGive($0) }) {
                give(cell)
            }
        }
        let target = max(Int((Double(cells.count) * spec.givenFraction).rounded()),
                         cells.count - (spec.maxTiles - spec.decoys))
        for cell in order where given.count < target && canGive(cell) {
            give(cell)
        }
        var bank = cells.filter { !given.contains($0) }.compactMap { answers[$0] }
        for _ in 0..<spec.decoys {
            let text = lexicon.entries[pool[Int(rng.next() % UInt64(pool.count))]].text
            bank.append(text[Int(rng.next() % UInt64(text.count))])
        }
        let columns = (cells.map(\.column).max() ?? 0) + 1
        let rows = (cells.map(\.row).max() ?? 0) + 1
        return Puzzle(columns: columns, rows: rows, slots: slots, answers: answers, given: given,
                      bank: shuffled(bank, using: &rng))
    }

    /// A blank cell where another fill disagrees with the answer, or nil when
    /// the answer is the only fill. Prefers a cell whose entries keep another
    /// blank, so no entry is dealt complete.
    private static func ambiguity(in puzzle: Puzzle, lexicon: Lexicon) -> Cell? {
        let fills = solutions(of: puzzle, in: lexicon, limit: 2)
        guard fills.count > 1, let other = fills.first(where: { $0 != puzzle.answers }) else { return nil }
        let differing = puzzle.cells.filter { other[$0] != puzzle.answers[$0] }
        let keepsBlank = differing.first { cell in
            puzzle.slots(through: cell).allSatisfy { number in
                puzzle.slots[number].cells.contains { $0 != cell && !puzzle.given.contains($0) }
            }
        }
        return keepsBlank ?? differing.first
    }

    /// `cell` filled in, its tile taken out of the bank.
    private static func reveal(_ cell: Cell, in puzzle: Puzzle) -> Puzzle {
        var bank = puzzle.bank
        if let character = puzzle.answers[cell], let tile = bank.firstIndex(of: character) {
            bank.remove(at: tile)
        }
        return Puzzle(columns: puzzle.columns, rows: puzzle.rows, slots: puzzle.slots, answers: puzzle.answers,
                      given: puzzle.given.union([cell]), bank: bank)
    }

    /// Fisher–Yates on our own RNG: the standard library's shuffle may change
    /// between Swift versions, and with it every level.
    static func shuffled<T>(_ items: [T], using rng: inout SeededRandom) -> [T] {
        var items = items
        for index in stride(from: items.count - 1, to: 0, by: -1) {
            items.swapAt(index, Int(rng.next() % UInt64(index + 1)))
        }
        return items
    }

    // MARK: - Checks

    /// Every horizontal and vertical run of two or more filled cells, as text:
    /// on a sound board these are exactly the slots' answers.
    static func runs(_ puzzle: Puzzle) -> [[Character]] {
        var runs: [[Character]] = []
        for axis in [Axis.across, .down] {
            let lines = axis == .across ? puzzle.rows : puzzle.columns
            let length = axis == .across ? puzzle.columns : puzzle.rows
            for line in 0..<lines {
                var run: [Character] = []
                for step in 0...length {
                    let cell = axis == .across ? Cell(column: step, row: line) : Cell(column: line, row: step)
                    if let character = puzzle.answers[cell] {
                        run.append(character)
                    } else {
                        if run.count >= 2 { runs.append(run) }
                        run = []
                    }
                }
            }
        }
        return runs
    }
}
