import CoreImage
import SpriteKit
import UIKit

final class MachineBoardNode: SKNode {
    typealias Rules = MachineRules
    typealias Style = MachineStyle

    let cell: CGFloat
    let gridSize: CGSize
    private let windLayer = SKNode()
    private let trailLayer = SKNode()
    private let partLayer = SKNode()
    private let ballLayer = SKNode()
    let markLayer = SKNode()
    private(set) var parts: [MachinePartNode] = []
    private var balls: [SKNode] = []
    private var tilts: [Int] = []
    private var opened: [Bool] = []
    private let calm = UIAccessibility.isReduceMotionEnabled

    init(cell: CGFloat) {
        self.cell = cell
        gridSize = CGSize(width: CGFloat(Rules.columns) * cell, height: CGFloat(Rules.rows) * cell)
        super.init()
        drawPegboard()
        for (layer, depth) in [(windLayer, 1), (trailLayer, 2), (partLayer, 3), (ballLayer, 5), (markLayer, 7)] {
            layer.zPosition = CGFloat(depth)
            addChild(layer)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func point(_ vec: Rules.Vec) -> CGPoint { CGPoint(x: vec.x * cell, y: vec.y * cell) }

    func vec(_ point: CGPoint) -> Rules.Vec { Rules.Vec(x: Double(point.x / cell), y: Double(point.y / cell)) }

    func contains(local point: CGPoint) -> Bool {
        CGRect(origin: .zero, size: gridSize).insetBy(dx: -6, dy: -6).contains(point)
    }

    /// Birch plywood in a wooden frame with an ink edge, a drilled hole at
    /// every cell center, drawn once into one texture.
    private func drawPegboard() {
        let pad: CGFloat = 10
        let outer = CGRect(x: -pad, y: -pad, width: gridSize.width + pad * 2, height: gridSize.height + pad * 2)
        let drop = Chrome.drop + 2
        let canvas = CGSize(width: outer.width + Chrome.outline * 2, height: outer.height + Chrome.outline * 2 + drop)
        let reused = Self.pegboardCell == cell ? Self.pegboard : nil
        let texture = reused ?? paintPegboard(outer: outer, pad: pad, drop: drop, canvas: canvas)
        Self.pegboard = texture
        Self.pegboardCell = cell
        let node = SKSpriteNode(texture: texture, size: canvas)
        node.anchorPoint = .zero
        node.position = CGPoint(x: outer.minX - Chrome.outline, y: outer.minY - Chrome.outline - drop)
        addChild(node)
    }

    /// The board on screen lends its texture to the next level's; weak, so
    /// leaving the game frees it.
    private static weak var pegboard: SKTexture?
    private static var pegboardCell: CGFloat = 0

    private func paintPegboard(outer: CGRect, pad: CGFloat, drop: CGFloat, canvas: CGSize) -> SKTexture {
        let wood = UIImage(named: "bg_machine_board.jpg") ?? UIImage(named: "bg_machine_board")
        let cell = cell
        let gridSize = gridSize
        let image = UIGraphicsImageRenderer(size: canvas).image { context in
            let cg = context.cgContext
            let frame = CGRect(x: Chrome.outline, y: Chrome.outline, width: outer.width, height: outer.height)
            let framePath = UIBezierPath(roundedRect: frame, cornerRadius: 14)
            cg.setFillColor(Chrome.ink.cgColor)
            cg.addPath(UIBezierPath(roundedRect: frame.offsetBy(dx: 0, dy: drop), cornerRadius: 14).cgPath)
            cg.fillPath()
            cg.setFillColor(Style.frame.cgColor)
            cg.addPath(framePath.cgPath)
            cg.fillPath()
            cg.setFillColor(UIColor(white: 1, alpha: 0.18).cgColor)
            cg.fill(CGRect(x: frame.minX + 4, y: frame.minY + 2, width: frame.width - 8, height: 3))
            let inner = CGRect(x: frame.minX + pad, y: frame.minY + pad, width: gridSize.width,
                               height: gridSize.height)
            let innerPath = UIBezierPath(roundedRect: inner, cornerRadius: 6)
            cg.saveGState()
            cg.addPath(innerPath.cgPath)
            cg.clip()
            if let wood {
                wood.draw(in: inner)
            } else {
                cg.setFillColor(Style.pegboard.cgColor)
                cg.fill(inner)
            }
            cg.setFillColor(UIColor(white: 0, alpha: 0.16).cgColor)
            cg.fill(CGRect(x: inner.minX, y: inner.minY, width: inner.width, height: 5))
            cg.fill(CGRect(x: inner.minX, y: inner.minY, width: 4, height: inner.height))
            Self.drillHoles(cg, in: inner, cell: cell)
            cg.restoreGState()
            cg.setStrokeColor(Chrome.ink.withAlphaComponent(0.55).cgColor)
            cg.setLineWidth(1.5)
            cg.addPath(innerPath.cgPath)
            cg.strokePath()
            cg.setStrokeColor(Chrome.ink.cgColor)
            cg.setLineWidth(Chrome.outline)
            cg.addPath(framePath.cgPath)
            cg.strokePath()
        }
        return SKTexture(image: image)
    }

    private static func drillHoles(_ cg: CGContext, in inner: CGRect, cell: CGFloat) {
        let radius = max(2, cell * 0.07)
        for row in 0..<Rules.rows {
            for column in 0..<Rules.columns {
                let center = CGPoint(x: inner.minX + (CGFloat(column) + 0.5) * cell,
                                     y: inner.maxY - (CGFloat(row) + 0.5) * cell)
                let hole = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                cg.setFillColor(UIColor(white: 1, alpha: 0.35).cgColor)
                cg.fillEllipse(in: hole.offsetBy(dx: 0, dy: 1))
                cg.setFillColor(Style.pegHole.cgColor)
                cg.fillEllipse(in: hole)
                cg.setFillColor(UIColor(white: 0, alpha: 0.45).cgColor)
                cg.fillEllipse(in: CGRect(x: hole.minX, y: hole.minY, width: hole.width, height: hole.height * 0.6))
            }
        }
    }

    /// Rebuilds every part and the balls where they start; `hiding` is a placed part being carried.
    func show(_ session: Rules.Session, hiding: Rules.Piece? = nil) {
        partLayer.removeAllChildren()
        ballLayer.removeAllChildren()
        windLayer.removeAllChildren()
        let pieces = session.level.fixed + session.placed.filter { $0 != hiding }
        let world = Rules.World(pieces: pieces)
        let fixed = session.level.fixed
        parts = world.pieces.map { piece in
            let node = MachinePartNode(piece: piece, fixed: fixed.contains(piece), cell: cell)
            node.position = point(piece.cell.origin)
            partLayer.addChild(node)
            return node
        }
        balls = world.balls.map { ball in
            let node = Style.ball(cell: cell)
            node.position = point(ball.position)
            ballLayer.addChild(node)
            return node
        }
        tilts = world.tilt
        opened = world.open
        drawWinds(world.winds)
    }

    private func drawWinds(_ winds: [Rules.Wind]) {
        for wind in winds {
            let dir = wind.push
            for (step, cellSpot) in wind.cells.enumerated() {
                let center = CGPoint(x: (CGFloat(cellSpot.x) + 0.5) * cell, y: (CGFloat(cellSpot.y) + 0.5) * cell)
                let chevron = CGMutablePath()
                chevron.addLines(between: [CGPoint(x: -0.14 * cell, y: -0.08 * cell), CGPoint(x: 0, y: 0.06 * cell),
                                           CGPoint(x: 0.14 * cell, y: -0.08 * cell)])
                let mark = Style.shape(chevron, stroke: Style.chalk.withAlphaComponent(0.55 - 0.1 * CGFloat(step)),
                                       width: 2)
                mark.position = center
                mark.zRotation = atan2(dir.y, dir.x) - .pi / 2
                windLayer.addChild(mark)
            }
        }
    }

    func startSpinning() {
        guard !calm else { return }
        for part in parts { part.blades?.run(.repeatForever(.rotate(byAngle: -.pi * 2, duration: 0.4))) }
    }

    /// Puts the balls and every moving part where `world` has them.
    func show(_ world: Rules.World) {
        for (index, ball) in world.balls.enumerated() where balls.indices.contains(index) {
            balls[index].position = point(ball.position)
        }
        for index in world.pieces.indices where parts.indices.contains(index) {
            let part = parts[index]
            if let start = world.toppled[index] { topple(part, since: world.time - start) }
            if world.tilt[index] != tilts[index] {
                tilts[index] = world.tilt[index]
                let turn = SKAction.rotate(toAngle: part.angle(tilt: world.tilt[index]), duration: calm ? 0 : 0.1,
                                           shortestUnitArc: true)
                part.plank?.run(turn)
            }
            if world.open[index], !opened[index] {
                opened[index] = true
                part.bar?.run(.scaleY(to: 0.12, duration: calm ? 0 : 0.12))
                part.button?.run(.scaleY(to: 0.4, duration: 0.06))
            }
        }
    }

    private func topple(_ part: MachinePartNode, since elapsed: Double) {
        let sign: CGFloat = part.piece.pose == 1 ? 1 : -1
        for (order, tile) in part.dominoes.enumerated() {
            let begin = Double(order) * Rules.Physics.dominoGap
            let progress = min(1, max(0, (elapsed - begin) / Rules.Physics.dominoFall))
            tile.zRotation = sign * CGFloat(progress) * 1.25
        }
    }

    func bounce(_ piece: Int) {
        guard parts.indices.contains(piece), let top = parts[piece].springTop else { return }
        top.removeAllActions()
        top.yScale = 1
        guard !calm else { return }
        top.run(.sequence([.scaleY(to: 0.7, duration: 0.03), .scaleY(to: 1.12, duration: 0.07),
                           .scaleY(to: 1, duration: 0.08)]))
    }

    func fill(_ piece: Int) {
        guard parts.indices.contains(piece), let liquid = parts[piece].liquid else { return }
        let from = Style.water
        let rise = SKAction.scaleY(to: 2.2, duration: calm ? 0 : 0.45)
        rise.timingMode = .easeOut
        let tint = SKAction.customAction(withDuration: calm ? 0.01 : 0.45) { node, time in
            let mix = min(1, time / 0.45)
            (node as? SKShapeNode)?.fillColor = Self.mix(from, Style.pink, mix)
        }
        liquid.run(.group([rise, tint]))
        guard !calm, let parent = liquid.parent else { return }
        splash(at: CGPoint(x: parent.position.x + cell * 0.5, y: parent.position.y + cell * 0.9))
    }

    /// Pink drops and bubbles jumping out of the beaker the ball fell into.
    private func splash(at point: CGPoint) {
        for index in 0..<14 {
            let size = cell * CGFloat.random(in: 0.1...0.2)
            let drop = SKShapeNode(circleOfRadius: size / 2)
            drop.fillColor = index.isMultiple(of: 3) ? .white : Style.pink
            drop.strokeColor = Chrome.ink
            drop.lineWidth = 1.5
            drop.position = point
            drop.zPosition = 8
            addChild(drop)
            let angle = CGFloat.random(in: 0.35...(.pi - 0.35))
            let reach = cell * CGFloat.random(in: 0.9...1.9)
            let out = SKAction.moveBy(x: cos(angle) * reach, y: sin(angle) * reach, duration: 0.28)
            out.timingMode = .easeOut
            let fall = SKAction.moveBy(x: cos(angle) * reach * 0.3, y: -cell * 1.1, duration: 0.4)
            fall.timingMode = .easeIn
            drop.run(.sequence([out, .group([fall, .fadeOut(withDuration: 0.4), .scale(to: 0.4, duration: 0.4)]),
                                .removeFromParent()]))
        }
        let ring = SKShapeNode(circleOfRadius: cell * 0.5)
        ring.strokeColor = .white
        ring.lineWidth = 4
        ring.position = point
        ring.zPosition = 8
        ring.setScale(0.3)
        addChild(ring)
        ring.run(.sequence([.group([.scale(to: 2.2, duration: 0.35), .fadeOut(withDuration: 0.35)]),
                            .removeFromParent()]))
    }

    static func mix(_ from: UIColor, _ to: UIColor, _ amount: CGFloat) -> UIColor {
        let one = CIColor(color: from)
        let two = CIColor(color: to)
        func blend(_ lhs: CGFloat, _ rhs: CGFloat) -> CGFloat { lhs + (rhs - lhs) * amount }
        return UIColor(red: blend(one.red, two.red), green: blend(one.green, two.green),
                       blue: blend(one.blue, two.blue), alpha: blend(one.alpha, two.alpha))
    }

    /// The paths the balls took on the last run that missed, in faint chalk.
    func drawTrail(_ paths: [[CGPoint]]) {
        trailLayer.removeAllChildren()
        for path in paths where path.count > 1 {
            let line = CGMutablePath()
            line.addLines(between: path)
            let dashed = line.copy(dashingWithPhase: 0, lengths: [4, 6])
            trailLayer.addChild(Style.shape(dashed, stroke: Style.chalk.withAlphaComponent(0.75), width: 2.5))
        }
    }

    func clearTrail() { trailLayer.removeAllChildren() }

    /// Outlines `piece`'s cells: chalk where it fits, red where it doesn't.
    func outline(_ piece: Rules.Piece?, fits: Bool) {
        markLayer.removeAllChildren()
        guard let piece else { return }
        for spot in piece.cells where spot.isOnBoard {
            let rect = CGRect(x: CGFloat(spot.x) * cell + 2, y: CGFloat(spot.y) * cell + 2, width: cell - 4,
                              height: cell - 4)
            let path = CGPath(roundedRect: rect, cornerWidth: 5, cornerHeight: 5, transform: nil)
            markLayer.addChild(Style.shape(fits ? path : path.copy(dashingWithPhase: 0, lengths: [4, 4]),
                                           fill: (fits ? Style.chalk : Style.miss).withAlphaComponent(0.18),
                                           stroke: fits ? Style.chalk : Style.miss, width: 2))
        }
    }

    func partNode(for piece: Rules.Piece) -> MachinePartNode? {
        parts.first { $0.piece == piece && !$0.isFixed }
    }
}
