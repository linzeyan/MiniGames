import Foundation

// An extension of the nested Board doesn't see SweetsRules' other types
// unqualified, the way the Board declared inside SweetsRules does.
private typealias Axis = SweetsRules.Axis
private typealias Blast = SweetsRules.Blast
private typealias Cell = SweetsRules.Cell
private typealias Drop = SweetsRules.Drop
private typealias Effect = SweetsRules.Effect
private typealias Match = SweetsRules.Match
private typealias Placement = SweetsRules.Placement
private typealias Step = SweetsRules.Step
private typealias Swap = SweetsRules.Swap
private typealias Sweet = SweetsRules.Sweet
private typealias Wave = SweetsRules.Wave

extension SweetsRules.Board {
    /// Plays `swap` through to a settled board and returns the script of
    /// everything that happened, or nil — board untouched — when the swap
    /// isn't allowed.
    ///
    /// The script runs: the swap; a combo's blasts if two specials (or a
    /// color bomb) met; then per cascade the matches, each wave of specials
    /// they set off, the specials earned, and the fall with refills — until
    /// nothing lines up. A board left without a move is shuffled last.
    mutating func resolve(_ swap: SweetsRules.Swap) -> [SweetsRules.Step]? {
        guard isValid(swap) else { return nil }
        exchange(swap)
        var steps: [Step] = [.swap(swap)]
        var cascade = 1
        if let opening = combo(swap) {
            steps += opening
            steps.append(settle())
            cascade += 1
        }
        var matches = findMatches()
        while !matches.isEmpty {
            steps += clear(matches, cascade: cascade, swap: cascade == 1 ? swap : nil)
            steps.append(settle())
            cascade += 1
            matches = findMatches()
        }
        if validSwaps().isEmpty {
            steps.append(.shuffle(shuffle()))
        }
        return steps
    }

    /// The cells `blast` clears.
    func area(of blast: SweetsRules.Blast) -> Set<SweetsRules.Cell> {
        let origin = blast.origin
        return Set(cells.filter { cell in
            let dc = abs(cell.column - origin.column)
            let dr = abs(cell.row - origin.row)
            switch blast.effect {
            case .line(.row): return dr == 0
            case .line(.column): return dc == 0
            case .cross(let width): return dr <= width / 2 || dc <= width / 2
            case .square(let radius): return max(dc, dr) <= radius
            case .color(let kind): return cell == origin || self[cell]?.kind == kind
            case .everything: return true
            }
        })
    }

    // MARK: - Combos

    /// A swap that sets specials off without lining anything up: a color
    /// bomb with anything, or two specials together, centered where the
    /// moved sweet landed. Nil for an ordinary swap.
    private mutating func combo(_ swap: Swap) -> [Step]? {
        guard let moved = self[swap.to], let other = self[swap.from] else { return nil }
        let both: Set<Cell> = [swap.from, swap.to]
        switch (moved, other) {
        case (.bomb, .bomb):
            return chain(Blast(origin: swap.to, effect: .everything), spent: both)
        case (.bomb, _):
            return colorBomb(at: swap.to, partner: other)
        case (_, .bomb):
            return colorBomb(at: swap.from, partner: moved)
        case (.striped, .striped):
            return chain(Blast(origin: swap.to, effect: .cross(width: 1)), spent: both)
        case (.striped, .wrapped), (.wrapped, .striped):
            return chain(Blast(origin: swap.to, effect: .cross(width: 3)), spent: both)
        case (.wrapped, .wrapped):
            return chain(Blast(origin: swap.to, effect: .square(radius: 2)), spent: both)
        default:
            return nil
        }
    }

    /// The bomb takes its partner's kind. Swapped with a stripe or a wrapped
    /// sweet, every sweet of that kind turns into one first, so the bomb's
    /// clear sets them all off.
    private mutating func colorBomb(at origin: Cell, partner: Sweet) -> [Step] {
        guard let kind = partner.kind else { return [] }
        let turned: [Placement] = cells.compactMap { cell in
            guard let sweet = self[cell], sweet.kind == kind else { return nil }
            switch (partner, sweet) {
            case (.striped, .striped), (.wrapped, .wrapped), (.plain, _): return nil
            case (.striped, _):
                // Alternating directions criss-cross the board instead of
                // clearing the same few rows over and over.
                let axis: Axis = (cell.column + cell.row) % 2 == 0 ? .row : .column
                return Placement(cell: cell, sweet: .striped(kind, axis))
            default: return Placement(cell: cell, sweet: .wrapped(kind))
            }
        }
        for placement in turned {
            self[placement.cell] = placement.sweet
        }
        let opening: [Step] = turned.isEmpty ? [] : [.transform(turned)]
        return opening + chain(Blast(origin: origin, effect: .color(kind)), spent: [origin])
    }

