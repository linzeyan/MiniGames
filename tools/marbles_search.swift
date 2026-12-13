// Picks Marble Pyramid's first seven pieces: every free 4-6-ball piece on the
// triangular grid with no symmetry at all (12 distinct turns and flips),
// random seven-piece sets of 35 balls, kept when both 35-ball boards have at
// least `--need` fillings. Prints each set that passes with its counts and
// timings; the chosen set is written into `MarblesRules.triangularShapes` by hand.
// `--square` picks the 90° set (see `squareClimb`), written into
// `MarblesRules.squareShapes` by hand.
// `--bench` times level generation on every board size of both lattices
// (build it with -O, and again with -Onone, the debug build's setting).
//
// Usage (from the repo root):
//   swiftc -O -parse-as-library SmallGame/Core/SeededRandom.swift SmallGame/Core/DifficultyCurve.swift \
//     SmallGame/Games/Marbles/MarblesRules.swift SmallGame/Games/Marbles/MarblesLevels.swift \
//     SmallGame/Games/Marbles/MarblesLattice.swift tools/marbles_search.swift -o build/marbles_search
//   build/marbles_search [--seed 1] [--tries 400] [--need 1000]
//   build/marbles_search --square [--seed 1] [--tries 4] [--draws 8]  # 90° set, hill climbing
//   build/marbles_search --square-first  # why the 90° levels have no fixed first set
//   build/marbles_search --bench   # level generation and hint times, levels 1-60 and 64-1000 every 4
//   build/marbles_search --check   # the built-in sets: turns and pyramid placements per piece, 60° fillings

import Foundation

@main
struct MarblesSearch {
    typealias Rules = MarblesRules

