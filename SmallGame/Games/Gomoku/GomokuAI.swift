import Foundation

/// The computer opponents for Five in a Row, and the shape scoring they
/// share.
///
/// Every empty point is scored by what a stone there would make along each
/// of its four lines — five, an open four, a four, an open three and so on
/// down to a two — for each side: what it makes for the mover is attack,
/// what it would make for the other side is defense. Shapes are read from
/// the nine cells centered on the point through a precomputed table, and
/// kept up to date as stones go down and come back off, so the hard
/// opponent can weigh thousands of positions in its time limit.
nonisolated enum GomokuAI {
    typealias Grid = GomokuRules.Grid

    enum Level {
        /// Takes a five, blocks a four, otherwise picks among its eight
        /// best-looking points at random: it often misses an open three.
        case easy
        /// The best-scoring point, attack and defense together; always
        /// answers an open three unless it has a faster win.
        case normal
        /// The normal player's scoring as the evaluation for an alpha-beta
        /// search, deepening until time runs out, after a search for a win
        /// by an unbroken run of fours (VCF).
        case hard
    }

    /// How long the hard opponent may think, counted from the call. The
    /// app's 0.38 s leaves room for unwinding the search, so a move is back
    /// inside 0.4 s; the tests count nodes instead, so a seeded game plays
    /// out the same on a loaded machine.
    struct Budget {
        var seconds: Double
        var nodes: Int

        static let standard = Budget(seconds: 0.38, nodes: .max)
    }

    /// The point `level` plays for the side to move on `board`.
    static func move(_ board: GomokuRules.Board, level: Level, using rng: inout SeededRandom,
                     budget: Budget = .standard) -> Int {
        let started = DispatchTime.now().uptimeNanoseconds
        let position = Position(board)
        let cell: Int
        switch level {
        case .easy: cell = position.easyMove(using: &rng)
        case .normal: cell = position.normalMove(using: &rng)
        case .hard: cell = Searcher(position, budget: budget, started: started).move(using: &rng)
        }
        return Grid.point(cell)
    }

    // MARK: - Shapes

    /// What one more stone makes along one line, weakest first.
    enum Shape: UInt8 {
        case none
        case closedTwo
        case openTwo
        case closedThree
        case openThree
        /// One way left to five.
        case four
        /// Two ways to five: can't be stopped.
        case openFour
        case five
    }

    /// Offsets of the eight cells around the center of a line window.
    static let window = [-4, -3, -2, -1, 1, 2, 3, 4]

    /// The shape for every window, indexed by its eight cells in base 3
    /// (0 empty, 1 the mover's, 2 blocked: the other side or the wall).
    /// `exact` is renju's black, for whom six in a row is no five.
    static let shapes = [buildShapes(exact: false), buildShapes(exact: true)]

    private static func buildShapes(exact: Bool) -> [Shape] {
        var memo = [Shape?](repeating: nil, count: 6561)
        var powers = [1]
        for _ in 1..<8 { powers.append(powers[powers.count - 1] * 3) }
        func digit(_ code: Int, _ index: Int) -> Int { code / powers[index] % 3 }
        func shape(_ code: Int) -> Shape {
            if let known = memo[code] { return known }
            // The run through the center: indexes 3, 2, 1, 0 lead left,
            // 4 up to 7 lead right.
            var run = 1
            var index = 3
            while index >= 0, digit(code, index) == 1 { run += 1; index -= 1 }
            index = 4
            while index < 8, digit(code, index) == 1 { run += 1; index += 1 }
            let result: Shape
            if exact ? run == 5 : run >= 5 {
                result = .five
            } else if run > 5 {
                result = .none
            } else {
                let next = (0..<8).filter { digit(code, $0) == 0 }.map { shape(code + powers[$0]) }
                let fives = next.filter { $0 == .five }.count
                result = fives >= 2 ? .openFour
                    : fives == 1 ? .four
                    : next.contains(.openFour) ? .openThree
                    : next.contains(.four) ? .closedThree
                    : next.contains(.openThree) ? .openTwo
                    : next.contains(.closedThree) ? .closedTwo : .none
            }
            memo[code] = result
            return result
        }
        return (0..<6561).map(shape)
    }

    static let win = 10_000_000
    static let openFourScore = 1_000_000
    static let fourThree = 100_000
    static let doubleThree = 50_000
    /// What each line shape adds to a point, below the combinations.
    static let weights = [0, 10, 60, 60, 1000, 1200, 0, 0]

    /// A point's score from its four line shapes, three bits each, for
    /// free play and for renju's black: looked up, not added up, because
    /// the search asks for it hundreds of thousands of times.
    static let scores = [false, true].map { restricted in
        (0..<4096).map { index in
            var counts = [Int](repeating: 0, count: 8)
            for line in 0..<4 {
                counts[index >> (3 * line) & 7] += 1
            }
            return combine(counts, restricted: restricted)
        }
    }

    /// A five, an open four or two fours, a four with an open three, two
    /// open threes, then the lines' shapes added up. Renju's black gets
    /// nothing for a double four or double three: it can't play one.
    private static func combine(_ counts: [Int], restricted: Bool) -> Int {
        if counts[7] > 0 { return win }
        if restricted, counts[5] + counts[6] >= 2 || counts[4] >= 2 { return 0 }
        if counts[6] > 0 || counts[5] >= 2 { return openFourScore }
        if counts[5] > 0, counts[4] > 0 { return fourThree }
        if counts[4] >= 2 { return doubleThree }
        return (0..<6).reduce(0) { $0 + counts[$1] * weights[$1] }
    }
}
