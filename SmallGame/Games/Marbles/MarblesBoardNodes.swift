import SpriteKit

/// Where balls go on screen, in ball diameters.
enum MarblesLayout {
    /// A flat point: on the triangular grid rows are √3/2 apart; square
    /// points are in doubled coordinates.
    static func spot(_ point: MarblesRules.Point, in lattice: MarblesRules.Lattice) -> CGPoint {
        if lattice == .square { return CGPoint(x: CGFloat(point.c0) / 2, y: CGFloat(point.c1) / 2) }
        return CGPoint(x: CGFloat(point.c0) + CGFloat(point.c1) / 2, y: CGFloat(point.c1) * sqrt(3) / 2)
    }

    /// A shape's ball centers at `diameter`, centered on the origin.
    static func spots(_ shape: MarblesRules.Shape, diameter: CGFloat, in lattice: MarblesRules.Lattice) -> [CGPoint] {
        let raw = shape.map { spot($0, in: lattice) }
        let xs = raw.map(\.x), ys = raw.map(\.y)
        let middle = CGPoint(x: ((xs.min() ?? 0) + (xs.max() ?? 0)) / 2, y: ((ys.min() ?? 0) + (ys.max() ?? 0)) / 2)
        return raw.map { CGPoint(x: ($0.x - middle.x) * diameter, y: ($0.y - middle.y) * diameter) }
    }

    /// The pyramid in 3D, y up, neighbors 1 apart. At 60° barycentric
    /// (a, b, c, d) summing to 4 over a tetrahedron with 4-ball edges; a
    /// square point sits at (c0 / 2, layer / √2, c1 / 2).
    static func position(_ point: MarblesRules.Point, in lattice: MarblesRules.Lattice) -> SIMD3<Float> {
        if lattice == .square {
            return SIMD3(Float(point.c0) / 2, Float(point.c3) / Float(2).squareRoot(), Float(point.c1) / 2)
        }
        let radius = 4 / Float(3).squareRoot()
        let corners: [SIMD3<Float>] = [SIMD3(0, 0, -radius), SIMD3(2, 0, radius / 2), SIMD3(-2, 0, radius / 2),
                                       SIMD3(0, 4 * (Float(2) / 3).squareRoot(), 0)]
        let weights = [point.c0, point.c1, point.c2, point.c3].map(Float.init)
        return zip(weights, corners).reduce(SIMD3<Float>()) { $0 + $1.0 * $1.1 } / 4
    }
}

/// The wooden tray of dimples and the pieces lying in it.
final class MarblesFlatBoard: SKNode {
    let board: MarblesRules.Board
    let diameter: CGFloat
    private let middle: CGPoint
    private let pieces = SKNode()
    private let ghost = SKNode()

