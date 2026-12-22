import Testing
@testable import SmallGame

/// The triangle line: equilateral boards at 60°; on the square grid a
/// staircase triangle on odd levels and a stack of them on even ones.
struct MarblesTriangleTests {
    private typealias Rules = MarblesRules

    private static let sampled = Array(Set(Array(1...45) + Array(stride(from: 48, through: 1000, by: 16))
            + [199, 200, 201, 202])).sorted()

    private func rows(_ board: Rules.Board, by axis: KeyPath<Rules.Point, Int>) -> [Int: Int] {
        Dictionary(grouping: board.cells, by: { $0[keyPath: axis] }).mapValues(\.count)
    }

    // MARK: - Boards

    /// At 60° rows of 9 down to 1 ball, from level 200 rows of 10.
    @Test func sixtyDegreeBoardsAreTriangles() {
        #expect(Rules.triangleBoards.map(\.count) == [45, 55])
        let rowLengths = Dictionary(uniqueKeysWithValues: (0..<9).map { ($0, 9 - $0) })
        #expect(rows(Rules.triangleBoards[0], by: \.c1) == rowLengths)
        #expect(Rules.triangleBoards.allSatisfy { $0.mode == .flat && $0.lattice == .triangular })
    }

    /// Square-grid staircases of 8 then 10, and the stack: layers of 28, 15,
    /// 6 and 1, every upper ball resting on four below, like the pyramid's.
    @Test func squareBoardsAreStaircasesAndAStack() {
        let boards = Rules.squareTriangleBoards
        #expect(boards.map(\.count) == [36, 50, 55])
        #expect(boards.map(\.mode) == [.flat, .pyramid, .flat])
        #expect(rows(boards[0], by: \.c1) == Dictionary(uniqueKeysWithValues: (0..<8).map { (2 * $0, 8 - $0) }))
        let stack = boards[1]
        #expect(rows(stack, by: \.c3) == [0: 28, 1: 15, 2: 6, 3: 1])
        for ball in stack.cells where ball.c3 > 0 {
            let below = stack.cells.filter { $0.c3 == ball.c3 - 1 && $0.isNeighbor(of: ball, in: .square) }
            #expect(below.count == 4, "\(ball)")
        }
    }

    /// Every placement on the stack stays inside it and keeps the piece's bonds.
    @Test func stackPlacementsKeepTheirShape() {
        let stack = Rules.squareTriangleBoards[1]
        for (piece, shape) in Rules.squareShapes.enumerated() {
            let placements = stack.placements[piece]
            #expect(!placements.isEmpty, "\(piece)")
            for placement in placements {
                #expect(bonds(placement.map { stack.cells[$0] }) == bonds(shape))
            }
        }
    }

    private func bonds(_ points: [Rules.Point]) -> Int {
        points.indices.flatMap { one in
            points.indices.filter { $0 > one && points[$0].isNeighbor(of: points[one], in: .square) }
        }.count
    }

    // MARK: - Levels

    /// Odd square-grid levels lie flat and even ones stack; at 60° every level lies flat.
    @Test func squareLevelsTakeTurnsAndSixtyDegreeOnesLieFlat() {
        for number in Self.sampled {
            let square = Rules.level(number, line: .triangle, lattice: .square)
            #expect(square.board.mode == (number.isMultiple(of: 2) ? .pyramid : .flat), "\(number)")
            #expect(Rules.level(number, line: .triangle, lattice: .triangular).board.mode == .flat)
        }
    }

