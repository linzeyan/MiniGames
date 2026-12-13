import simd
import Testing
@testable import SmallGame

struct MarblesRulesTests {
    private typealias Rules = MarblesRules

    /// Levels 1-45, then every 16th to 1000, plus both sides of every stage change.
    private static let sampled = Array(Set(Array(1...45) + Array(stride(from: 48, through: 1000, by: 16))
            + (Rules.flatStages + Rules.pyramidStages).flatMap { [$0.from - 1, $0.from] })).sorted()

    private func sixty(_ number: Int, _ mode: Rules.Mode) -> Rules.Level {
        Rules.level(number, mode: mode, lattice: .triangular)
    }

    private func emptyBoard(_ board: Rules.Board) -> [Bool] {
        [Bool](repeating: true, count: board.count)
    }

    // MARK: - Boards and pieces

    /// The first boards hold 35 balls, exactly the first seven pieces; the
    /// boards grow to a 9×7 tray and a six-layer pyramid.
    @Test func boardsGrowFromThirtyFive() {
        #expect(Rules.flatBoards.map(\.count) == [35, 42, 48, 54, 63])
        #expect(Rules.pyramidBoards.map(\.count) == [35, 46, 52, 56])
        #expect(Rules.firstSet.map { Rules.triangularShapes[$0].count }.reduce(0, +) == 35)
        #expect(Rules.triangularShapes.allSatisfy { (4...6).contains($0.count) })
        let layers = Dictionary(grouping: Rules.pyramidBoards[0].cells, by: \.c3).mapValues(\.count)
        #expect(layers == [0: 15, 1: 10, 2: 6, 3: 3, 4: 1])
        let largest = Dictionary(grouping: Rules.pyramidBoards[3].cells, by: \.c3).mapValues(\.count)
        #expect(largest == [0: 21, 1: 15, 2: 10, 3: 6, 4: 3, 5: 1])
        #expect(Set(Rules.flatBoards[4].cells.map(\.c1)).count == 9, "nine rows of seven")
    }

    /// The pyramid is face-centered packing: the apex rests on three balls,
    /// the one ball inside touches twelve.
    @Test func pyramidBallsTouchLikeStackedMarbles() {
        let cells = Rules.pyramidBoards[0].cells
        func touching(_ point: Rules.Point) -> Int { cells.filter { $0.isNeighbor(of: point, in: .triangular) }.count }
        #expect(touching(Rules.Point(0, 0, 0, 4)) == 3)
        #expect(touching(Rules.Point(1, 1, 1, 1)) == 12)
        #expect(touching(Rules.Point(4, 0, 0, 0)) == 3)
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

    /// The first set was picked for having many fillings, so a level with
    /// few pieces fixed still has room to be solved more than one way.
    @Test func bothFirstBoardsHaveAtLeastAThousandFillings() {
        var rng: SeededRandom?
        for board in [Rules.flatBoards[0], Rules.pyramidBoards[0]] {
            let count = Rules.fill(board, free: emptyBoard(board), pieces: Rules.firstSet,
                                   counting: .init(limit: 1000, keep: 0), using: &rng).count
            #expect(count == 1000, "\(board.mode)")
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
        for mode in Rules.Mode.allCases {
            for number in Self.sampled {
                let level = sixty(number, mode)
                let stage = Rules.stage(level: number, mode: mode, lattice: .triangular)
                #expect(level.board == stage.board)
                let all = level.fixed.merging(level.solution) { $1 }
                #expect(all.count == stage.pieces, "\(mode) \(number)")
                #expect(all.values.flatMap { $0 }.sorted() == Array(0..<level.board.count), "\(mode) \(number)")
                for (piece, cells) in all {
                    #expect(level.board.placements[piece].contains(cells))
                }
                #expect(Set(level.loose) == Set(level.solution.keys))
                #expect(level.fixed.count >= 2)
            }
        }
    }

    /// Players part-way through keep the levels they knew: levels 1-40 are
    /// the same puzzles as before the boards grew (fingerprints taken from
    /// the generator of 0d1eba4).
    @Test func theFirstFortyLevelsNeverChange() {
        for (mode, pinned) in [(Rules.Mode.flat, "8ab0308b45322aa3"), (.pyramid, "fc469b29df38aa31")] {
            var text = ""
            for number in 1...40 {
                text += describe(sixty(number, mode)) + "|"
            }
            var hash: UInt64 = 0xCBF2_9CE4_8422_2325
            for byte in text.utf8 {
                hash ^= UInt64(byte)
                hash = hash &* 0x100_0000_01B3
            }
            #expect(String(hash, radix: 16) == pinned, "\(mode)")
        }
        #expect(describe(sixty(1, .flat)) == "0:f15,20,21,22;1:f18,23,27,33;2:l5,10,11,16,17;"
            + "3:l19,24,28,29,34;4:f25,26,30,31,32;5:f0,1,2,3,6,7;6:f4,8,9,12,13,14")
        #expect(describe(sixty(40, .pyramid)) == "0:f28,30,33,34;1:l4,8,10,11;2:l13,14,21,23,29;"
            + "3:f5,9,12,22,24;4:f15,16,17,19,20;5:f0,1,2,3,6,7;6:l18,25,26,27,31,32")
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

    /// Anyone gets through the first 40 levels: the 35-ball boards and at
    /// most three pieces to place. Then the board and the pieces to place
    /// only grow, at least two pieces always stay fixed, and late levels
    /// leave many pieces to place.
    @Test func boardsAndPiecesToPlaceOnlyGrow() {
        for mode in Rules.Mode.allCases {
            #expect((1...40).allSatisfy { Rules.looseCount(level: $0, mode: mode, lattice: .triangular) <= 3 })
            #expect((1...40).allSatisfy { Rules.stage(level: $0, mode: mode, lattice: .triangular).board.count == 35 })
            #expect(Rules.stage(level: 41, mode: mode, lattice: .triangular).board.count > 35)
            #expect(Rules.looseCount(level: 1, mode: mode, lattice: .triangular) == 2)
            let counts = (1...1000).map { Rules.looseCount(level: $0, mode: mode, lattice: .triangular) }
            let sizes = (1...1000).map { Rules.stage(level: $0, mode: mode, lattice: .triangular).board.count }
            #expect(zip(counts, counts.dropFirst()).allSatisfy { $0 <= $1 })
            #expect(zip(sizes, sizes.dropFirst()).allSatisfy { $0 <= $1 })
            #expect((1...1000).allSatisfy {
                Rules.looseCount(level: $0, mode: mode, lattice: .triangular)
                    <= Rules.stage(level: $0, mode: mode, lattice: .triangular).pieces - 2
            })
            #expect(sizes.last == Rules.boards(mode, lattice: .triangular).last?.count)
            #expect((counts.last ?? 0) >= 9)
            for number in [25, 300] {
                #expect(sixty(number, mode).loose.count
                    == Rules.looseCount(level: number, mode: mode, lattice: .triangular))
            }
        }
    }

    // MARK: - Hints

    /// From an empty tray, following the hint piece by piece fills the board.
    @Test func followingHintsSolvesTheLevel() {
        for mode in Rules.Mode.allCases {
            for number in [1, 41, 150, 260, 420] {
                var session = Rules.Session(level: sixty(number, mode))
                while !session.isSolved {
                    guard case let .place(piece, cells) = session.hint else {
                        Issue.record("\(mode) \(number): no placement hinted")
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
        for mode in Rules.Mode.allCases {
            for number in [150, 230, 300] {
                let level = sixty(number, mode)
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
