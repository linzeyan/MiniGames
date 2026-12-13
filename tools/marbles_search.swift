// Picks Marble Pyramid's first seven pieces: every free 4-6-ball piece on the
// triangular grid with no symmetry at all (12 distinct turns and flips),
// random seven-piece sets of 35 balls, kept when both 35-ball boards have at
// least `--need` fillings. Prints each set that passes with its counts and
// timings; the chosen set is written into `MarblesRules.shapes` by hand.
// `--bench` times level generation on every board size (build it with -O,
// and again with -Onone, the debug build's setting).
//
// Usage (from the repo root):
//   swiftc -O -parse-as-library SmallGame/Core/SeededRandom.swift SmallGame/Core/DifficultyCurve.swift \
//     SmallGame/Games/Marbles/MarblesRules.swift SmallGame/Games/Marbles/MarblesLevels.swift \
//     tools/marbles_search.swift -o build/marbles_search
//   build/marbles_search [--seed 1] [--tries 400] [--need 1000]
//   build/marbles_search --bench   # level generation and hint times, levels 1-60 and 64-1000 every 4
//   build/marbles_search --check   # the built-in set: turns per piece, every filling counted

import Foundation

@main
struct MarblesSearch {
    typealias Rules = MarblesRules

    static func main() {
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
        if args.contains("--check") {
            for shape in Rules.shapes {
                print(describe(shape), "turns", Rules.orientations(of: shape, in: .flat).count,
                      "pyramid placements", Rules.placements(of: shape, on: Rules.pyramidBoards[0]).count)
            }
            for board in [Rules.flatBoards[0], Rules.pyramidBoards[0]] {
                let result = count(Rules.firstSet.map { Rules.shapes[$0] }, on: board, need: 10_000_000)
                print(board.mode, "fillings", result.0, String(format: "%.2f s", result.1))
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
        Rules.orientations(of: shape, in: .flat).min { $0.lexicographicallyPrecedes($1) } ?? shape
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
                Rules.orientations(of: $0, in: .flat).count >= minTurns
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
                Rules.orientations(of: $0, in: .flat).count >= minTurns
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
                    print("    " + describe(shape) + ",  // turns \(Rules.orientations(of: shape, in: .flat).count)")
                }
            }
        }
    }

    static func bench() {
        let levels = Array(1...60) + Array(stride(from: 64, through: 1000, by: 4))
        for mode in Rules.Mode.allCases {
            var slowest: [Int: (ms: Double, level: Int)] = [:]
            var total = 0.0
            for level in levels {
                let start = Date()
                let made = Rules.level(level, mode: mode)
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
                let made = Rules.level(level, mode: mode)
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
