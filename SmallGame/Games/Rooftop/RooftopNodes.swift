import SpriteKit
import UIKit

final class RooftopBuildingNode: SKNode {
    let building: RooftopRules.Building
    private(set) var obstacleNodes: [Int: SKNode] = [:]
    private var clear: [ClosedRange<Double>]

    init(_ building: RooftopRules.Building) {
        self.building = building
        clear = building.obstacles.map { ($0.x0 - 0.8)...($0.x1 + 0.8) }
            + building.ledges.map { ($0.x0 - 0.5)...($0.x1 + 0.5) }
        super.init()
        var rng = SeededRandom(seed: UInt64(max(0, building.x0) * 1000) &+ 7)
        let facade = RooftopStyle.facades[building.level % RooftopStyle.facades.count]
        let sheet = RooftopStyle.sheets[(building.level / 2) % RooftopStyle.sheets.count]
        var floor = building.startHeight
        for block in building.blocks {
            switch block.surface {
            case .roof:
                RooftopFacade.add(to: self, span: block.x0...block.x1, top: block.top, color: facade, rng: &rng)
                floor = block.top
            case .shed:
                RooftopFacade.add(to: self, span: block.x0...block.x1, top: floor, color: facade, rng: &rng)
                shed(block, floor: floor, color: sheet)
            case .slope:
                RooftopFacade.add(to: self, span: block.x0...block.x1, top: block.end, color: facade, rng: &rng)
                slope(block, color: sheet)
                floor = block.end
            }
        }
        backRow(rng: &rng)
        building.ledges.forEach(ledge)
        building.obstacles.forEach(obstacle)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func box(_ rect: CGRect, color: UIColor, depth: CGFloat) {
        RooftopFacade.sprite(self, color: color, rect, depth: depth)
    }

    private func ribs(_ rect: CGRect, depth: CGFloat) {
        var left = rect.minX
        while left < rect.maxX - 0.01 {
            let width = min(1, rect.maxX - left)
            let node = SKSpriteNode(texture: RooftopArt.ribs, size: CGSize(width: width, height: rect.height))
            node.anchorPoint = .zero
            node.position = CGPoint(x: left, y: rect.minY)
            node.zPosition = depth
            addChild(node)
            left += 1
        }
    }

    private func shed(_ block: RooftopRules.Block, floor: Double, color: UIColor) {
        let rect = CGRect(x: block.x0, y: floor, width: block.x1 - block.x0, height: block.top - floor)
        box(rect, color: color, depth: 0.4)
        ribs(rect, depth: 0.5)
        box(CGRect(x: block.x0 - 0.15, y: block.top - 0.2, width: rect.width + 0.3, height: 0.2),
            color: color.mixed(with: .black, by: 0.35), depth: 0.6)
        box(CGRect(x: block.x0, y: block.top - 0.42, width: rect.width, height: 0.22),
            color: UIColor(white: 0, alpha: 0.12), depth: 0.55)
        let door = CGRect(x: block.x1 - 1.6, y: floor, width: 0.9, height: min(1.9, rect.height - 0.45))
        box(door, color: color.mixed(with: .black, by: 0.3), depth: 0.55)
        let line = 0.07
        box(CGRect(x: block.x0 - 0.15, y: block.top - line, width: rect.width + 0.3, height: line),
            color: Chrome.ink, depth: 0.65)
        box(CGRect(x: block.x0, y: floor, width: line, height: rect.height), color: Chrome.ink, depth: 0.65)
        box(CGRect(x: block.x1 - line, y: floor, width: line, height: rect.height), color: Chrome.ink, depth: 0.65)
        if rect.width > 4, rect.height > 1.5 {
            let window = SKSpriteNode(texture: RooftopArt.cageWindow, size: CGSize(width: 0.9, height: 0.9))
            window.anchorPoint = .zero
            window.position = CGPoint(x: block.x0 + 1, y: floor + max(0.4, rect.height - 1.5))
            window.zPosition = 0.55
            addChild(window)
        }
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
        edge.strokeColor = Chrome.ink
        edge.lineWidth = 0.12
        edge.zPosition = 0.5
        addChild(edge)
    }

    private func backRow(rng: inout SeededRandom) {
        for x in building.coops {
            prop(RooftopArt.backCoop, size: CGSize(width: 1.5, height: 1.5), at: x)
        }
        let roofs = building.blocks.filter { $0.surface == .roof && $0.x1 - $0.x0 >= 6 }
        for block in roofs {
            if let left = spot(in: block, width: 1.5, rng: &rng) {
                prop(RooftopArt.raisedTank, size: CGSize(width: 1.5, height: 2.8), at: left + 0.75, on: block.top)
            }
            if rng.unit() < 0.5, let left = spot(in: block, width: 1.2, rng: &rng) {
                prop(RooftopArt.antenna, size: CGSize(width: 1.2, height: 2.4), at: left + 0.6, on: block.top)
            }
        }
    }

    private func spot(in block: RooftopRules.Block, width: Double, rng: inout SeededRandom) -> Double? {
        for _ in 0..<6 {
            let left = block.x0 + 0.5 + (block.x1 - block.x0 - width - 1) * rng.unit()
            let range = left...(left + width)
            if !clear.contains(where: { $0.overlaps(range) }) {
                clear.append(range)
                return left
            }
        }
        return nil
    }

    private func prop(_ texture: SKTexture, size: CGSize, at x: Double, on top: Double? = nil) {
        let node = SKSpriteNode(texture: texture, size: size)
        node.anchorPoint = CGPoint(x: 0.5, y: 0)
        node.position = CGPoint(x: x, y: (top ?? building.startHeight) - 0.2)
        node.zPosition = 0.15
        addChild(node)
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

    private func obstacle(_ obstacle: RooftopRules.Obstacle) {
        let kind = obstacle.kind
        let holder = SKNode()
        holder.position = CGPoint(x: (obstacle.x0 + obstacle.x1) / 2, y: obstacle.base)
        holder.zPosition = 3
        addChild(holder)
        if kind.isHigh {
            for side in [-1.0, 1.0] {
                let post = SKSpriteNode(color: RooftopArt.steel, size: CGSize(width: 0.07, height: kind.top + 0.05))
                post.anchorPoint = CGPoint(x: 0.5, y: 0)
                post.position = CGPoint(x: side * (kind.width / 2 - 0.05), y: 0)
                post.zPosition = -0.1
                holder.addChild(post)
            }
        } else {
            let shadow = SKSpriteNode(texture: RooftopArt.shadow, size: CGSize(width: kind.width + 0.2, height: 0.16))
            shadow.position = CGPoint(x: 0, y: 0.02)
            shadow.zPosition = -0.1
            holder.addChild(shadow)
        }
        let art = SKSpriteNode(texture: RooftopArt.obstacles[kind],
                               size: CGSize(width: kind.width, height: kind.top - kind.bottom))
        art.anchorPoint = CGPoint(x: 0.5, y: 0)
        art.position = CGPoint(x: 0, y: kind.bottom)
        holder.addChild(art)
        obstacleNodes[obstacle.id] = holder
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
                let legs = SKSpriteNode(color: color, size: CGSize(width: 8, height: 4))
                legs.anchorPoint = .zero
                legs.position = CGPoint(x: tank.position.x + 1, y: size.height - 1)
                block.addChild(legs)
            } else if rng.unit() < 0.3 {
                let mast = SKSpriteNode(color: color, size: CGSize(width: 1.5, height: 14))
                mast.anchorPoint = .zero
                mast.position = CGPoint(x: size.width * rng.unit(), y: size.height)
                block.addChild(mast)
            }
            windows(on: block, height: size.height)
            addChild(block)
            blocks.append(block)
            edge += size.width + (rng.unit() < 0.3 ? 6 : 0)
        }
        position.x = -offset
    }

    /// A few lit and dark windows near the top of a block, where it shows.
    private func windows(on block: SKSpriteNode, height: CGFloat) {
        let lit = UIColor(red: 1, green: 0.86, blue: 0.55, alpha: depth > 0.2 ? 0.9 : 0.6)
        let dark = color.mixed(with: .black, by: 0.18)
        var row = height - 10
        while row > height - 70 {
            var column: CGFloat = 5
            while column + 4 < block.size.width - 4 {
                if rng.unit() < 0.55 {
                    let pane = SKSpriteNode(color: rng.unit() < 0.35 ? lit : dark, size: CGSize(width: 4, height: 5))
                    pane.anchorPoint = .zero
                    pane.position = CGPoint(x: column, y: row)
                    block.addChild(pane)
                }
                column += 9
            }
            row -= 12
        }
    }
}
