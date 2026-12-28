import SpriteKit
import UIKit

/// The roof's palette and the pipe drawing shared by both modes.
enum PipesStyle {
    static let tile = UIColor(red: 0.6, green: 0.3, blue: 0.23, alpha: 1)
    static let tileLight = UIColor(red: 0.68, green: 0.36, blue: 0.27, alpha: 1)
    static let grout = UIColor(red: 0.3, green: 0.16, blue: 0.13, alpha: 0.92)
    static let pvc = UIColor(red: 0.84, green: 0.85, blue: 0.82, alpha: 1)
    /// Locked pipes are old iron: darker, so they read as fixed at a glance.
    static let iron = UIColor(red: 0.47, green: 0.5, blue: 0.52, alpha: 1)
    static let outline = UIColor(red: 0.16, green: 0.17, blue: 0.18, alpha: 1)
    static let brass = UIColor(red: 0.93, green: 0.72, blue: 0.3, alpha: 1)
    /// The HUD's painted sheet metal: teal, so it stands off the brick-red roof.
    static let steel = UIColor(red: 0.15, green: 0.36, blue: 0.4, alpha: 1)
    static let brassDeep = UIColor(red: 0.8, green: 0.55, blue: 0.12, alpha: 1)
    static let paper = UIColor(red: 0.97, green: 0.95, blue: 0.9, alpha: 1)
    static let spray = UIColor(red: 0.75, green: 0.92, blue: 1, alpha: 0.95)
    static let font = "AvenirNext-Bold"
    static let digits = "AvenirNextCondensed-Bold"

    /// Tank 0's water is blue, tank 1's orange; both together, muddy.
    static func water(_ tanks: UInt8) -> UIColor {
        switch tanks {
        case 1: UIColor(red: 0.2, green: 0.64, blue: 1, alpha: 1)
        case 2: UIColor(red: 1, green: 0.6, blue: 0.16, alpha: 1)
        default: UIColor(red: 0.5, green: 0.42, blue: 0.36, alpha: 1)
        }
    }

    static var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }

    /// Where an opening meets the cell's edge.
    static func edge(_ dir: Int, half: CGFloat) -> CGPoint {
        let step = PipesRules.steps[dir]
        return CGPoint(x: CGFloat(step.x) * half, y: CGFloat(step.y) * half)
    }

    /// The center line of a pipe with `mask`'s openings: straight through,
    /// bent round a corner, or a stub from the middle.
    static func path(_ mask: Int, side: CGFloat) -> CGPath {
        let half = side / 2
        let dirs = (0..<4).filter { mask & PipesRules.bit($0) != 0 }
        let path = CGMutablePath()
        if dirs.count == 2, dirs[1] - dirs[0] != 2 {
            path.move(to: edge(dirs[0], half: half))
            path.addQuadCurve(to: edge(dirs[1], half: half), control: .zero)
            return path
        }
        for dir in dirs {
            if dirs.contains(PipesRules.opposite(dir)) {
                guard dir < 2 else { continue }
                path.move(to: edge(dir, half: half))
                path.addLine(to: edge(PipesRules.opposite(dir), half: half))
            } else {
                path.move(to: .zero)
                path.addLine(to: edge(dir, half: half))
            }
        }
        return path
    }

    /// Water run from side `from` toward side `to`, `progress` of the way.
    static func waterPath(from: Int, to: Int, progress: CGFloat, side: CGFloat) -> CGPath {
        let half = side / 2
        let start = edge(from, half: half)
        let end = edge(to, half: half)
        let path = CGMutablePath()
        path.move(to: start)
        let progress = min(max(progress, 0), 1)
        if from == PipesRules.opposite(to) {
            path.addLine(to: CGPoint(x: start.x + (end.x - start.x) * progress,
                                     y: start.y + (end.y - start.y) * progress))
            return path
        }
        for step in 1...10 {
            let t = progress * CGFloat(step) / 10
            let rest = 1 - t
            path.addLine(to: CGPoint(x: rest * rest * start.x + t * t * end.x,
                                     y: rest * rest * start.y + t * t * end.y))
        }
        return path
    }

    static func stroke(_ path: CGPath, color: UIColor, width: CGFloat) -> SKShapeNode {
        let node = SKShapeNode(path: path)
        node.strokeColor = color
        node.lineWidth = width
        node.lineCap = .butt
        node.lineJoin = .round
        node.isAntialiased = true
        return node
    }

    /// The tank's mark, also on its taps: a circle for tank 0, a diamond for
    /// tank 1, so the two lines tell apart without their colors.
    static func mark(_ tank: Int, radius: CGFloat) -> SKShapeNode {
        let node: SKShapeNode
        if tank == 0 {
            node = SKShapeNode(circleOfRadius: radius)
        } else {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: radius * 1.2))
            path.addLine(to: CGPoint(x: radius * 1.2, y: 0))
            path.addLine(to: CGPoint(x: 0, y: -radius * 1.2))
            path.addLine(to: CGPoint(x: -radius * 1.2, y: 0))
            path.closeSubpath()
            node = SKShapeNode(path: path)
        }
        node.fillColor = water(UInt8(1) << tank)
        node.strokeColor = paper
        node.lineWidth = max(1.5, radius * 0.3)
        return node
    }

    static func sprite(_ name: String, side: CGFloat) -> SKSpriteNode {
        SKSpriteNode(texture: SKTexture(imageNamed: name), size: CGSize(width: side, height: side))
    }

}

