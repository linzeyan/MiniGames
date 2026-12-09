import Foundation

nonisolated extension PaddyRules {
    static let columns = 7
    static let rows = 11

    struct Cell: Hashable {
        let col: Int
        let row: Int

        init(_ col: Int, _ row: Int) {
            self.col = col
            self.row = row
        }

        var id: String { "\(col)-\(row)" }
        var center: Point { Point(x: Double(col) + 0.5, y: Double(row) + 0.5) }
    }

    /// Map coordinates in cells: x from the left edge, y up from the bottom.
    struct Point: Equatable {
        var x: Double
        var y: Double

        func distance(to other: Point) -> Double {
            hypot(x - other.x, y - other.y)
        }
    }

    /// Where a critter is: which path and how far along it.
    struct Spot: Equatable {
        let path: Int
        let distance: Double
    }

    /// A hand-drawn map: the paths from the top edge down to the barn (cell
    /// corners turned at right angles) and the tower plots beside them.
    struct Map {
        let id: String
        let paths: [[Cell]]
        let slots: [Cell]
        private let lengths: [Double]

        init(id: String, paths: [[Cell]], slots: [Cell]) {
            self.id = id
            self.paths = paths
            self.slots = slots
            lengths = paths.map { path in
                zip(path, path.dropFirst()).reduce(0) { $0 + $1.0.center.distance(to: $1.1.center) }
            }
        }

        var barn: Cell { paths[0].last ?? Cell(3, 0) }

        func length(of path: Int) -> Double {
            lengths[path]
        }

        func point(_ spot: Spot) -> Point {
            var left = max(0, spot.distance)
            let cells = paths[spot.path]
            for (from, to) in zip(cells, cells.dropFirst()) {
                let leg = from.center.distance(to: to.center)
                if left <= leg {
                    let share = leg > 0 ? left / leg : 0
                    return Point(x: from.center.x + (to.center.x - from.center.x) * share,
                                 y: from.center.y + (to.center.y - from.center.y) * share)
                }
                left -= leg
            }
            return cells.last?.center ?? Point(x: 0, y: 0)
        }

        /// Every cell a path runs over, its entry above the top row included.
        var pathCells: Set<Cell> {
            var cells = Set<Cell>()
            for path in paths {
                for (from, to) in zip(path, path.dropFirst()) {
                    let steps = max(abs(to.col - from.col), abs(to.row - from.row))
                    for step in 0...steps {
                        cells.insert(Cell(from.col + (to.col - from.col).signum() * step,
                                          from.row + (to.row - from.row).signum() * step))
                    }
                }
            }
            return cells
        }

        /// The nearest spot on any path to `point`, and that same place on
        /// every other path running through it (where paths merge).
        func rally(near point: Point) -> [Spot] {
            var best: (point: Point, gap: Double)?
            var spots: [Spot] = []
            for path in paths.indices {
                let spot = nearest(on: path, to: point)
                let at = self.point(spot)
                let gap = at.distance(to: point)
                if let current = best, gap > current.gap + 1e-6 {
                    continue
                }
                if let current = best, gap < current.gap - 1e-6 || at.distance(to: current.point) > 1e-6 {
                    spots = []
                }
                best = (at, gap)
                spots.append(spot)
            }
            return spots
        }

        private func nearest(on path: Int, to point: Point) -> Spot {
            var best = Spot(path: path, distance: 0)
            var bestGap = Double.infinity
            var walked = 0.0
            let cells = paths[path]
            for (from, to) in zip(cells, cells.dropFirst()) {
                let leg = from.center.distance(to: to.center)
                let dx = to.center.x - from.center.x, dy = to.center.y - from.center.y
                let share = leg > 0
                    ? min(1, max(0, ((point.x - from.center.x) * dx + (point.y - from.center.y) * dy) / (leg * leg)))
                    : 0
                let at = Point(x: from.center.x + dx * share, y: from.center.y + dy * share)
                let gap = at.distance(to: point)
                if gap < bestGap - 1e-9 {
                    bestGap = gap
                    best = Spot(path: path, distance: walked + leg * share)
                }
                walked += leg
            }
            return best
        }
    }

    /// Plains, then terraces, then the riverside: each opens when the one
    /// before it reaches `unlockWave`.
    static let maps: [Map] = [
        Map(id: "plain",
            paths: [[Cell(1, 11), Cell(1, 8), Cell(5, 8), Cell(5, 5), Cell(1, 5), Cell(1, 2), Cell(3, 2), Cell(3, 0)]],
            slots: [Cell(2, 9), Cell(0, 7), Cell(3, 7), Cell(6, 6), Cell(3, 6), Cell(2, 4), Cell(0, 3),
                    Cell(2, 1), Cell(4, 1)]),
        Map(id: "terrace",
            paths: [[Cell(0, 11), Cell(0, 9), Cell(6, 9), Cell(6, 7), Cell(0, 7), Cell(0, 5), Cell(6, 5), Cell(6, 3),
                     Cell(0, 3), Cell(0, 1), Cell(3, 1), Cell(3, 0)]],
            slots: [Cell(2, 10), Cell(2, 8), Cell(4, 8), Cell(1, 6), Cell(4, 6), Cell(2, 4), Cell(5, 4),
                    Cell(1, 2), Cell(4, 2), Cell(4, 0)]),
        Map(id: "river",
            paths: [[Cell(0, 11), Cell(0, 8), Cell(3, 8), Cell(3, 5), Cell(1, 5), Cell(1, 2), Cell(3, 2), Cell(3, 0)],
                    [Cell(6, 11), Cell(6, 8), Cell(3, 8), Cell(3, 5), Cell(1, 5), Cell(1, 2), Cell(3, 2), Cell(3, 0)]],
            slots: [Cell(1, 9), Cell(5, 9), Cell(2, 7), Cell(4, 7), Cell(4, 5), Cell(0, 6), Cell(2, 3),
                    Cell(0, 3), Cell(4, 2), Cell(2, 0)])
    ]

    static func map(id: String) -> Map? {
        maps.first { $0.id == id }
    }
}
