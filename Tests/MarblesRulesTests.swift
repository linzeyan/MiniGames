import simd
import Testing
@testable import SmallGame

struct MarblesRulesTests {
    private typealias Rules = MarblesRules

    private static let sampled = Array(1...60) + Array(stride(from: 64, through: 500, by: 8))

    private func emptyBoard(_ mode: Rules.Mode) -> [Bool] {
        [Bool](repeating: true, count: Rules.board(mode).count)
    }

    // MARK: - Boards and pieces

    /// Both boards hold 35 balls, and the seven pieces have exactly that
    /// many: one set fills either board.
    @Test func bothBoardsHoldExactlyThePieces() {
        #expect(Rules.flatBoard.count == 35)
        #expect(Rules.pyramidBoard.count == 35)
        #expect(Rules.shapes.map(\.count).reduce(0, +) == 35)
        #expect(Rules.shapes.allSatisfy { (4...6).contains($0.count) })
        let layers = Dictionary(grouping: Rules.pyramidBoard.cells, by: \.c3).mapValues(\.count)
        #expect(layers == [0: 15, 1: 10, 2: 6, 3: 3, 4: 1])
    }

    /// The pyramid is face-centered packing: the apex rests on three balls,
    /// the one ball inside touches twelve.
    @Test func pyramidBallsTouchLikeStackedMarbles() {
        let cells = Rules.pyramidBoard.cells
        func touching(_ point: Rules.Point) -> Int { cells.filter { $0.isNeighbor(of: point) }.count }
        #expect(touching(Rules.Point(0, 0, 0, 4)) == 3)
        #expect(touching(Rules.Point(1, 1, 1, 1)) == 12)
        #expect(touching(Rules.Point(4, 0, 0, 0)) == 3)
        for (one, other) in zip(cells, cells.dropFirst()) where one.isNeighbor(of: other) {
            let gap = MarblesLayout.position(one) - MarblesLayout.position(other)
            #expect(abs(simd_length(gap) - 1) < 0.0001, "neighbors sit one ball apart")
        }
    }

