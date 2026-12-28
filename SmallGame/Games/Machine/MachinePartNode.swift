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
        let side = max(6, cell * 0.17)
        for point in points {
            let bolt = MachineArt.sprite("machine_bolt", in: CGRect(x: point.x - side / 2, y: point.y - side / 2,
                                                                    width: side, height: side), shadow: false)
            bolt.zPosition = 2
            addChild(bolt)
        }
    }

    @discardableResult
    func art(_ name: String, _ x: Double, _ y: Double, _ width: Double, _ height: Double, ends: CGFloat = 0,
             on parent: SKNode? = nil) -> SKNode {
        let node = MachineArt.sprite(name, in: CGRect(x: x * cell, y: y * cell, width: width * cell,
                                                      height: height * cell), ends: ends)
        (parent ?? self).addChild(node)
        return node
    }

    private var plankName: String { isFixed ? "machine_girder" : "machine_plank" }

    private func drawRamp(length: Int) {
        let segment = Rules.ramp(length: length, pose: piece.pose)
        addChild(MachineArt.bar(plankName, from: pt(segment.from.x, segment.from.y), to: pt(segment.to.x, segment.to.y),
                                thickness: cell * 0.28))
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
        let top = SKNode()
        top.position = CGPoint(x: 0, y: -0.5 * cell)
        node.addChild(top)
        art(isFixed ? "machine_spring_iron" : "machine_spring", -0.42, 0, 0.84, 0.4, on: top)
        springTop = top
    }

    private func drawFan() {
        let node = holder(piece.pose)
        art(isFixed ? "machine_fan_iron" : "machine_fan", -0.42, -0.42, 0.84, 0.84, on: node)
        let spin = SKNode()
        spin.zPosition = 1
        let blades = SKSpriteNode(texture: SKTexture(imageNamed: "machine_blades"),
                                  size: CGSize(width: 0.66 * cell, height: 0.66 * cell))
        spin.addChild(blades)
        node.addChild(spin)
        blades.zRotation = 0.3
        self.blades = spin
        let arrow = MachineArt.chevron(width: 0.3 * cell, color: isFixed ? Style.chalk : Style.yellow)
        arrow.position = CGPoint(x: 0, y: 0.5 * cell)
        arrow.zPosition = 2
        node.addChild(arrow)
    }

    private func drawFunnel() {
        art(isFixed ? "machine_funnel_iron" : "machine_funnel", 0, -0.02, 3, 1.02)
    }

    private func drawBelt() {
        art("machine_belt", 0.02, 0.1, 1.96, 0.6, ends: 0.2)
        let sign: CGFloat = piece.pose == 0 ? 1 : -1
        for x in [0.7, 1.0, 1.3] {
            let arrow = MachineArt.chevron(width: 0.2 * cell, color: Style.yellow)
            arrow.position = pt(x, 0.4)
            arrow.zRotation = -sign * .pi / 2
            arrow.zPosition = 2
            addChild(arrow)
        }
        bolts([pt(0.2, 0.4), pt(1.8, 0.4)])
    }

    private func drawDominoes() {
        addChild(MachineArt.bar(plankName, from: pt(0.04, 0.07), to: pt(2.96, 0.07), thickness: cell * 0.14,
                                ends: 0.06))
        for spot in Rules.dominoSpots {
            let x = piece.pose == 1 ? 3 - spot : spot
            let tile = SKNode()
            tile.position = pt(x, 0.13)
            tile.zPosition = 1
            art(isFixed ? "machine_domino_iron" : "machine_domino", -0.11, 0, 0.22, 0.78, on: tile)
            addChild(tile)
            dominoes.append(tile)
        }
    }

    private func drawSeesaw() {
        art(isFixed ? "machine_fulcrum_iron" : "machine_fulcrum", 1.2, -0.02, 0.6, 0.5)
        let board = SKNode()
        board.position = pt(Rules.seesawPivot.x, Rules.seesawPivot.y)
        board.zPosition = 1
        let half = Rules.seesawHalf * cell
        board.addChild(MachineArt.bar(plankName, from: CGPoint(x: -half, y: 0), to: CGPoint(x: half, y: 0),
                                      thickness: cell * 0.18, ends: 0.08))
        for x in [-half, half] {
            board.addChild(MachineArt.bar(plankName, from: CGPoint(x: x, y: 0), to: CGPoint(x: x, y: 0.26 * cell),
                                          thickness: cell * 0.12, ends: 0.2, shadow: false))
        }
        board.zRotation = angle(tilt: piece.pose == 1 ? 1 : -1)
        addChild(board)
        plank = board
    }

    func angle(tilt: Int) -> CGFloat { CGFloat(-tilt) * CGFloat(Rules.seesawAngle) }

    private func drawBlock() {
        art("machine_block", 0.03, 0.03, 0.94, 0.94)
    }

    private func drawHopper() {
        art("machine_hopper", 0.02, 0.36, 0.96, 0.66)
    }
}
