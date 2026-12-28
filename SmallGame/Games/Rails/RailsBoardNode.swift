import SceneKit
import SpriteKit

/// The coaster through `Board3D`: blocks on the lawn, beads on
/// the spots where a block would join, a see-through preview of the move
/// being chosen, and the car.
final class RailsBoardNode: SKNode {
    typealias Rules = RailsRules

    private enum T {
        static let speed: Double = 3.2
        static let carLift: Double = 0.16
        static let fall: TimeInterval = 1.6
        static let lawnTop: Float = -0.5
        static let fitMargin: CGFloat = 6
    }

    let board: Board3D
    let size: Rules.Cell
    private let marker = SKShapeNode(circleOfRadius: 10)
    private var anchor: Int?
    private var shown: [Int: String] = [:]
    private let car = RailsStyle.car()

    /// The car's ride: points along the track and where each block starts.
    private var ride: [(position: SIMD3<Double>, normal: SIMD3<Double>)] = []
    private var rideStarts: [Int] = []
    private var along: Double = 0
    private var lengths: [Double] = []
    private var finish: (() -> Void)?
    private var falling: (velocity: SIMD3<Float>, left: TimeInterval)?
    private(set) var isRiding = false
    /// Called with the index of each block as the car rolls onto it.
    var onBlock: ((Int) -> Void)?
    private var lastBlock = -1

    init(size viewport: CGSize, level: Rules.Level) {
        size = level.size
        var cells: [SIMD3<Float>] = []
        for depth in 0..<level.size.z {
            for y in 0..<level.size.y {
                for x in 0..<level.size.x { cells.append(SIMD3(Float(x), Float(y), Float(depth))) }
            }
        }
        board = Board3D(size: viewport, cells: cells, cellRadius: 0.5)
        super.init()
        var view = board.view
        view.yaw = Self.openingYaw(level, around: view)
        board.setView(view)
        view.distance = board.distance(fitting: Self.extent(level.size), margin: T.fitMargin)
        board.setView(view)
        addChild(board)
        board.world.addChildNode(RailsStyle.lawn(level.size))
        board.world.addChildNode(car)
        marker.strokeColor = RailsStyle.bunting
        marker.lineWidth = 3
        marker.fillColor = .clear
        marker.zPosition = 5
        marker.isHidden = true
        addChild(marker)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func openingYaw(_ level: Rules.Level, around view: Board3D.View) -> Float {
        let solid = level.loop.flatMap(\.solid)
        let track = Rules.run(level.loop, from: level.start, stations: []).steps.flatMap { Rules.path(of: $0) }
        let yaws = (0..<4).map { view.yaw + Float($0) * .pi / 2 }
        let seen = yaws.map { turn in
            let pitch = Double(view.pitch), yaw = Double(turn)
            let eye = SIMD3<Double>(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))
            return track.filter { sample in
                let origin = sample.position + sample.normal * 0.06
                return (sample.normal * eye).sum() > 0.05 && !solid.contains { hits($0, from: origin, toward: eye) }
            }.count
        }
        return yaws[seen.indices.max { seen[$0] < seen[$1] } ?? 0]
    }

    /// The corners of the lawn island and of the room above it: all of it
    /// stays inside the viewport, so nothing is cut off at its edge.
    private static func extent(_ size: Rules.Cell) -> [SIMD3<Float>] {
        let low = SIMD3<Float>(-1.1, -1.15, -1.1), high = SIMD3<Float>(Float(size.x) + 0.1, Float(size.y) - 0.5,
                                                                     Float(size.z) + 0.1)
        return (0..<8).map { corner in
            SIMD3(corner & 1 == 0 ? low.x : high.x, corner & 2 == 0 ? low.y : high.y, corner & 4 == 0 ? low.z : high.z)
        }
    }

    private static func hits(_ cell: Rules.Cell, from origin: SIMD3<Double>, toward direction: SIMD3<Double>) -> Bool {
        var near = 0.0001, far = Double.infinity
        for axis in 0..<3 {
            let low = Double(cell[axis]) - 0.5 - origin[axis], high = Double(cell[axis]) + 0.5 - origin[axis]
            guard direction[axis] != 0 else {
                if low > 0 || high < 0 { return false }
                continue
            }
            let first = low / direction[axis], second = high / direction[axis]
            near = max(near, min(first, second))
            far = min(far, max(first, second))
        }
        return near <= far
    }