    /// Centered on its position, as large as fits in `room`.
    init(room: CGSize, board: MarblesRules.Board) {
        self.board = board
        let spots = board.cells.map { MarblesLayout.spot($0, in: board.lattice) }
        let xs = spots.map(\.x), ys = spots.map(\.y)
        let left = xs.min() ?? 0, bottom = ys.min() ?? 0
        let width = (xs.max() ?? 0) - left + 1, height = (ys.max() ?? 0) - bottom + 1
        middle = CGPoint(x: left + (width - 1) / 2, y: bottom + (height - 1) / 2)
        diameter = min(64, (room.width - 28) / width, (room.height - 28) / height)
        super.init()
        let top = ys.max() ?? 0
        let base: [CGFloat] = spots.filter { $0.y == bottom }.map(\.x)
        let peak = spots.filter { $0.y == top }
        if peak.count == 1, let apex = peak.first, let low = base.min(), let high = base.max() {
            let corners = [CGPoint(x: low, y: bottom), CGPoint(x: high, y: bottom), apex]
            let scale = diameter, center = middle
            addTriangle(corners.map { CGPoint(x: ($0.x - center.x) * scale, y: ($0.y - center.y) * scale) })
        } else {
            let frame = CGSize(width: width * diameter + 22, height: height * diameter + 22)
            let corner = 11 + diameter * (board.lattice == .square ? 0.27 : 0.5)
            let shadow = Chrome.shadow(width: frame.width * 1.08, height: frame.height * 0.5, alpha: 0.4)
            shadow.position = CGPoint(x: 0, y: -frame.height * 0.36)
            shadow.zPosition = -2
            addChild(shadow)
            let edge = SKShapeNode(rectOf: frame, cornerRadius: corner)
            edge.fillColor = Chrome.ink
            edge.strokeColor = Chrome.ink
            edge.lineWidth = Chrome.outline
            edge.position = CGPoint(x: 0, y: -5)
            addChild(edge)
            let tray = SKShapeNode(rectOf: frame, cornerRadius: corner)
            tray.fillColor = .white
            tray.fillTexture = SKTexture(image: MarblesStyle.woodGrain)
            tray.strokeColor = Chrome.ink
            tray.lineWidth = Chrome.outline
            addChild(tray)
        }
        let dimple = MarblesStyle.dimple(square: board.lattice == .square, side: (diameter * 0.86 * 3).rounded())
        for cell in board.cells.indices {
            let node = SKSpriteNode(texture: dimple, size: CGSize(width: diameter * 0.86, height: diameter * 0.86))
            node.position = spot(cell)
            addChild(node)
        }
        pieces.zPosition = 2
        addChild(pieces)
        ghost.zPosition = 3
        addChild(ghost)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func addTriangle(_ corners: [CGPoint]) {
        let path = CGMutablePath()
        path.addLines(between: corners)
        path.closeSubpath()
        let rim = diameter + 25 + 2 * Chrome.outline
        let layers: [(UIColor, CGFloat, CGFloat)] = [(Chrome.ink, rim, -5), (Chrome.ink, rim, 0),
                                                     (MarblesStyle.woodLight, diameter + 25, 0),
                                                     (MarblesStyle.wood, diameter + 19, 0)]
        for (color, width, drop) in layers {
            let plate = SKShapeNode(path: path)
            plate.fillColor = color == Chrome.ink ? Chrome.ink : MarblesStyle.wood
            plate.strokeColor = color
            plate.lineWidth = width
            plate.lineJoin = .round
            plate.position = CGPoint(x: 0, y: drop)
            addChild(plate)
        }
    }

    /// A cell's center in this node.
    func spot(_ cell: Int) -> CGPoint {
        let raw = MarblesLayout.spot(board.cells[cell], in: board.lattice)
        return CGPoint(x: (raw.x - middle.x) * diameter, y: (raw.y - middle.y) * diameter)
    }

    /// The dimple under `point` (in this node), if it's within a ball's reach.
    func cell(at point: CGPoint) -> Int? {
        let nearest = board.cells.indices.min {
            hypot(spot($0).x - point.x, spot($0).y - point.y) < hypot(spot($1).x - point.x, spot($1).y - point.y)
        }
        guard let nearest else { return nil }
        return hypot(spot(nearest).x - point.x, spot(nearest).y - point.y) < diameter * 0.62 ? nearest : nil
    }

    func sync(_ session: MarblesRules.Session, hiding hidden: Int? = nil) {
        pieces.removeAllChildren()
        let all = session.level.fixed.merging(session.placed) { $1 }
        for (piece, cells) in all where piece != hidden {
            let fixed = session.isFixed(piece)
            let node = MarblesStyle.piece(piece, spots: cells.map(spot), diameter: diameter, fixed: fixed)
            node.name = "piece-\(piece)"
            pieces.addChild(node)
        }
    }

    /// A see-through stand-in: where a dragged piece would land, or a hint.
    func showGhost(_ piece: Int?, cells: [Int] = [], pulse: Bool = false) {
        ghost.removeAllChildren()
        ghost.removeAllActions()
        guard let piece else { return }
        ghost.addChild(MarblesStyle.piece(piece, spots: cells.map(spot), diameter: diameter, fixed: false))
        ghost.alpha = 0.45
        guard pulse, !UIAccessibility.isReduceMotionEnabled else { return }
        ghost.run(.repeatForever(.sequence([.fadeAlpha(to: 0.2, duration: 0.45), .fadeAlpha(to: 0.6, duration: 0.45)])))
    }

    func node(of piece: Int) -> SKNode? { pieces.childNode(withName: "piece-\(piece)") }

    /// Every ball lifts a little in turn: the tray is full.
    func celebrate() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        for (order, node) in pieces.children.enumerated() {
            node.run(.sequence([.wait(forDuration: 0.06 * Double(order)), .scale(to: 1.06, duration: 0.12),
                                .scale(to: 1, duration: 0.18)]))
        }
    }
}

/// The shelf below the board: one row of slots for the pieces not yet
/// placed, in level order, that scrolls sideways when they don't all fit.
/// Every slot is the same size and holds every turn of every loose piece.
final class MarblesTray: SKNode {
    let rect: CGRect
    let diameter: CGFloat
    let lattice: MarblesRules.Lattice
    let slotWidth: CGFloat
    private let corner: CGFloat
    private let crop = SKCropNode()
    private let content = SKNode()
    private var order: [Int] = []
    private var nodes: [Int: SKNode] = [:]
    private(set) var offset: CGFloat = 0