    static func main() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let args = CommandLine.arguments
        func option(_ name: String, _ fallback: Int) -> Int {
            guard let index = args.firstIndex(of: name), index + 1 < args.count else { return fallback }
            return Int(args[index + 1]) ?? fallback
        }
        if args.contains("--climb") {
            climb(seed: UInt64(option("--seed", 1)), rounds: option("--tries", 8), need: option("--need", 1000),
                  minTurns: option("--min-turns", 12))
            return
        }
        if args.contains("--square-first") {
            squareFirstSets()
            return
        }
        if args.contains("--square") {
            squareClimb(seed: UInt64(option("--seed", 1)), rounds: option("--tries", 4), draws: option("--draws", 8))
            return
        }
        if args.contains("--check") {
            for shape in Rules.triangularShapes {
                print(describe(shape), "turns", Rules.orientations(of: shape, in: .flat, lattice: .triangular).count,
                      "pyramid placements", Rules.placements(of: shape, on: Rules.pyramidBoards[0]).count)
            }
            for board in [Rules.flatBoards[0], Rules.pyramidBoards[0]] {
                let result = count(Rules.firstSet.map { Rules.triangularShapes[$0] }, on: board, need: 10_000_000)
                print(board.mode, "fillings", result.0, String(format: "%.2f s", result.1))
            }
            let boards = Rules.squarePyramidBoards
            for shape in Rules.squareShapes {
                print(describeSquare(shape), "turns", Rules.orientations(of: shape, in: .flat, lattice: .square).count,
                      "pyramid placements", boards.map { "\($0.count): \(Rules.placements(of: shape, on: $0).count)" })
            }
            return
        }
        if args.contains("--bench") {
            bench()
            return
        }
        search(seed: UInt64(option("--seed", 1)), tries: option("--tries", 400), need: option("--need", 1000),
               minTurns: option("--min-turns", 12),
               flatNeed: option("--flat-need", option("--need", 1000)), args: args)
    }

    static func canonical(_ shape: Rules.Shape) -> Rules.Shape {
        Rules.orientations(of: shape, in: .flat, lattice: .triangular).min { $0.lexicographicallyPrecedes($1) } ?? shape
    }

    static func pieces(size: Int) -> [Rules.Shape] {
        var level: Set<Rules.Shape> = [[Rules.Point.axial(0, 0)]]
        let steps = [(1, 0), (-1, 0), (0, 1), (0, -1), (1, -1), (-1, 1)].map { Rules.Point.axial($0.0, $0.1) }
        for _ in 1..<size {
            var next = Set<Rules.Shape>()
            for shape in level {
                for point in shape {
                    for step in steps where !shape.contains(point + step) {
                        next.insert(canonical(shape + [point + step]))
                    }
                }
            }
            level = next
        }
        return level.sorted { $0.lexicographicallyPrecedes($1) }
    }

    static func count(_ set: [Rules.Shape], on board: Rules.Board, need: Int) -> (Int, Double) {
        let table = Dictionary(uniqueKeysWithValues: set.indices.map { ($0, Rules.placements(of: set[$0], on: board)) })
        var rng: SeededRandom?
        let start = Date()
        let result = Rules.fill(board, free: [Bool](repeating: true, count: board.count),
                                pieces: table, counting: .init(limit: need, keep: 0), using: &rng)
        return (result.count, Date().timeIntervalSince(start))
    }

    static func describe(_ shape: Rules.Shape) -> String {
        "[" + shape.map { ".axial(\($0.c0), \($0.c1))" }.joined(separator: ", ") + "]"
    }

    static func search(seed: UInt64, tries: Int, need: Int, minTurns: Int, flatNeed: Int, args: [String]) {
        var pool: [Rules.Shape] = []
        for size in 4...6 {
            let all = pieces(size: size)
            let asymmetric = all.filter {
                Rules.orientations(of: $0, in: .flat, lattice: .triangular).count >= minTurns
                    && !Rules.placements(of: $0, on: Rules.pyramidBoards[0]).isEmpty
            }
            print("size \(size): \(all.count) free pieces, \(asymmetric.count) asymmetric that fit the pyramid")
            pool += asymmetric
        }
        var rng = SeededRandom(seed: seed)
        var passed = 0
        for attempt in 0..<tries {
            var indices = Array(pool.indices)
            Rules.shuffle(&indices, using: &rng)
            var set: [Rules.Shape] = []
            var total = 0
            for index in indices where set.count < 7 {
                let size = pool[index].count
                let left = 7 - set.count - 1
                let rest = 35 - total - size
                guard rest >= left * 4, rest <= left * 6 else { continue }
                set.append(pool[index])
                total += size
            }
            guard set.count == 7, total == 35 else { continue }
            let flat = count(set, on: Rules.flatBoards[0], need: need)
            if args.contains("--verbose") { print("try \(attempt): flat \(flat.0)") }
            guard flat.0 >= flatNeed else { continue }
            let pyramid = count(set, on: Rules.pyramidBoards[0], need: need)
            print("try \(attempt): flat \(flat.0) (\(String(format: "%.2f", flat.1)) s), "
                  + "pyramid \(pyramid.0) (\(String(format: "%.2f", pyramid.1)) s)")
            guard pyramid.0 >= need else { continue }
            passed += 1
            print("PASS sizes \(set.map(\.count))")
            for shape in set { print("    " + describe(shape) + ",") }
        }
        print("passed \(passed) of \(tries)")
    }

    /// Hill climbing from random sets: swap one piece for another of the same
    /// size while the smaller of the two counts grows.
    static func climb(seed: UInt64, rounds: Int, need: Int, minTurns: Int) {
        let pool = (4...6).flatMap { size in
            pieces(size: size).filter {
                Rules.orientations(of: $0, in: .flat, lattice: .triangular).count >= minTurns
                    && !Rules.placements(of: $0, on: Rules.pyramidBoards[0]).isEmpty
            }
        }
        var rng = SeededRandom(seed: seed)
        func score(_ set: [Rules.Shape]) -> (Int, Int) {
            (count(set, on: Rules.flatBoards[0], need: need).0, count(set, on: Rules.pyramidBoards[0], need: need).0)
        }
        let sizes = [[5, 5, 5, 5, 5, 5, 5], [4, 5, 5, 5, 5, 5, 6], [4, 4, 5, 5, 5, 6, 6], [4, 4, 4, 5, 6, 6, 6]]
        for start in 0..<rounds {
            let plan = sizes[start % sizes.count]
            var set: [Rules.Shape] = []
            for size in plan {
                let options = pool.filter { $0.count == size && !set.contains($0) }
                guard !options.isEmpty else { break }
                set.append(options[Int(rng.next() % UInt64(options.count))])
            }
            guard set.count == plan.count else { continue }
            var best = score(set)
            var stale = 0
            while stale < 150 {
                let slot = Int(rng.next() % 7)
                let options = pool.filter { $0.count == set[slot].count && !set.contains($0) }
                guard !options.isEmpty else {
                    stale += 1
                    continue
                }
                var trial = set
                trial[slot] = options[Int(rng.next() % UInt64(options.count))]
                let result = score(trial)
                if min(result.0, result.1) > min(best.0, best.1) {
                    set = trial
                    best = result
                    stale = 0
                } else {
                    stale += 1
                }
                if min(best.0, best.1) >= need { break }
            }
            print("start \(start) sizes \(plan): flat \(best.0) pyramid \(best.1)")
            if min(best.0, best.1) >= need / 4 {
                for shape in set {
                    print("    " + describe(shape) + ",  // turns \(Rules.orientations(of: shape, in: .flat, lattice: .triangular).count)")
                }
            }
        }
    }

    static func bench() {
        let levels = Array(1...60) + Array(stride(from: 64, through: 1000, by: 4))
        for lattice in Rules.Lattice.allCases {
            print("== \(lattice)")
            bench(lattice, levels: levels)
        }
    }

    static func bench(_ lattice: Rules.Lattice, levels: [Int]) {
        for mode in Rules.Mode.allCases {
            var slowest: [Int: (ms: Double, level: Int)] = [:]
            var total = 0.0
            for level in levels {
                let start = Date()
                let made = Rules.level(level, mode: mode, lattice: lattice)
                let took = Date().timeIntervalSince(start) * 1000
                total += took
                if took > slowest[made.board.count]?.ms ?? -1 { slowest[made.board.count] = (took, level) }
            }
            print("\(mode): \(levels.count) levels, total \(String(format: "%.0f", total)) ms")
            for (balls, worst) in slowest.sorted(by: { $0.key < $1.key }) {
                print("  \(balls) balls: slowest \(String(format: "%.1f", worst.ms)) ms (level \(worst.level))")
            }
            var worstHint = 0.0
            var rng = SeededRandom(seed: 9)
            for level in [225, 240, 300, 400, 500, 700, 1000] {
                let made = Rules.level(level, mode: mode, lattice: lattice)
                for trial in 0..<20 {
                    var session = Rules.Session(level: made)
                    for piece in made.loose.prefix(trial % 3 + 1) {
                        let options = made.board.placements[piece].filter { session.fits(piece, on: $0) }
                        if !options.isEmpty { _ = session.place(piece, on: options[Int(rng.next() % UInt64(options.count))]) }
                    }
                    let start = Date()
                    _ = session.hint
                    worstHint = max(worstHint, Date().timeIntervalSince(start))
                }
            }
            print("\(mode): slowest hint \(String(format: "%.1f", worstHint * 1000)) ms "
                  + "(7 levels 225-1000, 1-3 loose pieces dropped at random first)")
        }
    }
}

