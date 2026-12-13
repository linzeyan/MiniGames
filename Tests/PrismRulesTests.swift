import Testing
@testable import SmallGame

struct PrismRulesTests {
    private typealias Rules = PrismRules
    private typealias Cell = PrismRules.Cell
    private typealias Light = PrismRules.Light

    private func at(_ x: Int, _ y: Int) -> Cell { Cell(x: x, y: y) }

    /// Pieces as (cell, kind, turn); everything but mirrors is fixed.
    private func board(_ width: Int, _ height: Int, _ pieces: [(Cell, PrismRules.Kind, Int)]) -> PrismRules.Board {
        var board = PrismRules.Board(width: width, height: height)
        for (cell, kind, turn) in pieces {
            board[cell] = PrismRules.Piece(kind: kind, turn: turn, isFixed: kind != .mirror)
        }
        return board
    }

    private func received(_ board: PrismRules.Board, _ x: Int, _ y: Int) -> Light {
        Rules.trace(board).received[board.index(Cell(x: x, y: y))]
    }

    /// Both faces of a mirror reflect: `/` turns a beam going right upward,
    /// `\` turns it downward, and every heading comes back out turned.
    @Test func mirrorsTurnTheBeamEitherWay() {
        #expect((0..<4).map { Rules.reflect($0, turn: 0) } == [1, 0, 3, 2])
        #expect((0..<4).map { Rules.reflect($0, turn: 1) } == [3, 2, 1, 0])
        let up = board(3, 3, [(at(0, 1), .source, 1), (at(2, 1), .mirror, 0), (at(2, 2), .lantern(.white), 0),
                              (at(2, 0), .lantern(.white), 0)])
        #expect(received(up, 2, 2) == .white && received(up, 2, 0).isEmpty)
        var down = up
        down[Cell(x: 2, y: 1)]?.turn = 1
        #expect(received(down, 2, 0) == .white && received(down, 2, 2).isEmpty)
    }

    /// A half-mirror lights both ways at once: on through, and aside.
    @Test func halfMirrorsSplitOneBeamIntoTwo() {
        let split = board(4, 3, [(at(0, 1), .source, 1), (at(2, 1), .splitter, 0), (at(3, 1), .lantern(.white), 0),
                                 (at(2, 2), .lantern(.white), 0)])
        #expect(Rules.isSolved(split))
    }

    /// White into a prism's back fans out red straight on, green to the left,
    /// blue to the right. From any other side, or colored, light just passes.
    @Test func prismsFanOutWhiteOnlyThroughTheirBack() {
        let fan = board(5, 5, [(at(0, 2), .source, 1), (at(2, 2), .prism, 1), (at(4, 2), .lantern(.red), 0),
                               (at(2, 4), .lantern(.green), 0), (at(2, 0), .lantern(.blue), 0)])
        #expect(Rules.isSolved(fan))
        var sideways = fan
        sideways[Cell(x: 2, y: 2)]?.turn = 0
        #expect(received(sideways, 4, 2) == .white && received(sideways, 2, 4).isEmpty)
        var red = fan
        red[Cell(x: 1, y: 2)] = PrismRules.Piece(kind: .filter(.red))
        #expect(received(red, 4, 2) == .red && received(red, 2, 4).isEmpty && received(red, 2, 0).isEmpty)
    }

    /// Cellophane lets only its own color through: white comes out tinted,
    /// its own color passes, any other color is stopped.
    @Test func cellophaneLetsOnlyItsColorThrough() {
        let tinted = board(4, 1, [(at(0, 0), .source, 1), (at(1, 0), .filter(.red), 0), (at(3, 0), .lantern(.red), 0)])
        #expect(Rules.isSolved(tinted))
        var twice = tinted
        twice[Cell(x: 2, y: 0)] = PrismRules.Piece(kind: .filter(.red))
        #expect(received(twice, 3, 0) == .red)
        twice[Cell(x: 2, y: 0)] = PrismRules.Piece(kind: .filter(.green))
        #expect(received(twice, 3, 0).isEmpty)
    }

