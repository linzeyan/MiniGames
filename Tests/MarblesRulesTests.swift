import simd
import Testing
@testable import SmallGame

struct MarblesRulesTests {
    private typealias Rules = MarblesRules

    /// Levels 1-45, then every 16th to 1000, plus both sides of every stage change.
    private static let sampled = Array(Set(Array(1...45) + Array(stride(from: 48, through: 1000, by: 16))
            + (Rules.flatStages + Rules.pyramidStages).flatMap { [$0.from - 1, $0.from] })).sorted()

    private func sixty(_ number: Int, _ line: Rules.Line) -> Rules.Level {
        Rules.level(number, line: line, lattice: .triangular)
    }

    private func emptyBoard(_ board: Rules.Board) -> [Bool] {
        [Bool](repeating: true, count: board.count)
    }

    // MARK: - Boards and pieces

    /// Level 1 already plays on a large board (players found the small ones'
    /// marbles too big): five rows of eleven and a flat-topped pyramid; late
    /// levels add a sixth row, its nudged rows one short so both sides line
    /// up, and the pyramid's last two layers.
    @Test func boardsAreLargeFromLevelOne() {
        #expect(Rules.flatBoards.map(\.count) == [55, 63])
        #expect(Rules.pyramidBoards.map(\.count) == [52, 56])
        #expect(Rules.triangularShapes.allSatisfy { (4...6).contains($0.count) })
        let rows = Dictionary(grouping: Rules.flatBoards[1].cells, by: \.c1).mapValues(\.count)
        #expect(rows == [0: 11, 1: 10, 2: 11, 3: 10, 4: 11, 5: 10])
        let firstRows = Dictionary(grouping: Rules.flatBoards[0].cells, by: \.c1).mapValues(\.count)
        #expect(firstRows == [0: 11, 1: 11, 2: 11, 3: 11, 4: 11])
        let layers = Dictionary(grouping: Rules.pyramidBoards[0].cells, by: \.c3).mapValues(\.count)
        #expect(layers == [0: 21, 1: 15, 2: 10, 3: 6])
        let largest = Dictionary(grouping: Rules.pyramidBoards[1].cells, by: \.c3).mapValues(\.count)
        #expect(largest == [0: 21, 1: 15, 2: 10, 3: 6, 4: 3, 5: 1])
    }

    /// A stage's piece count is the only one whose balls can add up to its
    /// board, in both layouts: a level swapping one drawn piece for another
    /// of its size still has the stage's number of pieces.
    @Test func eachBoardTakesExactlyItsStagesPieces() {
        for lattice in Rules.Lattice.allCases {
            let sizes = Rules.shapes(lattice).map(\.count)
            var reach: Set<[Int]> = [[0, 0]]
            for size in sizes {
                for state in reach { reach.insert([state[0] + 1, state[1] + size]) }
            }
            for line in [Rules.Line.flat, .pyramid] {
                for stage in Rules.stages(line, lattice: lattice) {
                    let counts = reach.filter { $0[1] == stage.board.count }.map { $0[0] }
                    #expect(counts == [stage.pieces], "\(lattice) \(line) \(stage.board.count)")
                }
            }
        }
    }

    /// The pyramid is face-centered packing: the apex rests on three balls,
    /// a ball inside touches twelve; the flat-topped board is the same
    /// pyramid with its top two layers off.
    @Test func pyramidBallsTouchLikeStackedMarbles() {
        let cells = Rules.pyramidBoards[1].cells
        func touching(_ point: Rules.Point) -> Int { cells.filter { $0.isNeighbor(of: point, in: .triangular) }.count }
        #expect(touching(Rules.Point(0, 0, 0, 5)) == 3)
        #expect(touching(Rules.Point(1, 1, 2, 1)) == 12)
        #expect(touching(Rules.Point(5, 0, 0, 0)) == 3)
        #expect(Set(Rules.pyramidBoards[0].cells) == Set(cells.filter { $0.c3 < 4 }))
        for (one, other) in zip(cells, cells.dropFirst()) where one.isNeighbor(of: other, in: .triangular) {
            let gap = MarblesLayout.position(one, in: .triangular) - MarblesLayout.position(other, in: .triangular)
            #expect(abs(simd_length(gap) - 1) < 0.0001, "neighbors sit one ball apart")
        }
    }

