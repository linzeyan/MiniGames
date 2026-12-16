import Foundation

nonisolated extension MachineRules {
    /// What the light bulb shows: a tray part's place in the machine, and
    /// the player's part sitting in the way, if any.
    struct Hint: Equatable, Sendable {
        var piece: Piece
        var blocking: Int?
    }

    /// A level in play: the parts the player has set down, in the order
    /// they went down. The world sorts them, so the order never matters.
    struct Session: Sendable {
        let level: Level
        private(set) var placed: [Piece] = []

        init(level: Level) {
            self.level = level
        }

        /// What's left in the tray, in `Kind` order.
        var tray: [Kind] {
            var left = level.tray
            for piece in placed {
                if let index = left.firstIndex(of: piece.kind) { left.remove(at: index) }
            }
            return left
        }

        var pieces: [Piece] { level.fixed + placed }

        func world() -> World { World(pieces: pieces) }

        func placedIndex(at cell: Cell) -> Int? { placed.firstIndex { $0.cells.contains(cell) } }

        func fixedPiece(at cell: Cell) -> Piece? { level.fixed.first { $0.cells.contains(cell) } }

        /// On the board, and on no cell another part takes.
        func fits(_ piece: Piece, ignoring index: Int? = nil) -> Bool {
            guard piece.isInside else { return false }
            let others = level.fixed + placed.indices.filter { $0 != index }.map { placed[$0] }
            let taken = Set(others.flatMap(\.cells))
            return taken.isDisjoint(with: piece.cells)
        }

        @discardableResult
        mutating func place(_ piece: Piece) -> Bool {
            guard tray.contains(piece.kind), fits(piece) else { return false }
            placed.append(piece)
            return true
        }

        @discardableResult
        mutating func move(_ index: Int, to cell: Cell) -> Bool {
            let moved = placed[index].moved(to: cell)
            guard fits(moved, ignoring: index) else { return false }
            placed[index] = moved
            return true
        }

        /// Turns a part to its next way of facing that fits where it stands.
        @discardableResult
        mutating func turn(_ index: Int) -> Bool {
            var next = placed[index]
            for _ in 1..<max(1, next.kind.poses) {
                next = next.turned()
                if fits(next, ignoring: index) {
                    placed[index] = next
                    return true
                }
            }
            return false
        }

        mutating func takeBack(_ index: Int) {
            placed.remove(at: index)
        }

        /// The first tray part of the machine, in the order the ball meets
        /// them, that isn't set down exactly where it goes.
        var hint: Hint? {
            guard let piece = level.solution.first(where: { !placed.contains($0) }) else { return nil }
            let blocking = placed.firstIndex { !Set($0.cells).isDisjoint(with: piece.cells) }
            return Hint(piece: piece, blocking: blocking)
        }
    }
}
