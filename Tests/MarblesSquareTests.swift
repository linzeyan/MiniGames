import simd
import Testing
@testable import SmallGame

/// The 90° layout: a square-grid tray and a square-based pyramid, with its
/// own regular pieces and its own levels.
struct MarblesSquareTests {
    private typealias Rules = MarblesRules

    /// Levels 1-45, then every 16th to 1000, plus both sides of every stage change.
    private static let sampled = Array(Set(Array(1...45) + Array(stride(from: 48, through: 1000, by: 16))
            + (Rules.squareFlatStages + Rules.squarePyramidStages).flatMap { [$0.from - 1, $0.from] })).sorted()

    private func square(_ cells: [(Int, Int)]) -> Rules.Shape {
        cells.map { Rules.Point.square($0.0, $0.1) }
    }

    private func canonical(_ shape: Rules.Shape) -> Rules.Shape {
        Rules.orientations(of: shape, in: .flat, lattice: .square).min { $0.lexicographicallyPrecedes($1) } ?? []
    }

    // MARK: - Boards and pieces

    /// Level 1 already plays on the 11×5 tray and the full five-layer
    /// pyramid (players found the small boards' marbles too big); late
    /// levels add a sixth row of eleven.
    @Test func boardsAreLargeFromLevelOne() {
        #expect(Rules.squareFlatBoards.map(\.count) == [55, 66])
        #expect(Rules.squarePyramidBoards.map(\.count) == [55])
        let layers = Dictionary(grouping: Rules.squarePyramidBoards[0].cells, by: \.c3).mapValues(\.count)
        #expect(layers == [0: 25, 1: 16, 2: 9, 3: 4, 4: 1])
        #expect(Rules.squareFlatBoards.map { Set($0.cells.map(\.c1)).count } == [5, 6])
        #expect(Rules.squareFlatBoards.allSatisfy { Set($0.cells.map(\.c0)).count == 11 })
        #expect((Rules.squareFlatBoards + Rules.squarePyramidBoards).allSatisfy { $0.lattice == .square })
    }

    /// The shapes asked for by name are in the set: a straight five, a plus,
    /// a small and a big L, a 2×2 square, and the two diagonal ones, the
    /// staircase W and the lightning N.
    @Test func theRequestedShapesAreThere() {
        let have = Set(Rules.squareShapes.map(canonical))
        let asked = [[(0, 0), (1, 0), (2, 0), (3, 0), (4, 0)], [(1, 0), (0, 1), (1, 1), (2, 1), (1, 2)],
                     [(0, 0), (1, 0), (2, 0), (0, 1)], [(0, 0), (1, 0), (2, 0), (3, 0), (0, 1)],
                     [(0, 0), (1, 0), (0, 1), (1, 1)], [(0, 0), (1, 0), (1, 1), (2, 1), (2, 2)],
                     [(0, 0), (1, 0), (2, 0), (2, 1), (3, 1)]]
        for cells in asked {
            #expect(have.contains(canonical(square(cells))), "\(cells)")
        }
    }

    /// Fifteen different regular pieces of 3-5 balls, none the odd F shape;
    /// on the tray each has the turns its symmetry allows, in the pyramid
    /// three times as many (three plane families).
    @Test func piecesAreDifferentAndRegular() {
        #expect(Rules.squareShapes.count == 15)
        #expect(Set(Rules.squareShapes.map(canonical)).count == Rules.squareShapes.count)
        #expect(Rules.squareShapes.allSatisfy { (3...5).contains($0.count) })
        let odd = canonical(square([(1, 0), (2, 0), (0, 1), (1, 1), (1, 2)]))
        #expect(!Rules.squareShapes.map(canonical).contains(odd))
        for shape in Rules.squareShapes {
            let flat = Rules.orientations(of: shape, in: .flat, lattice: .square).count
            #expect([1, 2, 4, 8].contains(flat))
            #expect(Rules.orientations(of: shape, in: .pyramid, lattice: .square).count == 3 * flat)
        }
        let plus = square([(1, 0), (0, 1), (1, 1), (2, 1), (1, 2)])
        #expect(Rules.orientations(of: plus, in: .flat, lattice: .square).count == 1)
    }

    /// Every ball rests on four below; neighbors in the pyramid sit one ball
    /// apart; the apex touches four.
    @Test func pyramidBallsTouchLikeStackedMarbles() {
        let cells = Rules.squarePyramidBoards[0].cells
        func touching(_ point: Rules.Point) -> Int { cells.filter { $0.isNeighbor(of: point, in: .square) }.count }
        #expect(touching(.square(0, 0, layer: 4)) == 4)
        #expect(touching(.square(1, 1, layer: 1)) == 12)
        #expect(touching(.square(0, 0)) == 3)
        for one in cells {
            for other in cells where one.isNeighbor(of: other, in: .square) {
                let gap = MarblesLayout.position(one, in: .square) - MarblesLayout.position(other, in: .square)
                #expect(abs(simd_length(gap) - 1) < 0.0001)
            }
        }
    }

    /// Each plane family's two steps are one ball long and at right angles,
    /// so a flat shape keeps its shape in every one of them.
    @Test func planeStepsAreUnitAndSquare() {
        for (across, up) in Rules.squarePlanes {
            let one = MarblesLayout.position(across, in: .square), two = MarblesLayout.position(up, in: .square)
            #expect(abs(simd_length(one) - 1) < 0.0001 && abs(simd_length(two) - 1) < 0.0001)
            #expect(abs(simd_dot(one, two)) < 0.0001)
        }
    }