    /// No piece is so symmetric it slips in every which way: all but one
    /// have 12 ways to lie on the flat tray, one has a mirror and 6; in the
    /// pyramid each lies those ways in any of the four plane directions.
    @Test func everyPieceHasItsFullSetOfTurns() {
        let turns = Rules.triangularShapes.map { Rules.orientations(of: $0, in: .flat, lattice: .triangular).count }
        #expect(turns.filter { $0 == 12 }.count == Rules.triangularShapes.count - 1)
        #expect(turns.filter { $0 == 6 }.count == 1)
        for (shape, flat) in zip(Rules.triangularShapes, turns) {
            #expect(Rules.orientations(of: shape, in: .pyramid, lattice: .triangular).count == 4 * flat)
        }
    }

    /// However a piece is turned or flipped it never matches another one.
    @Test func everyPieceIsDifferent() {
        let canonical = Rules.triangularShapes.map { shape in
            Rules.orientations(of: shape, in: .flat, lattice: .triangular)
                .min { $0.lexicographicallyPrecedes($1) } ?? []
        }
        #expect(Rules.triangularShapes.count == 13)
        #expect(Set(canonical).count == Rules.triangularShapes.count)
    }

    /// The pieces a stage draws fill its board many ways, in both layouts,
    /// so a late level with few pieces fixed can be solved more than one way.
    @Test func everyStagesPiecesFillItsBoardManyWays() {
        var rng: SeededRandom?
        for lattice in Rules.Lattice.allCases {
            for line in [Rules.Line.flat, .pyramid] {
                for stage in Rules.stages(line, lattice: lattice) {
                    let level = Rules.level(stage.from, line: line, lattice: lattice)
                    let pieces = level.fixed.keys.sorted() + level.loose
                    let count = Rules.fill(stage.board, free: emptyBoard(stage.board), pieces: pieces,
                                           counting: .init(limit: 10, keep: 0), using: &rng).count
                    #expect(count == 10, "\(lattice) \(line) \(stage.board.count)")
                }
            }
        }
    }

    /// Every pyramid placement is a real, connected piece inside the pyramid:
    /// its balls touch the same way the piece's do.
    @Test func pyramidPlacementsStayInsideAndKeepTheirShape() {
        for board in Rules.pyramidBoards {
            let cells = board.cells
            for (piece, shape) in Rules.triangularShapes.enumerated() {
                let bonds = bondCount(shape)
                let placements = board.placements[piece]
                #expect(!placements.isEmpty)
                #expect(Set(placements).count == placements.count)
                for placement in placements {
                    #expect(Set(placement).count == shape.count)
                    #expect(placement.allSatisfy { cells.indices.contains($0) })
                    #expect(bondCount(placement.map { cells[$0] }) == bonds)
                }
            }
        }
    }

    private func bondCount(_ points: [Rules.Point]) -> Int {
        points.indices.flatMap { one in
            points.indices.filter { $0 > one && points[$0].isNeighbor(of: points[one], in: .triangular) }
        }.count
    }

    /// Turning six times or flipping twice is no change; a turn keeps a ball
    /// where it was held.
    @Test func turningAndFlippingAreRealMoves() {
        let shape = Rules.triangularShapes[0]
        var turned = shape
        for _ in 0..<6 { turned = Rules.turned(turned, in: .triangular) }
        #expect(turned == shape)
        #expect(Rules.flipped(Rules.flipped(shape, in: .triangular), in: .triangular) == shape)
        #expect(Rules.normalized(Rules.turned(shape, in: .triangular)) != Rules.normalized(shape))
        let board = Rules.flatBoards[0]
        let middle = board.index[.axial(1, 3)] ?? 0
        let cells = Rules.cells(of: Rules.turned(shape, in: .triangular), holding: 1, on: middle, in: board)
        #expect(cells?[1] == middle)
    }

    // MARK: - Levels