    /// Light adds up in a lantern: red and green make yellow. Red alone, or
    /// with white mixed in, isn't yellow — the lantern stays dark.
    @Test func lanternsMixTheLightThatReachesThem() {
        let mixed = board(5, 5, [(at(0, 2), .source, 1), (at(1, 2), .filter(.red), 0), (at(2, 0), .source, 0),
                                 (at(2, 1), .filter(.green), 0), (at(2, 2), .lantern([.red, .green]), 0)])
        #expect(Rules.isSolved(mixed))
        var white = mixed
        white[Cell(x: 2, y: 1)] = nil
        #expect(received(white, 2, 2) == .white)
        #expect(!Rules.isSolved(white))
        var red = mixed
        red[Cell(x: 2, y: 0)] = nil
        #expect(received(red, 2, 2) == .red)
        #expect(!Rules.isSolved(red))
    }

    /// A lantern takes the beam that hits it: nothing goes on to light the
    /// one behind it.
    @Test func lanternsStopTheLight() {
        let row = board(5, 1, [(at(0, 0), .source, 1), (at(2, 0), .lantern(.white), 0),
                               (at(4, 0), .lantern(.white), 0)])
        #expect(received(row, 2, 0) == .white && received(row, 4, 0).isEmpty)
    }

    /// A beam bent back onto its own path stops instead of circling forever.
    @Test func aLoopingBeamStops() {
        let loop = board(5, 5, [(at(0, 1), .source, 1), (at(1, 1), .splitter, 1), (at(3, 1), .mirror, 0),
                                (at(3, 3), .mirror, 1), (at(1, 3), .mirror, 0)])
        let trace = Rules.trace(loop)
        #expect(trace.segments.count < 12)
        #expect(trace.crossings[loop.index(Cell(x: 2, y: 1))] == 1 << (1 * 4))
    }

    // MARK: - Levels

    private static let sample = Array(1...60) + Array(stride(from: 64, through: 500, by: 8))
    private static let strictSample = sample.filter { $0 >= Rules.strictFrom }

    /// Every level is dealt dark, and the way it was built lights it: each
    /// move of the solution is allowed, one after another — and from level
    /// 41 it also puts down every tray piece and lights every optic. The
    /// first sixty in full, then every eighth to 500.
    @Test func everyLevelIsDealtDarkAndCanBeLit() {
        for level in Self.sample {
            let dealt = Rules.level(level)
            #expect(dealt.board.mustUseAll == (level >= Rules.strictFrom), "level \(level)")
            #expect(!Rules.lanternsLit(dealt.board), "level \(level)")
            var board = dealt.board
            for move in dealt.solution {
                guard let next = Rules.apply(move, to: board) else {
                    Issue.record("level \(level): \(move) refused")
                    break
                }
                board = next
            }
            #expect(Rules.isSolved(board), "level \(level)")
        }
    }

    /// A level is the same board on every device and every replay.
    @Test func levelsAreFixedByTheirNumber() {
        #expect(Rules.level(37).board == Rules.level(37).board)
        #expect(Rules.level(37).solution == Rules.level(37).solution)
        #expect(Rules.level(37).board != Rules.level(38).board)
    }

    /// The first ten teach turning: no tray, only fixed pieces to turn. From
    /// level 11 the tray teaches placing.
    @Test func theFirstTenLevelsOnlyTurn() {
        for level in 1...Rules.tutorialLevels {
            let board = Rules.level(level).board
            #expect(board.tray.isEmpty, "level \(level)")
            #expect(board.cells.contains { $0?.isFixed == true && $0?.kind.isRotatable == true }, "level \(level)")
        }
        #expect(!Rules.level(Rules.tutorialLevels + 1).board.tray.isEmpty)
    }

    /// Levels 1–40 are for anyone: at most three pieces to place, lit
    /// lanterns are enough, at most two lanterns and no mixed colors.
    @Test func theFirstFortyLevelsStaySmall() {
        for level in 1...DifficultyCurve.easyUntil {
            let board = Rules.level(level).board
            #expect(board.tray.count <= 3, "level \(level)")
            #expect(!board.mustUseAll, "level \(level)")
            #expect(board.lanterns.count <= 2, "level \(level)")
            #expect(board.lanterns.allSatisfy { $0.target.hues != 2 }, "level \(level)")
        }
    }