    func index(_ cell: Rules.Cell) -> Int { cell.x + size.x * (cell.y + size.y * cell.z) }

    func cell(_ index: Int) -> Rules.Cell {
        Rules.Cell(index % size.x, index / size.x % size.y, index / (size.x * size.y))
    }

    /// Blocks and spot beads to match the session; a newly set block drops in.
    func sync(_ session: Rules.Session, spots: Set<Rules.Cell>, animated: Bool) {
        var wanted: [Int: (key: String, make: () -> SCNNode)] = [:]
        let stations = Dictionary(session.level.stations.map { ($0.cell, $0.kind) }) { first, _ in first }
        for piece in session.level.fixed {
            let station = stations[piece.cell]
            wanted[index(piece.cell)] = ("fixed-\(piece.kind)-\(piece.pose)",
                                         { RailsStyle.block(piece, fixed: true, station: station) })
        }
        for piece in session.placed.values {
            wanted[index(piece.cell)] = ("placed-\(piece.kind)-\(piece.pose)",
                                         { RailsStyle.block(piece, fixed: false) })
        }
        for cell in spots where wanted[index(cell)] == nil { wanted[index(cell)] = ("spot", RailsStyle.spot) }
        for cell in Set(shown.keys).subtracting(wanted.keys) {
            board.set(nil, at: cell)
            shown[cell] = nil
        }
        for (cell, item) in wanted where shown[cell] != item.key {
            board.set(item.make(), at: cell, animated: animated && item.key.hasPrefix("placed"))
            shown[cell] = item.key
        }
    }

    /// Shows `piece` see-through, with a ring on `spot`, the cell it was chosen from.
    func preview(_ piece: Rules.Piece?, at spot: Rules.Cell? = nil) {
        guard let piece else {
            anchor = nil
            board.showPreview([:])
            follow()
            return
        }
        anchor = index(spot ?? piece.cell)
        board.showPreview([index(piece.cell): RailsStyle.block(piece, fixed: false)])
        follow()
    }

    /// Keeps the ring on the chosen cell as the view turns.
    func follow() {
        guard let anchor else {
            marker.isHidden = true
            return
        }
        let seen = board.project(board.cells[anchor])
        marker.isHidden = false
        marker.position = seen.point
        marker.setScale(seen.scale * 0.62 / 10)
    }

    // MARK: - The car

    /// Parks the car halfway along the platform.
    func park(_ level: Rules.Level) {
        stop()
        let run = Rules.run(level.loop, from: level.start, stations: [])
        guard let first = run.steps.first else { return }
        let path = Rules.path(of: first)
        place(at: path[path.count / 2], toward: path[path.count / 2 + 1].position - path[path.count / 2].position)
        car.opacity = 1
    }

    private func stop() {
        car.removeAllActions()
        ride = []
        falling = nil
        finish = nil
        fallDone = nil
        isRiding = false
    }

    private func place(at sample: Rules.Sample, toward ahead: SIMD3<Double>) {
        place(position: sample.position, normal: sample.normal, ahead: ahead)
    }

    private func place(position: SIMD3<Double>, normal: SIMD3<Double>, ahead: SIMD3<Double>) {
        let forward = simd_normalize(SIMD3<Float>(ahead))
        let up = simd_normalize(SIMD3<Float>(normal))
        let right = simd_normalize(simd_cross(up, forward))
        car.simdPosition = SIMD3<Float>(position + normal * T.carLift)
        car.simdOrientation = simd_quatf(simd_float3x3(columns: (right, simd_cross(forward, right), forward)))
    }

