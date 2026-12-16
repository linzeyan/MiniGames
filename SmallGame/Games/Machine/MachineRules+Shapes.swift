import Foundation

nonisolated extension MachineRules {
    /// The numbers the whole machine runs on, in cells and seconds.
    enum Physics {
        static let step = 1.0 / 240
        static let gravity = 22.0
        static let maxSpeed = 16.0
        static let rollDrag = 0.9
        static let floorDrag = 3.0
        static let ballBounce = 0.55
        static let wallBounce = 0.3
        static let beltSpeed = 3.6
        static let beltGrip = 14.0
        static let springSpeed = 9.5
        static let windPush = 34.0
        static let windReach = 4
        static let dominoGap = 0.12
        static let dominoFall = 0.16
        static let pushSpeed = 3.4
        static let seesawLaunch = 10.5
        static let seesawImpact = 1.0
        static let tubeSpeed = 2.5
        static let restSpeed = 0.12
        static let restTime = 0.5
        static let timeLimit = 30.0
    }

    struct Rect: Equatable, Sendable {
        var minX: Double
        var minY: Double
        var maxX: Double
        var maxY: Double

        func contains(_ point: Vec) -> Bool {
            point.x >= minX && point.x <= maxX && point.y >= minY && point.y <= maxY
        }
    }

    /// What a segment does besides being solid.
    enum Role: Equatable, Sendable {
        case solid
        /// The i-th domino of a row, there until it falls.
        case domino(Int)
        /// The seesaw plank for one tilt: −1 left end down, +1 right end down.
        case plank(Int)
        /// The gate's bar, there until its button is pressed.
        case gateBar
    }

    /// A wall the ball can't pass: a capsule from `from` to `to`.
    struct Segment: Sendable {
        var from: Vec
        var to: Vec
        var thickness = 0.05
        var bounce = 0.12
        /// A spring's face: the speed it sends the ball off with.
        var kick: Vec?
        /// A belt's top: the speed it carries the ball at, along from → to.
        var drive: Double?
        var role = Role.solid
        /// The piece it belongs to, once in a world.
        var piece = 0
    }

    /// Everything one piece puts on the board, in board coordinates.
    struct Shape: Sendable {
        var segments: [Segment] = []
        var wind: Dir?
        var goal: Rect?
        var button: Rect?
        var mouth: Vec?
        var exit: (point: Vec, dir: Dir)?
        /// The ball it holds before anything happens.
        var home: Vec?
    }

    static func shape(_ piece: Piece) -> Shape {
        var shape = localShape(piece)
        let origin = piece.cell.origin
        shape.segments = shape.segments.map {
            var segment = $0
            segment.from += origin
            segment.to += origin
            return segment
        }
        shape.goal = shape.goal.map { Rect(minX: $0.minX + origin.x, minY: $0.minY + origin.y,
                                           maxX: $0.maxX + origin.x, maxY: $0.maxY + origin.y) }
        shape.mouth = shape.mouth.map { $0 + origin }
        shape.home = shape.home.map { $0 + origin }
        if let partner = piece.partner {
            let offset = partner.origin
            shape.button = shape.button.map { Rect(minX: $0.minX + offset.x, minY: $0.minY + offset.y,
                                                   maxX: $0.maxX + offset.x, maxY: $0.maxY + offset.y) }
            shape.exit = shape.exit.map { ($0.point + offset, $0.dir) }
            shape.segments += partnerSegments(piece).map {
                var segment = $0
                segment.from += offset
                segment.to += offset
                return segment
            }
        }
        return shape
    }

    private static func localShape(_ piece: Piece) -> Shape {
        switch piece.kind {
        case .ramp: Shape(segments: [ramp(length: 2, pose: piece.pose)])
        case .longRamp: Shape(segments: [ramp(length: 3, pose: piece.pose)])
        case .spring: spring(Dir(rawValue: piece.pose) ?? .up)
        case .fan: fan(Dir(rawValue: piece.pose) ?? .up)
        case .funnel: funnel()
        case .belt: belt(forward: piece.pose == 0)
        case .dominoes: mirrored(dominoes(), piece.pose == 1)
        case .seesaw: mirrored(seesaw(), piece.pose == 1)
        case .gate: mirrored(gate(), piece.pose == 1)
        case .tube: Shape(mouth: Vec(x: 0.5, y: 0.55), exit: (Vec(x: 0.5, y: 0.5) + tubeExit(piece.pose).vec * 0.25,
                                                               tubeExit(piece.pose)))
        case .block: Shape(segments: box(0.04, 0.04, 0.96, 0.96, thickness: 0.03, bounce: Physics.wallBounce))
        case .beaker: beaker()
        case .hopper: Shape(home: Vec(x: 0.5, y: 0.5))
        }
    }

    static func tubeExit(_ pose: Int) -> Dir { [.down, .left, .right][pose % 3] }

    /// The button cup that sits at a gate's partner cell.
    private static func partnerSegments(_ piece: Piece) -> [Segment] {
        guard piece.kind == .gate else { return [] }
        return [Segment(from: Vec(x: 0.12, y: 0.1), to: Vec(x: 0.88, y: 0.1)),
                Segment(from: Vec(x: 0.12, y: 0.1), to: Vec(x: 0.12, y: 0.6)),
                Segment(from: Vec(x: 0.88, y: 0.1), to: Vec(x: 0.88, y: 0.6))]
    }

    /// Ramp poses in tap order: shallow falling right, steep falling right,
    /// steep falling left, shallow falling left.
    static func ramp(length: Int, pose: Int) -> Segment {
        let long = Double(length) - 0.04
        let (from, to) = switch pose {
        case 1: (Vec(x: 0.2, y: long), Vec(x: 0.8, y: 0.04))
        case 2: (Vec(x: 0.2, y: 0.04), Vec(x: 0.8, y: long))
        case 3: (Vec(x: 0.04, y: 0.2), Vec(x: long, y: 0.8))
        default: (Vec(x: 0.04, y: 0.8), Vec(x: long, y: 0.2))
        }
        return Segment(from: from, to: to, thickness: 0.06, bounce: 0.1)
    }

    static func box(_ minX: Double, _ minY: Double, _ maxX: Double, _ maxY: Double,
                    thickness: Double = 0.04, bounce: Double = 0.2) -> [Segment] {
        let corners = [Vec(x: minX, y: minY), Vec(x: maxX, y: minY), Vec(x: maxX, y: maxY), Vec(x: minX, y: maxY)]
        return corners.indices.map {
            Segment(from: corners[$0], to: corners[($0 + 1) % 4], thickness: thickness, bounce: bounce)
        }
    }

    /// `point` turned a quarter `turns` times counter-clockwise about the cell's middle.
    static func turned(_ point: Vec, _ turns: Int) -> Vec {
        var offset = point - Vec(x: 0.5, y: 0.5)
        for _ in 0..<(turns % 4) { offset = Vec(x: -offset.y, y: offset.x) }
        return offset + Vec(x: 0.5, y: 0.5)
    }

    private static func spring(_ dir: Dir) -> Shape {
        var segments = box(0.12, 0.02, 0.88, 0.36)
        segments[2].kick = Dir.up.vec * Physics.springSpeed
        segments[2].bounce = 0
        return Shape(segments: segments.map {
            var segment = $0
            segment.from = turned($0.from, dir.rawValue)
            segment.to = turned($0.to, dir.rawValue)
            segment.kick = $0.kick.map { _ in dir.vec * Physics.springSpeed }
            return segment
        })
    }

    private static func fan(_ dir: Dir) -> Shape {
        Shape(segments: box(0.16, 0.16, 0.84, 0.84, thickness: 0.03), wind: dir)
    }

    private static func funnel() -> Shape {
        Shape(segments: [Segment(from: Vec(x: 0.03, y: 0.97), to: Vec(x: 1.0, y: 0.22)),
                         Segment(from: Vec(x: 1.0, y: 0.22), to: Vec(x: 1.0, y: 0.0)),
                         Segment(from: Vec(x: 2.97, y: 0.97), to: Vec(x: 2.0, y: 0.22)),
                         Segment(from: Vec(x: 2.0, y: 0.22), to: Vec(x: 2.0, y: 0.0))])
    }

    private static func belt(forward: Bool) -> Shape {
        var segments = box(0.06, 0.22, 1.94, 0.58)
        segments[2] = Segment(from: Vec(x: 0.06, y: 0.58), to: Vec(x: 1.94, y: 0.58), bounce: 0.05,
                              drive: forward ? Physics.beltSpeed : -Physics.beltSpeed)
        return Shape(segments: segments)
    }

    /// Where the dominoes stand, left to right, before mirroring.
    static let dominoSpots = [0.4, 0.9, 1.4]

    private static func dominoes() -> Shape {
        var segments = [Segment(from: Vec(x: 0.04, y: 0.1), to: Vec(x: 2.96, y: 0.1), thickness: 0.04)]
        for (index, x) in dominoSpots.enumerated() {
            segments.append(Segment(from: Vec(x: x, y: 0.14), to: Vec(x: x, y: 0.9), thickness: 0.06,
                                    role: .domino(index)))
        }
        return Shape(segments: segments, home: Vec(x: 2.25, y: 0.14 + ballRadius))
    }

    static let seesawPivot = Vec(x: 1.5, y: 0.5)
    static let seesawAngle = 15.0 * Double.pi / 180
    static let seesawHalf = 1.4

    /// The plank's two ends for a tilt (−1 left end down), and its upward normal.
    static func plank(tilt: Int) -> (low: Vec, high: Vec, normal: Vec) {
        let along = Vec(x: cos(seesawAngle), y: Double(-tilt) * sin(seesawAngle))
        let left = seesawPivot - along * seesawHalf
        let right = seesawPivot + along * seesawHalf
        let normal = Vec(x: -along.y, y: along.x)
        return tilt < 0 ? (left, right, normal) : (right, left, normal)
    }

    private static func seesaw() -> Shape {
        var segments = [Segment(from: Vec(x: 1.5, y: 0.44), to: Vec(x: 1.24, y: 0.0)),
                        Segment(from: Vec(x: 1.5, y: 0.44), to: Vec(x: 1.76, y: 0.0))]
        for tilt in [-1, 1] {
            let plank = plank(tilt: tilt)
            segments.append(Segment(from: plank.low, to: plank.high, thickness: 0.06, bounce: 0.15,
                                    role: .plank(tilt)))
            for end in [plank.low, plank.high] {
                segments.append(Segment(from: end, to: end + plank.normal * 0.24, thickness: 0.04,
                                        role: .plank(tilt)))
            }
        }
        return Shape(segments: segments, home: seesawSeat(tilt: -1, side: -1))
    }

    private static func gate() -> Shape {
        let ledge = Segment(from: Vec(x: 0.04, y: 0.44), to: Vec(x: 1.96, y: 0.24))
        let back = Segment(from: Vec(x: 0.04, y: 0.44), to: Vec(x: 0.04, y: 0.95))
        let bar = Segment(from: Vec(x: 1.52, y: 0.28), to: Vec(x: 1.52, y: 0.98), thickness: 0.06, role: .gateBar)
        let homeX = 1.52 - 0.06 - ballRadius - 0.01
        let ledgeY = 0.44 - 0.2 * (homeX - 0.04) / 1.92
        return Shape(segments: [ledge, back, bar], button: Rect(minX: 0.12, minY: 0.1, maxX: 0.88, maxY: 0.8),
                     home: Vec(x: homeX, y: ledgeY + ballRadius + 0.055))
    }

    private static func beaker() -> Shape {
        Shape(segments: [Segment(from: Vec(x: 0.05, y: 0.04), to: Vec(x: 0.05, y: 0.85)),
                         Segment(from: Vec(x: 0.95, y: 0.04), to: Vec(x: 0.95, y: 0.85)),
                         Segment(from: Vec(x: 0.05, y: 0.04), to: Vec(x: 0.95, y: 0.04))],
              goal: Rect(minX: 0.1, minY: 0.04, maxX: 0.9, maxY: 0.75))
    }

    /// A 3-wide shape flipped left to right (its button cell is not).
    private static func mirrored(_ shape: Shape, _ flip: Bool) -> Shape {
        guard flip else { return shape }
        var flipped = shape
        let width = 3.0
        let span = shape.button == nil ? width : 2.0
        flipped.segments = shape.segments.map {
            var segment = $0
            segment.from.x = span - $0.from.x
            segment.to.x = span - $0.to.x
            if case .plank(let tilt) = $0.role { segment.role = .plank(-tilt) }
            return segment
        }
        flipped.home = shape.home.map { Vec(x: span - $0.x, y: $0.y) }
        return flipped
    }
}
