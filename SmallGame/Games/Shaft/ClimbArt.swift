import SpriteKit
import UIKit

/// Drawing shared by Up We Go and Down We Go: painted platforms laid over
/// their hit boxes, the scrolling tower or shaft backdrop, a hint plate, the
/// dust of a landing and a crumbling platform's pieces.
enum ClimbArt {
    static let calm = UIAccessibility.isReduceMotionEnabled

    /// A platform sprite as wide as `width` plus a little overhang, its
    /// walkable top on the node's top edge (`top` is where that edge sits
    /// in the art, as a fraction of its height from the top).
    static func ledge(_ texture: SKTexture, width: CGFloat, hitHeight: CGFloat, top: CGFloat) -> SKSpriteNode {
        let drawn = width + 6
        let tall = drawn * texture.size().height / texture.size().width
        let sprite = SKSpriteNode(texture: texture, size: CGSize(width: drawn, height: tall))
        sprite.anchorPoint = CGPoint(x: 0.5, y: 1 - top)
        sprite.position = CGPoint(x: 0, y: hitHeight / 2)
        return sprite
    }

    /// A row of ledges spanning `width`: the wide safe ground at the start.
    static func ledgeRow(_ texture: SKTexture, width: CGFloat, piece: CGFloat, hitHeight: CGFloat,
                         top: CGFloat) -> SKNode {
        let row = SKNode()
        let count = max(1, Int(ceil(width / (piece * 0.9))))
        let step = count > 1 ? (width - piece) / CGFloat(count - 1) : 0
        for index in 0..<count {
            let sprite = ledge(texture, width: piece, hitHeight: hitHeight, top: top)
            sprite.position.x = -width / 2 + piece / 2 + CGFloat(index) * step
            sprite.xScale = index.isMultiple(of: 2) ? 1 : -1
            row.addChild(sprite)
        }
        return row
    }

    /// A vertical tile repeated down the screen, scrolled by `offset` points.
    /// With `stagger`, the right half runs that fraction of a tile behind the
    /// left, so the two walls never show the same feature side by side.
    final class Backdrop: SKNode {
        private let tiles: [(sprite: SKSpriteNode, lag: CGFloat)]
        private let tileHeight: CGFloat

        init(imageNamed name: String, size: CGSize, dim: CGFloat = 0, stagger: CGFloat = 0) {
            let texture = SKTexture(imageNamed: name)
            let tall = size.width * texture.size().height / texture.size().width
            tileHeight = tall
            let count = Int(ceil(size.height / tall)) + 2
            let columns: [(rect: CGRect, lag: CGFloat)] = stagger == 0
                ? [(CGRect(x: 0, y: 0, width: 1, height: 1), 0)]
                : [(CGRect(x: 0, y: 0, width: 0.5, height: 1), 0),
                   (CGRect(x: 0.5, y: 0, width: 0.5, height: 1), stagger * tall)]
            tiles = columns.flatMap { rect, lag in
                (0..<count).map { _ in
                    let tile = SKSpriteNode(texture: SKTexture(rect: rect, in: texture),
                                            size: CGSize(width: size.width * rect.width, height: tall))
                    tile.anchorPoint = .zero
                    tile.position.x = size.width * rect.minX
                    tile.color = .black
                    tile.colorBlendFactor = dim
                    let whole = CGRect(x: -tile.position.x, y: 0, width: size.width, height: tall)
                    if let arrows = SecretClue.arrows(on: name, in: whole), arrows.position.x > 0,
                       arrows.position.x < tile.size.width {
                        arrows.zPosition = 0.5
                        tile.addChild(arrows)
                    }
                    return (tile, lag)
                }
            }
            super.init()
            zPosition = -10
            tiles.forEach { addChild($0.sprite) }
            scroll(to: 0)
        }

        @available(*, unavailable)
        required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        func scroll(to offset: CGFloat) {
            var row: [CGFloat: Int] = [:]
            for (tile, lag) in tiles {
                let phase = (offset + lag).truncatingRemainder(dividingBy: tileHeight)
                let start = phase > 0 ? phase - tileHeight : phase
                let index = row[lag, default: 0]
                row[lag] = index + 1
                tile.position.y = start + CGFloat(index) * tileHeight
            }
        }
    }

    /// The opening hint: game-colored plate, outlined rounded type.
    static func hint(_ text: String, fill: UIColor, at position: CGPoint, duration: TimeInterval) -> SKNode {
        let label = Chrome.label(text, font: Chrome.textFont(size: 17))
        let plate = Chrome.plateNode(size: CGSize(width: label.frame.width + 36, height: 42), fill: fill)
        plate.addChild(label)
        label.zPosition = 1
        plate.position = position
        plate.zPosition = 40
        plate.alpha = 0
        plate.run(.sequence([.fadeIn(withDuration: 0.2), .wait(forDuration: duration),
                             .fadeOut(withDuration: 0.4), .removeFromParent()]))
        return plate
    }

