import Foundation

// An extension of the nested Board doesn't see FloodRules' other types
// unqualified, the way the Board declared inside FloodRules does.
private typealias Blast = FloodRules.Blast
private typealias Cell = FloodRules.Cell
private typealias Drop = FloodRules.Drop
private typealias Effect = FloodRules.Effect
private typealias Match = FloodRules.Match
private typealias Placement = FloodRules.Placement
private typealias Step = FloodRules.Step
private typealias Swap = FloodRules.Swap
private typealias Tile = FloodRules.Tile
private typealias Wave = FloodRules.Wave

extension FloodRules.Board {
    /// Plays `swap` through to a settled board and returns the script of
    /// everything that happened, or nil — board untouched — when the swap
    /// isn't allowed.
    ///
    /// The script runs: the swap; the swapped specials going off, if the
    /// swap set any off; then per cascade the matches, each wave of specials
    /// they set off, the specials earned, and the fall with refills — until
    /// nothing lines up. The water, the climb and any shuffle are the
    /// `Game`'s to add.
    mutating func resolve(_ swap: FloodRules.Swap) -> [FloodRules.Step]? {
        guard isValid(swap) else { return nil }
        exchange(swap)
        var steps: [Step] = [.swap(swap)]
        var cascade = 1
        if let opening = opening(swap) {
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
        return steps
    }

    /// The cells `blast` clears.
    func area(of blast: FloodRules.Blast) -> Set<FloodRules.Cell> {
        let origin = blast.origin
        return Set(cells.filter { cell in
            switch blast.effect {
            case .line(.row): cell.row == origin.row
            case .line(.column): cell.column == origin.column
            case .square: abs(cell.column - origin.column) <= 1 && abs(cell.row - origin.row) <= 1
            case .kind(let kind): cell == origin || self[cell]?.kind == kind
            }
        })
    }

    /// The swap the idle hint shows and the demo plays: the most marks
    /// collected right away, then the most tiles cleared, ties to the lowest
    /// on the board. Only what the board shows counts — a refill can't be
    /// seen coming, so the bot doesn't get to see it either.
    func bestSwap() -> FloodRules.Swap? {
        var best: (swap: Swap, value: Int)?
        for swap in validSwaps() {
            let value = payoff(swap)
            if value > best?.value ?? -1 {
                best = (swap, value)
            }
        }
        return best?.swap
    }

    private func payoff(_ swap: Swap) -> Int {
        var board = self
        board.exchange(swap)
        var steps = board.opening(swap) ?? []
        if steps.isEmpty {
            let matches = board.findMatches()
            let matched = matches.reduce(into: Set<Cell>()) { $0.formUnion($1.cells) }
            // Without a special caught in it, the clear is just the matched
            // tiles: worth skipping the chain for, every swap of every move.
            if !matched.contains(where: { board[$0]?.special != nil }) {
                return matched.reduce(0) { $0 + (board[$1]?.mark == nil ? 1 : 101) }
            }
            steps = board.clear(matches, cascade: 1, swap: swap)
        }
        let waves: [Wave] = steps.compactMap { step in
            if case .clear(let wave) = step { return wave }
            return nil
        }
        let marks = waves.reduce(0) { $0 + $1.stairs.count + $1.buckets.count }
        let cleared = waves.reduce(0) { $0 + $1.cleared.count }
        return marks * 100 + cleared
    }

    // MARK: - Specials swapped

    /// A swap that sets specials off without lining anything up: a pump with
    /// anything, or two specials, each going off where it landed — no
    /// combos. Nil for an ordinary swap.
    private mutating func opening(_ swap: Swap) -> [Step]? {
        guard let moved = self[swap.to], let other = self[swap.from] else { return nil }
        let isOpening = moved.special == .pump || other.special == .pump
            || (moved.special != nil && other.special != nil)
        guard isOpening else { return nil }
        var blasts: [Blast] = []
        var cleared: Set<Cell> = []
        for (cell, tile, partner) in [(swap.to, moved, other), (swap.from, other, moved)] where tile.special != nil {
            // A pump takes its partner's kind; two pumps each take the kind
            // most left by the other.
            let effect: Effect = if tile.special == .pump, let kind = partner.kind {
                .kind(kind)
            } else {
                self.effect(at: cell, sparing: cleared)
            }
            let blast = Blast(origin: cell, effect: effect)
            blasts.append(blast)
            cleared.formUnion(area(of: blast))
        }
        return chain(wave(cascade: 1, blasts: blasts, cleared: cleared), spent: Set(blasts.map(\.origin)))
    }

    // MARK: - Clearing

    /// Clears a cascade's matches and whatever they set off, then sets each
    /// earned special on its match.
    private mutating func clear(_ matches: [Match], cascade: Int, swap: Swap?) -> [Step] {
        let matched = matches.reduce(into: Set<Cell>()) { $0.formUnion($1.cells) }
        var steps = chain(wave(cascade: cascade, blasts: [], cleared: matched), spent: [])
        let created = matches.compactMap { match in
            match.reward.map { Placement(cell: spot(for: match, swap: swap), tile: .special($0, kind: match.kind)) }
        }
        for placement in created {
            self[placement.cell] = placement.tile
        }
        if !created.isEmpty {
            steps.append(.create(created))
        }
        return steps
    }

    /// Where a match's special appears: on the swapped tile that made it,
    /// the one the player moved first; in a cascade, on its lowest, then
    /// leftmost cell.
    private func spot(for match: Match, swap: Swap?) -> Cell {
        if let swap {
            if match.cells.contains(swap.to) { return swap.to }
            if match.cells.contains(swap.from) { return swap.from }
        }
        return match.cells.min() ?? Cell(0, 0)
    }

    /// A wave over `cleared`, with the marks it collects read off the tiles
    /// still standing there.
    private func wave(cascade: Int, blasts: [Blast], cleared: Set<Cell>) -> Wave {
        let sorted = cleared.sorted()
        return Wave(cascade: cascade, blasts: blasts, cleared: cleared,
                    stairs: sorted.filter { self[$0]?.mark == .stairs },
                    buckets: sorted.filter { self[$0]?.mark == .bucket })
    }

    /// Clears `first`, then wave by wave every special caught in the last
    /// wave — the chain reaction — and empties all the cells. `spent`
    /// specials already went off and don't again.
    private mutating func chain(_ first: Wave, spent: Set<Cell>) -> [Step] {
        var spent = spent
        var cleared = first.cleared
        var current = first
        var steps: [Step] = [.clear(first)]
        while true {
            let triggers = current.cleared.filter { self[$0]?.special != nil && !spent.contains($0) }.sorted()
            guard !triggers.isEmpty else { break }
            spent.formUnion(triggers)
            let blasts = triggers.map { Blast(origin: $0, effect: effect(at: $0, sparing: cleared)) }
            let hit = blasts.reduce(into: Set<Cell>()) { $0.formUnion(area(of: $1)) }.subtracting(cleared)
            cleared.formUnion(hit)
            current = wave(cascade: first.cascade, blasts: blasts, cleared: hit)
            steps.append(.clear(current))
        }
        for cell in cleared {
            self[cell] = nil
        }
        return steps
    }

    /// What the special at `cell` does when it goes off on its own. A pump
    /// with no partner takes the kind most left on the board.
    private func effect(at cell: Cell, sparing cleared: Set<Cell>) -> Effect {
        switch self[cell]?.special {
        case .flashlight(let axis)?: return .line(axis)
        case .sandbag?: return .square
        default:
            var counts = Array(repeating: 0, count: FloodRules.kinds)
            for other in cells where !cleared.contains(other) {
                if let kind = self[other]?.kind {
                    counts[kind] += 1
                }
            }
            return .kind(counts.indices.max { counts[$0] < counts[$1] } ?? 0)
        }
    }

    // MARK: - Falling

    /// Drops every tile onto the one below, column by column, and fills the
    /// gaps left at the top from the RNG.
    private mutating func settle() -> Step {
        var drops: [Drop] = []
        for column in 0..<columns {
            var landing = 0
            for row in 0..<rows {
                let cell = Cell(column, row)
                guard let tile = self[cell] else { continue }
                if row != landing {
                    let target = Cell(column, landing)
                    self[target] = tile
                    self[cell] = nil
                    drops.append(Drop(tile: tile, from: cell, to: target))
                }
                landing += 1
            }
            for row in landing..<rows {
                let tile = nextTile()
                let target = Cell(column, row)
                self[target] = tile
                drops.append(Drop(tile: tile, from: Cell(column, row - landing + rows), to: target))
            }
        }
        return .settle(drops)
    }
}