/// One cell's pipe: the pipe body turned to its heading, water in its
/// channels, and for a tank or a tap the art standing upright on top.
final class PipeNode: SKNode {
    private(set) var pipe: PipesRules.Pipe
    let side: CGFloat
    private let body = SKNode()
    /// Water strokes per channel (a bridge has two).
    private var water: [SKShapeNode] = []
    private var shownWater: [UInt8] = [0, 0]
    private var drip: SKNode?
    private var lock: SKNode?
    private var faucet: (art: SKSpriteNode, mark: SKNode)?
    /// A tap's own length of pipe, drawn unturned so it can bend into the
    /// tap's inlet whichever side the opening is on.
    private var stub: SKNode?
    private var quarterTurns: Int

    init(pipe: PipesRules.Pipe, side: CGFloat) {
        self.pipe = pipe
        self.side = side
        quarterTurns = pipe.turn
        super.init()
        body.zRotation = -.pi / 2 * CGFloat(pipe.turn)
        addChild(body)
        draw()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var isFaucet: Bool {
        if case .faucet = pipe.role { true } else { false }
    }

    private func draw() {
        let channels = isFaucet ? [] : pipe.shape == .bridge ? [0b1010, 0b0101] : [pipe.shape.base]
        for (index, mask) in channels.enumerated() {
            let (layer, flow) = channel(PipesStyle.path(mask, side: side), raised: pipe.shape == .bridge && index == 1)
            layer.zPosition = CGFloat(index) * 3
            water.append(flow)
            body.addChild(layer)
        }
        if [.tee, .cross].contains(pipe.shape) {
            let fitting = SKShapeNode(circleOfRadius: side * 0.2)
            fitting.fillColor = pipe.isLocked ? PipesStyle.iron : PipesStyle.pvc
            fitting.strokeColor = PipesStyle.outline
            fitting.lineWidth = side * 0.05
            fitting.zPosition = 1
            body.addChild(fitting)
        }
        drawArt()
        if pipe.isLocked { showLock() }
    }

    /// One run of pipe along `path`: dark outline, PVC or iron, a shine, and
    /// the water stroke (hidden until filled).
    private func channel(_ path: CGPath, raised: Bool) -> (SKNode, SKShapeNode) {
        let layer = SKNode()
        if raised {
            let shadow = PipesStyle.stroke(path, color: UIColor(white: 0, alpha: 0.45), width: side * 0.46)
            shadow.position = CGPoint(x: 0, y: -side * 0.08)
            layer.addChild(shadow)
        }
        layer.addChild(PipesStyle.stroke(path, color: PipesStyle.outline, width: side * 0.38))
        layer.addChild(PipesStyle.stroke(path, color: pipe.isLocked ? PipesStyle.iron : PipesStyle.pvc,
                                         width: side * 0.28))
        let shine = PipesStyle.stroke(path, color: UIColor(white: 1, alpha: 0.35), width: side * 0.05)
        shine.position = CGPoint(x: -side * 0.05, y: side * 0.05)
        layer.addChild(shine)
        let flow = PipesStyle.stroke(path, color: PipesStyle.water(1), width: side * 0.15)
        flow.alpha = 0
        layer.addChild(flow)
        return (layer, flow)
    }

    /// A tank or a tap stands upright over its pipe, whichever way the pipe turns.
    private func drawArt() {
        switch pipe.role {
        case .tank(let tank):
            let art = PipesStyle.sprite(tank == 0 ? "pipes_tank_a" : "pipes_tank_b", side: side * 0.8)
            art.zPosition = 6
            art.addContactShadow(width: side * 0.62, below: side * 0.36, alpha: 0.35)
            addChild(art)
            let mark = PipesStyle.mark(tank, radius: side * 0.1)
            mark.position = CGPoint(x: side * 0.28, y: -side * 0.3)
            mark.zPosition = 7
            addChild(mark)
        case .faucet(let tank):
            let art = PipesStyle.sprite("pipes_faucet", side: side * 0.56)
            art.zPosition = 6
            art.addContactShadow(width: side * 0.4, below: side * 0.3, alpha: 0.3)
            addChild(art)
            let mark = PipesStyle.mark(tank, radius: side * 0.08)
            mark.zPosition = 7
            addChild(mark)
            faucet = (art, mark)
            placeFaucet()
        case .pipe:
            break
        }
    }

    /// The tap stands back from its opening so the pipe stub stays in view,
    /// the stub running into the tap's inlet (`faucetLayout`).
    private func placeFaucet() {
        guard let faucet else { return }
        let layout = Self.faucetLayout(opening: pipe.mask.trailingZeroBitCount, side: side)
        faucet.art.position = layout.position
        faucet.art.xScale = layout.facing
        faucet.art.size = CGSize(width: layout.width, height: layout.width)
        faucet.mark.position = CGPoint(x: layout.position.x - side * 0.2 * layout.facing,
                                       y: layout.position.y + side * 0.2)
        stub?.removeFromParent()
        let (layer, flow) = channel(layout.stub, raised: false)
        addChild(layer)
        stub = layer
        let shown = shownWater[0]
        flow.strokeColor = PipesStyle.water(shown == 0 ? 1 : shown)
        flow.alpha = shown == 0 ? 0 : 0.95
        water = [flow]
    }

    /// Where `pipes_faucet` takes its water, as fractions of the sprite's
    /// width from its center when it faces right: the threaded end at its back.
    static let inlet = CGPoint(x: -0.4, y: -0.13)

    /// The tap's place, size and facing in a cell whose one opening is
    /// `opening`, and the stub of pipe from that opening's edge to the tap's
    /// inlet. A side opening runs straight in; one above or below runs down
    /// or up beside the tap and bends into its back.
    struct FaucetLayout {
        let position: CGPoint
        let width: CGFloat
        let facing: CGFloat
        let stub: CGPath
    }

    static func faucetLayout(opening: Int, side: CGFloat) -> FaucetLayout {
        let path = CGMutablePath()
        path.move(to: PipesStyle.edge(opening, half: side / 2))
        guard opening == 1 || opening == 3 else {
            let width = side * 0.5
            let end = CGPoint(x: side * 0.12, y: opening == 0 ? -side * 0.19 : side * 0.06)
            path.addLine(to: CGPoint(x: 0, y: end.y + (opening == 0 ? 1 : -1) * end.x))
            path.addQuadCurve(to: end, control: CGPoint(x: 0, y: end.y))
            return FaucetLayout(position: CGPoint(x: end.x - inlet.x * width, y: end.y - inlet.y * width),
                                width: width, facing: 1, stub: path)
        }
        let width = side * 0.56
        let facing: CGFloat = opening == 1 ? -1 : 1
        let position = CGPoint(x: side * 0.2 * facing, y: -inlet.y * width)
        path.addLine(to: CGPoint(x: position.x + inlet.x * width * facing, y: 0))
        return FaucetLayout(position: position, width: width, facing: facing, stub: path)
    }

    private var spout: CGPoint {
        guard let art = faucet?.art else { return .zero }
        return CGPoint(x: art.position.x + side * 0.18 * (art.xScale < 0 ? -1 : 1), y: art.position.y - side * 0.2)
    }

    private func showLock() {
        guard lock == nil else { return }
        let badge = Chrome.glyphNode(.lock, size: max(14, side * 0.26))
        badge.position = CGPoint(x: -side * 0.32, y: side * 0.32)
        badge.zPosition = 8
        addChild(badge)
        lock = badge
    }

    /// Takes a new state of the same cell: a turn spins the body the short way round.
    func update(_ next: PipesRules.Pipe, animated: Bool) {
        if next.turn != pipe.turn {
            let step = (next.turn - pipe.turn + pipe.shape.turns) % pipe.shape.turns
            quarterTurns += step == 3 ? -1 : step
            let angle = -.pi / 2 * CGFloat(quarterTurns)
            body.removeAction(forKey: "turn")
            if animated, !PipesStyle.reduceMotion {
                let turn = SKAction.rotate(toAngle: angle, duration: 0.12, shortestUnitArc: false)
                turn.timingMode = .easeOut
                body.run(turn, withKey: "turn")
            } else {
                body.zRotation = angle
            }
        }
        if next.isLocked, !pipe.isLocked {
            showLock()
            lock?.setScale(0.2)
            lock?.run(.scale(to: 1, duration: 0.18))
        }
        let turned = next.turn != pipe.turn
        pipe = next
        if turned { placeFaucet() }
    }

    /// Fills or empties each channel; `delay` lets water arrive in order along the line.
    func setWater(_ tanks: [UInt8], delay: TimeInterval, animated: Bool) {
        for (index, flow) in water.enumerated() {
            let now = index < tanks.count ? tanks[index] : 0
            guard now != shownWater[index] else { continue }
            shownWater[index] = now
            flow.removeAllActions()
            if now != 0 { flow.strokeColor = PipesStyle.water(now) }
            let target: CGFloat = now == 0 ? 0 : 0.95
            if animated, !PipesStyle.reduceMotion {
                flow.run(.sequence([.wait(forDuration: now == 0 ? 0 : delay),
                                    .fadeAlpha(to: target, duration: now == 0 ? 0.08 : 0.16)]))
            } else {
                flow.alpha = target
            }
        }
    }

    /// A tap with its own water drips.
    func setRunning(_ running: Bool) {
        guard running != (drip != nil) else { return }
        drip?.removeFromParent()
        drip = nil
        guard running, case .faucet(let tank) = pipe.role else { return }
        let drop = SKShapeNode(ellipseOf: CGSize(width: side * 0.08, height: side * 0.12))
        drop.fillColor = PipesStyle.water(UInt8(1) << tank)
        drop.strokeColor = UIColor(white: 1, alpha: 0.7)
        drop.lineWidth = 1
        drop.zPosition = 9
        let top = spout
        drop.position = top
        if !PipesStyle.reduceMotion {
            let fall = SKAction.sequence([
                .group([.moveBy(x: 0, y: -side * 0.22, duration: 0.45), .fadeOut(withDuration: 0.45)]),
                .run { [weak drop] in
                    drop?.position = top
                    drop?.alpha = 1
                }
            ])
            drop.run(.repeatForever(fall))
        }
        addChild(drop)
        drip = drop
    }

    /// A running tap's splash when the level clears: drops thrown up and out.
    func splash(after delay: TimeInterval) {
        guard !PipesStyle.reduceMotion, case .faucet(let tank) = pipe.role else { return }
        let origin = spout
        for index in 0..<6 {
            let drop = SKShapeNode(circleOfRadius: side * 0.055)
            drop.fillColor = PipesStyle.water(UInt8(1) << tank)
            drop.strokeColor = Chrome.ink
            drop.lineWidth = 1.5
            drop.position = origin
            drop.zPosition = 9
            drop.alpha = 0
            addChild(drop)
            let angle = CGFloat.pi / 2 + (CGFloat(index) - 2.5) * 0.32
            let rise = SKAction.moveBy(x: cos(angle) * side * 0.5, y: sin(angle) * side * 0.45, duration: 0.24)
            rise.timingMode = .easeOut
            let fall = SKAction.moveBy(x: cos(angle) * side * 0.15, y: -side * 0.4, duration: 0.3)
            fall.timingMode = .easeIn
            drop.run(.sequence([.wait(forDuration: delay), .fadeIn(withDuration: 0.03), rise,
                                .group([fall, .fadeOut(withDuration: 0.3)]), .removeFromParent()]))
        }
    }

    func shake() {
        guard !PipesStyle.reduceMotion else { return }
        run(.sequence([.moveBy(x: 4, y: 0, duration: 0.04), .moveBy(x: -8, y: 0, duration: 0.08),
                       .moveBy(x: 4, y: 0, duration: 0.04)]))
    }
}
