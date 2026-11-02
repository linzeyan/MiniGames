import Foundation

nonisolated extension GomokuAI {
    /// A board the AI plays on and takes back, with every empty cell's
    /// shapes kept current.
    final class Position {
        private(set) var grid: Grid
        let renju: Bool
        private(set) var turn: UInt8
        /// Shapes by side (black 0, white 1), line and cell.
        private var shapeTable: [Shape]
        /// Stones within two cells, any direction: only these cells are
        /// worth considering.
        private var near: [UInt8]
        private(set) var stones = 0
        private static let area = Grid.stride * Grid.stride

        init(_ board: GomokuRules.Board) {
            grid = board.grid
            renju = board.renju
            turn = board.turn.rawValue
            shapeTable = Array(repeating: .none, count: 8 * Self.area)
            near = Array(repeating: 0, count: Self.area)
            for cell in Grid.cells where grid.cells[cell] != Grid.empty {
                stones += 1
                touch(cell, by: 1)
            }
            for cell in Grid.cells where grid.cells[cell] == Grid.empty {
                for line in 0..<4 { refresh(cell, line) }
            }
        }

        func shape(_ cell: Int, _ color: UInt8, _ line: Int) -> Shape {
            shapeTable[(Int(color - 1) * 4 + line) * Self.area + cell]
        }

        func isEmpty(_ cell: Int) -> Bool {
            grid.cells[cell] == Grid.empty
        }

        /// Empty cells with a stone within two; the center on an empty board.
        var candidates: [Int] {
            guard stones > 0 else { return [Grid.cell(GomokuRules.pointCount / 2)] }
            return Grid.cells.filter { grid.cells[$0] == Grid.empty && near[$0] > 0 }
        }

        func play(_ cell: Int) {
            grid.cells[cell] = turn
            turn = 3 - turn
            stones += 1
            touch(cell, by: 1)
            refreshLines(through: cell)
        }

        /// Hands the move to the other side without a stone: what could it
        /// do if it were its turn?
        func pass() {
            turn = 3 - turn
        }

        func undo(_ cell: Int) {
            grid.cells[cell] = Grid.empty
            turn = 3 - turn
            stones -= 1
            touch(cell, by: -1)
            refreshLines(through: cell)
        }

        /// Whether `color` may play `cell`: everything but renju's
        /// forbidden points for black.
        func isLegal(_ cell: Int, for color: UInt8) -> Bool {
            guard renju, color == GomokuRules.Stone.black.rawValue else { return true }
            return !grid.isForbidden(cell)
        }

        /// What a `color` stone on `cell` is worth to `color`, from its
        /// four line shapes (`GomokuAI.scores`).
        func score(_ cell: Int, _ color: UInt8) -> Int {
            let base = Int(color - 1) * 4 * Self.area + cell
            let index = Int(shapeTable[base].rawValue) << 9 | Int(shapeTable[base + Self.area].rawValue) << 6
                | Int(shapeTable[base + 2 * Self.area].rawValue) << 3 | Int(shapeTable[base + 3 * Self.area].rawValue)
            let restricted = renju && color == GomokuRules.Stone.black.rawValue
            return GomokuAI.scores[restricted ? 1 : 0][index]
        }

        // Written out line by line: these run at every node of the search.
        func makesFive(_ cell: Int, _ color: UInt8) -> Bool {
            let base = Int(color - 1) * 4 * Self.area + cell
            return shapeTable[base] == .five || shapeTable[base + Self.area] == .five
                || shapeTable[base + 2 * Self.area] == .five || shapeTable[base + 3 * Self.area] == .five
        }

        func makesFour(_ cell: Int, _ color: UInt8) -> Bool {
            let base = Int(color - 1) * 4 * Self.area + cell
            let four = Shape.four.rawValue
            return shapeTable[base].rawValue >= four || shapeTable[base + Self.area].rawValue >= four
                || shapeTable[base + 2 * Self.area].rawValue >= four
                || shapeTable[base + 3 * Self.area].rawValue >= four
        }

        /// Cells where `color` would make five, among those on the four
        /// lines through `cell` (the only ones a move there can change), or
        /// anywhere when `cell` is nil.
        func fivePoints(_ color: UInt8, around cell: Int? = nil) -> [Int] {
            guard let cell else { return candidates.filter { makesFive($0, color) } }
            var found: [Int] = []
            for step in Grid.steps {
                for offset in -4...4 where offset != 0 {
                    let other = cell + offset * step
                    if grid.cells[other] == Grid.empty, makesFive(other, color), !found.contains(other) {
                        found.append(other)
                    }
                }
            }
            return found
        }

        private func touch(_ cell: Int, by amount: Int) {
            for dy in -2...2 {
                for dx in -2...2 {
                    let other = cell + dy * Grid.stride + dx
                    near[other] = UInt8(Int(near[other]) + amount)
                }
            }
        }

        private func refreshLines(through cell: Int) {
            for line in 0..<4 {
                let step = Grid.steps[line]
                for offset in -4...4 {
                    let other = cell + offset * step
                    if grid.cells[other] == Grid.empty { refresh(other, line) }
                }
            }
        }

        private func refresh(_ cell: Int, _ line: Int) {
            let step = Grid.steps[line]
            for color: UInt8 in [1, 2] {
                var code = 0
                var power = 1
                for offset in GomokuAI.window {
                    let value = grid.cells[cell + offset * step]
                    code += (value == Grid.empty ? 0 : value == color ? 1 : 2) * power
                    power *= 3
                }
                let exact = renju && color == GomokuRules.Stone.black.rawValue
                shapeTable[(Int(color - 1) * 4 + line) * Self.area + cell] = GomokuAI.shapes[exact ? 1 : 0][code]
            }
        }

        // MARK: The easy and normal opponents

        /// Legal candidates for the side to move, best first by attack plus
        /// defense; ties in random order.
        func ranked(using rng: inout SeededRandom) -> [(cell: Int, score: Int)] {
            let me = turn
            let other = 3 - me
            return candidates.map { ($0, score($0, me) + score($0, other), rng.next()) }
                .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2 < $1.2 }
                .map { (cell: $0.0, score: $0.1) }
        }

        /// The forced moves every opponent makes: its own five, else the
        /// block of the other side's.
        func forced() -> Int? {
            let me = turn
            if let five = candidates.first(where: { makesFive($0, me) && isLegal($0, for: me) }) { return five }
            return fivePoints(3 - me).first { isLegal($0, for: me) }
        }

        func easyMove(using rng: inout SeededRandom) -> Int {
            if let forced = forced() { return forced }
            let options = ranked(using: &rng).lazy.filter { self.isLegal($0.cell, for: self.turn) }.prefix(8)
            let pick = Array(options)
            guard !pick.isEmpty else { return anyLegal() }
            return pick[Int(rng.next() % UInt64(pick.count))].cell
        }

        func normalMove(using rng: inout SeededRandom) -> Int {
            if let forced = forced() { return forced }
            let me = turn
            let other = 3 - me
            let options = ranked(using: &rng).filter { isLegal($0.cell, for: me) }
            guard let best = options.first else { return anyLegal() }
            // A four-three wins before anything the other side has short of
            // a four, which `forced` already answered.
            if let win = options.first(where: { score($0.cell, me) >= fourThree }) { return win.cell }
            // An open three (a point where the other side makes an open
            // four): block it.
            guard candidates.contains(where: { score($0, other) >= openFourScore }) else { return best.cell }
            for option in options.prefix(20) {
                play(option.cell)
                let isBlocked = !candidates.contains { score($0, other) >= openFourScore }
                undo(option.cell)
                if isBlocked { return option.cell }
            }
            return best.cell
        }

        /// Any legal empty point, for a board with nothing better.
        func anyLegal() -> Int {
            Grid.cells.first { isEmpty($0) && isLegal($0, for: turn) } ?? Grid.cells[0]
        }
    }
}
