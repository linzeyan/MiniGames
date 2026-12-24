import Testing
@testable import SmallGame

/// The triangle tag: equilateral boards at 60°; on the square grid two
/// lines, staircase triangles lying flat and a stack of them.
struct MarblesTriangleTests {
    private typealias Rules = MarblesRules

    private func lines(_ lattice: Rules.Lattice) -> [Rules.Line] {
        Rules.Line.lines(lattice).filter { $0.tab == .triangle }
    }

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
        #expect(boards.map(\.count) == [36, 55])
        #expect(boards.allSatisfy { $0.mode == .flat })
        #expect(rows(boards[0], by: \.c1) == Dictionary(uniqueKeysWithValues: (0..<8).map { (2 * $0, 8 - $0) }))
        #expect(Rules.squareTriangleStackBoards.map(\.count) == [50])
        let stack = Rules.squareTriangleStackBoards[0]
        #expect(stack.mode == .pyramid)
        #expect(rows(stack, by: \.c3) == [0: 28, 1: 15, 2: 6, 3: 1])
        for ball in stack.cells where ball.c3 > 0 {
            let below = stack.cells.filter { $0.c3 == ball.c3 - 1 && $0.isNeighbor(of: ball, in: .square) }
            #expect(below.count == 4, "\(ball)")
        }
    }

    /// Every placement on the stack stays inside it and keeps the piece's bonds.
    @Test func stackPlacementsKeepTheirShape() {
        let stack = Rules.squareTriangleStackBoards[0]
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

    /// On the square grid every flat level lies flat and every stacked one
    /// stacks; at 60° there is only the flat line, which a stacked one opens.
    @Test func eachSquareLineKeepsItsShapeAndSixtyDegreeOnesLieFlat() {
        #expect(lines(.square) == [.triangle, .triangleStack] && lines(.triangular) == [.triangle])
        #expect(Rules.Line.triangleStack.on(.triangular) == .triangle)
        for number in Self.sampled {
            #expect(Rules.level(number, line: .triangle, lattice: .square).board.mode == .flat, "\(number)")
            #expect(Rules.level(number, line: .triangleStack, lattice: .square).board.mode == .pyramid)
            #expect(Rules.level(number, line: .triangle, lattice: .triangular).board.mode == .flat)
            #expect(Rules.level(number, line: .triangleStack, lattice: .triangular)
                == Rules.level(number, line: .triangle, lattice: .triangular))
        }
    }

    @Test func everyLevelIsAFillableBoard() {
        for lattice in Rules.Lattice.allCases {
            for line in lines(lattice) {
                for number in Self.sampled {
                    check(Rules.level(number, line: line, lattice: lattice),
                          stage: Rules.stage(level: number, line: line, lattice: lattice))
                }
            }
        }
    }

    private func check(_ level: Rules.Level, stage: Rules.Stage) {
        let number = level.number, lattice = level.board.lattice, line = level.line
        #expect(level.board == stage.board)
        let all = level.fixed.merging(level.solution) { $1 }
        #expect(all.count == stage.pieces, "\(lattice) \(line) \(number)")
        #expect(all.values.flatMap { $0 }.sorted() == Array(0..<level.board.count), "\(lattice) \(line) \(number)")
        for (piece, cells) in all {
            #expect(level.board.placements[piece].contains(cells))
        }
        #expect(Set(level.loose) == Set(level.solution.keys))
        #expect(level.loose.count == Rules.looseCount(level: number, line: line, lattice: lattice))
        #expect(level.fixed.count >= 2)
    }

    /// A stage's pieces can add up to its board, and the first level's set
    /// fills it more than one way (the stack's level 1 has the fewest: 2).
    @Test func everyStagesPiecesFillItsBoardManyWays() {
        var rng: SeededRandom?
        for lattice in Rules.Lattice.allCases {
            let sizes = Rules.shapes(lattice).map(\.count)
            var reach: Set<[Int]> = [[0, 0]]
            for size in sizes {
                for state in reach { reach.insert([state[0] + 1, state[1] + size]) }
            }
            for line in lines(lattice) {
                for stage in Rules.stages(line, lattice: lattice) {
                    #expect(reach.contains([stage.pieces, stage.board.count]), "\(lattice) \(stage.board.count)")
                    let level = Rules.level(stage.from, line: line, lattice: lattice)
                    #expect(level.board == stage.board)
                    let count = Rules.fill(stage.board, free: [Bool](repeating: true, count: stage.board.count),
                                           pieces: level.fixed.keys.sorted() + level.loose,
                                           counting: .init(limit: 10, keep: 0), using: &rng).count
                    #expect(count >= 2, "\(lattice) \(stage.board.count)")
                }
            }
        }
    }

    /// The same promise as the other lines: at most three pieces to place
    /// in the first 40 levels, then boards and pieces to place only grow.
    @Test func boardsAndPiecesToPlaceOnlyGrow() {
        for lattice in Rules.Lattice.allCases {
            for line in lines(lattice) {
                #expect((1...40).allSatisfy { Rules.looseCount(level: $0, line: line, lattice: lattice) <= 3 })
                let numbers = Array(1...1000)
                let counts = numbers.map { Rules.looseCount(level: $0, line: line, lattice: lattice) }
                let stages = numbers.map { Rules.stage(level: $0, line: line, lattice: lattice) }
                #expect(zip(counts, counts.dropFirst()).allSatisfy { $0 <= $1 }, "\(lattice) \(line)")
                #expect(zip(stages, stages.dropFirst()).allSatisfy { $0.board.count <= $1.board.count })
                #expect(zip(counts, stages).allSatisfy { $0 <= $1.pieces - 2 })
                #expect((counts.last ?? 0) >= 8, "\(lattice) \(line)")
            }
        }
    }

    /// Same number, same puzzle.
    @Test func levelsAreFixedBySeed() {
        for lattice in Rules.Lattice.allCases {
            for line in lines(lattice) {
                for number in [1, 2, 40, 333] {
                    #expect(Rules.level(number, line: line, lattice: lattice)
                        == Rules.level(number, line: line, lattice: lattice))
                }
                #expect(Rules.level(7, line: line, lattice: lattice).solution
                    != Rules.level(9, line: line, lattice: lattice).solution)
            }
        }
    }

    @Test func followingHintsSolvesTheLevel() {
        for lattice in Rules.Lattice.allCases {
            for (line, number) in lines(lattice).flatMap({ line in [1, 2, 41, 150, 260, 421].map { (line, $0) } }) {
                var session = Rules.Session(level: Rules.level(number, line: line, lattice: lattice))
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
