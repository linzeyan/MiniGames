import Testing
@testable import SmallGame

/// Boards and script readers shared by the Sweet Swap tests.
///
/// Boards are written the way they look on screen, top row first, one token
/// per sweet: r o y b p k are the six kinds (red, orange, yellow, blue,
/// purple, pink). A trailing `-` is a stripe that clears its row, `|` one
/// that clears its column, `*` a wrapped sweet; `@` is a color bomb.
/// Cells are (column, row) with row 0 at the bottom, as in the rules.
enum SweetsFixtures {
    typealias Rules = SweetsRules
    typealias Cell = SweetsRules.Cell
    typealias Placement = SweetsRules.Placement

    // MARK: - Boards

    /// Moving a red into row 2 fills r r _ r: four in a row.
    static let fourInARow = layout(
        "b p k r o y",
        "o y b p k r",
        "r r k r p o",
        "y b r o y b",
        "k o y b o p")

    /// Moving the bottom red up fills the corner of an L of reds.
    static let corner = layout(
        "p o y b o",
        "y r k p b",
        "k r b o y",
        "o y r r p",
        "b r o y k")
    static let cornerSwap = Rules.Swap(from: Cell(1, 0), to: Cell(1, 1))

    /// The yellow column clears, and the red above it falls into r r _ r.
    static let cascade = layout(
        "y b k o p",
        "p k o b y",
        "b o r p k",
        "k p b y b",
        "o b y k p",
        "r r y r o")
    static let cascadeSwap = Rules.Swap(from: Cell(3, 2), to: Cell(2, 2))

    /// A 7×7 board that can't line anything up — each row runs through the
    /// kinds, each column alternates two — with `pair` as the middle two
    /// sweets of row 3 (columns 3 and 4).
    static func middleRow(_ pair: String) -> Rules.Board {
        layout(
            "r o y b p k r",
            "b p k r o y b",
            "r o y b p k r",
            "b p k \(pair) y b",
            "r o y b p k r",
            "b p k r o y b",
            "r o y b p k r")
    }

    static func layout(_ lines: String...) -> Rules.Board {
        let rows = lines.map { $0.split(separator: " ").map(sweet) }
        let board = Rules.Board(columns: rows[0].count, rows: rows.count, sweets: rows.reversed().flatMap { $0 },
                                seed: 1)
        #expect(board.findMatches().isEmpty, "a test board must start without a line")
        return board
    }

    private static func sweet(_ token: Substring) -> Rules.Sweet {
        if token == "@" { return .bomb }
        guard let letter = token.first, let kind = Array("roybpk").firstIndex(of: letter) else {
            fatalError("unknown sweet \(token)")
        }
        switch token.dropFirst() {
        case "-": return .striped(kind, .row)
        case "|": return .striped(kind, .column)
        case "*": return .wrapped(kind)
        default: return .plain(kind)
        }
    }

    // MARK: - Reading scripts

    static func waves(_ steps: [Rules.Step]) -> [Rules.Wave] {
        steps.compactMap { step in
            if case .clear(let wave) = step { return wave }
            return nil
        }
    }

    static func created(_ steps: [Rules.Step]) -> [Placement] {
        steps.flatMap { step -> [Placement] in
            if case .create(let placements) = step { return placements }
            return []
        }
    }

    /// Specials created by cascade `cascade`'s matches.
    static func created(_ steps: [Rules.Step], cascade: Int) -> [Placement] {
        var current = 0
        var found: [Placement] = []
        for step in steps {
            switch step {
            case .clear(let wave): current = wave.cascade
            case .create(let placements) where current == cascade: found += placements
            default: break
            }
        }
        return found
    }

    static func contents(of board: Rules.Board) -> [Cell: Rules.Sweet] {
        Dictionary(uniqueKeysWithValues: board.cells.compactMap { cell in board[cell].map { (cell, $0) } })
    }

    static func counts(_ sweets: [Rules.Sweet]) -> [Rules.Sweet: Int] {
        Dictionary(sweets.map { ($0, 1) }, uniquingKeysWith: +)
    }

    /// Plays a script the way the scene does — only from what the steps
    /// say — checking each step finds the board as it expects: a sweet to
    /// clear or drop, an empty cell to create into or land on.
    static func replay(_ steps: [Rules.Step], from start: Rules.Board) -> [Cell: Rules.Sweet] {
        var shown = contents(of: start)
        for step in steps {
            switch step {
            case .swap(let swap):
                (shown[swap.from], shown[swap.to]) = (shown[swap.to], shown[swap.from])
            case .transform(let placements):
                for placement in placements {
                    #expect(shown[placement.cell]?.kind == placement.sweet.kind)
                    shown[placement.cell] = placement.sweet
                }
            case .clear(let wave):
                for cell in wave.cleared {
                    #expect(shown.removeValue(forKey: cell) != nil, "cleared an empty \(cell)")
                }
            case .create(let placements):
                for placement in placements {
                    #expect(shown[placement.cell] == nil, "created onto a sweet at \(placement.cell)")
                    shown[placement.cell] = placement.sweet
                }
            case .settle(let drops):
                settle(drops, on: &shown, rows: start.rows)
            case .shuffle(let placements):
                shown = Dictionary(uniqueKeysWithValues: placements.map { ($0.cell, $0.sweet) })
            }
        }
        return shown
    }

    private static func settle(_ drops: [Rules.Drop], on shown: inout [Cell: Rules.Sweet], rows: Int) {
        let falling = drops.map { drop in
            (drop, drop.from.row >= rows ? drop.sweet : shown.removeValue(forKey: drop.from))
        }
        for (drop, sweet) in falling {
            #expect(sweet == drop.sweet, "dropped the wrong sweet from \(drop.from)")
            #expect(shown[drop.to] == nil, "landed on a sweet at \(drop.to)")
            shown[drop.to] = sweet
        }
    }
}