    /// No piece is so symmetric it slips in every which way: six have 12
    /// ways to lie on the flat tray, one has a mirror and 6; in the pyramid
    /// each lies those ways in any of the four plane directions.
    @Test func everyPieceHasItsFullSetOfTurns() {
        let turns = Rules.shapes.map { Rules.orientations(of: $0, in: .flat).count }
        #expect(turns.sorted() == [6, 12, 12, 12, 12, 12, 12])
        for (shape, flat) in zip(Rules.shapes, turns) {
            #expect(Rules.orientations(of: shape, in: .pyramid).count == 4 * flat)
        }
        #expect(Set(Rules.shapes.map { Rules.orientations(of: $0, in: .flat).min { $0.lexicographicallyPrecedes($1) } })
            .count == 7, "seven different pieces")
    }

    /// The set was picked for having many fillings, so a level with few
    /// pieces fixed still has room to be solved more than one way.
    @Test func bothBoardsHaveAtLeastAThousandFillings() {
        var rng: SeededRandom?
        for mode in Rules.Mode.allCases {
            let count = Rules.fill(mode, free: emptyBoard(mode), pieces: Array(0..<7),
                                   counting: .init(limit: 1000, keep: 0), using: &rng).count
            #expect(count == 1000, "\(mode)")
        }
    }

    /// Every pyramid placement is a real, connected piece inside the pyramid:
    /// its balls touch the same way the piece's do.
    @Test func pyramidPlacementsStayInsideAndKeepTheirShape() {
        let cells = Rules.pyramidBoard.cells
        for (piece, shape) in Rules.shapes.enumerated() {
            let bonds = bondCount(shape)
            let placements = Rules.placements(piece, in: .pyramid)
            #expect(!placements.isEmpty)
            #expect(Set(placements).count == placements.count)
            for placement in placements {
                #expect(Set(placement).count == shape.count)
                #expect(placement.allSatisfy { cells.indices.contains($0) })
                #expect(bondCount(placement.map { cells[$0] }) == bonds)
            }
        }
    }

    private func bondCount(_ points: [Rules.Point]) -> Int {
        points.indices.flatMap { one in points.indices.filter { $0 > one && points[$0].isNeighbor(of: points[one]) } }
            .count
    }

    /// Turning six times or flipping twice is no change; a turn keeps a ball
    /// where it was held.
    @Test func turningAndFlippingAreRealMoves() {
        let shape = Rules.shapes[0]
        var turned = shape
        for _ in 0..<6 { turned = Rules.turned(turned) }
        #expect(turned == shape)
        #expect(Rules.flipped(Rules.flipped(shape)) == shape)
        #expect(Rules.normalized(Rules.turned(shape)) != Rules.normalized(shape))
        let middle = Rules.flatBoard.index[.axial(1, 3)] ?? 0
        let cells = Rules.cells(of: Rules.turned(shape), holding: 1, on: middle)
        #expect(cells?[1] == middle)
    }

    // MARK: - Levels

    /// Every sampled level of both lines is a real filling: fixed and loose
    /// pieces cover every ball once, and each placement is the piece's own.
    @Test func everyLevelIsAFillableBoard() {
        for mode in Rules.Mode.allCases {
            for number in Self.sampled {
                let level = Rules.level(number, mode: mode)
                let all = level.fixed.merging(level.solution) { $1 }
                #expect(all.count == 7)
                #expect(all.values.flatMap { $0 }.sorted() == Array(0..<35), "\(mode) \(number)")
                for (piece, cells) in all {
                    #expect(Rules.placements(piece, in: mode).contains(cells))
                }
                #expect(Set(level.loose) == Set(level.solution.keys))
            }
        }
    }

    /// Level N is the same puzzle for everyone, and the two lines differ.
    @Test func levelsAreFixedBySeed() {
        for number in [1, 40, 333] {
            #expect(Rules.level(number, mode: .flat) == Rules.level(number, mode: .flat))
            #expect(Rules.level(number, mode: .pyramid) == Rules.level(number, mode: .pyramid))
        }
        #expect(Rules.level(7, mode: .flat).solution != Rules.level(8, mode: .flat).solution)
    }

    /// Anyone gets through the first 40 levels: at most three pieces to
    /// place; then it only gets harder, never to an empty board.
    @Test func piecesToPlaceGrowSlowly() {
        #expect((1...40).allSatisfy { Rules.looseCount(level: $0) <= 3 })
        #expect(Rules.looseCount(level: 1) == 2)
        let counts = (1...600).map(Rules.looseCount)
        #expect(zip(counts, counts.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(counts.last == 6)
        for mode in Rules.Mode.allCases {
            #expect(Rules.level(25, mode: mode).loose.count == Rules.looseCount(level: 25))
        }
    }

    // MARK: - Hints

    /// From an empty tray, following the hint piece by piece fills the board.
    @Test func followingHintsSolvesTheLevel() {
        for mode in Rules.Mode.allCases {
            for number in [1, 41, 150, 260] {
                var session = Rules.Session(level: Rules.level(number, mode: mode))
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
                let level = Rules.level(number, mode: mode)
                var session = Rules.Session(level: level)
                let piece = try #require(level.loose.first)
                let blocking = Rules.placements(piece, in: mode).first { cells in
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
        let level = Rules.level(30, mode: .flat)
        var session = Rules.Session(level: level)
        let piece = try #require(level.loose.first)
        let cells = try #require(level.solution[piece])
        let fixedCell = try #require(level.fixed.values.first?.first)
        let overlapping = Rules.placements(piece, in: .flat).first { $0.contains(fixedCell) }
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
        let level = Rules.level(12, mode: .pyramid)
        var session = Rules.Session(level: level)
        for (piece, cells) in level.solution {
            #expect(!session.isSolved)
            let done = session.place(piece, on: cells)
            #expect(done)
        }
        #expect(session.isSolved)
    }
}