// MARK: - The 90° set

/// Every free 3-5-ball piece of the square grid has a common name; the
/// search enumerates them and checks each one has a name here.
extension MarblesSearch {
    static let squareNames: [(name: String, cells: [(Int, Int)])] = [
        ("I3", [(0, 0), (1, 0), (2, 0)]), ("V3", [(0, 0), (1, 0), (0, 1)]),
        ("I4", [(0, 0), (1, 0), (2, 0), (3, 0)]), ("O4", [(0, 0), (1, 0), (0, 1), (1, 1)]),
        ("L4", [(0, 0), (1, 0), (2, 0), (0, 1)]), ("T4", [(0, 0), (1, 0), (2, 0), (1, 1)]),
        ("S4", [(0, 0), (1, 0), (1, 1), (2, 1)]),
        ("I5", [(0, 0), (1, 0), (2, 0), (3, 0), (4, 0)]), ("X5", [(1, 0), (0, 1), (1, 1), (2, 1), (1, 2)]),
        ("L5", [(0, 0), (1, 0), (2, 0), (3, 0), (0, 1)]), ("T5", [(0, 2), (1, 2), (2, 2), (1, 1), (1, 0)]),
        ("V5", [(0, 0), (1, 0), (2, 0), (0, 1), (0, 2)]), ("U5", [(0, 0), (1, 0), (2, 0), (0, 1), (2, 1)]),
        ("P5", [(0, 0), (1, 0), (0, 1), (1, 1), (0, 2)]), ("W5", [(0, 0), (1, 0), (1, 1), (2, 1), (2, 2)]),
        ("Y5", [(0, 0), (1, 0), (2, 0), (3, 0), (1, 1)]), ("N5", [(0, 0), (1, 0), (2, 0), (2, 1), (3, 1)]),
        ("Z5", [(0, 0), (1, 0), (1, 1), (1, 2), (2, 2)]), ("F5", [(1, 0), (2, 0), (0, 1), (1, 1), (1, 2)])
    ]