    /// Never an easier level than the one before: every knob holds or grows,
    /// up to seven pieces to place and four lanterns. (At level 11 one of the
    /// tutorial's two fixed pieces moves into the tray: still two pieces.)
    @Test func difficultyOnlyRises() {
        func knobs(_ level: Int) -> [Int] {
            let size = Rules.size(level: level)
            let pieces = Rules.trayPieces(level: level) + Rules.fixedPieces(level: level)
            return [Rules.trayPieces(level: level), pieces, Rules.lanterns(level: level),
                    Rules.mixedLanterns(level: level), Rules.walls(level: level),
                    size.width, size.height, Rules.kinds(level: level).count]
        }
        for level in 2...600 {
            #expect(zip(knobs(level), knobs(level - 1)).allSatisfy { $0 >= $1 }, "level \(level)")
        }
        #expect(Rules.trayPieces(level: 400) == 7 && Rules.lanterns(level: 400) == 4)
        #expect(Rules.mixedLanterns(level: Rules.mixesFrom - 1) == 0 && Rules.mixedLanterns(level: Rules.mixesFrom) > 0)
        #expect(Rules.walls(level: Rules.strictFrom) > Rules.walls(level: Rules.strictFrom - 1))
    }

    /// Levels 1–40 are the same boards and solutions they were before the
    /// stricter rule: a player halfway through them meets nothing new.
    @Test func theFirstFortyLevelsAreUnchanged() {
        func code(_ kind: PrismRules.Kind) -> String {
            switch kind {
            case .wall: "W"
            case .source: "S"
            case .lantern(let light): "L\(light.rawValue)"
            case .mirror: "M"
            case .splitter: "H"
            case .prism: "P"
            case .filter(let light): "F\(light.rawValue)"
            }
        }
        func code(_ move: PrismRules.Move) -> String {
            switch move {
            case let .place(slot, cell): "p\(slot)@\(cell.x).\(cell.y)"
            case .rotate(let cell): "r\(cell.x).\(cell.y)"
            case let .move(from, to): "m\(from.x).\(from.y)>\(to.x).\(to.y)"
            case .takeBack(let cell): "t\(cell.x).\(cell.y)"
            }
        }
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for level in 1...(Rules.strictFrom - 1) {
            let dealt = Rules.level(level)
            let pieces = (dealt.board.cells + dealt.board.tray).map { piece in
                piece.map { "\(code($0.kind))\($0.turn)\($0.isFixed ? 1 : 0)" } ?? "-"
            }
            for byte in (pieces + dealt.solution.map(code)).joined(separator: ",").utf8 {
                hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3
            }
        }
        #expect(String(hash, radix: 16) == "5a00339e0e3a884b")
    }

    // MARK: - Use every piece (level 41 on)

    /// A half-mirror lights the lantern above it and sends the rest off the
    /// board's right edge; one spare mirror in the tray.
    private func lit(withSpare spare: Bool, strict: Bool) -> PrismRules.Board {
        var lit = board(4, 4, [(at(0, 1), .source, 1), (at(2, 1), .splitter, 0), (at(2, 3), .lantern(.white), 0)])
        lit.tray = spare ? [PrismRules.Piece(kind: .mirror)] : []
        lit.mustUseAll = strict
        return lit
    }

    /// Before level 41 lit lanterns clear the level, spare piece or not;
    /// from 41 a piece left in the tray holds it back, and says so.
    @Test func fromLevel41ATrayPieceLeftOverIsNotAClear() {
        #expect(Rules.isSolved(lit(withSpare: true, strict: false)))
        let strict = lit(withSpare: true, strict: true)
        let trace = Rules.trace(strict)
        #expect(Rules.lanternsLit(strict, trace) && !Rules.isSolved(strict, trace))
        #expect(Rules.shortfall(strict, trace) == .trayLeft)
        #expect(Rules.isSolved(lit(withSpare: false, strict: true)))
    }

    /// From 41 a piece set down in the dark holds the level back and is
    /// named; put on a beam where it does no harm, the level clears.
    @Test func fromLevel41EveryPieceMustBeInTheLight() {
        var session = Rules.Session(start: lit(withSpare: true, strict: true))
        let parked = session.apply(.place(slot: 0, at: at(0, 3)))
        let trace = Rules.trace(session.board)
        #expect(parked && Rules.lanternsLit(session.board, trace) && !Rules.isSolved(session.board, trace))
        #expect(Rules.shortfall(session.board, trace) == .dark([session.board.index(at(0, 3))]))
        let moved = session.apply(.move(from: at(0, 3), to: at(3, 1)))
        #expect(moved && Rules.isSolved(session.board), "on the beam heading off the board it harms nothing")
    }