    private static let puffTexture: SKTexture = {
        let side: CGFloat = 24
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let cg = context.cgContext
            let ring = CGRect(x: 2, y: 2, width: side - 4, height: side - 4)
            cg.setFillColor(UIColor(white: 0.97, alpha: 1).cgColor)
            cg.fillEllipse(in: ring)
            cg.setFillColor(UIColor(red: 0.78, green: 0.8, blue: 0.9, alpha: 1).cgColor)
            cg.fillEllipse(in: CGRect(x: 6, y: 11, width: 13, height: 9))
            cg.setStrokeColor(Chrome.ink.cgColor)
            cg.setLineWidth(2)
            cg.strokeEllipse(in: ring)
        }
        return SKTexture(image: image)
    }()

    /// Two puffs of dust kicked out sideways from `point`.
    static func dust(at point: CGPoint, in parent: SKNode, size: CGFloat = 13) {
        for side: CGFloat in [-1, 1] {
            let puff = SKSpriteNode(texture: puffTexture, size: CGSize(width: size, height: size))
            puff.position = CGPoint(x: point.x + side * size * 0.6, y: point.y + size * 0.3)
            puff.zPosition = 6
            parent.addChild(puff)
            let drift: SKAction = calm ? .wait(forDuration: 0.25)
                : .group([.moveBy(x: side * size * 1.4, y: size * 0.5, duration: 0.3), .scale(to: 0.4, duration: 0.3)])
            puff.run(.sequence([.group([drift, .fadeOut(withDuration: 0.3)]), .removeFromParent()]))
        }
    }

    /// A crumbling platform: it trembles for `warning` seconds (darkens under
    /// Reduce Motion), then its art breaks into three pieces that fall away.
    /// `node` is removed after `warning + 0.1` s, when the scene drops it.
    static func crumble(_ node: SKNode, art: SKSpriteNode, warning: TimeInterval) {
        let tremble: SKAction = calm
            ? .run { art.color = .black; art.colorBlendFactor = 0.25 }
            : .repeat(.sequence([.moveBy(x: 1.5, y: 0, duration: 0.03), .moveBy(x: -1.5, y: 0, duration: 0.03)]),
                      count: max(1, Int(warning / 0.06)))
        node.run(.sequence([
            .group([tremble, .wait(forDuration: warning)]),
            .wait(forDuration: 0.1),
            .run { shatter(art, from: node) },
            .removeFromParent()
        ]))
    }

    private static func shatter(_ art: SKSpriteNode, from node: SKNode) {
        guard let parent = node.parent, let texture = art.texture else { return }
        let origin = parent.convert(art.position, from: node)
        let width = art.size.width
        for index in 0..<3 {
            let rect = CGRect(x: CGFloat(index) / 3, y: 0, width: 1.0 / 3, height: 1)
            let piece = SKSpriteNode(texture: SKTexture(rect: rect, in: texture),
                                     size: CGSize(width: width / 3, height: art.size.height))
            piece.anchorPoint = CGPoint(x: 0.5, y: art.anchorPoint.y)
            piece.position = CGPoint(x: origin.x - width / 3 + CGFloat(index) * width / 3, y: origin.y)
            piece.zPosition = node.zPosition
            parent.addChild(piece)
            let spin = CGFloat(index - 1) * 0.8
            let fall: SKAction = calm ? .wait(forDuration: 0.3)
                : .group([.moveBy(x: CGFloat(index - 1) * 14, y: -70, duration: 0.45),
                          .rotate(byAngle: -spin, duration: 0.45)])
            piece.run(.sequence([.group([fall, .fadeOut(withDuration: 0.45)]), .removeFromParent()]))
        }
    }

    /// The run is over: the hero pops back up from wherever it is in the
    /// hurt pose and tumbles off the bottom (under Reduce Motion it fades),
    /// the world jolts, then `done` runs to show the card.
    static func knockOut(_ player: SKSpriteNode, hurt: SKTexture, world: SKNode, scene: SKScene,
                         done: @escaping () -> Void) {
        player.removeAllActions()
        player.childNode(withName: "contactShadow")?.isHidden = true
        player.texture = hurt
        player.position.y = max(player.position.y, player.size.height * 0.2)
        player.zPosition = 45
        if calm {
            player.run(.sequence([.wait(forDuration: 0.5), .fadeOut(withDuration: 0.2), .run(done)]))
            return
        }
        let hop = SKAction.moveBy(x: 0, y: 90, duration: 0.28)
        hop.timingMode = .easeOut
        let drop = SKAction.moveTo(y: -player.size.height, duration: 0.45)
        drop.timingMode = .easeIn
        player.run(.sequence([.group([.sequence([hop, drop]), .rotate(byAngle: .pi, duration: 0.73)]), .run(done)]))
        jolt(world, scene: scene)
    }

    /// A short camera-free shake: the whole `node` jolts and settles. Under
    /// Reduce Motion a red edge flashes instead.
    static func jolt(_ node: SKNode, scene: SKScene, strength: CGFloat = 4) {
        if calm {
            let edge = SKShapeNode(rect: CGRect(origin: .zero, size: scene.size).insetBy(dx: 3, dy: 3))
            edge.strokeColor = UIColor(red: 0.95, green: 0.27, blue: 0.33, alpha: 0.9)
            edge.lineWidth = 6
            edge.zPosition = 60
            scene.addChild(edge)
            edge.run(.sequence([.fadeOut(withDuration: 0.35), .removeFromParent()]))
            return
        }
        let steps = [CGPoint(x: strength, y: -strength / 2), CGPoint(x: -strength, y: strength / 2),
                     CGPoint(x: strength / 2, y: 0), .zero]
        node.run(.sequence(steps.map { .move(to: $0, duration: 0.04) }), withKey: "jolt")
    }
}
