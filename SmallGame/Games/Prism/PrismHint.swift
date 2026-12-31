import Foundation

extension PrismRules {
    /// The next thing to do toward the level's own answer.
    enum Hint: Equatable {
        case place(slot: Int, at: Cell)
        case turn(Cell)
        /// It stands where the answer has something else, or nothing.
        case takeBack(Cell)
    }

    /// Follows the order the light reaches the pieces, so each step shows on
    /// the board. Nil once `board` is the answer.
    static func hint(for level: Level, on board: Board) -> Hint? {
        let answer = replay(level.solution, on: level.board)
        for cell in order(of: level, answer: answer) {
            guard let goal = answer[cell] else { continue }
            guard let piece = board[cell] else {
                if let slot = board.tray.firstIndex(where: { $0?.kind == goal.kind }) {
                    return .place(slot: slot, at: cell)
                }
                return board.cells.indices.first { index in
                    guard let stray = board.cells[index], stray.kind == goal.kind else { return false }
                    return !stray.isFixed && answer.cells[index]?.kind != goal.kind
                }.map { .takeBack(board.cell($0)) }
            }
            guard piece.kind == goal.kind else { return .takeBack(cell) }
            guard piece.turn == goal.turn else { return .turn(cell) }
        }
        return board.cells.indices.first { index in
            answer.cells[index] == nil && board.cells[index]?.isFixed == false
        }.map { .takeBack(board.cell($0)) }
    }

    private static func order(of level: Level, answer: Board) -> [Cell] {
        let played = level.solution.compactMap { move -> Cell? in
            switch move {
            case let .place(_, cell), let .rotate(cell): cell
            case .move, .takeBack: nil
            }
        }
        let optics = answer.cells.indices.filter { answer.cells[$0]?.kind.isOptic == true }.map(answer.cell)
        var seen = Set<Cell>()
        return (played + optics).filter { seen.insert($0).inserted }
    }
}