    static func squareCanonical(_ shape: Rules.Shape) -> Rules.Shape {
        Rules.orientations(of: shape, in: .flat, lattice: .square).min { $0.lexicographicallyPrecedes($1) } ?? shape
    }

    /// Free square pieces of `size` balls, by growing one ball at a time.
    static func squarePieces(size: Int) -> [Rules.Shape] {
        var level: Set<Rules.Shape> = [[Rules.Point.square(0, 0)]]
        let steps = [(1, 0), (-1, 0), (0, 1), (0, -1)].map { Rules.Point.square($0.0, $0.1) }
        for _ in 1..<size {
            var next = Set<Rules.Shape>()
            for shape in level {
                for point in shape {
                    for step in steps where !shape.contains(point + step) {
                        next.insert(squareCanonical(shape + [point + step]))
                    }
                }
            }
            level = next
        }
        return level.sorted { $0.lexicographicallyPrecedes($1) }
    }

    static func describeSquare(_ shape: Rules.Shape) -> String {
        "[" + shape.map { ".square(\($0.c0 / 2), \($0.c1 / 2))" }.joined(separator: ", ") + "]"
    }

    static func combinations<T>(_ items: [T], _ size: Int) -> [[T]] {
        guard size > 0 else { return [[]] }
        guard items.count >= size else { return [] }
        let head = items[0], rest = Array(items.dropFirst())
        return combinations(rest, size - 1).map { [head] + $0 } + combinations(rest, size)
    }

    static func squareShape(_ name: String) -> Rules.Shape {
        squareNames.first { $0.name == name }.map { $0.cells.map { Rules.Point.square($0.0, $0.1) } } ?? []
    }

    /// Checks the name table against the enumeration of every free 3-5-ball
    /// piece; returns the names, F5 left out (no regular shape).
    static func squarePool() -> [String] {
        var found = 0
        for size in 3...5 {
            for shape in squarePieces(size: size) {
                guard squareNames.contains(where: { squareCanonical(squareShape($0.name)) == shape }) else {
                    fatalError("unnamed piece \(describeSquare(shape))")
                }
                found += 1
            }
        }
        print("free pieces 3-5:", found, "(F5 left out: no regular shape)")
        return squareNames.map(\.name).filter { $0 != "F5" }
    }

    static let squareRequired = ["I5", "X5", "L5", "L4", "O4"]