    @Test func everyLevelIsAFillableBoard() {
        for lattice in Rules.Lattice.allCases {
            for number in Self.sampled {
                let level = Rules.level(number, line: .triangle, lattice: lattice)
                let stage = Rules.stage(level: number, line: .triangle, lattice: lattice)
                #expect(level.board == stage.board)
                let all = level.fixed.merging(level.solution) { $1 }
                #expect(all.count == stage.pieces, "\(lattice) \(number)")
                #expect(all.values.flatMap { $0 }.sorted() == Array(0..<level.board.count), "\(lattice) \(number)")
                for (piece, cells) in all {
                    #expect(level.board.placements[piece].contains(cells))
                }
                #expect(Set(level.loose) == Set(level.solution.keys))
                #expect(level.loose.count == Rules.looseCount(level: number, line: .triangle, lattice: lattice))
                #expect(level.fixed.count >= 2)
            }
        }
    }

    /// A stage's pieces can add up to its board, and the first level's set
    /// fills it more than one way (the stack's fewest: 4 on level 2).
    @Test func everyStagesPiecesFillItsBoardManyWays() {
        var rng: SeededRandom?
        for lattice in Rules.Lattice.allCases {
            let sizes = Rules.shapes(lattice).map(\.count)
            var reach: Set<[Int]> = [[0, 0]]
            for size in sizes {
                for state in reach { reach.insert([state[0] + 1, state[1] + size]) }
            }
            for stage in Rules.stages(.triangle, lattice: lattice) {
                #expect(reach.contains([stage.pieces, stage.board.count]), "\(lattice) \(stage.board.count)")
                guard let first = (stage.from...).first(where: stage.holds) else { continue }
                let level = Rules.level(first, line: .triangle, lattice: lattice)
                #expect(level.board == stage.board)
                let count = Rules.fill(stage.board, free: [Bool](repeating: true, count: stage.board.count),
                                       pieces: level.fixed.keys.sorted() + level.loose,
                                       counting: .init(limit: 10, keep: 0), using: &rng).count
                #expect(count >= 4, "\(lattice) \(stage.board.count)")
            }
        }
    }

    /// The same promise as the other lines: at most three pieces to place
    /// in the first 40 levels, then boards and pieces to place only grow —
    /// on the square grid separately for the flat and the stacked levels.
    @Test func boardsAndPiecesToPlaceOnlyGrow() {
        for lattice in Rules.Lattice.allCases {
            #expect((1...40).allSatisfy { Rules.looseCount(level: $0, line: .triangle, lattice: lattice) <= 3 })
            for parity in [1, 2] {
                let numbers = Array(stride(from: parity, through: 1000, by: 2))
                let counts = numbers.map { Rules.looseCount(level: $0, line: .triangle, lattice: lattice) }
                let stages = numbers.map { Rules.stage(level: $0, line: .triangle, lattice: lattice) }
                #expect(zip(counts, counts.dropFirst()).allSatisfy { $0 <= $1 }, "\(lattice) \(parity)")
                #expect(zip(stages, stages.dropFirst()).allSatisfy { $0.board.count <= $1.board.count })
                #expect(zip(counts, stages).allSatisfy { $0 <= $1.pieces - 2 })
                #expect((counts.last ?? 0) >= 8, "\(lattice) \(parity)")
            }
        }
    }

    /// Same number, same puzzle.
    @Test func levelsAreFixedBySeed() {
        for lattice in Rules.Lattice.allCases {
            for number in [1, 2, 40, 333] {
                #expect(Rules.level(number, line: .triangle, lattice: lattice)
                    == Rules.level(number, line: .triangle, lattice: lattice))
            }
            #expect(Rules.level(7, line: .triangle, lattice: lattice).solution
                != Rules.level(9, line: .triangle, lattice: lattice).solution)
        }
    }

    @Test func followingHintsSolvesTheLevel() {
        for lattice in Rules.Lattice.allCases {
            for number in [1, 2, 41, 150, 260, 421] {
                var session = Rules.Session(level: Rules.level(number, line: .triangle, lattice: lattice))
                while !session.isSolved {
                    guard case let .place(piece, cells) = session.hint else {
                        Issue.record("\(lattice) \(number): no placement hinted")
                        return
                    }
                    let done = session.place(piece, on: cells)
                    #expect(done)
                }
            }
        }
    }
}
