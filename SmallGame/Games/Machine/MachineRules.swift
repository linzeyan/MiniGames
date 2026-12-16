import Foundation

/// Chain Reaction's rules: a pegboard of cells on the science-room shelf,
/// parts that sit on it, and steel balls rolling through them.
///
/// Only the balls move by physics (circle against segment and circle
/// against circle, fixed 1/240 s steps). Everything else — dominoes,
/// seesaw, gate, belt, fan, test tube — runs a fixed rule once something
/// sets it off, so the same layout always plays out the same way and the
/// level generator and the tests run the very world the scene draws.
///
/// Units are cells; cell (x, y) spans x…x+1, y…y+1, y up, row 0 at the bottom.
nonisolated enum MachineRules {
    static let columns = 9
    static let rows = 14
    static let ballRadius = 0.24

    struct Cell: Hashable, Sendable {
        var x: Int
        var y: Int

        static func + (lhs: Cell, rhs: Cell) -> Cell { Cell(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
        static func - (lhs: Cell, rhs: Cell) -> Cell { Cell(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
        static func += (lhs: inout Cell, rhs: Cell) { lhs = lhs + rhs }

        var isOnBoard: Bool { (0..<columns).contains(x) && (0..<rows).contains(y) }
        var index: Int { y * columns + x }
        var origin: Vec { Vec(x: Double(x), y: Double(y)) }
    }

    struct Vec: Equatable, Sendable {
        var x: Double
        var y: Double

        static let zero = Vec(x: 0, y: 0)
        static func + (lhs: Vec, rhs: Vec) -> Vec { Vec(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
        static func - (lhs: Vec, rhs: Vec) -> Vec { Vec(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
        static func * (lhs: Vec, rhs: Double) -> Vec { Vec(x: lhs.x * rhs, y: lhs.y * rhs) }
        static func += (lhs: inout Vec, rhs: Vec) { lhs = lhs + rhs }
        static func -= (lhs: inout Vec, rhs: Vec) { lhs = lhs - rhs }
        static func *= (lhs: inout Vec, rhs: Double) { lhs = lhs * rhs }

        func dot(_ other: Vec) -> Double { x * other.x + y * other.y }
        var length: Double { (x * x + y * y).squareRoot() }
        var cell: Cell { Cell(x: Int(x.rounded(.down)), y: Int(y.rounded(.down))) }
    }

    enum Dir: Int, CaseIterable, Sendable {
        case up, left, down, right

        var vec: Vec {
            switch self {
            case .up: Vec(x: 0, y: 1)
            case .left: Vec(x: -1, y: 0)
            case .down: Vec(x: 0, y: -1)
            case .right: Vec(x: 1, y: 0)
            }
        }

        var step: Cell { Cell(x: Int(vec.x), y: Int(vec.y)) }
    }

    /// Every part. The first eight can sit in the tray; the rest belong to
    /// the level: the tube and the gate join two places, the block is a
    /// fixed obstacle, the beaker is the goal and the hopper holds the first ball.
    enum Kind: String, CaseIterable, Sendable {
        case ramp, longRamp, spring, belt, fan, funnel, dominoes, seesaw
        case tube, gate, block, beaker, hopper

        /// How many ways it can face: a tap cycles through them.
        var poses: Int {
            switch self {
            case .ramp, .longRamp, .spring, .fan: 4
            case .belt, .dominoes, .seesaw, .gate: 2
            case .tube: 3
            case .funnel, .block, .beaker, .hopper: 1
            }
        }

        var isTrayKind: Bool {
            switch self {
            case .ramp, .longRamp, .spring, .belt, .fan, .funnel, .dominoes, .seesaw: true
            case .tube, .gate, .block, .beaker, .hopper: false
            }
        }

        /// Width and height in cells, facing `pose`. Ramps stand up when turned.
        func size(_ pose: Int) -> Cell {
            let standing = pose == 1 || pose == 2
            return switch self {
            case .ramp: Cell(x: standing ? 1 : 2, y: standing ? 2 : 1)
            case .longRamp: Cell(x: standing ? 1 : 3, y: standing ? 3 : 1)
            case .belt, .gate: Cell(x: 2, y: 1)
            case .funnel, .dominoes, .seesaw: Cell(x: 3, y: 1)
            case .spring, .fan, .tube, .block, .beaker, .hopper: Cell(x: 1, y: 1)
            }
        }
    }

    /// A part on the board: its kind, its bottom-left cell, which way it
    /// faces, and for the tube and the gate the second place it joins — the
    /// tube's exit, the gate's button.
    struct Piece: Hashable, Sendable {
        var kind: Kind
        var cell: Cell
        var pose = 0
        var partner: Cell?

        var size: Cell { kind.size(pose) }

        var body: [Cell] {
            let size = size
            return (0..<size.y).flatMap { dy in (0..<size.x).map { dx in Cell(x: cell.x + dx, y: cell.y + dy) } }
        }

        /// Every cell it takes, the partner's included.
        var cells: [Cell] { partner.map { body + [$0] } ?? body }

        var isInside: Bool { cells.allSatisfy(\.isOnBoard) }

        func turned() -> Piece {
            var next = self
            next.pose = (pose + 1) % kind.poses
            return next
        }

        func moved(to cell: Cell) -> Piece {
            var next = self
            next.cell = cell
            return next
        }

        /// The world's order: lowest row first, then left to right. The
        /// world sorts its pieces so the player's layout runs exactly like
        /// the same layout reached in any other order.
        static func before(_ lhs: Piece, _ rhs: Piece) -> Bool {
            if lhs.cell.y != rhs.cell.y { return lhs.cell.y < rhs.cell.y }
            if lhs.cell.x != rhs.cell.x { return lhs.cell.x < rhs.cell.x }
            if lhs.kind != rhs.kind { return lhs.kind.order < rhs.kind.order }
            return lhs.pose < rhs.pose
        }
    }
}

nonisolated extension MachineRules.Kind {
    var order: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}