    init(rect: CGRect, loose: [Int], lattice: MarblesRules.Lattice) {
        let reach = loose.flatMap {
            MarblesRules.orientations(of: MarblesRules.shapes(lattice)[$0], in: .flat, lattice: lattice)
        }
            .reduce(CGSize(width: 1, height: 1)) { reach, shape in
                let spots = shape.map { MarblesLayout.spot($0, in: lattice) }
                let xs = spots.map(\.x), ys = spots.map(\.y)
                return CGSize(width: max(reach.width, (xs.max() ?? 0) - (xs.min() ?? 0) + 1),
                              height: max(reach.height, (ys.max() ?? 0) - (ys.min() ?? 0) + 1))
            }
        self.rect = rect
        diameter = min(18, (rect.height - 14) / reach.height)
        slotWidth = max(56, reach.width * diameter + 18)
        corner = min(14, rect.height * 0.16)
        self.lattice = lattice
        super.init()
        let mask = SKSpriteNode(color: .white, size: rect.size)
        mask.position = CGPoint(x: rect.midX, y: rect.midY)
        crop.maskNode = mask
        crop.addChild(content)
        addChild(crop)
        order = loose
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The row starts and ends this far in from the screen's sides, and slides past them.
    static let inset: CGFloat = 12

    var contentWidth: CGFloat { CGFloat(order.count) * slotWidth + 2 * Self.inset }
    var maxOffset: CGFloat { max(0, contentWidth - rect.width) }
    var canScroll: Bool { maxOffset > 0 }

    /// Each shown piece's slot in the tray's parent, the scroll applied;
    /// slots scrolled out of view lie outside `rect`.
    var slots: [Int: CGRect] {
        let left = (canScroll ? rect.minX - offset : rect.midX - contentWidth / 2) + Self.inset
        return Dictionary(uniqueKeysWithValues: order.enumerated().map { index, piece in
            (piece, CGRect(x: left + CGFloat(index) * slotWidth, y: rect.minY, width: slotWidth, height: rect.height))
        })
    }

    func slot(at point: CGPoint) -> Int? {
        guard rect.contains(point) else { return nil }
        return slots.first { $0.value.contains(point) }?.key
    }

    /// Ball centers of `piece` as drawn in its slot, in the tray's parent.
    func spots(of piece: Int, shape: MarblesRules.Shape) -> [CGPoint] {
        guard let slot = slots[piece] else { return [] }
        return MarblesLayout.spots(shape, diameter: diameter, in: lattice)
            .map { CGPoint(x: $0.x + slot.midX, y: $0.y + slot.midY) }
    }

    /// Draws `pieces` in order; `hidden` keeps its slot empty while it's dragged.
    func sync(_ pieces: [Int], hiding hidden: Int?, shapes: [Int: MarblesRules.Shape], selected: Int?) {
        order = pieces
        offset = min(max(offset, 0), maxOffset)
        content.removeAllChildren()
        nodes = [:]
        for (piece, slot) in slots {
            let card = SKShapeNode(rect: slot.insetBy(dx: 4, dy: 5), cornerRadius: corner)
            card.fillColor = UIColor(red: 0.12, green: 0.07, blue: 0.04, alpha: 0.42)
            card.strokeColor = piece == selected ? MarblesStyle.amber : UIColor(white: 1, alpha: 0.1)
            card.lineWidth = piece == selected ? 3 : 1
            content.addChild(card)
            guard piece != hidden, let shape = shapes[piece] else { continue }
            let spots = spots(of: piece, shape: shape)
            let node = MarblesStyle.piece(piece, spots: spots, diameter: diameter, fixed: false)
            node.zPosition = 1
            content.addChild(node)
            nodes[piece] = node
        }
        content.position = .zero
    }

    /// Slides the row by `dx` (a finger moving right shows earlier slots).
    func scroll(by dx: CGFloat) {
        let next = min(max(offset - dx, 0), maxOffset)
        content.position.x += offset - next
        offset = next
    }

    /// Scrolls just far enough to show `piece`'s whole slot.
    func reveal(_ piece: Int) {
        guard canScroll, let slot = slots[piece] else { return }
        if slot.minX < rect.minX + Self.inset { scroll(by: rect.minX + Self.inset - slot.minX) }
        if slot.maxX > rect.maxX - Self.inset { scroll(by: rect.maxX - Self.inset - slot.maxX) }
    }

    /// Keeps sliding after a flick, slowing to a stop.
    func coast(from velocity: CGFloat) {
        guard canScroll, abs(velocity) > 60 else { return }
        let duration: CGFloat = 0.5
        var last: CGFloat = 0
        run(.customAction(withDuration: duration) { [weak self] _, elapsed in
            let time = min(elapsed / duration, 1)
            let travelled = velocity * duration / 2 * (1 - (1 - time) * (1 - time))
            self?.scroll(by: travelled - last)
            last = travelled
        }, withKey: "coast")
    }

    func stopCoasting() { removeAction(forKey: "coast") }

    func node(of piece: Int) -> SKNode? { nodes[piece] }

    /// A hinted piece nods in its slot.
    func nudge(_ piece: Int) {
        guard let node = nodes[piece], !UIAccessibility.isReduceMotionEnabled else { return }
        node.run(.sequence([.moveBy(x: 0, y: 6, duration: 0.12), .moveBy(x: 0, y: -6, duration: 0.18)]))
    }
}
