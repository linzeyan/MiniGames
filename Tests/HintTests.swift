import Testing
@testable import SmallGame

/// The light bulb in Test Tube Sort and Light the Lanterns: doing what it
/// says, over and over, finishes the level from anywhere a player got to.
struct HintTests {
    private nonisolated static let levels = [1, 2, 5, 11, 24, 41, 60, 97, 150, 203, 260, 333, 400, 512]

    // MARK: - Test Tube Sort

    private static func follow(_ session: inout LabRules.Session) {
        var taps = 0
        while let hint = session.hint(), taps < 250 {
            taps += 1
            switch hint {
            case .pour(let move):
                let poured = session.pour(move)
                #expect(poured, "\(move) can't be poured")
            case .undo:
                #expect(session.canUndo)
                session.undo()
            }
        }
    }

    @Test(arguments: levels)
    func theLabsHintsFinishTheLevel(_ level: Int) {
        var session = LabRules.Session(level: level)
        Self.follow(&session)
        #expect(LabRules.isSolved(session.rack))
    }

    /// Stray pours, some of them into a dead end, with the hint now and then
    /// asked for and not followed.
    @Test(arguments: levels)
    func theLabsHintsRecoverFromStrayPours(_ level: Int) {
        var session = LabRules.Session(level: level)
        var rng = SeededRandom(seed: UInt64(level))
        for round in 0..<40 {
            let moves = LabRules.moves(session.rack)
            guard !moves.isEmpty else { break }
            if round % 3 == 0 { _ = session.hint() }
            _ = session.pour(moves[Int(rng.next() % UInt64(moves.count))])
        }
        Self.follow(&session)
        #expect(LabRules.isSolved(session.rack))
    }

    @Test func aDeadEndSaysToUndo() {
        var session = LabRules.Session(start: [[0, 1, 0], [1, 0, 1], [0, 1]])
        while let move = LabRules.moves(session.rack).first { _ = session.pour(move) }
        guard !LabRules.isSolved(session.rack) else { return }
        #expect(session.hint() == .undo)
    }

    // MARK: - Light the Lanterns

    private static func follow(_ session: inout PrismRules.Session, on level: PrismRules.Level) {
        var taps = 0
        while let hint = PrismRules.hint(for: level, on: session.board), taps < 250 {
            taps += 1
            let move: PrismRules.Move = switch hint {
            case let .place(slot, cell): .place(slot: slot, at: cell)
            case let .turn(cell): .rotate(cell)
            case let .takeBack(cell): .takeBack(cell)
            }
            let allowed = session.apply(move)
            #expect(allowed, "\(move) refused")
        }
    }

    @Test(arguments: levels)
    func theLanternsHintsFinishTheLevel(_ level: Int) {
        let dealt = PrismRules.level(level)
        var session = PrismRules.Session(start: dealt.board)
        Self.follow(&session, on: dealt)
        #expect(PrismRules.isSolved(session.board))
    }

    /// Every tray piece set down somewhere at random and every piece turned
    /// some first.
    @Test(arguments: levels)
    func theLanternsHintsRecoverFromAMess(_ level: Int) {
        let dealt = PrismRules.level(level)
        var session = PrismRules.Session(start: dealt.board)
        var rng = SeededRandom(seed: UInt64(level))
        for slot in session.board.tray.indices {
            let empty = session.board.cells.indices.filter { session.board.cells[$0] == nil }
            let cell = session.board.cell(empty[Int(rng.next() % UInt64(empty.count))])
            _ = session.apply(.place(slot: slot, at: cell))
        }
        for index in session.board.cells.indices {
            for _ in 0..<(rng.next() % 4) { _ = session.apply(.rotate(session.board.cell(index))) }
        }
        Self.follow(&session, on: dealt)
        #expect(PrismRules.isSolved(session.board))
    }
}
