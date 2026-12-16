import SpriteKit
import UIKit

/// The roof's tiles and a pipe per cell; draws water and leaks from a `Flow`.
final class PipesBoardNode: SKNode {
    let width: Int
    let height: Int
    let side: CGFloat
    private let origin: CGPoint
    private(set) var pipes: [PipeNode?]
    private let sprays = SKNode()
    private var shownLeaks: Set<PipesRules.Leak> = []

    /// Fitted into `rect`, cells at most `maxSide` points.
    init(width: Int, height: Int, in rect: CGRect, maxSide: CGFloat = 80) {
        self.width = width
        self.height = height
        side = floor(min(maxSide, (rect.width - 20) / CGFloat(width), (rect.height - 20) / CGFloat(height)))
        origin = CGPoint(x: rect.midX - side * CGFloat(width) / 2, y: rect.midY - side * CGFloat(height) / 2)
        pipes = Array(repeating: nil, count: width * height)
        super.init()
        drawRoof()
        sprays.zPosition = 20
        addChild(sprays)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var frameRect: CGRect {
        CGRect(x: origin.x, y: origin.y, width: side * CGFloat(width), height: side * CGFloat(height))
    }

    private func drawRoof() {
        let bed = SKShapeNode(rect: frameRect.insetBy(dx: -6, dy: -6), cornerRadius: 10)
        bed.fillColor = PipesStyle.grout
        bed.strokeColor = UIColor(white: 0, alpha: 0.3)
        bed.lineWidth = 1
        bed.zPosition = -2
        addChild(bed)
        let shadow = SKShapeNode(rect: frameRect.insetBy(dx: -6, dy: -6).offsetBy(dx: 0, dy: -5), cornerRadius: 10)
        shadow.fillColor = UIColor(white: 0, alpha: 0.28)
        shadow.strokeColor = .clear
        shadow.zPosition = -3
        addChild(shadow)
        let light = CGMutablePath()
        let dark = CGMutablePath()
        for y in 0..<height {
            for x in 0..<width {
                let rect = CGRect(x: origin.x + CGFloat(x) * side + 1.5, y: origin.y + CGFloat(y) * side + 1.5,
                                  width: side - 3, height: side - 3)
                ((x + y) % 2 == 0 ? light : dark).addRoundedRect(in: rect, cornerWidth: 3, cornerHeight: 3)
            }
        }
        for (path, color) in [(light, PipesStyle.tileLight), (dark, PipesStyle.tile)] {
            let tiles = SKShapeNode(path: path)
            tiles.fillColor = color
            tiles.strokeColor = .clear
            tiles.zPosition = -1
            addChild(tiles)
        }
    }

    func center(_ cell: PipesRules.Cell) -> CGPoint {
        CGPoint(x: origin.x + (CGFloat(cell.x) + 0.5) * side, y: origin.y + (CGFloat(cell.y) + 0.5) * side)
    }

    func cell(at point: CGPoint) -> PipesRules.Cell? {
        let x = Int(floor((point.x - origin.x) / side))
        let y = Int(floor((point.y - origin.y) / side))
        return (0..<width).contains(x) && (0..<height).contains(y) ? PipesRules.Cell(x: x, y: y) : nil
    }

    func node(_ cell: PipesRules.Cell) -> PipeNode? { pipes[cell.y * width + cell.x] }

    /// Lines the pipes up with `cells`: new pipes appear, turned ones turn.
    func sync(_ cells: [PipesRules.Pipe?], animated: Bool) {
        for index in cells.indices {
            let cell = PipesRules.Cell(x: index % width, y: index / width)
            switch (pipes[index], cells[index]) {
            case let (node?, pipe?) where node.pipe.shape == pipe.shape && node.pipe.role == pipe.role:
                node.update(pipe, animated: animated)
            case let (node, pipe):
                node?.removeFromParent()
                pipes[index] = nil
                guard let pipe else { continue }
                let fresh = PipeNode(pipe: pipe, side: side)
                fresh.position = center(cell)
                fresh.zPosition = 2
                addChild(fresh)
                pipes[index] = fresh
                if animated, node != nil || !PipesStyle.reduceMotion {
                    fresh.setScale(0.6)
                    let pop = SKAction.scale(to: 1, duration: 0.14)
                    pop.timingMode = .easeOut
                    fresh.run(pop)
                }
            }
        }
    }

    /// Water from a puzzle's flow, arriving pipe by pipe from the tank; and
    /// spray at every open end it reaches.
    func paint(_ flow: PipesRules.Flow, animated: Bool) {
        for (index, node) in pipes.enumerated() {
            guard let node else { continue }
            let channels = [flow.water[index * 2], flow.water[index * 2 + 1]]
            let depth = min(flow.depth[index * 2], flow.depth[index * 2 + 1])
            node.setWater(channels, delay: min(0.6, Double(depth == .max ? 0 : depth) * 0.035), animated: animated)
        }
        showLeaks(flow.leaks)
    }

    func showLeaks(_ leaks: Set<PipesRules.Leak>) {
        guard leaks != shownLeaks else { return }
        shownLeaks = leaks
        sprays.removeAllChildren()
        for leak in leaks {
            let spray = Self.spray(side: side)
            let at = center(leak.cell)
            let edge = PipesStyle.edge(leak.dir, half: side / 2)
            spray.position = CGPoint(x: at.x + edge.x, y: at.y + edge.y)
            spray.zRotation = -.pi / 2 * CGFloat(leak.dir)
            sprays.addChild(spray)
        }
    }

    /// Water spurting out of an open end: three drops fanning outward (up at rotation 0).
    static func spray(side: CGFloat) -> SKNode {
        let node = SKNode()
        for (index, angle) in [-0.5, 0, 0.5].enumerated() {
            let drop = SKShapeNode(circleOfRadius: side * (index == 1 ? 0.075 : 0.055))
            drop.fillColor = PipesStyle.spray
            drop.strokeColor = UIColor(red: 0.2, green: 0.5, blue: 0.85, alpha: 0.9)
            drop.lineWidth = 1
            let out = CGPoint(x: sin(angle) * side * 0.2, y: cos(angle) * side * 0.2)
            drop.position = CGPoint(x: out.x * 0.5, y: out.y * 0.5)
            if !PipesStyle.reduceMotion {
                let burst = SKAction.sequence([
                    .group([.move(to: out, duration: 0.5), .fadeAlpha(to: 0.2, duration: 0.5)]),
                    .run { [weak drop] in
                        drop?.position = CGPoint(x: out.x * 0.3, y: out.y * 0.3)
                        drop?.alpha = 1
                    }
                ])
                drop.run(.sequence([.wait(forDuration: Double(index) * 0.15), .repeatForever(burst)]))
            }
            node.addChild(drop)
        }
        return node
    }
}
