import Foundation

/// Pure rules for "Number Place" (sudoku): a 9×9 grid where every row,
/// column and 3×3 box holds 1–9 once. Cells are numbered 0–80 in reading
/// order; a grid is 81 digits, 0 for blank. Level `n` is generated from its
/// number and graded by the techniques a person needs to solve it.
///
/// `nonisolated`: the session is part of a `GameSave`, which can't build on
/// main-actor-only Codable, and the session calls into these tables.
nonisolated enum SudokuRules {
    /// The hardest technique tier the levels ask for. Tier 4 (X-Wing,
    /// guessing) is never dealt.
    static let maxTechnique = 3
    /// Retries for a level whose first draw misses its tier, each seeded
    /// `level × 1000 + k`.
    static let retries = 50
    /// Clue-for-blank swaps a draw may try before it counts as a miss.
    static let swapLimit = 400

    /// A level's target: the technique tier it must need, and its clue count.
    struct Tier: Equatable {
        let technique: Int
        let clues: ClosedRange<Int>
    }

    /// The level curve on `DifficultyCurve`: clues thin out from 44–48 at
    /// level 1 to 24–28 at 400. Singles alone carry the first 249 levels,
    /// clues doing all the ramping; past 200 the curve's steps bring the
    /// techniques — locked candidates at the second step (250), pairs and
    /// triples at the fifth (325) — and a tier-2 level can't fall to singles.
    static func tier(level: Int) -> Tier {
        let middle = Int(DifficultyCurve.value(at: level, from: 46, to: 26).rounded())
        // Thresholds halfway between steps: progress past 200 sits on exact
        // multiples of 0.05, where a comparison could round either way.
        let progress = DifficultyCurve.progress(level: level)
        let technique = progress < 0.675 ? 1 : progress < 0.825 ? 2 : 3
        return Tier(technique: technique, clues: middle - 2...middle + 2)
    }

    // MARK: - Geometry

    static func row(_ cell: Int) -> Int { cell / 9 }
    static func column(_ cell: Int) -> Int { cell % 9 }
    static func box(_ cell: Int) -> Int { cell / 27 * 3 + cell % 9 / 3 }

    /// The 27 units: rows 0–8, columns 9–17, boxes 18–26.
    static let units: [[Int]] = (0..<9).map { row in (0..<9).map { row * 9 + $0 } }
        + (0..<9).map { column in (0..<9).map { $0 * 9 + column } }
        + (0..<9).map { box in (0..<9).map { (box / 3 * 3 + $0 / 3) * 9 + box % 3 * 3 + $0 % 3 } }

    /// The 20 cells sharing a row, column or box with each cell.
    static let peers: [[Int]] = (0..<81).map { cell in
        (0..<81).filter { other in
            other != cell && (row(other) == row(cell) || column(other) == column(cell) || box(other) == box(cell))
        }
    }

    static func bit(_ digit: Int) -> Int { 1 << (digit - 1) }

    /// Digits 1–9 not yet used by any peer of `cell` in `grid`.
    static func candidates(of cell: Int, in grid: [Int]) -> Int {
        peers[cell].reduce(0x1FF) { mask, peer in grid[peer] == 0 ? mask : mask & ~bit(grid[peer]) }
    }

    // MARK: - Checks

    /// Cells whose digit repeats in a row, column or box — every cell of each
    /// clash, so both sides show red. Compares digits only, never the answer.
    static func conflicts(in grid: [Int]) -> Set<Int> {
        var clashing: Set<Int> = []
        for unit in units {
            var seen: [Int: Int] = [:]
            for cell in unit where grid[cell] != 0 {
                if let first = seen[grid[cell]] {
                    clashing.insert(first)
                    clashing.insert(cell)
                } else {
                    seen[grid[cell]] = cell
                }
            }
        }
        return clashing
    }

    /// Every cell filled and every unit holding 1–9 once.
    static func isValidSolution(_ grid: [Int]) -> Bool {
        grid.count == 81 && units.allSatisfy { unit in Set(unit.map { grid[$0] }) == Set(1...9) }
    }

    /// Solutions of `grid`, counted by backtracking up to `limit` (two is
    /// enough to tell a unique puzzle from one that isn't).
    static func countSolutions(_ grid: [Int], limit: Int = 2) -> Int {
        var grid = grid
        var count = 0
        func search() {
            // The blank with the fewest candidates first keeps the tree small.
            var best = -1
            var bestMask = 0
            var bestCount = 10
            for cell in 0..<81 where grid[cell] == 0 {
                let mask = candidates(of: cell, in: grid)
                let options = mask.nonzeroBitCount
                if options < bestCount {
                    best = cell
                    bestMask = mask
                    bestCount = options
                    if options <= 1 { break }
                }
            }
            guard best >= 0 else {
                count += 1
                return
            }
            for digit in 1...9 where bestMask & bit(digit) != 0 {
                grid[best] = digit
                search()
                if count >= limit { return }
            }
            grid[best] = 0
        }
        search()
        return count
    }

    // MARK: - Logic solver

    /// Where a box crosses a row or column: the three shared cells, the rest
    /// of the box, the rest of the line. Fixed, so worked out once.
    struct Crossing {
        let shared: [Int]
        let restOfBox: [Int]
        let restOfLine: [Int]
    }

    static let crossings: [Crossing] = (18..<27).flatMap { box in
        (0..<18).compactMap { line -> Crossing? in
            let shared = units[line].filter(units[box].contains)
            guard !shared.isEmpty else { return nil }
            return Crossing(shared: shared, restOfBox: units[box].filter { !shared.contains($0) },
                            restOfLine: units[line].filter { !shared.contains($0) })
        }
    }

    // MARK: - Generator
    // Main-actor like `SeededRandom` (the app's default isolation); only the
    // session and the solver have to be usable from a nonisolated save.

    /// A dealt level: its clues and its answer.
    nonisolated struct Puzzle: Equatable {
        let givens: [Int]
        let solution: [Int]
    }

    /// What generating a level produced, for the tests: the technique it
    /// needs and whether every try missed the tier and the closest was taken.
    struct Generated {
        let puzzle: Puzzle
        let technique: Int
        let isFallback: Bool
    }

    @MainActor
    static func puzzle(level: Int) -> Puzzle {
        generate(level: level).puzzle
    }

    /// Level `level`: seeded by its number, retried with `level × 1000 + k`
    /// when a draw misses the level's tier; after `retries` misses, the
    /// closest draw.
    @MainActor
    static func generate(level: Int) -> Generated {
        let tier = tier(level: level)
        var closest: (draw: Draw, distance: Int)?
        for attempt in 0...retries {
            let draw = draw(seed: attempt == 0 ? level : level * 1000 + attempt, tier: tier)
            let distance = abs(draw.technique - tier.technique) * 100
                + max(0, draw.clues - tier.clues.upperBound) + max(0, tier.clues.lowerBound - draw.clues)
            if distance == 0 {
                return Generated(puzzle: draw.puzzle, technique: draw.technique, isFallback: false)
            }
            if let closest, closest.distance <= distance { continue }
            closest = (draw, distance)
        }
        guard let closest else { preconditionFailure("retries is at least 0") }
        return Generated(puzzle: closest.draw.puzzle, technique: closest.draw.technique, isFallback: true)
    }

    private struct Draw {
        let puzzle: Puzzle
        let technique: Int
        let clues: Int
    }

    /// One try: a random full grid, then clues dug out in random order down
    /// to a random target in the level's clue range. A clue stays out only
    /// while the tier's techniques still solve the grid, which also keeps the
    /// solution unique.
    ///
    /// Random digging nearly always leaves a grid singles can finish, even at
    /// 25 clues (about one in twenty needs pairs), so a draw that ends too
    /// easy walks instead of starting over: swap a clue for a blank, keep the
    /// swap while the grid still solves, until it needs the tier. A swap costs
    /// one solve; a fresh draw costs eighty.
    @MainActor
    private static func draw(seed: Int, tier: Tier) -> Draw {
        var rng = SeededRandom(seed: UInt64(seed) &* 0x9E37_79B9_7F4A_7C15)
        let solution = fullGrid(using: &rng)
        let target = tier.clues.lowerBound + Int(rng.next() % UInt64(tier.clues.count))
        var grid = solution
        var clues = 81
        var technique = 1
        for cell in shuffled(Array(0..<81), using: &rng) {
            grid[cell] = 0
            guard let grade = grade(grid, cap: tier.technique) else {
                grid[cell] = solution[cell]
                continue
            }
            clues -= 1
            technique = grade
            if clues <= target { break }
        }
        var given = (0..<81).filter { grid[$0] != 0 }
        var blank = (0..<81).filter { grid[$0] == 0 }
        var swaps = 0
        while technique < tier.technique, swaps < swapLimit {
            swaps += 1
            let outIndex = Int(rng.next() % UInt64(given.count))
            let backIndex = Int(rng.next() % UInt64(blank.count))
            let out = given[outIndex]
            let back = blank[backIndex]
            grid[out] = 0
            grid[back] = solution[back]
            if let grade = grade(grid, cap: tier.technique) {
                technique = grade
                given[outIndex] = back
                blank[backIndex] = out
            } else {
                grid[out] = solution[out]
                grid[back] = 0
            }
        }
        // A dig that stalled above the target digs on once the walk got there.
        if technique == tier.technique {
            for cell in shuffled(given, using: &rng) where clues > target {
                grid[cell] = 0
                if grade(grid, cap: tier.technique) == tier.technique {
                    clues -= 1
                } else {
                    grid[cell] = solution[cell]
                }
            }
        }
        return Draw(puzzle: Puzzle(givens: grid, solution: solution), technique: technique, clues: clues)
    }

    /// A random complete grid: backtracking cell by cell, digits tried in a
    /// seeded order.
    @MainActor
    static func fullGrid(using rng: inout SeededRandom) -> [Int] {
        var grid = Array(repeating: 0, count: 81)
        func fill(_ cell: Int) -> Bool {
            guard cell < 81 else { return true }
            let mask = candidates(of: cell, in: grid)
            for digit in shuffled(Array(1...9), using: &rng) where mask & bit(digit) != 0 {
                grid[cell] = digit
                if fill(cell + 1) { return true }
            }
            grid[cell] = 0
            return false
        }
        _ = fill(0)
        return grid
    }

    /// Fisher–Yates on our own RNG: the standard library's shuffle may change
    /// between Swift versions, and with it every level.
    @MainActor
    private static func shuffled<T>(_ items: [T], using rng: inout SeededRandom) -> [T] {
        var items = items
        for index in stride(from: items.count - 1, to: 0, by: -1) {
            items.swapAt(index, Int(rng.next() % UInt64(index + 1)))
        }
        return items
    }
}
