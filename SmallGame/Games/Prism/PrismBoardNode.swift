import SpriteKit

/// The board and tray of one deal, fitted between the HUD and the buttons:
/// stone slabs on a dark mat, a node per piece kept in line with the session,
/// and the light drawn over the slabs.
final class PrismBoardNode: SKNode {
    enum T {
        static let maxCell: CGFloat = 64
        static let slot: CGFloat = 52
        static let slotGap: CGFloat = 6
        static let perRow = 6
        static let trayPad: CGFloat = 8
    }

    private let width: Int
    private let height: Int
    private(set) var cell: CGFloat = 50
    private var origin = CGPoint.zero
    private(set) var slots: [CGPoint] = []
    private let beams = SKNode()
    private let hover = SKShapeNode()
    private let picked = SKShapeNode()
    private let needs = SKNode()
    private var needSpots: [CGPoint] = []
    private var hintRing: SKNode?
    private(set) var pieces: [Int: PrismPieceNode] = [:]
    private(set) var trayPieces: [Int: PrismPieceNode] = [:]

    /// Lays out `board` with the tray sitting on `floor` and the board below `ceiling`.
    init(board: PrismRules.Board, size: CGSize, floor: CGFloat, ceiling: CGFloat) {
        width = board.width
        height = board.height
        super.init()
        let count = board.tray.count
        let rows = (count + T.perRow - 1) / T.perRow
        let columns = min(count, T.perRow)
        let trayWidth = CGFloat(columns) * (T.slot + T.slotGap) - T.slotGap + T.trayPad * 2
        let trayHeight = CGFloat(rows) * (T.slot + T.slotGap) - T.slotGap + T.trayPad * 2
        let trayRect = CGRect(x: (size.width - trayWidth) / 2, y: floor, width: trayWidth, height: trayHeight)
        let bottom = rows == 0 ? floor : trayRect.maxY + 18
        cell = min(T.maxCell, (size.width - 24) / CGFloat(width), (ceiling - bottom - 12) / CGFloat(height))
            .rounded(.down)
        origin = CGPoint(x: (size.width - cell * CGFloat(width)) / 2,
                         y: (bottom + (ceiling - bottom - cell * CGFloat(height)) / 2).rounded())
        slots = (0..<count).map { slot in
            let row = slot / T.perRow
            let inRow = min(T.perRow, count - row * T.perRow)
            let column = CGFloat(slot % T.perRow) - CGFloat(inRow - 1) / 2
            return CGPoint(x: size.width / 2 + column * (T.slot + T.slotGap),
                           y: trayRect.maxY - T.trayPad - T.slot / 2 - CGFloat(row) * (T.slot + T.slotGap))
        }
        addChild(slabs())
        if rows > 0 { addChild(tray(trayRect)) }
        beams.zPosition = 2
        addChild(beams)
        addChild(needs)
        for (outline, color) in [(hover, UIColor.white), (picked, PrismStyle.amber)] {
            outline.strokeColor = color.withAlphaComponent(0.85)
            outline.lineWidth = 2
            outline.fillColor = color.withAlphaComponent(0.12)
            outline.zPosition = 1
            outline.isHidden = true
            addChild(outline)
        }
        hover.path = CGPath(roundedRect: CGRect(x: -cell / 2 + 2, y: -cell / 2 + 2, width: cell - 4, height: cell - 4),
                            cornerWidth: 8, cornerHeight: 8, transform: nil)
        picked.path = CGPath(roundedRect: CGRect(x: -T.slot / 2, y: -T.slot / 2, width: T.slot, height: T.slot),
                             cornerWidth: 10, cornerHeight: 10, transform: nil)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The paved square: a curb in the kit's outline round one stone slab
    /// per cell, a few shaded darker so the paving doesn't read as a grid.
    private func slabs() -> SKNode {
        let rect = CGRect(x: origin.x, y: origin.y, width: cell * CGFloat(width), height: cell * CGFloat(height))
        let curb = Chrome.plateNode(size: rect.insetBy(dx: -8, dy: -8).size, fill: PrismStyle.curb, radius: 14)
        curb.position = CGPoint(x: rect.midX, y: rect.midY)
        let texture = SKTexture(imageNamed: "prism_slab")
        for y in 0..<height {
            for x in 0..<width {
                let slab = SKSpriteNode(texture: texture, size: CGSize(width: cell + 1, height: cell + 1))
                let center = point(PrismRules.Cell(x: x, y: y))
                slab.position = CGPoint(x: center.x - rect.midX, y: center.y - rect.midY)
                slab.color = PrismStyle.night
                slab.colorBlendFactor = [0.3, 0.36, 0.42, 0.33][(x * 7 + y * 13) % 4]
                slab.zPosition = 1
                curb.addChild(slab)
            }
        }
        return curb
    }

    /// A wooden tray; its corners follow the wells' plus the padding.
    private func tray(_ rect: CGRect) -> SKNode {
        let back = Chrome.plateNode(size: rect.size, fill: PrismStyle.wood, radius: 10 + T.trayPad)
        back.position = CGPoint(x: rect.midX, y: rect.midY)
        let path = CGMutablePath()
        for center in slots {
            path.addRoundedRect(in: CGRect(x: center.x - T.slot / 2, y: center.y - T.slot / 2, width: T.slot,
                                           height: T.slot), cornerWidth: 10, cornerHeight: 10)
        }
        let wells = SKShapeNode(path: path)
        wells.fillColor = UIColor(white: 0, alpha: 0.3)
        wells.strokeColor = Chrome.ink.withAlphaComponent(0.5)
        wells.lineWidth = 1.5
        wells.position = CGPoint(x: -rect.midX, y: -rect.midY)
        wells.zPosition = 1
        back.addChild(wells)
        return back
    }

    /// The board's center, where the clear banner goes.
    var middle: CGPoint {
        CGPoint(x: origin.x + cell * CGFloat(width) / 2, y: origin.y + cell * CGFloat(height) / 2)
    }

    func point(_ cell: PrismRules.Cell) -> CGPoint {
        CGPoint(x: origin.x + (CGFloat(cell.x) + 0.5) * self.cell,
                y: origin.y + (CGFloat(cell.y) + 0.5) * self.cell)
    }

    func cell(at point: CGPoint) -> PrismRules.Cell? {
        let cell = PrismRules.Cell(x: Int(((point.x - origin.x) / self.cell).rounded(.down)),
                                   y: Int(((point.y - origin.y) / self.cell).rounded(.down)))
        return (0..<width).contains(cell.x) && (0..<height).contains(cell.y) ? cell : nil
    }

    func slot(at point: CGPoint) -> Int? {
        let reach = T.slot / 2 + T.slotGap / 2
        return slots.indices.first { abs(point.x - slots[$0].x) <= reach && abs(point.y - slots[$0].y) <= reach }
    }

    /// Outlines the empty square a dragged piece would land on.
    func showHover(_ cell: PrismRules.Cell?) {
        hover.isHidden = cell == nil
        if let cell { hover.position = point(cell) }
    }

    /// Rings the square a hint is about, until the next touch.
    func showHint(at cell: PrismRules.Cell?) {
        hintRing?.removeFromParent()
        hintRing = cell.map { _ in PrismStyle.needRing(side: self.cell - 2) }
        guard let cell, let hintRing else { return }
        hintRing.position = point(cell)
        addChild(hintRing)
    }

    /// Brings every piece node in line with `board`; a changed turn swings
    /// round and a new piece settles in when `animated`.
    func sync(_ board: PrismRules.Board, selected: Int?, animated: Bool) {
        for index in board.cells.indices {
            let spot = (point(board.cell(index)), cell)
            sync(&pieces, key: index, piece: board.cells[index], at: spot, animated: animated)
        }
        for slot in board.tray.indices {
            sync(&trayPieces, key: slot, piece: board.tray[slot], at: (slots[slot], T.slot), animated: animated)
        }
        picked.isHidden = selected == nil
        if let selected { picked.position = slots[selected] }
    }

    private func sync(_ nodes: inout [Int: PrismPieceNode], key: Int, piece: PrismRules.Piece?,
                      at spot: (position: CGPoint, side: CGFloat), animated: Bool) {
        guard let piece else {
            nodes.removeValue(forKey: key)?.removeFromParent()
            return
        }
        if let node = nodes[key], node.piece.kind == piece.kind, node.piece.isFixed == piece.isFixed {
            node.alpha = 1
            node.setTurn(piece.turn, animated: animated)
            return
        }
        nodes[key]?.removeFromParent()
        let node = PrismPieceNode(piece: piece, side: spot.side)
        node.position = spot.position
        node.zPosition = 3
        addChild(node)
        nodes[key] = node
        if animated {
            node.setScale(1.12)
            node.run(.scale(to: 1, duration: 0.14))
        }
    }

    /// Rings what a lit board still lacks: the pieces left in the tray, or
    /// the optics no beam reaches.
    func showNeeds(_ shortfall: PrismRules.Shortfall?, on board: PrismRules.Board) {
        let spots: [CGPoint]
        let side: CGFloat
        switch shortfall {
        case .trayLeft:
            spots = board.tray.indices.filter { board.tray[$0] != nil }.map { slots[$0] }
            side = T.slot + 4
        case .dark(let cells):
            spots = cells.map { point(board.cell($0)) }
            side = cell - 2
        case nil:
            spots = []
            side = 0
        }
        guard spots != needSpots else { return }
        needSpots = spots
        needs.removeAllChildren()
        for spot in spots {
            let ring = PrismStyle.needRing(side: side)
            ring.position = spot
            needs.addChild(ring)
        }
    }

    /// The level cleared: each lantern throws a few gold sparks upward. The
    /// lit lanterns and the banner stay as the cue under Reduce Motion.
    func celebrate(_ board: PrismRules.Board) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        for (order, lantern) in board.lanterns.enumerated() {
            guard let node = pieces[lantern.index] else { continue }
            for index in 0..<4 {
                let star = Chrome.iconNode(.star, size: max(10, cell * 0.22))
                star.position = node.position
                star.zPosition = 20
                star.alpha = 0
                addChild(star)
                let angle = CGFloat.pi / 2 + (CGFloat(index) - 1.5) * 0.5
                let fly = SKAction.moveBy(x: cos(angle) * cell * 0.8, y: sin(angle) * cell * 0.9, duration: 0.55)
                fly.timingMode = .easeOut
                star.run(.sequence([.wait(forDuration: Double(order) * 0.06), .fadeIn(withDuration: 0.04),
                                    .group([fly, .sequence([.wait(forDuration: 0.3), .fadeOut(withDuration: 0.25)])]),
                                    .removeFromParent()]))
            }
        }
    }

    /// Draws the light of `board` over the slabs and lights its lanterns.
    @discardableResult
    func paint(_ board: PrismRules.Board) -> PrismRules.Trace {
        let trace = PrismRules.trace(board)
        beams.removeAllChildren()
        for segment in trace.segments {
            beams.addChild(PrismStyle.beam(from: halfPoint(segment.start), to: halfPoint(segment.end),
                                           light: segment.light, width: cell * 0.34))
        }
        for (index, _) in board.lanterns {
            pieces[index]?.show(received: trace.received[index])
        }
        return trace
    }

    private func halfPoint(_ point: SIMD2<Int>) -> CGPoint {
        CGPoint(x: origin.x + CGFloat(point.x) * cell / 2, y: origin.y + CGFloat(point.y) * cell / 2)
    }
}
