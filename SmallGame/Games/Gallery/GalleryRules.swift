import CoreGraphics
import Foundation

/// Masterpiece Jigsaw's rules: how a painting is cut, where each piece
/// belongs, when a dropped piece snaps home and when the picture is done.
nonisolated enum GalleryRules {
    /// The piece counts on offer. A painting's own count is the nearest grid
    /// of nearly square pieces, so it can land a little off the tier.
    static let tiers = [12, 30, 56, 99]
    /// A piece snaps home within this share of a piece's width.
    static let snapShare = 0.15

    nonisolated struct Grid: Equatable {
        let cols: Int
        let rows: Int
        var count: Int { cols * rows }
    }

    /// The grid closest to `pieces` whose pieces are closest to square on a
    /// picture `aspect` (width / height) wide. The count may move by an
    /// eighth of the tier (two for small ones) to get squarer pieces.
    static func grid(pieces: Int, aspect: Double) -> Grid {
        let slack = max(2, pieces / 8)
        var best = Grid(cols: 1, rows: pieces)
        var bestCost = Double.infinity
        for cols in 2...pieces {
            for rows in 2...pieces where abs(cols * rows - pieces) <= slack {
                let cell = aspect * Double(rows) / Double(cols)
                let cost = abs(log(cell)) + 0.6 * Double(abs(cols * rows - pieces)) / Double(pieces)
                if cost < bestCost {
                    bestCost = cost
                    best = Grid(cols: cols, rows: rows)
                }
            }
        }
        return best
    }

    /// One side of a piece: straight on the picture's edge, otherwise a
    /// knob sticking out or a socket taking the neighbor's knob.
    enum Side: Equatable {
        case flat, tab, blank
    }

    nonisolated struct Curve: Equatable {
        let start: CGPoint
        let control1: CGPoint
        let control2: CGPoint
        let end: CGPoint

        var reversed: Curve { Curve(start: end, control1: control2, control2: control1, end: start) }
    }

    /// How a picture is cut: the grid, which way each inner edge's knob
    /// points, and the seed that wobbles the knobs' shapes.
    nonisolated struct Cut: Equatable {
        let cols: Int
        let rows: Int
        /// Inner edges, the vertical ones row by row, then the horizontal
        /// ones: true when the knob belongs to the piece on the left / above.
        let knobs: [Bool]
        let seed: Int

        static let knobSize = 0.1
        static let wobble = 0.04

        init(grid: Grid, seed: Int) {
            cols = grid.cols
            rows = grid.rows
            self.seed = seed
            var random = SeededRandom(seed: UInt64(seed))
            knobs = (0..<(rows * (cols - 1) + (rows - 1) * cols)).map { _ in random.next() & 1 == 1 }
        }

        /// A saved cut; nil when the knobs don't fit the grid.
        init?(cols: Int, rows: Int, knobs text: String, seed: Int) {
            guard cols >= 1, rows >= 1, seed >= 0, text.count == rows * (cols - 1) + (rows - 1) * cols,
                  text.allSatisfy({ $0 == "0" || $0 == "1" }) else { return nil }
            self.cols = cols
            self.rows = rows
            self.seed = seed
            knobs = text.map { $0 == "1" }
        }

        var knobText: String { String(knobs.map { $0 ? "1" : "0" }) }
        var count: Int { cols * rows }

        func row(_ piece: Int) -> Int { piece / cols }
        func col(_ piece: Int) -> Int { piece % cols }

        func isBorder(_ piece: Int) -> Bool {
            let row = row(piece), col = col(piece)
            return row == 0 || col == 0 || row == rows - 1 || col == cols - 1
        }

        private func vertical(row: Int, col: Int) -> Int { row * (cols - 1) + col }
        private func horizontal(row: Int, col: Int) -> Int { rows * (cols - 1) + row * cols + col }

        /// Top, right, bottom, left.
        func sides(of piece: Int) -> [Side] {
            let row = row(piece), col = col(piece)
            func side(_ edge: Int?, ownsKnob: Bool) -> Side {
                guard let edge else { return .flat }
                return knobs[edge] == ownsKnob ? .tab : .blank
            }
            return [
                side(row > 0 ? horizontal(row: row - 1, col: col) : nil, ownsKnob: false),
                side(col < cols - 1 ? vertical(row: row, col: col) : nil, ownsKnob: true),
                side(row < rows - 1 ? horizontal(row: row, col: col) : nil, ownsKnob: true),
                side(col > 0 ? vertical(row: row, col: col - 1) : nil, ownsKnob: false)
            ]
        }

        /// Where the piece's cell sits on a board of `cell`-sized cells,
        /// y down from the top-left corner.
        func frame(of piece: Int, cell: CGSize) -> CGRect {
            CGRect(x: Double(col(piece)) * cell.width, y: Double(row(piece)) * cell.height,
                   width: cell.width, height: cell.height)
        }

        /// The piece's outline in board coordinates (y down), clockwise from
        /// its top-left corner. Neighbors trace the very same curves.
        func outline(of piece: Int, cell: CGSize) -> [Curve] {
            let row = row(piece), col = col(piece)
            let box = frame(of: piece, cell: cell)
            let topLeft = CGPoint(x: box.minX, y: box.minY), topRight = CGPoint(x: box.maxX, y: box.minY)
            let bottomRight = CGPoint(x: box.maxX, y: box.maxY), bottomLeft = CGPoint(x: box.minX, y: box.maxY)
            var curves: [Curve] = []
            curves += row > 0 ? edge(horizontal(row: row - 1, col: col), cell: cell) : [line(topLeft, topRight)]
            curves += col < cols - 1 ? edge(vertical(row: row, col: col), cell: cell) : [line(topRight, bottomRight)]
            curves += row < rows - 1
                ? edge(horizontal(row: row, col: col), cell: cell).reversed().map(\.reversed)
                : [line(bottomRight, bottomLeft)]
            curves += col > 0
                ? edge(vertical(row: row, col: col - 1), cell: cell).reversed().map(\.reversed)
                : [line(bottomLeft, topLeft)]
            return curves
        }

        /// An inner edge as three curves: vertical edges run down, horizontal
        /// ones run right, and the knob bulges toward the piece that doesn't
        /// own it. The classic shape: a neck, a round head, a neck back.
        func edge(_ index: Int, cell: CGSize) -> [Curve] {
            let verticalCount = rows * (cols - 1)
            let start: CGPoint, end: CGPoint, normal: CGVector
            if index < verticalCount {
                let row = index / (cols - 1), col = index % (cols - 1)
                start = CGPoint(x: Double(col + 1) * cell.width, y: Double(row) * cell.height)
                end = CGPoint(x: start.x, y: start.y + cell.height)
                normal = CGVector(dx: 1, dy: 0)
            } else {
                let row = (index - verticalCount) / cols, col = (index - verticalCount) % cols
                start = CGPoint(x: Double(col) * cell.width, y: Double(row + 1) * cell.height)
                end = CGPoint(x: start.x + cell.width, y: start.y)
                normal = CGVector(dx: 0, dy: 1)
            }
            let along = CGVector(dx: end.x - start.x, dy: end.y - start.y)
            let depth = min(cell.width, cell.height) * (knobs[index] ? 1 : -1)
            var random = SeededRandom(seed: UInt64(seed) &+ UInt64(index + 1) &* 0x9E37_79B9_7F4A_7C15)
            let jitter = { (random.unit() * 2 - 1) * Self.wobble }
            let start1 = jitter(), shift = jitter(), rise = jitter(), lean = jitter(), end1 = jitter()
            let t = Self.knobSize
            let point = { (x: Double, y: Double) in
                CGPoint(x: start.x + along.dx * x + normal.dx * y * depth,
                        y: start.y + along.dy * x + normal.dy * y * depth)
            }
            let points = [point(0, 0), point(0.2, start1), point(0.5 + shift + lean, -t + rise),
                          point(0.5 - t + shift, t + rise), point(0.5 - 2 * t + shift - lean, 3 * t + rise),
                          point(0.5 + 2 * t + shift - lean, 3 * t + rise), point(0.5 + t + shift, t + rise),
                          point(0.5 + shift + lean, -t + rise), point(0.8, end1), point(1, 0)]
            return [Curve(start: points[0], control1: points[1], control2: points[2], end: points[3]),
                    Curve(start: points[3], control1: points[4], control2: points[5], end: points[6]),
                    Curve(start: points[6], control1: points[7], control2: points[8], end: points[9])]
        }

        /// How far past its cell a piece's knobs can reach, as a share of
        /// the shorter cell side: the curves stay inside their control points.
        static let reach = 3 * knobSize + wobble

        private func line(_ from: CGPoint, _ to: CGPoint) -> Curve {
            Curve(start: from,
                  control1: CGPoint(x: from.x + (to.x - from.x) / 3, y: from.y + (to.y - from.y) / 3),
                  control2: CGPoint(x: from.x + (to.x - from.x) * 2 / 3, y: from.y + (to.y - from.y) * 2 / 3),
                  end: to)
        }
    }

    /// Whether a piece let go `offset` away from its home snaps in: within
    /// 15% of a piece's width, or `minimum` (points) on a small piece a
    /// fingertip can't place that finely.
    static func snaps(_ offset: CGVector, cellWidth: Double, minimum: Double = 0) -> Bool {
        hypot(offset.dx, offset.dy) <= max(cellWidth * snapShare, minimum)
    }

    /// One painting at one tier: the cut and which pieces are home. Saved
    /// whole in `GallerySave` (the cut itself, not just its seed).
    nonisolated struct Session: Equatable {
        let painting: String
        let tier: Int
        let cut: Cut
        private(set) var placed: Set<Int>

        init(painting: Painting, tier: Int) {
            self.painting = painting.id
            self.tier = tier
            cut = Cut(grid: GalleryRules.grid(pieces: tier, aspect: painting.aspect),
                      seed: GalleryRules.seed(painting: painting.id, tier: tier))
            placed = []
        }

        /// A saved board; nil when it's damaged.
        init?(board: GallerySave.Board) {
            guard let cut = Cut(cols: board.cols, rows: board.rows, knobs: board.knobs, seed: board.seed),
                  board.placed.allSatisfy((0..<cut.count).contains) else { return nil }
            painting = board.painting
            tier = board.tier
            self.cut = cut
            placed = Set(board.placed)
        }

        var board: GallerySave.Board {
            GallerySave.Board(painting: painting, tier: tier, cols: cut.cols, rows: cut.rows,
                              knobs: cut.knobText, seed: cut.seed, placed: placed.sorted())
        }

        var isComplete: Bool { placed.count == cut.count }

        /// Puts a piece home; false when it already is.
        @discardableResult
        mutating func place(_ piece: Int) -> Bool {
            guard (0..<cut.count).contains(piece), !placed.contains(piece) else { return false }
            placed.insert(piece)
            return true
        }

        /// The tray: pieces not yet home, in the shuffled order they were
        /// dealt; only the border pieces when `bordersOnly`.
        func tray(bordersOnly: Bool) -> [Int] {
            dealOrder.filter { !placed.contains($0) && (!bordersOnly || cut.isBorder($0)) }
        }

        var dealOrder: [Int] {
            var random = SeededRandom(seed: UInt64(cut.seed) &+ 0x5EED)
            return Array(0..<cut.count).shuffled(using: &random)
        }
    }

    /// The same painting at the same tier is always cut the same way.
    static func seed(painting: String, tier: Int) -> Int {
        var hash: UInt32 = 2_166_136_261
        for byte in "\(painting)#\(tier)".utf8 {
            hash = (hash ^ UInt32(byte)) &* 16_777_619
        }
        return Int(hash)
    }
}
