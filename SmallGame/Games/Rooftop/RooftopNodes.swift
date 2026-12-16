import SpriteKit
import UIKit

final class RooftopBuildingNode: SKNode {
    let building: RooftopRules.Building
    private(set) var obstacleNodes: [Int: SKSpriteNode] = [:]
    private(set) var coopNodes: [SKSpriteNode] = []

    init(_ building: RooftopRules.Building) {
        self.building = building
        super.init()
        let facade = RooftopStyle.facades[building.level % RooftopStyle.facades.count]
        let sheet = RooftopStyle.sheets[(building.level / 2) % RooftopStyle.sheets.count]
        var floor = building.startHeight
        for block in building.blocks {
            switch block.surface {
            case .roof:
                column(block.x0, block.x1, top: block.top, color: facade)
                floor = block.top
            case .shed:
                column(block.x0, block.x1, top: floor, color: facade)
                shed(block, floor: floor, color: sheet)
            case .slope:
                column(block.x0, block.x1, top: block.end, color: facade)
                slope(block, color: sheet)
                floor = block.end
            }
        }
        building.ledges.forEach(ledge)
        for x in building.coops {
            let node = sprite(RooftopStyle.coop, width: 1.7, at: CGPoint(x: x, y: building.startHeight))
            node.zPosition = 1
            coopNodes.append(node)
        }
        for obstacle in building.obstacles {
            let kind = obstacle.kind
            let node = sprite(RooftopStyle.texture(of: kind), width: kind.width + 0.25,
                              at: CGPoint(x: (obstacle.x0 + obstacle.x1) / 2, y: obstacle.base),
                              height: kind.top + (kind.isHigh ? 0.1 : 0.15))
            node.zPosition = 3
            obstacleNodes[obstacle.id] = node
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func box(_ rect: CGRect, color: UIColor, depth: CGFloat) {
        let node = SKSpriteNode(color: color, size: rect.size)
        node.anchorPoint = .zero
        node.position = rect.origin
        node.zPosition = depth
        addChild(node)
    }

    private func column(_ x0: Double, _ x1: Double, top: Double, color: UIColor) {
        let width = x1 - x0
        box(CGRect(x: x0, y: top - 40, width: width, height: 40), color: color, depth: 0)
        box(CGRect(x: x0, y: top - 0.22, width: width, height: 0.22), color: color.lighter, depth: 0.2)
        box(CGRect(x: x0, y: top - 0.5, width: width, height: 0.08), color: UIColor(white: 0, alpha: 0.12),
            depth: 0.2)
        var spot = x0 + 0.7
        while spot + 1 < x1 - 0.4 {
            for row in 0..<4 {
                let window = SKSpriteNode(texture: RooftopStyle.window, size: CGSize(width: 0.95, height: 1.2))
                window.anchorPoint = .zero
                window.position = CGPoint(x: spot, y: top - 2.3 - Double(row) * 3)
                window.zPosition = 0.1
                addChild(window)
            }
            spot += 2.4
        }
    }

    private func shed(_ block: RooftopRules.Block, floor: Double, color: UIColor) {
        let rect = CGRect(x: block.x0, y: floor, width: block.x1 - block.x0, height: block.top - floor)
        box(rect, color: color, depth: 0.4)
        let stripes = SKSpriteNode(texture: RooftopStyle.sheet, size: rect.size)
        stripes.anchorPoint = .zero
        stripes.position = rect.origin
        stripes.zPosition = 0.5
        addChild(stripes)
        box(CGRect(x: block.x0 - 0.12, y: block.top - 0.16, width: rect.width + 0.24, height: 0.16),
            color: color.darker, depth: 0.6)
        let door = CGRect(x: block.x1 - 1.6, y: floor, width: 0.9, height: min(1.9, rect.height - 0.4))
        box(door, color: color.darker.withAlphaComponent(0.8), depth: 0.55)
    }

    private func slope(_ block: RooftopRules.Block, color: UIColor) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: block.x0, y: block.end))
        path.addLine(to: CGPoint(x: block.x0, y: block.top))
        path.addLine(to: CGPoint(x: block.x1, y: block.end))
        path.closeSubpath()
        let fill = SKShapeNode(path: path)
        fill.fillColor = color
        fill.strokeColor = .clear
        fill.zPosition = 0.4
        addChild(fill)
        let edge = SKShapeNode(path: {
            let line = CGMutablePath()
            line.move(to: CGPoint(x: block.x0 - 0.1, y: block.top + 0.04))
            line.addLine(to: CGPoint(x: block.x1, y: block.end))
            return line
        }())
        edge.strokeColor = color.darker
        edge.lineWidth = 0.14
        edge.zPosition = 0.5
        addChild(edge)
    }

    private func ledge(_ ledge: RooftopRules.Ledge) {
        let width = ledge.x1 - ledge.x0
        switch ledge.kind {
        case .awning:
            let node = SKSpriteNode(texture: RooftopStyle.awning, size: CGSize(width: width + 0.1, height: 0.4))
            node.anchorPoint = CGPoint(x: 0, y: 1)
            node.position = CGPoint(x: ledge.x0 - 0.1, y: ledge.y + 0.08)
            node.zPosition = 2
            addChild(node)
        case .grille:
            let node = SKSpriteNode(texture: RooftopStyle.grille, size: CGSize(width: width, height: 0.9))
            node.anchorPoint = CGPoint(x: 0, y: 1)
            node.position = CGPoint(x: ledge.x0, y: ledge.y)
            node.zPosition = 2
            addChild(node)
        }
    }

    private func sprite(_ texture: SKTexture, width: Double, at foot: CGPoint, height: Double? = nil) -> SKSpriteNode {
        let aspect = texture.size().height / max(1, texture.size().width)
        let node = SKSpriteNode(texture: texture, size: CGSize(width: width, height: height ?? width * aspect))
        node.anchorPoint = CGPoint(x: 0.5, y: 0)
        node.position = foot
        addChild(node)
        return node
    }

    func knock(_ id: Int, forward speed: Double) {
        guard let node = obstacleNodes.removeValue(forKey: id) else { return }
        let fly = SKAction.group([.moveBy(x: max(1.5, speed * 0.35), y: 0.9, duration: 0.45),
                                  .rotate(byAngle: -1.4, duration: 0.45),
                                  .fadeOut(withDuration: 0.45)])
        fly.timingMode = .easeOut
        node.run(.sequence([fly, .removeFromParent()]))
    }
}