    // MARK: - Clearing

    /// Clears a cascade's matches and whatever they set off, then sets each
    /// earned special on its match.
    private mutating func clear(_ matches: [Match], cascade: Int, swap: Swap?) -> [Step] {
        let matched = matches.reduce(into: Set<Cell>()) { $0.formUnion($1.cells) }
        var steps = chain(Wave(cascade: cascade, blasts: [], cleared: matched), spent: [])
        let created = matches.compactMap { match in
            match.reward.map { Placement(cell: spot(for: match, swap: swap), sweet: $0) }
        }
        for placement in created {
            self[placement.cell] = placement.sweet
        }
        if !created.isEmpty {
            steps.append(.create(created))
        }
        return steps
    }

    /// Where a match's special appears: on the swapped sweet that made it,
    /// the one the player moved first; in a cascade, on its lowest, then
    /// leftmost cell.
    private func spot(for match: Match, swap: Swap?) -> Cell {
        if let swap {
            if match.cells.contains(swap.to) { return swap.to }
            if match.cells.contains(swap.from) { return swap.from }
        }
        return match.cells.min() ?? Cell(0, 0)
    }

    private mutating func chain(_ blast: Blast, spent: Set<Cell>) -> [Step] {
        chain(Wave(cascade: 1, blasts: [blast], cleared: area(of: blast)), spent: spent)
    }

    /// Clears `first`, then wave by wave every special caught in the last
    /// wave — the chain reaction — and empties all the cells. `spent`
    /// specials were used up by a combo and don't go off again.
    private mutating func chain(_ first: Wave, spent: Set<Cell>) -> [Step] {
        var spent = spent
        var cleared = first.cleared
        var wave = first
        var steps: [Step] = [.clear(first)]
        while true {
            let triggers = wave.cleared.filter { self[$0]?.isSpecial == true && !spent.contains($0) }.sorted()
            guard !triggers.isEmpty else { break }
            spent.formUnion(triggers)
            let blasts = triggers.map { Blast(origin: $0, effect: effect(at: $0, sparing: cleared)) }
            let hit = blasts.reduce(into: Set<Cell>()) { $0.formUnion(area(of: $1)) }.subtracting(cleared)
            cleared.formUnion(hit)
            wave = Wave(cascade: first.cascade, blasts: blasts, cleared: hit)
            steps.append(.clear(wave))
        }
        for cell in cleared {
            self[cell] = nil
        }
        return steps
    }

    /// What the special at `cell` does when something else clears it. A
    /// color bomb caught in a blast has no partner, so it takes the kind
    /// most left on the board.
    private func effect(at cell: Cell, sparing cleared: Set<Cell>) -> Effect {
        switch self[cell] {
        case .striped(_, let axis)?: return .line(axis)
        case .wrapped?: return .square(radius: 1)
        default:
            var counts = Array(repeating: 0, count: SweetsRules.kinds)
            for other in cells where !cleared.contains(other) {
                if let kind = self[other]?.kind {
                    counts[kind] += 1
                }
            }
            return .color(counts.indices.max { counts[$0] < counts[$1] } ?? 0)
        }
    }

    // MARK: - Falling

    /// Drops every sweet onto the one below, column by column, and fills
    /// the gaps left at the top from the RNG.
    private mutating func settle() -> Step {
        var drops: [Drop] = []
        for column in 0..<columns {
            var landing = 0
            for row in 0..<rows {
                let cell = Cell(column, row)
                guard let sweet = self[cell] else { continue }
                if row != landing {
                    let target = Cell(column, landing)
                    self[target] = sweet
                    self[cell] = nil
                    drops.append(Drop(sweet: sweet, from: cell, to: target))
                }
                landing += 1
            }
            for row in landing..<rows {
                let sweet = Sweet.plain(nextKind())
                let target = Cell(column, row)
                self[target] = sweet
                drops.append(Drop(sweet: sweet, from: Cell(column, row - landing + rows), to: target))
            }
        }
        return .settle(drops)
    }
}
