import SpriteKit
import UIKit

final class MachinePartNode: SKNode {
    typealias Rules = MachineRules
    typealias Style = MachineStyle

    let piece: Rules.Piece
    let isFixed: Bool
    let cell: CGFloat
    private(set) var dominoes: [SKNode] = []
    private(set) var plank: SKNode?
    var bar: SKNode?
    var button: SKNode?
    private(set) var springTop: SKNode?
    private(set) var blades: SKNode?
    var liquid: SKShapeNode?

    init(piece: Rules.Piece, fixed: Bool, cell: CGFloat) {
        self.piece = piece
        isFixed = fixed
        self.cell = cell
        super.init()
        draw()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * cell, y: y * cell) }

    var tone: UIColor {
        if isFixed { return Style.iron }
        return switch piece.kind {
        case .ramp, .longRamp, .seesaw: Style.wood
        case .spring: Style.red
        case .fan: Style.blue
        case .belt: Style.rubber
        case .dominoes: Style.chalk
        case .funnel, .tube, .beaker: Style.glass
        case .gate, .block, .hopper: Style.iron
        }
    }

    var edge: UIColor { isFixed ? Style.color(0x1F2328) : Style.woodEdge }

    private func draw() {
        switch piece.kind {
        case .ramp: drawRamp(length: 2)
        case .longRamp: drawRamp(length: 3)
        case .spring: drawSpring()
        case .fan: drawFan()
        case .funnel: drawFunnel()
        case .belt: drawBelt()
        case .dominoes: drawDominoes()
        case .seesaw: drawSeesaw()
        case .gate: drawGate()
        case .tube: drawTube()
        case .block: drawBlock()
        case .beaker: drawBeaker()
        case .hopper: drawHopper()
        }
    }

    func bolts(_ points: [CGPoint]) {
        guard isFixed else { return }
        for point in points {
            let bolt = Style.disc(point, max(2, cell * 0.06), fill: Style.bolt, stroke: Style.color(0x1F2328),
                                  width: 1)
            bolt.zPosition = 2
            addChild(bolt)
        }
    }

    private func drawRamp(length: Int) {
        let segment = Rules.ramp(length: length, pose: piece.pose)
        let from = pt(segment.from.x, segment.from.y)
        let to = pt(segment.to.x, segment.to.y)
        addChild(Style.line(from, to, color: edge, width: cell * 0.22))
        addChild(Style.line(from, to, color: tone, width: cell * 0.15))
        let ends = [0.18, 0.82].map { CGPoint(x: from.x + (to.x - from.x) * $0, y: from.y + (to.y - from.y) * $0) }
        if isFixed {
            bolts(ends)
        } else {
            for point in ends { addChild(Style.disc(point, cell * 0.045, fill: Style.woodEdge)) }
        }
    }

    private func holder(_ dir: Int) -> SKNode {
        let node = SKNode()
        node.position = pt(0.5, 0.5)
        node.zRotation = CGFloat(dir) * .pi / 2
        addChild(node)
        return node
    }

    private func drawSpring() {
        let node = holder(piece.pose)
        let base = Style.box(CGRect(x: -0.38 * cell, y: -0.48 * cell, width: 0.76 * cell, height: 0.08 * cell),
                             radius: 2, fill: isFixed ? Style.iron : Style.color(0x6B7078))
        node.addChild(base)
        let coil = CGMutablePath()
        coil.move(to: CGPoint(x: 0, y: -0.4 * cell))
        for step in 0..<6 {
            let x = (step.isMultiple(of: 2) ? -0.24 : 0.24) * cell
            coil.addLine(to: CGPoint(x: x, y: (-0.38 + Double(step) * 0.034) * cell))
        }
        coil.addLine(to: CGPoint(x: 0, y: -0.18 * cell))
        node.addChild(Style.shape(coil, stroke: Style.steel, width: max(1.5, cell * 0.05)))
        let top = SKNode()
        top.addChild(Style.box(CGRect(x: -0.38 * cell, y: -0.2 * cell, width: 0.76 * cell, height: 0.08 * cell),
                               radius: 2, fill: tone, stroke: edge, width: 1))
        node.addChild(top)
        springTop = top
        if isFixed {
            for x in [-0.3, 0.3] {
                node.addChild(Style.disc(CGPoint(x: x * cell, y: -0.44 * cell), max(2, cell * 0.05),
                                         fill: Style.bolt))
            }
        }
    }

    private func drawFan() {
        let node = holder(piece.pose)
        let side = 0.68 * cell
        node.addChild(Style.box(CGRect(x: -side / 2, y: -side / 2, width: side, height: side), radius: cell * 0.12,
                                fill: tone, stroke: Style.color(0x1F2328, alpha: 0.6), width: 1))
        let spin = SKNode()
        for turn in 0..<3 {
            let blade = Style.shape(CGPath(ellipseIn: CGRect(x: -0.05 * cell, y: 0, width: 0.1 * cell,
                                                             height: 0.24 * cell), transform: nil),
                                    fill: Style.chalk)
            blade.zRotation = CGFloat(turn) * 2 * .pi / 3
            spin.addChild(blade)
        }
        spin.addChild(Style.disc(.zero, cell * 0.06, fill: Style.desk))
        node.addChild(spin)
        blades = spin
        let arrow = CGMutablePath()
        arrow.move(to: CGPoint(x: -0.12 * cell, y: 0.37 * cell))
        arrow.addLine(to: CGPoint(x: 0, y: 0.47 * cell))
        arrow.addLine(to: CGPoint(x: 0.12 * cell, y: 0.37 * cell))
        node.addChild(Style.shape(arrow, stroke: isFixed ? Style.chalk : Style.desk, width: 2.5))
        bolts([pt(0.22, 0.22), pt(0.78, 0.78)])
    }

    private func drawFunnel() {
        let outline = CGMutablePath()
        outline.addLines(between: [pt(0.03, 0.97), pt(1, 0.22), pt(1, 0), pt(2, 0), pt(2, 0.22), pt(2.97, 0.97)])
        let fill = outline.mutableCopy() ?? CGMutablePath()
        fill.closeSubpath()
        addChild(Style.shape(fill, fill: Style.glass.withAlphaComponent(0.28)))
        let rim = isFixed ? Style.iron : Style.color(0x8FBFCB)
        addChild(Style.shape(outline, stroke: rim, width: max(2, cell * 0.08)))
        addChild(Style.shape(outline, stroke: UIColor(white: 1, alpha: 0.55), width: 1))
        bolts([pt(0.2, 0.84), pt(2.8, 0.84)])
    }

    private func drawBelt() {
        let rect = CGRect(origin: pt(0.06, 0.22), size: CGSize(width: 1.88 * cell, height: 0.36 * cell))
        addChild(Style.box(rect, radius: rect.height / 2, fill: Style.rubber, stroke: isFixed ? Style.bolt : edge,
                           width: 1.5))
        for x in [0.24, 1.76] { addChild(Style.disc(pt(x, 0.4), cell * 0.11, fill: Style.steel)) }
        let sign: CGFloat = piece.pose == 0 ? 1 : -1
        for x in [0.72, 1.0, 1.28] {
            let arrow = CGMutablePath()
            arrow.move(to: CGPoint(x: (x - 0.06 * sign) * cell, y: 0.48 * cell))
            arrow.addLine(to: CGPoint(x: (x + 0.06 * sign) * cell, y: 0.4 * cell))
            arrow.addLine(to: CGPoint(x: (x - 0.06 * sign) * cell, y: 0.32 * cell))
            addChild(Style.shape(arrow, stroke: Style.yellow, width: 2))
        }
        bolts([pt(0.24, 0.4), pt(1.76, 0.4)])
    }

    private func drawDominoes() {
        addChild(Style.line(pt(0.04, 0.1), pt(2.96, 0.1), color: isFixed ? Style.iron : Style.woodEdge,
                            width: cell * 0.08))
        for spot in Rules.dominoSpots {
            let x = piece.pose == 1 ? 3 - spot : spot
            let tile = SKNode()
            tile.position = pt(x, 0.14)
            tile.addChild(Style.box(CGRect(x: -0.07 * cell, y: 0, width: 0.14 * cell, height: 0.76 * cell),
                                    radius: 2, fill: isFixed ? Style.bolt : Style.chalk, stroke: Style.desk,
                                    width: 1))
            for y in [0.22, 0.54] { tile.addChild(Style.disc(pt(0, y), cell * 0.03, fill: Style.desk)) }
            addChild(tile)
            dominoes.append(tile)
        }
        bolts([pt(0.12, 0.1), pt(2.88, 0.1)])
    }

    private func drawSeesaw() {
        let fulcrum = CGMutablePath()
        fulcrum.addLines(between: [pt(1.24, 0), pt(1.5, 0.44), pt(1.76, 0)])
        fulcrum.closeSubpath()
        addChild(Style.shape(fulcrum, fill: isFixed ? Style.iron : Style.woodEdge))
        let board = SKNode()
        board.position = pt(Rules.seesawPivot.x, Rules.seesawPivot.y)
        let half = Rules.seesawHalf * cell
        board.addChild(Style.box(CGRect(x: -half, y: -0.06 * cell, width: half * 2, height: 0.12 * cell), radius: 3,
                                 fill: tone, stroke: edge, width: 1.5))
        for x in [-half, half] {
            board.addChild(Style.line(CGPoint(x: x, y: 0), CGPoint(x: x, y: 0.26 * cell), color: edge,
                                      width: cell * 0.08))
        }
        board.addChild(Style.disc(.zero, cell * 0.07, fill: isFixed ? Style.bolt : Style.woodEdge))
        board.zRotation = angle(tilt: piece.pose == 1 ? 1 : -1)
        addChild(board)
        plank = board
    }

    func angle(tilt: Int) -> CGFloat { CGFloat(-tilt) * CGFloat(Rules.seesawAngle) }

    private func drawBlock() {
        addChild(Style.box(CGRect(origin: pt(0.04, 0.04), size: CGSize(width: 0.92 * cell, height: 0.92 * cell)),
                           radius: cell * 0.1, fill: Style.iron, stroke: Style.color(0x1F2328), width: 1.5))
        addChild(Style.line(pt(0.2, 0.5), pt(0.8, 0.5), color: Style.color(0x2E3339), width: 2))
        bolts([pt(0.2, 0.2), pt(0.8, 0.2), pt(0.2, 0.8), pt(0.8, 0.8)])
    }

    private func drawHopper() {
        let mouth = CGMutablePath()
        mouth.addLines(between: [pt(0.08, 1.0), pt(0.26, 0.74), pt(0.26, 0.5)])
        mouth.move(to: pt(0.92, 1.0))
        mouth.addLines(between: [pt(0.92, 1.0), pt(0.74, 0.74), pt(0.74, 0.5)])
        addChild(Style.shape(mouth, stroke: Style.color(0x8FBFCB), width: max(2, cell * 0.07)))
        addChild(Style.line(pt(0.0, 0.9), pt(1.0, 0.9), color: Style.iron, width: cell * 0.1))
        bolts([pt(0.06, 0.9), pt(0.94, 0.9)])
    }
}