    /// From level 41 the tray holds exactly the solution's pieces — no
    /// decoys — and leaving any one of them out never clears the level.
    @Test func fromLevel41EveryTrayPieceIsNeeded() {
        for level in Self.strictSample {
            let dealt = Rules.level(level)
            let placed = dealt.solution.compactMap { move -> Int? in
                if case .place(let slot, _) = move { slot } else { nil }
            }
            #expect(placed.sorted() == Array(dealt.board.tray.indices), "level \(level)")
            for slot in placed {
                let without = dealt.solution.filter { move in
                    if case .place(slot, _) = move { false } else { true }
                }
                #expect(!Rules.isSolved(Rules.replay(without, on: dealt.board)), "level \(level) slot \(slot)")
            }
        }
    }

    /// The pots stand where shortcuts would run: from level 41 no board one
    /// move from the solution lights every lantern with a tray piece left
    /// over (which would leave that piece free to park on any harmless beam).
    @Test func fromLevel41WallsBlockOneMoveShortcuts() {
        for level in [41, 97, 201, 313, 400] {
            let dealt = Rules.level(level)
            let solved = Rules.replay(dealt.solution, on: dealt.board)
            let lifted = solved.cells.indices.filter { solved.cells[$0].map { !$0.isFixed } ?? false }
            #expect(Rules.shortcuts(of: solved, lifted: lifted).isEmpty, "level \(level)")
            #expect(solved.cells.filter { $0?.kind == .wall }.count == Rules.walls(level: level), "level \(level)")
        }
    }

    // MARK: - Session

    /// Placing, turning, moving and taking back all redraw the light; taking
    /// a piece back leaves the light as it was before it went down.
    @Test func takingAPieceBackRestoresTheLight() {
        var start = board(4, 3, [(at(0, 1), .source, 1), (at(2, 2), .lantern(.white), 0)])
        start.tray = [PrismRules.Piece(kind: .mirror)]
        var session = Rules.Session(start: start)
        let dark = Rules.trace(session.board).segments
        let placed = session.apply(.place(slot: 0, at: at(2, 1)))
        let lit = Rules.isSolved(session.board)
        let turned = session.apply(.rotate(at(2, 1)))
        let turnedAway = !Rules.isSolved(session.board)
        let moved = session.apply(.move(from: at(2, 1), to: at(3, 1)))
        let takenBack = session.apply(.takeBack(at(3, 1)))
        #expect(placed && lit && turned && turnedAway && moved && takenBack)
        #expect(Rules.trace(session.board).segments == dark)
        #expect(session.board.tray.compactMap { $0 }.count == 1)
    }

    /// Fixed pieces turn but never move; cellophane, walls and lanterns don't
    /// turn; nothing goes onto a taken square. A refused move leaves nothing
    /// to undo.
    @Test func refusedMovesChangeNothing() {
        var start = board(4, 3, [(at(0, 1), .source, 1), (at(1, 1), .filter(.red), 0), (at(2, 2), .lantern(.red), 0)])
        start[at(3, 1)] = PrismRules.Piece(kind: .mirror, isFixed: true)
        start.tray = [PrismRules.Piece(kind: .mirror)]
        var session = Rules.Session(start: start)
        let refused: [PrismRules.Move] = [.place(slot: 0, at: at(1, 1)), .rotate(at(1, 1)), .rotate(at(0, 0)),
                                          .move(from: at(3, 1), to: at(3, 0)), .takeBack(at(3, 1))]
        for move in refused {
            let applied = session.apply(move)
            #expect(!applied, "\(move)")
        }
        #expect(!session.canUndo)
        let turned = session.apply(.rotate(at(3, 1)))
        #expect(turned)
    }

    /// Undo walks back move by move to the deal, and a restart is itself
    /// undoable, so a mis-tap on it costs nothing.
    @Test func undoAndRestartWalkBackToTheDeal() {
        var session = Rules.Session(level: 12)
        let solution = Rules.level(12).solution
        for move in solution {
            let applied = session.apply(move)
            #expect(applied)
        }
        #expect(Rules.isSolved(session.board))
        let solved = session.board
        session.restart()
        #expect(session.board == session.start)
        session.undo()
        #expect(session.board == solved)
        for _ in solution {
            session.undo()
        }
        #expect(session.board == session.start)
        #expect(!session.canUndo)
    }
}
