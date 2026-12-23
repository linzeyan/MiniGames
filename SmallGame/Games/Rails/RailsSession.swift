import Foundation

nonisolated extension RailsRules {
    /// A level in play: the blocks the player has set down, by first cell,
    /// and every earlier state for undo. Restarts go on the history too.
    struct Session: Sendable {
        let level: Level
        private(set) var placed: [Cell: Piece] = [:]
        private var history: [[Cell: Piece]] = []

        init(level: Level) {
            self.level = level
        }

        var canUndo: Bool { !history.isEmpty }
        var canRestart: Bool { !placed.isEmpty }

        /// Kinds left in the tray and how many of each.
        var tray: [Kind: Int] {
            var left: [Kind: Int] = [:]
            for kind in level.tray { left[kind, default: 0] += 1 }
            for piece in placed.values { left[piece.kind, default: 0] -= 1 }
            return left.filter { $0.value > 0 }
        }

        var pieces: [Piece] { level.fixed + placed.values.sorted(by: RailsRules.before) }

        /// The block the player set that covers `cell`.
        func placedPiece(at cell: Cell) -> Piece? { placed.values.first { $0.solid.contains(cell) } }

        /// Whether a block the level set covers `cell`.
        func isFixed(_ cell: Cell) -> Bool { level.fixed.contains { $0.solid.contains(cell) } }

        /// Whether `piece` may go down: one of its kind left, its cells free
        /// of blocks and of room other cars need, and room for its own car.
        func fits(_ piece: Piece) -> Bool {
            (tray[piece.kind] ?? 0) > 0 && Taken(pieces).admits(piece, in: level)
        }

        /// Track ends with nothing joined to them yet.
        var looseEnds: [JointSide] {
            let ends = pieces.flatMap(\.ends)
            let all = Set(ends)
            return ends.filter { !all.contains($0.turned) }
        }

        /// Ways to set a block of `kind` that join the track at a loose end
        /// whose next cell is `cell`, most joints first.
        func options(_ kind: Kind, at cell: Cell) -> [Piece] {
            guard (tray[kind] ?? 0) > 0 else { return [] }
            let taken = Taken(pieces)
            let loose = Set(looseEnds.map(\.turned))
            var joins: [Piece: Int] = [:]
            for side in loose where inLine(side) == cell {
                for piece in RailsRules.pieces(entering: side, kinds: [kind]) where taken.admits(piece, in: level) {
                    joins[piece] = piece.ends.filter { loose.contains($0) }.count
                }
            }
            return joins.sorted { first, second in
                first.value != second.value ? first.value > second.value : RailsRules.before(first.key, second.key)
            }.map(\.key)
        }

        /// Empty cells just past a loose end, where some block in the tray
        /// would join the track.
        var spots: Set<Cell> {
            let taken = Taken(pieces)
            let kinds = Array(tray.keys)
            var cells = Set<Cell>()
            for end in looseEnds {
                let side = end.turned
                let cell = inLine(side)
                guard !cells.contains(cell) else { continue }
                if RailsRules.pieces(entering: side, kinds: kinds).contains(where: { taken.admits($0, in: level) }) {
                    cells.insert(cell)
                }
            }
            return cells
        }

        /// The spot `piece` would be chosen from: its cell next to the loose end it joins.
        func spot(for piece: Piece) -> Cell {
            let loose = Set(looseEnds.map(\.turned))
            return inLine(piece.ends.first(where: loose.contains) ?? piece.ends[0])
        }

        @discardableResult
        mutating func place(_ piece: Piece) -> Bool {
            guard fits(piece) else { return false }
            history.append(placed)
            placed[piece.cell] = piece
            return true
        }

        /// The player's block covering `cell` back to the tray.
        @discardableResult
        mutating func remove(at cell: Cell) -> Bool {
            guard let piece = placedPiece(at: cell) else { return false }
            history.append(placed)
            placed[piece.cell] = nil
            return true
        }

        mutating func undo() {
            if let last = history.popLast() { placed = last }
        }

        mutating func restart() {
            guard canRestart else { return }
            history.append(placed)
            placed = [:]
        }

        enum Hint: Equatable {
            case place(Piece)
            /// Take back the player's block whose first cell this is.
            case remove(Cell)
        }

        /// The next missing block of the level's own track, in ride order;
        /// or, when a block the player set is in its way, that block.
        var hint: Hint? {
            guard let next = level.loop.first(where: { level.holes.contains($0) && placed[$0.cell] != $0 }) else {
                return nil
            }
            if fits(next) { return .place(next) }
            let stray = placed.values.filter { !level.holes.contains($0) }.sorted(by: RailsRules.before)
            let blocking = stray.first { RailsRules.clash($0, next) } ?? stray.first { $0.kind == next.kind }
                ?? stray.first
            return blocking.map { .remove($0.cell) }
        }

        /// The car's ride over the track as it stands.
        var run: Run {
            RailsRules.run(pieces, from: level.start, stations: level.stations.map(\.cell))
        }
    }

    /// A fixed order for blocks: by pose, then by first cell.
    static func before(_ first: Piece, _ second: Piece) -> Bool {
        (first.kind.rawValue, first.pose, first.cell.x, first.cell.y, first.cell.z)
            < (second.kind.rawValue, second.pose, second.cell.x, second.cell.y, second.cell.z)
    }

    /// Whether two blocks can't both stand: one fills a cell the other fills or keeps clear.
    static func clash(_ first: Piece, _ second: Piece) -> Bool {
        let filled = Set(first.solid)
        return !filled.isDisjoint(with: second.solid) || !filled.isDisjoint(with: second.open)
            || !Set(second.solid).isDisjoint(with: first.open)
    }

    /// The cells blocks fill and the cells their cars need kept clear.
    private struct Taken {
        var solid = Set<Cell>()
        var open = Set<Cell>()

        init(_ pieces: [Piece]) {
            for piece in pieces {
                solid.formUnion(piece.solid)
                open.formUnion(piece.open)
            }
        }

        /// Room for `piece`: its cells inside the level and free, its car's cells above the ground and unfilled.
        func admits(_ piece: Piece, in level: Level) -> Bool {
            piece.solid.allSatisfy { level.contains($0) && !solid.contains($0) && !open.contains($0) }
                && piece.open.allSatisfy { $0.y >= 0 && !solid.contains($0) }
        }
    }
}
