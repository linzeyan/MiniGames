import SpriteKit

/// The desk in scene points: the graph paper, everything the level put on
/// it, the player's magnets, the ball and the faint trail of the last roll.
/// Converts between world units (900 × 1600) and its own points.
final class MagnetsTable: SKNode {
    typealias Rules = MagnetsRules

    let board: Rules.Board
    let scale: CGFloat
    let size: CGSize
    private let magnetLayer = SKNode()
    private let trailLayer = SKNode()
    private var bellNodes: [SKNode] = []
    private var holeNodes: [SKNode] = []
    private let cup = SKSpriteNode(imageNamed: "magnets_cup")
    let ball = SKSpriteNode(imageNamed: "magnets_ball")
    private var hold: SKNode?
    private var ghost: SKNode?
    private(set) var magnetNodes: [SKNode] = []

    init(board: Rules.Board, scale: CGFloat) {
        self.board = board
        self.scale = scale
        size = CGSize(width: Rules.width * scale, height: Rules.height * scale)
        super.init()
        addChild(MagnetsStyle.mat(size: size, cell: 50 * scale))
        drawFixtures()
        trailLayer.zPosition = 3
        addChild(trailLayer)
        magnetLayer.zPosition = 4
        addChild(magnetLayer)
        ball.size = CGSize(width: Rules.ballRadius * 2 * scale, height: Rules.ballRadius * 2 * scale)
        ball.zPosition = 6
        MagnetsStyle.dropShadow(under: ball, size: ball.size, round: true)
        addChild(ball)
        park()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func point(_ world: Rules.Vec) -> CGPoint {
        CGPoint(x: (world.x - Rules.width / 2) * scale, y: (world.y - Rules.height / 2) * scale)
    }

    func world(_ local: CGPoint) -> Rules.Vec {
        Rules.Vec(x: local.x / scale + Rules.width / 2, y: local.y / scale + Rules.height / 2)
    }

    func contains(world: Rules.Vec) -> Bool {
        world.x >= 0 && world.x <= Rules.width && world.y >= 0 && world.y <= Rules.height
    }

    private func length(_ world: Double) -> CGFloat { CGFloat(world) * scale }

    private func sprite(_ name: String, width: CGFloat, height: CGFloat) -> SKSpriteNode {
        SKSpriteNode(texture: SKTexture(imageNamed: name), size: CGSize(width: width, height: height))
    }

    // MARK: - What the level put down

    private func drawFixtures() {
        let fixtures = SKNode()
        fixtures.zPosition = 1
        addChild(fixtures)
        for book in board.books {
            let size = CGSize(width: length(book.size.x), height: length(book.size.y))
            let node = MagnetsStyle.book(size: size)
            MagnetsStyle.dropShadow(under: node, size: CGSize(width: size.width + 8, height: size.height + 8),
                                    round: false)
            node.position = point(book.center)
            fixtures.addChild(node)
        }
        drawLauncher(in: fixtures)
        if board.cup.isTurning { fixtures.addChild(turntable()) }
        drawStraws(in: fixtures)
        for obstacle in board.obstacles { fixtures.addChild(obstacleNode(obstacle)) }
        for body in board.bodies {
            fixtures.addChild(bodyNode(body))
        }
        for bell in board.bells {
            let side = length(Rules.bellRadius * 2.3)
            let node = sprite("magnets_bell", width: side, height: side)
            MagnetsStyle.dropShadow(under: node, size: CGSize(width: side * 0.8, height: side * 0.8), round: true)
            node.position = point(bell)
            fixtures.addChild(node)
            bellNodes.append(node)
        }
        cup.size = CGSize(width: length(board.cup.radius * 2), height: length(board.cup.radius * 2))
        cup.zPosition = 2
        MagnetsStyle.dropShadow(under: cup, size: CGSize(width: cup.size.width * 0.92, height: cup.size.height * 0.92),
                                round: true)
        addChild(cup)
        moveCup(to: 0)
    }

    /// A wooden lazy Susan; the cup rides round its groove.
    private func turntable() -> SKNode {
        let side = length(board.cup.reach + 6) * 2
        let disc = sprite("magnets_turntable", width: side, height: side)
        disc.position = point(board.cup.center)
        MagnetsStyle.dropShadow(under: disc, size: CGSize(width: side * 0.96, height: side * 0.96), round: true)
        let groove = SKShapeNode(circleOfRadius: length(board.cup.orbit))
        groove.strokeColor = MagnetsStyle.pencil.withAlphaComponent(0.4)
        groove.lineWidth = 1.5
        groove.zPosition = 1
        disc.addChild(groove)
        return disc
    }

    private func drawStraws(in layer: SKNode) {
        for (index, straw) in board.straws.enumerated() {
            let color = [UIColor(red: 0.93, green: 0.36, blue: 0.6, alpha: 1), MagnetsStyle.grid][index % 2]
            let link = SKShapeNode(path: dashed(from: point(straw.first), to: point(straw.second)))
            link.strokeColor = color.withAlphaComponent(0.3)
            link.lineWidth = 2
            link.lineCap = .round
            layer.addChild(link)
            for end in [straw.first, straw.second] {
                let hole = MagnetsStyle.hole(radius: length(Rules.strawRadius), color: color)
                hole.position = point(end)
                layer.addChild(hole)
                holeNodes.append(hole)
            }
        }
    }

    /// The art is drawn lying long-side across, in a square canvas: a node as
    /// wide as the long side fits it, turned a quarter for an upright one.
    private func obstacleNode(_ obstacle: Rules.Obstacle) -> SKNode {
        let long = length(max(obstacle.size.x, obstacle.size.y))
        let name = switch obstacle.prop {
        case .eraser: "magnets_eraser"
        case .pencilCase: "magnets_pencilcase"
        case .glue: "magnets_glue"
        }
        let node = sprite(name, width: long, height: long)
        node.position = point(obstacle.center)
        let turned = obstacle.size.y > obstacle.size.x
        node.zRotation = turned ? .pi / 2 : 0
        let short = length(min(obstacle.size.x, obstacle.size.y))
        let holder = SKNode()
        holder.position = node.position
        node.position = .zero
        let shadowSize = turned ? CGSize(width: short, height: long * 0.96) : CGSize(width: long * 0.96, height: short)
        MagnetsStyle.dropShadow(under: holder, size: shadowSize, round: obstacle.prop == .glue)
        holder.addChild(node)
        return holder
    }

    private func dashed(from start: CGPoint, to end: CGPoint) -> CGPath {
        let path = CGMutablePath()
        path.move(to: start)
        path.addLine(to: end)
        return path.copy(dashingWithPhase: 0, lengths: [2, 7])
    }

    /// A spring plunger pointing the way the ball goes, or for a ball that
    /// starts still, a pencil ring round where it sits.
    private func drawLauncher(in layer: SKNode) {
        let launch = board.launch
        let keepOut = SKShapeNode(circleOfRadius: length(Rules.launchClearance))
        keepOut.path = keepOut.path?.copy(dashingWithPhase: 0, lengths: [3, 5])
        keepOut.strokeColor = MagnetsStyle.pencil.withAlphaComponent(0.35)
        keepOut.lineWidth = 1.2
        keepOut.position = point(launch.position)
        layer.addChild(keepOut)
        guard !launch.isStill else { return }
        let heading = atan2(launch.velocity.y, launch.velocity.x)
        let plunger = SKNode()
        plunger.position = point(launch.position)
        plunger.zRotation = CGFloat(heading)
        let back = length(Rules.ballRadius * 3.6)
        let spring = sprite("magnets_launcher", width: back * 1.15, height: back * 1.15)
        spring.position = CGPoint(x: -back / 2 - length(Rules.ballRadius) * 0.4, y: 0)
        MagnetsStyle.dropShadow(under: spring, size: CGSize(width: back, height: back * 0.3), round: false)
        plunger.addChild(spring)
        for step in 0..<3 {
            let chevron = CGMutablePath()
            let x = length(Rules.ballRadius * 2.2) + CGFloat(step) * 9
            chevron.addLines(between: [CGPoint(x: x - 4, y: 6), CGPoint(x: x + 2, y: 0), CGPoint(x: x - 4, y: -6)])
            let mark = SKShapeNode(path: chevron)
            mark.strokeColor = MagnetsStyle.push.withAlphaComponent(0.75 - CGFloat(step) * 0.2)
            mark.lineWidth = 2
            mark.lineCap = .round
            mark.lineJoin = .round
            plunger.addChild(mark)
        }
        layer.addChild(plunger)
    }

    private func bodyNode(_ body: Rules.Body) -> SKNode {
        let node = SKNode()
        node.position = point(body.position)
        let radius = length(body.radius)
        switch body.kind {
        case .teacher:
            node.addChild(MagnetsStyle.field(radius: radius, color: MagnetsStyle.pull, strength: 1))
            node.addChild(MagnetsStyle.castShadow(sprite("magnets_teacher", width: radius * 2, height: radius * 2)))
        case .iron:
            node.addChild(MagnetsStyle.field(radius: radius * 0.8, color: MagnetsStyle.pencil, strength: 0.5))
            node.addChild(MagnetsStyle.castShadow(sprite("magnets_iron", width: radius * 2, height: radius * 2)))
        case .pusher:
            node.addChild(MagnetsStyle.field(radius: radius, color: MagnetsStyle.push, strength: 0.9))
            node.addChild(disc("magnets_pusher", radius: radius))
            let pole = Chrome.label("N", font: Chrome.numberFont(size: max(12, radius * 0.95)))
            pole.zPosition = 1
            node.addChild(pole)
            MagnetsStyle.dropShadow(under: node, size: CGSize(width: radius * 1.9, height: radius * 1.9), round: true)
        }
        return node
    }

    private func disc(_ name: String, radius: CGFloat) -> SKSpriteNode {
        sprite(name, width: radius * 2, height: radius * 2)
    }

    // MARK: - The player's magnets

    func magnetNode(power: Double, alpha: CGFloat = 1) -> SKNode {
        let node = SKNode()
        let radius = length(Rules.radius(power: power))
        node.addChild(MagnetsStyle.field(radius: radius, color: MagnetsStyle.pull,
                                         strength: CGFloat(power / Rules.maxPower)))
        MagnetsStyle.dropShadow(under: node, size: CGSize(width: radius * 1.9, height: radius * 1.9), round: true)
        node.addChild(disc("magnets_player", radius: radius))
        node.alpha = alpha
        return node
    }

    func sync(_ magnets: [Rules.Magnet]) {
        magnetLayer.removeAllChildren()
        magnetNodes = magnets.map { magnet in
            let node = magnetNode(power: magnet.power)
            node.position = point(magnet.position)
            magnetLayer.addChild(node)
            return node
        }
    }

    /// The growing magnet under a held finger; red-ringed when it can't go there.
    func showHold(at world: Rules.Vec?, power: Double, refused: Bool = false) {
        hold?.removeFromParent()
        hold = nil
        guard let world else { return }
        let node: SKNode
        if refused {
            let ring = SKShapeNode(circleOfRadius: length(Rules.radius(power: Rules.minPower)))
            ring.strokeColor = MagnetsStyle.push
            ring.lineWidth = 2.5
            ring.fillColor = MagnetsStyle.push.withAlphaComponent(0.15)
            node = ring
        } else {
            node = magnetNode(power: power, alpha: 0.85)
        }
        node.position = point(world)
        node.zPosition = 7
        addChild(node)
        hold = node
    }

    /// The hint: one magnet of the answer, see-through, with a dashed rim.
    func showGhost(_ magnet: Rules.Magnet?) {
        ghost?.removeFromParent()
        ghost = nil
        guard let magnet else { return }
        let node = SKNode()
        let radius = length(magnet.radius)
        node.addChild(MagnetsStyle.field(radius: radius, color: MagnetsStyle.pull, strength: 0.6))
        let rim = SKShapeNode(circleOfRadius: radius)
        rim.path = rim.path?.copy(dashingWithPhase: 0, lengths: [5, 4])
        rim.strokeColor = MagnetsStyle.pull
        rim.lineWidth = 2
        rim.fillColor = MagnetsStyle.pull.withAlphaComponent(0.18)
        node.addChild(rim)
        node.position = point(magnet.position)
        node.zPosition = 3.5
        node.alpha = 0
        node.run(.fadeIn(withDuration: 0.2))
        addChild(node)
        ghost = node
    }

    // MARK: - The roll

    func park() {
        ball.removeAllActions()
        ball.alpha = 1
        ball.setScale(1)
        ball.position = point(board.launch.position)
        moveCup(to: 0)
        for bell in bellNodes {
            bell.removeAllActions()
            bell.alpha = 1
            bell.setScale(1)
            (bell as? SKSpriteNode)?.colorBlendFactor = 0
        }
    }

    func moveCup(to time: Double) {
        cup.position = point(board.cup.position(at: time))
    }

    func ring(_ index: Int) {
        guard bellNodes.indices.contains(index), let bell = bellNodes[index] as? SKSpriteNode else { return }
        bell.color = UIColor(red: 1, green: 0.95, blue: 0.6, alpha: 1)
        bell.colorBlendFactor = 0.5
        guard !MagnetsStyle.calm else { return }
        let shake = SKAction.sequence([.rotate(toAngle: 0.25, duration: 0.06), .rotate(toAngle: -0.25, duration: 0.1),
                                       .rotate(toAngle: 0, duration: 0.08)])
        bell.run(shake)
    }

    func blinkHoles() {
        guard !MagnetsStyle.calm else { return }
        for hole in holeNodes {
            hole.run(.sequence([.scale(to: 1.15, duration: 0.08), .scale(to: 1, duration: 0.14)]))
        }
    }

    /// The roll so far (or a miss's whole roll) as a pencil line; `faint`
    /// is how a miss is left on the desk to adjust by.
    func showTrail(_ run: Rules.Run?, upTo end: Int? = nil, faint: Bool) {
        trailLayer.removeAllChildren()
        guard let run, run.path.count > 1 else { return }
        let last = min(end ?? run.path.count - 1, run.path.count - 1)
        guard last > 0 else { return }
        let path = CGMutablePath()
        path.move(to: point(run.path[0]))
        for index in 1...last {
            if run.breaks.contains(index) {
                path.move(to: point(run.path[index]))
            } else {
                path.addLine(to: point(run.path[index]))
            }
        }
        let line = SKShapeNode(path: faint ? path.copy(dashingWithPhase: 0, lengths: [1, 5]) : path)
        line.strokeColor = MagnetsStyle.pencil.withAlphaComponent(faint ? 0.55 : 0.35)
        line.lineWidth = faint ? 2.2 : 1.6
        line.lineCap = .round
        line.lineJoin = .round
        trailLayer.addChild(line)
        guard faint, run.outcome != .cleared else { return }
        let cross = CGMutablePath()
        let at = point(run.path[last])
        cross.addLines(between: [CGPoint(x: at.x - 5, y: at.y - 5), CGPoint(x: at.x + 5, y: at.y + 5)])
        cross.addLines(between: [CGPoint(x: at.x - 5, y: at.y + 5), CGPoint(x: at.x + 5, y: at.y - 5)])
        let mark = SKShapeNode(path: cross)
        mark.strokeColor = MagnetsStyle.push.withAlphaComponent(0.8)
        mark.lineWidth = 2
        mark.lineCap = .round
        trailLayer.addChild(mark)
    }
}

extension MagnetsTable {
    func celebrate() {
        cup.run(.sequence([.colorize(with: MagnetsStyle.brass, colorBlendFactor: 0.5, duration: 0.1),
                           .colorize(withColorBlendFactor: 0, duration: 0.4)]))
        guard !MagnetsStyle.calm else { return }
        for index in 0..<8 {
            let star = Chrome.iconNode(.star, size: 16)
            star.position = cup.position
            star.zPosition = 8
            addChild(star)
            let angle = CGFloat(index) / 8 * 2 * .pi + 0.2
            let reach = cup.size.width * (0.9 + CGFloat(index % 2) * 0.35)
            let fly = SKAction.moveBy(x: cos(angle) * reach, y: sin(angle) * reach, duration: 0.5)
            fly.timingMode = .easeOut
            star.run(.sequence([.group([fly, .rotate(byAngle: 1.2, duration: 0.5),
                                        .sequence([.wait(forDuration: 0.25), .fadeOut(withDuration: 0.25)])]),
                                .removeFromParent()]))
        }
    }
}
