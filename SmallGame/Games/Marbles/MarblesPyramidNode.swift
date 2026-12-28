import SceneKit
import SpriteKit

/// The pyramid on its wooden base, through `Board3D`: glass balls where
/// pieces lie, pale beads on the empty spots, and a see-through preview of
/// the move being chosen.
final class MarblesPyramidNode: SKNode {
    private enum T {
        static let squareYaw: Float = 0.22
        static let stackYaw: Float = 0.22 + .pi * 5 / 4
        static let largestBall: CGFloat = 36
        static let fitMargin: CGFloat = 10
    }

    let board: Board3D
    private let marker = SKShapeNode(circleOfRadius: 10)
    private var shown: [Int: (piece: Int, fixed: Bool)] = [:]
    private var anchor: Int?

    let points: [MarblesRules.Point]
    let lattice: MarblesRules.Lattice
    /// The base's corners and the balls' tops, in world space: what the
    /// opening view keeps on screen.
    private(set) var footprint: [SIMD3<Float>] = []

    init(size: CGSize, board pyramid: MarblesRules.Board) {
        points = pyramid.cells
        lattice = pyramid.lattice
        board = Board3D(size: size, cells: pyramid.cells.map { MarblesLayout.position($0, in: pyramid.lattice) },
                        cellRadius: 0.5)
        super.init()
        addChild(board)
        var view = board.view
        let base: SCNNode
        if lattice == .square {
            let side = (pyramid.cells.map(\.c0).max() ?? 8) / 2
            let isSquare = pyramid.cells.filter { $0.c3 == 0 }.count == (side + 1) * (side + 1)
            base = isSquare ? Self.squareBase(side: side) : Self.squareTriangleBase(side: side)
            view.yaw = isSquare ? T.squareYaw : T.stackYaw
        } else {
            base = Self.base(side: pyramid.cells.map(\.c0).max() ?? 4)
        }
        board.world.addChildNode(base)
        board.setView(view)
        let (low, high) = base.boundingBox
        let corners = (0..<8).map { corner in
            base.simdConvertPosition(SIMD3(Float(corner & 1 == 0 ? low.x : high.x),
                                           Float(corner & 2 == 0 ? low.y : high.y),
                                           Float(corner & 4 == 0 ? low.z : high.z)), to: nil)
        }
        footprint = corners + board.cells.map { $0 + SIMD3(0, 0.45, 0) }
        let grow = Float(board.project(board.center).scale * 0.84 / T.largestBall)
        board.center(on: footprint)
        view.distance = min(view.distance * max(1, grow),
                            max(board.distance(fitting: footprint, margin: T.fitMargin), view.distance * grow))
        board.setView(view)
        board.center(on: footprint)
        marker.strokeColor = MarblesStyle.amber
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

    /// A low wooden triangle under the bottom layer, `side` balls past the first along each edge.
    private static func base(side: Int) -> SCNNode {
        let corners = [MarblesRules.Point(side, 0, 0, 0), MarblesRules.Point(0, side, 0, 0),
                       MarblesRules.Point(0, 0, side, 0)]
            .map { MarblesLayout.position($0, in: .triangular) }
        let middle = corners.reduce(SIMD3<Float>(), +) / 3
        let path = UIBezierPath()
        for (index, corner) in corners.enumerated() {
            let out = corner + simd_normalize(corner - middle) * 0.8
            let point = CGPoint(x: CGFloat(out.x), y: CGFloat(-out.z))
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.close()
        return plank(path)
    }

    /// A low wooden square under the bottom layer, `side` balls past the first along each edge.
    private static func squareBase(side: Int) -> SCNNode {
        let reach = CGFloat(side) + 1.1
        let rect = CGRect(x: -0.55, y: -CGFloat(side) - 0.55, width: reach, height: reach)
        return plank(UIBezierPath(roundedRect: rect, cornerRadius: 0.4))
    }

    /// A low wooden right triangle under a stack of square-grid triangles,
    /// its legs along the floor's x and z and its two sharp tips cut off
    /// square just past the corner marbles.
    private static func squareTriangleBase(side: Int) -> SCNNode {
        let edge: CGFloat = 0.55, end = CGFloat(side) + edge, cut = edge - edge * sqrt(2)
        let path = UIBezierPath()
        path.move(to: CGPoint(x: -edge, y: edge))
        path.addLine(to: CGPoint(x: end, y: edge))
        path.addLine(to: CGPoint(x: end, y: cut))
        path.addLine(to: CGPoint(x: -cut, y: -end))
        path.addLine(to: CGPoint(x: -edge, y: -end))
        path.close()
        return plank(path)
    }

    /// `path` (x along the floor's x, y along its −z) as a wooden slab just under the balls.
    private static func plank(_ path: UIBezierPath) -> SCNNode {
        let shape = SCNShape(path: path, extrusionDepth: 0.25)
        shape.chamferRadius = 0.08
        let top = SCNMaterial()
        top.diffuse.contents = MarblesStyle.woodGrain
        top.diffuse.wrapS = .repeat
        top.diffuse.wrapT = .repeat
        top.diffuse.contentsTransform = SCNMatrix4MakeScale(0.25, 0.25, 1)
        top.specular.contents = UIColor(white: 1, alpha: 0.12)
        let edge = SCNMaterial()
        edge.diffuse.contents = MarblesStyle.wood
        edge.specular.contents = UIColor.black
        shape.materials = [top, edge, edge, top, edge]
        let node = SCNNode(geometry: shape)
        node.simdEulerAngles = SIMD3(-.pi / 2, 0, 0)
        node.simdPosition = SIMD3(0, -0.42 - 0.125, 0)
        return node
    }

    /// Balls and beads to match the session; a newly placed piece drops in.
    func sync(_ session: MarblesRules.Session, animated: Bool) {
        let owner = session.owner
        for cell in owner.indices {
            guard let piece = owner[cell] else {
                if shown[cell] != nil || board.content(at: cell) == nil {
                    board.set(MarblesStyle.slot3D(), at: cell)
                    shown[cell] = nil
                }
                continue
            }
            let fixed = session.isFixed(piece)
            if let current = shown[cell], current.piece == piece, current.fixed == fixed { continue }
            let cells = (session.level.fixed[piece] ?? session.placed[piece]) ?? []
            board.set(MarblesStyle.ball3D(piece, fixed: fixed, toward: bonds(of: cells, at: cell)), at: cell,
                      animated: animated)
            shown[cell] = (piece, fixed)
        }
    }

    /// Shows `piece` on `cells` see-through, with a ring on `anchor`.
    func preview(_ piece: Int?, cells: [Int], anchor: Int?) {
        self.anchor = anchor
        guard let piece else {
            board.showPreview([:])
            follow()
            return
        }
        board.showPreview(Dictionary(uniqueKeysWithValues: cells.map { cell in
            (cell, MarblesStyle.ball3D(piece, fixed: false, toward: bonds(of: cells, at: cell)))
        }))
        follow()
    }

    /// From `cell` toward each of its neighbors among `cells`, in board space.
    private func bonds(of cells: [Int], at cell: Int) -> [SIMD3<Float>] {
        cells.filter { points[$0].isNeighbor(of: points[cell], in: lattice) }
            .map { board.cells[$0] - board.cells[cell] }
    }

    /// Keeps the ring on the anchor as the view turns.
    func follow() {
        guard let anchor else {
            marker.isHidden = true
            return
        }
        let seen = board.project(board.cells[anchor])
        marker.isHidden = false
        marker.position = seen.point
        marker.setScale(seen.scale * 0.55 / 10)
    }

    /// The level is full: every ball hops in turn, front to back.
    func celebrate() {
        guard !board.isCalm else { return }
        let order = board.cells.indices.sorted { board.cells[$0].y < board.cells[$1].y }
        for (step, cell) in order.enumerated() {
            guard let node = board.content(at: cell) else { continue }
            let hop = SCNAction.sequence([.wait(duration: 0.02 * Double(step)),
                                          .moveBy(x: 0, y: 0.25, z: 0, duration: 0.1),
                                          .moveBy(x: 0, y: -0.25, z: 0, duration: 0.14)])
            node.runAction(hop)
        }
    }

    /// The balls of `piece` blink: take this one out.
    func flash(_ cells: [Int]) {
        for cell in cells {
            board.content(at: cell)?.runAction(.sequence([.fadeOpacity(to: 0.2, duration: 0.18),
                                                          .fadeOpacity(to: 1, duration: 0.18),
                                                          .fadeOpacity(to: 0.2, duration: 0.18),
                                                          .fadeOpacity(to: 1, duration: 0.18)]))
        }
    }
}