    /// Every sampled level of both lines, on every board size, is a real
    /// filling: its pieces cover every ball once, each placement is the
    /// piece's own, and the stage's number of pieces is used.
    @Test func everyLevelIsAFillableBoard() {
        for line in [Rules.Line.flat, .pyramid] {
            for number in Self.sampled {
                let level = sixty(number, line)
                let stage = Rules.stage(level: number, line: line, lattice: .triangular)
                #expect(level.board == stage.board)
                let all = level.fixed.merging(level.solution) { $1 }
                #expect(all.count == stage.pieces, "\(line) \(number)")
                #expect(all.values.flatMap { $0 }.sorted() == Array(0..<level.board.count), "\(line) \(number)")
                for (piece, cells) in all {
                    #expect(level.board.placements[piece].contains(cells))
                }
                #expect(Set(level.loose) == Set(level.solution.keys))
                #expect(level.fixed.count >= 2)
            }
        }
    }

    /// Players part-way through keep the levels they knew: levels 1-40 of
    /// every line stay the same puzzles (fingerprints pinned 2026-12-13,
    /// when level 1 moved to the large boards; the triangle lines 2026-12-22,
    /// the 90° ones again 2026-12-24 when flat and stacked became two lines
    /// before either had shipped).
    @Test func theFirstFortyLevelsNeverChange() {
        let pinned: [(Rules.Lattice, Rules.Line, String)] = [
            (.triangular, .flat, "2c1ea41bc5b163c7"), (.triangular, .pyramid, "8048af333be6e766"),
            (.square, .flat, "8ac2c62b234e65dd"), (.square, .pyramid, "c26ac4bbcae5c05"),
            (.triangular, .triangle, "17de7fcb539749ce"), (.square, .triangle, "3347517cd480831f"),
            (.square, .triangleStack, "c2f3a9cfac44aabe")
        ]
        for (lattice, line, fingerprint) in pinned {
            var text = ""
            for number in 1...40 {
                text += describe(Rules.level(number, line: line, lattice: lattice)) + "|"
            }
            var hash: UInt64 = 0xCBF2_9CE4_8422_2325
            for byte in text.utf8 {
                hash ^= UInt64(byte)
                hash = hash &* 0x100_0000_01B3
            }
            #expect(String(hash, radix: 16) == fingerprint, "\(lattice) \(line)")
        }
        #expect(describe(sixty(1, .flat)) == "2:f23,34,35,36,47;3:f3,4,14,15,27;4:f9,10,19,20,21;"
            + "5:f5,6,7,8,16,17;6:f0,1,2,12,13,24;7:l25,26,37,48,49;8:f30,31,39,40,42;"
            + "10:f32,41,43,52,53,54;11:l11,22,33,44,45,46;12:f18,28,29,38,50,51")
        #expect(describe(Rules.level(40, line: .pyramid, lattice: .square)) == "0:f0,25,41,50,54;"
            + "2:f8,13,18,23,24;3:f33,37,38,39;5:l12,35,40,49,53;6:l26,27,28,30,32;7:f10,15,20,21,22;"
            + "8:f1,2,3,6,7;10:f4,9,14,19;11:l31,36,42,46;12:f11,16,17;13:f43,45,47,51,52;14:f5,29,34,44,48")
    }

    private func describe(_ level: Rules.Level) -> String {
        level.fixed.merging(level.solution) { $1 }.keys.sorted().map { piece in
            let cells = level.fixed[piece] ?? level.solution[piece] ?? []
            return "\(piece):\(level.fixed[piece] != nil ? "f" : "l")" + cells.map(String.init).joined(separator: ",")
        }.joined(separator: ";")
    }

    /// Level N is the same puzzle for everyone, and the two lines differ.
    @Test func levelsAreFixedBySeed() {
        for number in [1, 40, 333, 777] {
            #expect(sixty(number, .flat) == sixty(number, .flat))
            #expect(sixty(number, .pyramid) == sixty(number, .pyramid))
        }
        #expect(sixty(7, .flat).solution != sixty(8, .flat).solution)
        #expect(sixty(300, .flat).solution != sixty(301, .flat).solution)
    }

    /// Anyone gets through the first 40 levels: the first board, with at
    /// most three pieces to place. Then the board and the pieces to place
    /// only grow, at least two pieces always stay fixed, and late levels
    /// leave many pieces to place.
    @Test func boardsAndPiecesToPlaceOnlyGrow() {
        for line in [Rules.Line.flat, .pyramid] {
            let first = Rules.boards(line, lattice: .triangular)[0]
            #expect((1...40).allSatisfy { Rules.looseCount(level: $0, line: line, lattice: .triangular) <= 3 })
            #expect((1...40).allSatisfy { Rules.stage(level: $0, line: line, lattice: .triangular).board == first })
            #expect(Rules.looseCount(level: 1, line: line, lattice: .triangular) == 2)
            let counts = (1...1000).map { Rules.looseCount(level: $0, line: line, lattice: .triangular) }
            let sizes = (1...1000).map { Rules.stage(level: $0, line: line, lattice: .triangular).board.count }
            #expect(zip(counts, counts.dropFirst()).allSatisfy { $0 <= $1 })
            #expect(zip(sizes, sizes.dropFirst()).allSatisfy { $0 <= $1 })
            #expect((1...1000).allSatisfy {
                Rules.looseCount(level: $0, line: line, lattice: .triangular)
                    <= Rules.stage(level: $0, line: line, lattice: .triangular).pieces - 2
            })
            #expect(sizes.last == Rules.boards(line, lattice: .triangular).last?.count)
            #expect((counts.last ?? 0) >= 9)
            for number in [25, 300] {
                #expect(sixty(number, line).loose.count
                    == Rules.looseCount(level: number, line: line, lattice: .triangular))
            }
        }
    }

    // MARK: - Hints

    /// From an empty tray, following the hint piece by piece fills the board.
    @Test func followingHintsSolvesTheLevel() {
        for line in [Rules.Line.flat, .pyramid] {
            for number in [1, 41, 150, 260, 420] {
                var session = Rules.Session(level: sixty(number, line))
                while !session.isSolved {
                    guard case let .place(piece, cells) = session.hint else {
                        Issue.record("\(line) \(number): no placement hinted")
                        return
                    }
                    let done = session.place(piece, on: cells)
                    #expect(done)
                }
                #expect(session.hint == nil)
            }
        }
    }

    /// A board that can't be finished anymore gets a "take this out" hint,
    /// and taking that piece out makes it finishable again.
    @Test func aDeadBoardHintsWhichPieceToTakeOut() throws {
        var checked = 0
        for line in [Rules.Line.flat, .pyramid] {
            for number in [150, 230, 300] {
                let level = sixty(number, line)
                var session = Rules.Session(level: level)
                let piece = try #require(level.loose.first)
                let blocking = level.board.placements[piece].first { cells in
                    guard session.fits(piece, on: cells) else { return false }
                    var trial = session
                    _ = trial.place(piece, on: cells)
                    if case .remove = trial.hint { return true }
                    return false
                }
                guard let blocking else { continue }
                let done = session.place(piece, on: blocking)
                #expect(done)
                #expect(session.hint == .remove(piece: piece))
                let removed = session.remove(piece)
                #expect(removed)
                if case .place = session.hint {} else { Issue.record("removal should make it finishable") }
                checked += 1
            }
        }
        #expect(checked >= 4)
    }

    // MARK: - Session

    /// Fixed pieces' balls are taken; a refused move leaves nothing to undo;
    /// restart can be undone.
    @Test func sessionPlacesUndoesAndRestarts() throws {
        let level = sixty(30, .flat)
        var session = Rules.Session(level: level)
        let piece = try #require(level.loose.first)
        let cells = try #require(level.solution[piece])
        let fixedCell = try #require(level.fixed.values.first?.first)
        let overlapping = level.board.placements[piece].first { $0.contains(fixedCell) }
        let done = session.place(piece, on: try #require(overlapping))
        #expect(!done)
        #expect(!session.canUndo)
        let placed = session.place(piece, on: cells)
        #expect(placed)
        #expect(session.owner[cells[0]] == piece)
        #expect(!session.tray.contains(piece))
        session.restart()
        #expect(session.placed.isEmpty)
        session.undo()
        #expect(session.placed[piece] == cells)
        session.undo()
        #expect(session.placed.isEmpty && !session.canUndo)
    }

    @Test func placingEveryLoosePieceSolves() {
        let level = sixty(12, .pyramid)
        var session = Rules.Session(level: level)
        for (piece, cells) in level.solution {
            #expect(!session.isSolved)
            let done = session.place(piece, on: cells)
            #expect(done)
        }
        #expect(session.isSolved)
    }
}