    /// Sends the car along `run`'s blocks; `done` is called at the end of the
    /// ride, after a derailed car has fallen. Calm, it jumps to the end.
    func start(_ run: Rules.Run, calm: Bool, done: @escaping () -> Void) {
        stop()
        car.opacity = 1
        ride = []
        rideStarts = []
        for step in run.steps {
            let samples = Rules.path(of: step)
            rideStarts.append(ride.count)
            ride += (ride.isEmpty ? samples : Array(samples.dropFirst())).map { ($0.position, $0.normal) }
        }
        guard ride.count > 1 else { return done() }
        lengths = [0]
        for (first, second) in zip(ride, ride.dropFirst()) {
            lengths.append((lengths.last ?? 0) + simd_length(second.position - first.position))
        }
        along = calm ? (lengths.last ?? 0) : 0
        lastBlock = -1
        isRiding = true
        fallDone = done
        let derailed = run.outcome == .derailed
        finish = { [weak self] in
            guard let self else { return }
            if derailed, !calm {
                let last = ride[ride.count - 1].position - ride[ride.count - 2].position
                var velocity = SIMD3<Float>(simd_normalize(last) * T.speed)
                velocity.y += 2.2
                falling = (velocity, T.fall)
            } else {
                isRiding = false
                done()
            }
        }
        update(elapsed: 0)
    }

    private var fallDone: (() -> Void)?

    private func onLawn(_ point: SIMD3<Float>) -> Bool {
        point.x > -1.1 && point.x < Float(size.x) + 0.1 && point.z > -1.1 && point.z < Float(size.z) + 0.1
    }

    /// A little cloud of dust where the derailed car hits the grass.
    private func puff(at point: SIMD3<Float>) {
        guard !board.isCalm else { return }
        for index in 0..<6 {
            let ball = SCNNode(geometry: SCNSphere(radius: 0.12))
            ball.geometry?.firstMaterial = RailsStyle.material(RailsStyle.cream, key: "dust", shine: 4)
            let angle = Float(index) / 6 * 2 * .pi
            ball.simdPosition = point + SIMD3(cos(angle) * 0.1, 0, sin(angle) * 0.1)
            let drift = SCNVector3(cos(angle) * 0.45, 0.35, sin(angle) * 0.45)
            ball.runAction(.sequence([.group([.move(by: drift, duration: 0.6), .scale(to: 2.2, duration: 0.6),
                                              .fadeOut(duration: 0.6)]), .removeFromParentNode()]))
            board.world.addChildNode(ball)
        }
    }

    /// Moves the car along its ride, or lets it fall off the end.
    func update(elapsed: TimeInterval) {
        if var fall = falling {
            fall.velocity.y -= Float(9 * elapsed)
            car.simdPosition += fall.velocity * Float(elapsed)
            let landed = car.simdPosition.y <= T.lawnTop + 0.12 && fall.velocity.y < 0 && onLawn(car.simdPosition)
            if landed {
                car.simdPosition.y = T.lawnTop + 0.12
                if fall.velocity.y < -1.2 { puff(at: car.simdPosition) }
                fall.velocity = SIMD3(fall.velocity.x * 0.5, -fall.velocity.y * 0.35, fall.velocity.z * 0.5)
            } else {
                car.simdOrientation = simd_quatf(angle: Float(elapsed) * 7, axis: simd_normalize(SIMD3(1, 0, 0.4)))
                    * car.simdOrientation
            }
            fall.left -= elapsed
            car.opacity = CGFloat(min(1, max(0, fall.left / 0.4)))
            falling = fall
            if fall.left <= 0 {
                falling = nil
                isRiding = false
                fallDone?()
                fallDone = nil
            }
            return
        }
        guard isRiding, !ride.isEmpty, let total = lengths.last else { return }
        along = min(total, along + elapsed * T.speed)
        let index = lengths.firstIndex { $0 >= along } ?? ride.count - 1
        let low = max(0, index - 1)
        let span = lengths[index] - lengths[low]
        let mix = span > 0 ? (along - lengths[low]) / span : 1
        let position = ride[low].position + (ride[index].position - ride[low].position) * mix
        let normal = simd_normalize(ride[low].normal + (ride[index].normal - ride[low].normal) * mix)
        let next = max(index, 1)
        place(position: position, normal: normal, ahead: ride[next].position - ride[next - 1].position)
        let block = (rideStarts.lastIndex { $0 <= low }) ?? 0
        if block != lastBlock {
            lastBlock = block
            onBlock?(block)
        }
        if along >= total {
            let end = finish
            finish = nil
            end?()
        }
    }
}
