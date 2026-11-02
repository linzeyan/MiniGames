import Testing
@testable import SmallGame

/// Boards and script readers shared by the Typhoon Escape tests.
///
/// Boards are written the way they look on screen, top row first, one token
/// per tile: s u c n r are the five kinds (slipper, umbrella, candle,
/// noodles, radio), `@` is a pump. A trailing `-` makes a flashlight that
/// lights its row, `|` one that lights its column, `*` a sandbag; `^` sticks
/// stairs on the tile, `+` a bucket. Cells are (column, row), row 0 at the
/// bottom, as in the rules.
enum FloodFixtures {
    typealias Rules = FloodRules
    typealias Step = FloodRules.Step
    typealias Wave = FloodRules.Wave
    typealias Placement = FloodRules.Placement

    // MARK: - Boards

    /// Moving a slipper up into row 2 fills s s _ s: four in a row.
    static let fourInARow = layout(
        "n r c u n r",
        "u c n r u c",
        "s s u s r n",
        "c n s c u r",
        "r u c n c u")

    static func layout(_ rows: String...) -> Rules.Board {
        let tokens = rows.reversed().map { $0.split(separator: " ").map(tile) }
        let columns = tokens[0].count
        precondition(tokens.allSatisfy { $0.count == columns }, "ragged layout")
        return Rules.Board(columns: columns, rows: tokens.count, tiles: tokens.flatMap { $0 }, seed: 7)
    }

    static func tile(_ token: Substring) -> Rules.Tile {
        let kinds: [Character] = ["s", "u", "c", "n", "r"]
        let mark: Rules.Mark? = token.contains("^") ? .stairs : token.contains("+") ? .bucket : nil
        guard let first = token.first, let kind = kinds.firstIndex(of: first) else {
            return Rules.Tile(kind: nil, special: .pump, mark: mark)
        }
        let special: Rules.Special? = token.contains("-") ? .flashlight(.row)
            : token.contains("|") ? .flashlight(.column) : token.contains("*") ? .sandbag : nil
        return Rules.Tile(kind: kind, special: special, mark: mark)
    }

    static func waves(_ steps: [Step]) -> [Wave] {
        steps.compactMap { if case .clear(let wave) = $0 { wave } else { nil } }
    }

    static func tallies(_ steps: [Step]) -> [Rules.Tally] {
        steps.compactMap { if case .collect(let tally) = $0 { tally } else { nil } }
    }

    /// Specials earned on the move itself.
    static func created(_ steps: [Step]) -> [Placement] {
        steps.compactMap { if case .create(let placements) = $0 { placements } else { nil } }.first ?? []
    }

    static func order(_ lhs: Rules.Tile, _ rhs: Rules.Tile) -> Bool {
        "\(lhs)" < "\(rhs)"
    }
}