    /// Every pyramid placement stays inside, its balls a ball apart where
    /// the piece's are, and its distances all the flat piece's distances.
    @Test func pyramidPlacementsKeepTheirShape() {
        for board in Rules.squarePyramidBoards {
            for (piece, shape) in Rules.squareShapes.enumerated() {
                let wanted = distances(shape.map { MarblesLayout.spot($0, in: .square) }
                    .map { SIMD3<Float>(Float($0.x), Float($0.y), 0) })
                let placements = board.placements[piece]
                #expect(Set(placements).count == placements.count)
                for placement in placements {
                    #expect(Set(placement).count == shape.count)
                    #expect(placement.allSatisfy { board.cells.indices.contains($0) })
                    let got = distances(placement.map { MarblesLayout.position(board.cells[$0], in: .square) })
                    #expect(zip(got, wanted).allSatisfy { abs($0 - $1) < 0.0001 } && got.count == wanted.count)
                }
            }
        }
        let straight = Rules.squareShapes.firstIndex { canonical($0) == canonical(square((0..<5).map { ($0, 0) })) }
        #expect(straight.map { Rules.squarePyramidBoards[0].placements[$0].count } ?? 0 > 0)
    }

    private func distances(_ points: [SIMD3<Float>]) -> [Float] {
        points.indices.flatMap { one in
            points.indices.filter { $0 > one }.map { simd_length(points[$0] - points[one]) }
        }.sorted()
    }

    /// Turning four times or flipping twice is no change; a turn keeps the held ball.
    @Test func turningAndFlippingAreRealMoves() {
        let shape = Rules.squareShapes[0]
        var turned = shape
        for _ in 0..<4 { turned = Rules.turned(turned, in: .square) }
        #expect(turned == shape)
        #expect(Rules.flipped(Rules.flipped(shape, in: .square), in: .square) == shape)
        let ell = square([(0, 0), (1, 0), (2, 0), (0, 1)])
        #expect(Rules.normalized(Rules.turned(ell, in: .square)) != Rules.normalized(ell))
        let board = Rules.squareFlatBoards[0]
        let middle = board.index[.square(2, 2)] ?? 0
        #expect(Rules.cells(of: Rules.turned(ell, in: .square), holding: 1, on: middle, in: board)?[1] == middle)
    }

    // MARK: - Levels

    @Test func everyLevelIsAFillableBoard() {
        for line in [Rules.Line.flat, .pyramid] {
            for number in Self.sampled {
                let level = Rules.level(number, line: line, lattice: .square)
                let stage = Rules.stage(level: number, line: line, lattice: .square)
                #expect(level.board == stage.board)
                let all = level.fixed.merging(level.solution) { $1 }
                #expect(all.count == stage.pieces, "\(line) \(number)")
                #expect(all.values.flatMap { $0 }.sorted() == Array(0..<level.board.count), "\(line) \(number)")
                for (piece, cells) in all {
                    #expect(level.board.placements[piece].contains(cells))
                }
                #expect(Set(level.loose) == Set(level.solution.keys))
                #expect(level.loose.count == Rules.looseCount(level: number, line: line, lattice: .square))
                #expect(level.fixed.count >= 2)
            }
        }
    }

    /// Same number, same puzzle; the 90° levels aren't the 60° ones.
    @Test func levelsAreFixedBySeed() {
        for number in [1, 40, 333, 777] {
            for line in [Rules.Line.flat, .pyramid] {
                let level = Rules.level(number, line: line, lattice: .square)
                #expect(level == Rules.level(number, line: line, lattice: .square))
            }
        }
        #expect(Rules.level(7, line: .flat, lattice: .square).solution
            != Rules.level(8, line: .flat, lattice: .square).solution)
        #expect(Rules.level(1, line: .flat, lattice: .square) != Rules.level(1, line: .flat, lattice: .triangular))
    }

    /// The same promise as at 60°: three pieces at most to place in the
    /// first 40 levels, then the board and the pieces to place only grow,
    /// with at least two always fixed.
    @Test func boardsAndPiecesToPlaceOnlyGrow() {
        for line in [Rules.Line.flat, .pyramid] {
            let counts = (1...1000).map { Rules.looseCount(level: $0, line: line, lattice: .square) }
            let stages = (1...1000).map { Rules.stage(level: $0, line: line, lattice: .square) }
            #expect(counts.prefix(40).allSatisfy { $0 <= 3 })
            #expect(stages.prefix(40).allSatisfy { $0.board.count == 55 })
            #expect(zip(counts, counts.dropFirst()).allSatisfy { $0 <= $1 })
            #expect(zip(stages, stages.dropFirst()).allSatisfy {
                $0.board.count <= $1.board.count && $0.pieces <= $1.pieces
            })
            #expect(zip(counts, stages).allSatisfy { $0 <= $1.pieces - 2 })
            #expect(stages.last?.board.count == Rules.boards(line, lattice: .square).last?.count)
            #expect((counts.last ?? 0) >= 9)
        }
    }

    @Test func followingHintsSolvesTheLevel() {
        for line in [Rules.Line.flat, .pyramid] {
            for number in [1, 41, 150, 260, 420] {
                var session = Rules.Session(level: Rules.level(number, line: line, lattice: .square))
                while !session.isSolved {
                    guard case let .place(piece, cells) = session.hint else {
                        Issue.record("\(line) \(number): no placement hinted")
                        return
                    }
                    let done = session.place(piece, on: cells)
                    #expect(done)
                }
            }
        }
    }
}
