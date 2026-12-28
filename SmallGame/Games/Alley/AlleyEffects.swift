import SpriteKit
import UIKit

extension AlleyStyle {
    /// Unlit lanterns hung on the maze's brick faces, in the maze node's own
    /// coordinates.
    static func lanterns(_ maze: AlleyRules.Maze, cell: CGFloat) -> [SKSpriteNode] {
        lanternSpots(maze).map { spot in
            let node = sprite(lantern, side: cell * 0.62, layer: 1)
            node.position = CGPoint(x: (CGFloat(spot.x) + 0.5) * cell,
                                    y: (CGFloat(spot.y) + 0.5 - 0.18) * cell)
            node.alpha = 0.75
            return node
        }
    }

    /// The lane cleared: the lanterns light up one after another and the cat hops.
    static func celebrate(lanterns: [SKSpriteNode], cat: SKNode, cell: CGFloat, calm: Bool) {
        for (order, lantern) in lanterns.enumerated() {
            let light = SKAction.run {
                lantern.alpha = 1
                lantern.color = glow
                lantern.colorBlendFactor = 0.25
            }
            lantern.run(calm ? light : .sequence([.wait(forDuration: Double(order) * 0.08), light,
                                                 .scale(to: 1.35, duration: 0.1), .scale(to: 1, duration: 0.12)]))
        }
        guard !calm else { return }
        cat.run(.sequence([.moveBy(x: 0, y: cell * 0.7, duration: 0.16),
                           .moveBy(x: 0, y: -cell * 0.7, duration: 0.18)]))
    }

    /// Caught: a white flash over the screen and stars round the cat's head.
    static func dizzy(at spot: CGPoint, cell: CGFloat, screen: CGSize, calm: Bool) -> [SKNode] {
        let flash = SKSpriteNode(color: .white, size: screen)
        flash.anchorPoint = .zero
        flash.zPosition = 30
        flash.alpha = 0.55
        flash.run(.sequence([.fadeOut(withDuration: 0.18), .removeFromParent()]))
        let ring = SKNode()
        ring.position = CGPoint(x: spot.x, y: spot.y + cell * 0.6)
        ring.zPosition = 26
        for index in 0..<3 {
            let star = Chrome.iconNode(.star, size: cell * 0.36)
            let angle = CGFloat(index) / 3 * .pi * 2
            star.position = CGPoint(x: cos(angle) * cell * 0.45, y: sin(angle) * cell * 0.16)
            ring.addChild(star)
        }
        ring.run(.sequence([calm ? .wait(forDuration: 1.1) : .rotate(byAngle: .pi * 2, duration: 1.1),
                            .fadeOut(withDuration: 0.2), .removeFromParent()]))
        return [flash, ring]
    }
}