/// Distant city blocks drawn as flat silhouettes in screen space, scrolled at
/// a fraction of the camera so they read as far away.
final class RooftopSkyline: SKNode {
    private let depth: CGFloat
    let color: UIColor
    private var blocks: [SKSpriteNode] = []
    private var rng: SeededRandom
    private let width: CGFloat

    init(width: CGFloat, depth: CGFloat, color: UIColor, seed: UInt64) {
        self.depth = depth
        self.color = color
        self.width = width
        rng = SeededRandom(seed: seed)
        super.init()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func scroll(to cameraX: CGFloat) {
        let offset = cameraX * depth
        blocks.removeAll { block in
            let gone = block.position.x + block.size.width < offset - 20
            if gone { block.removeFromParent() }
            return gone
        }
        var edge = blocks.last.map { $0.position.x + $0.size.width } ?? offset - 20
        while edge < offset + width + 40 {
            let size = CGSize(width: 30 + 70 * rng.unit(), height: 640 + 140 * rng.unit())
            let block = SKSpriteNode(color: color, size: size)
            block.anchorPoint = .zero
            block.position = CGPoint(x: edge, y: -600)
            if rng.unit() < 0.45 {
                let tank = SKSpriteNode(color: color, size: CGSize(width: 10, height: 8))
                tank.anchorPoint = .zero
                tank.position = CGPoint(x: 6 + (size.width - 20) * rng.unit(), y: size.height)
                block.addChild(tank)
            }
            addChild(block)
            blocks.append(block)
            edge += size.width + (rng.unit() < 0.3 ? 6 : 0)
        }
        position.x = -offset
    }
}

private extension UIColor {
    var lighter: UIColor { blended(with: .white, by: 0.35) }
    var darker: UIColor { blended(with: .black, by: 0.3) }

    func blended(with other: UIColor, by amount: CGFloat) -> UIColor {
        var (r1, g1, b1, a1) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        var (r2, g2, b2, a2) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * amount, green: g1 + (g2 - g1) * amount,
                       blue: b1 + (b2 - b1) * amount, alpha: a1)
    }
}
