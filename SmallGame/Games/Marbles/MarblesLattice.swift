import Foundation

/// The 90° way to stack marbles: a square grid on the flat tray, a
/// square-based pyramid (layer k is (n − k) × (n − k) balls, each resting on
/// four below).
///
/// A square point is `Point(2i + k, 2j + k, 0, k)`: ball (i, j) of layer k,
/// in doubled coordinates so every layer fits one integer grid. In space it
/// sits at (c0 / 2, c1 / 2, k / √2), so neighbors are one ball apart. A flat
/// piece lies in one of three families of planes, each a unit square grid:
/// level, or leaning along either diagonal of the floor.
nonisolated extension MarblesRules {
    enum Lattice: String, CaseIterable, Sendable {
        case square, triangular
    }

    static func shapes(_ lattice: Lattice) -> [Shape] {
        lattice == .square ? squareShapes : triangularShapes
    }

    /// The 90° pieces: thirteen picked with `tools/marbles_search.swift
    /// --square`, then the diagonal W5 and N5; see marbles.md for the names.
    static let squareShapes: [Shape] = [
        [.square(0, 0), .square(1, 0), .square(2, 0), .square(3, 0), .square(4, 0)],
        [.square(1, 0), .square(0, 1), .square(1, 1), .square(2, 1), .square(1, 2)],
        [.square(0, 0), .square(1, 0), .square(2, 0), .square(3, 0), .square(0, 1)],
        [.square(0, 0), .square(1, 0), .square(2, 0), .square(0, 1)],
        [.square(0, 0), .square(1, 0), .square(0, 1), .square(1, 1)],
        [.square(0, 2), .square(1, 2), .square(2, 2), .square(1, 1), .square(1, 0)],
        [.square(0, 0), .square(1, 0), .square(2, 0), .square(0, 1), .square(2, 1)],
        [.square(0, 0), .square(1, 0), .square(2, 0), .square(0, 1), .square(0, 2)],
        [.square(0, 0), .square(1, 0), .square(0, 1), .square(1, 1), .square(0, 2)],
        [.square(0, 0), .square(1, 0), .square(2, 0), .square(3, 0), .square(1, 1)],
        [.square(0, 0), .square(1, 0), .square(2, 0), .square(3, 0)],
        [.square(0, 0), .square(1, 0), .square(1, 1), .square(2, 1)],
        [.square(0, 0), .square(1, 0), .square(0, 1)],
        [.square(0, 0), .square(1, 0), .square(1, 1), .square(2, 1), .square(2, 2)],
        [.square(0, 0), .square(1, 0), .square(2, 0), .square(2, 1), .square(3, 1)]
    ]

    /// Each plane family's two unit steps, as square-point offsets.
    static let squarePlanes: [(Point, Point)] = [
        (Point(2, 0, 0, 0), Point(0, 2, 0, 0)),
        (Point(1, 1, 0, 1), Point(-1, -1, 0, 1)),
        (Point(1, -1, 0, 1), Point(-1, 1, 0, 1))
    ]

    /// The eight turns and flips of a flat square shape, laid in every plane
    /// family the board has: only the level one on the flat tray.
    static func squareOrientations(of shape: Shape, in mode: Mode) -> [Shape] {
        var seen = Set<Shape>()
        var result: [Shape] = []
        for (across, up) in mode == .flat ? Array(squarePlanes.prefix(1)) : squarePlanes {
            for swap in [false, true] {
                for (signX, signY) in [(1, 1), (-1, 1), (1, -1), (-1, -1)] {
                    let laid = normalized(shape.map { point in
                        let (x, y) = swap ? (point.c1 / 2, point.c0 / 2) : (point.c0 / 2, point.c1 / 2)
                        return across.scaled(signX * x) + up.scaled(signY * y)
                    })
                    if seen.insert(laid).inserted { result.append(laid) }
                }
            }
        }
        return result
    }
}

nonisolated extension MarblesRules.Point {
    /// Ball (`x`, `y`) of square layer `layer`.
    static func square(_ x: Int, _ y: Int, layer: Int = 0) -> Self {
        Self(2 * x + layer, 2 * y + layer, 0, layer)
    }

    func scaled(_ factor: Int) -> Self {
        Self(c0 * factor, c1 * factor, c2 * factor, c3 * factor)
    }
}
