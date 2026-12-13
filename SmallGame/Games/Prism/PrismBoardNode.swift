import SpriteKit

/// The board and tray of one deal, fitted between the HUD and the buttons:
/// stone slabs on a dark mat, a node per piece kept in line with the session,
/// and the light drawn over the slabs.
final class PrismBoardNode: SKNode {
    enum T {
        static let maxCell: CGFloat = 60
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
        cell = min(T.maxCell, (size.width - 28) / CGFloat(width), (ceiling - bottom - 12) / CGFloat(height))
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

    private func slabs() -> SKNode {
        let rect = CGRect(x: origin.x, y: origin.y, width: cell * CGFloat(width), height: cell * CGFloat(height))
        let mat = SKShapeNode(rect: rect.insetBy(dx: -6, dy: -6), cornerRadius: 14)
        mat.fillColor = UIColor(red: 0.05, green: 0.06, blue: 0.14, alpha: 0.72)
        mat.strokeColor = UIColor(white: 1, alpha: 0.1)
        mat.lineWidth = 1
        let path = CGMutablePath()
        for y in 0..<height {
            for x in 0..<width {
                let center = point(PrismRules.Cell(x: x, y: y))
                path.addRoundedRect(in: CGRect(x: center.x - cell / 2 + 2, y: center.y - cell / 2 + 2,
                                               width: cell - 4, height: cell - 4), cornerWidth: 8, cornerHeight: 8)
            }
        }
        let tiles = SKShapeNode(path: path)
        tiles.fillColor = UIColor(red: 0.62, green: 0.64, blue: 0.74, alpha: 0.13)
        tiles.strokeColor = UIColor(white: 1, alpha: 0.05)
        mat.addChild(tiles)
        return mat
    }

    /// A wooden tray; its corners follow the wells' plus the padding.
    private func tray(_ rect: CGRect) -> SKNode {
        let back = SKShapeNode(rect: rect, cornerRadius: 10 + T.trayPad)
        back.fillColor = UIColor(red: 0.2, green: 0.12, blue: 0.08, alpha: 0.85)
        back.strokeColor = PrismStyle.amber.withAlphaComponent(0.3)
        back.lineWidth = 1
        let path = CGMutablePath()
        for center in slots {
            path.addRoundedRect(in: CGRect(x: center.x - T.slot / 2, y: center.y - T.slot / 2, width: T.slot,
                                           height: T.slot), cornerWidth: 10, cornerHeight: 10)
        }
        let wells = SKShapeNode(path: path)
        wells.fillColor = UIColor(white: 0, alpha: 0.28)
        wells.strokeColor = .clear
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