    /// A fixed first seven for both 30-ball boards (6x5 tray, four-layer
    /// pyramid), as at 60°: X5, L5, L4 and O4 (I5 is too long for that
    /// pyramid) and every way to add three more making 30 balls, counted
    /// exhaustively. The pyramid has at most 16 fillings with any of them,
    /// so the 90° levels draw their pieces on every board instead.
    static func squareFirstSets() {
        let order = squarePool()
        let flat = Rules.squareFlatBoards[0], pyramid = Rules.squarePyramidBoards[0]
        print("I5 placements in the first pyramid:", Rules.placements(of: squareShape("I5"), on: pyramid).count)
        let required = squareRequired.filter { $0 != "I5" }
        var ranked: [(names: [String], flat: Int, pyramid: Int)] = []
        for extra in combinations(order.filter { !squareRequired.contains($0) }, 3) {
            let names = required + extra
            guard names.map({ squareShape($0).count }).reduce(0, +) == 30 else { continue }
            let set = names.map(squareShape)
            ranked.append((names, count(set, on: flat, need: 10_000_000).0, count(set, on: pyramid, need: 10_000_000).0))
        }
        ranked.sort { min($0.flat, $0.pyramid) > min($1.flat, $1.pyramid) }
        print("\(ranked.count) sets of 30 balls (flat 6x5, pyramid 4 layers), every filling counted")
        for entry in ranked { print("  \(entry.names.joined(separator: " ")): flat \(entry.flat) pyramid \(entry.pyramid)") }
    }

    /// Whether some `count` of `sizes` add up to `total`.
    static func feasible(_ sizes: [Int], count: Int, total: Int) -> Bool {
        var reach: Set<[Int]> = [[0, 0]]
        for size in sizes {
            for state in reach where state[0] < count && state[1] + size <= total {
                reach.insert([state[0] + 1, state[1] + size])
            }
        }
        return reach.contains([count, total])
    }

    /// The smallest, over every stage of both 90° lines, of the average
    /// number of fillings (counted up to 50) of `draws` stage sets drawn by
    /// the generator's own `draw`, plus a thousandth of their sum so a climb
    /// stuck at a zero still moves; -1 when some stage can't be drawn.
    static func squareScore(_ names: [String], draws: Int, report: Bool = false) -> Double {
        let shapes = names.map(squareShape)
        var worst = Double.infinity, sum = 0.0
        var line = ""
        for stage in Rules.squareFlatStages + Rules.squarePyramidStages {
            guard feasible(shapes.map(\.count), count: stage.pieces, total: stage.board.count) else { return -1 }
            var rng = SeededRandom(seed: 7)
            var total = 0
            for _ in 0..<draws {
                let set = Rules.draw(stage.pieces, totaling: stage.board.count, from: shapes, using: &rng)
                let table = Dictionary(uniqueKeysWithValues: set.map {
                    ($0, Rules.placements(of: shapes[$0], on: stage.board))
                })
                var none: SeededRandom?
                total += Rules.fill(stage.board, free: [Bool](repeating: true, count: stage.board.count),
                                    pieces: table, counting: .init(limit: 50, keep: 0, steps: 100_000),
                                    using: &none).count
            }
            let average = Double(total) / Double(draws)
            worst = min(worst, average)
            sum += average
            line += " \(stage.board.mode)\(stage.board.count)=\(String(format: "%.1f", average))"
        }
        if report { print("   ", line) }
        return worst + sum / 1000
    }

    /// The 90° set: the five pieces asked for (I5, X5, L5, L4, O4) and eight
    /// more from the other regular 3-5-ball pieces. Hill climbing from random
    /// sets: swap one of the eight for an unused piece while `squareScore`
    /// grows. Prints each round's best.
    static func squareClimb(seed: UInt64, rounds: Int, draws: Int) {
        let others = squarePool().filter { !squareRequired.contains($0) }
        var rng = SeededRandom(seed: seed)
        for round in 0..<rounds {
            var extra = others
            Rules.shuffle(&extra, using: &rng)
            extra = Array(extra.prefix(8))
            var best = squareScore(squareRequired + extra, draws: draws)
            var stale = 0
            while stale < 40 {
                let slot = Int(rng.next() % 8)
                let unused = others.filter { !extra.contains($0) }
                var trial = extra
                trial[slot] = unused[Int(rng.next() % UInt64(unused.count))]
                let score = squareScore(squareRequired + trial, draws: draws)
                if score > best {
                    extra = trial
                    best = score
                    stale = 0
                } else {
                    stale += 1
                }
            }
            let names = squareRequired + extra
            let balls = names.map { squareShape($0).count }.reduce(0, +)
            print("round \(round): \(names.joined(separator: " ")) (\(balls) balls) score \(String(format: "%.1f", best))")
            _ = squareScore(names, draws: draws, report: true)
        }
    }
}
