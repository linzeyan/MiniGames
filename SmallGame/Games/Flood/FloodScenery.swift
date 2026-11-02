import SpriteKit
import UIKit

/// The flood: one sheet of water across the whole screen whose surface sits
/// `level` cells over the board's bottom. Translucent, so the tiles it
/// covers still show, and the run ends when it reaches the kid at the top.
/// Below zero the surface is under the board, toward the bottom of the
/// screen — the water is still downstairs.
final class FloodWater: SKNode {
    private let boardRect: CGRect
    private let cell: CGFloat
    private let sceneSize: CGSize
    private let swell = SKNode()
    private let nextLine = SKShapeNode()

    init(size: CGSize, boardRect: CGRect, cell: CGFloat) {
        self.boardRect = boardRect
        self.cell = cell
        sceneSize = size
        super.init()
        zPosition = 20
        let body = SKSpriteNode(color: FloodStyle.waterColor, size: CGSize(width: size.width, height: size.height + 60))
        body.anchorPoint = CGPoint(x: 0, y: 1)
        body.alpha = 0.34
        swell.addChild(body)
        let surface = SKSpriteNode(color: UIColor(red: 0.75, green: 0.9, blue: 1, alpha: 1),
                                   size: CGSize(width: size.width, height: 4))
        surface.anchorPoint = CGPoint(x: 0, y: 1)
        surface.alpha = 0.7
        swell.addChild(surface)
        let bob = SKAction.moveBy(x: 0, y: 3, duration: 1.1)
        bob.timingMode = .easeInEaseOut
        swell.run(.repeatForever(.sequence([bob, bob.reversed()])))
        addChild(swell)
        // Where the next move's rise will bring the surface: a dashed line
        // across the board, red once that's the kid's feet.
        let line = CGMutablePath()
        line.move(to: CGPoint(x: boardRect.minX, y: 0))
        line.addLine(to: CGPoint(x: boardRect.maxX, y: 0))
        nextLine.path = line.copy(dashingWithPhase: 0, lengths: [6, 5])
        nextLine.lineWidth = 2
        addChild(nextLine)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func surfaceY(_ level: Double) -> CGFloat {
        min(sceneSize.height, max(-40, boardRect.minY + CGFloat(level) * cell))
    }

    func show(_ level: Double, duration: TimeInterval) {
        removeAction(forKey: "level")
        let move = SKAction.moveTo(y: surfaceY(level), duration: duration)
        move.timingMode = .easeInEaseOut
        run(move, withKey: "level")
    }

    /// The dashed line `rise` cells over `level`; hidden while it would sit
    /// below the board, and once the water is over the kid. Drawn no higher
    /// than the kid's feet: past them it ran up over the HUD, and "this move
    /// reaches the kid" is all a higher line could say.
    func preview(from level: Double, rise: Double) {
        let target = level + rise
        nextLine.position = CGPoint(x: 0, y: surfaceY(min(target, FloodRules.floodLine)) - surfaceY(level))
        nextLine.isHidden = target <= 0 || level >= FloodRules.floodLine
        nextLine.strokeColor = target >= FloodRules.floodLine ? FloodStyle.danger : UIColor(white: 1, alpha: 0.45)
    }
}

/// The building's cross-section beside the board: a ladder up the side with
/// a rung per cell of water, and the kid on the landing at its top — where
/// the water must not reach.
final class FloodLadder: SKNode {
    private let kid: SKSpriteNode
    private let rect: CGRect

    init(rect: CGRect, cell: CGFloat) {
        self.rect = rect
        kid = SKSpriteNode(texture: SKTexture(imageNamed: "flood_kid"), size: CGSize(width: 58, height: 58))
        super.init()
        zPosition = 3
        let wall = SKShapeNode(rect: rect.insetBy(dx: -2, dy: -5), cornerRadius: 8)
        wall.fillColor = UIColor(red: 0.07, green: 0.1, blue: 0.18, alpha: 0.62)
        wall.strokeColor = .clear
        addChild(wall)
        let wood = UIColor(red: 0.72, green: 0.5, blue: 0.3, alpha: 1)
        let rails = CGMutablePath()
        for x in [rect.minX + 7, rect.maxX - 7] {
            rails.move(to: CGPoint(x: x, y: rect.minY))
            rails.addLine(to: CGPoint(x: x, y: rect.maxY))
        }
        var y = rect.minY + cell / 2
        while y < rect.maxY {
            rails.move(to: CGPoint(x: rect.minX + 7, y: y))
            rails.addLine(to: CGPoint(x: rect.maxX - 7, y: y))
            y += cell
        }
        let ladder = SKShapeNode(path: rails)
        ladder.strokeColor = wood
        ladder.lineWidth = 4
        ladder.lineCap = .round
        addChild(ladder)
        let landing = SKShapeNode(rect: CGRect(x: rect.minX - 6, y: rect.maxY - 3, width: rect.width + 12, height: 7),
                                  cornerRadius: 3)
        landing.fillColor = UIColor(red: 0.55, green: 0.36, blue: 0.22, alpha: 1)
        landing.strokeColor = UIColor(red: 0.3, green: 0.18, blue: 0.1, alpha: 1)
        landing.lineWidth = 1.5
        addChild(landing)
        kid.anchorPoint = CGPoint(x: 0.5, y: 0)
        kid.zPosition = 2
        addChild(kid)
        reset()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func reset() {
        kid.removeAllActions()
        kid.alpha = 1
        kid.zRotation = 0
        kid.position = CGPoint(x: rect.midX, y: rect.maxY + 3)
    }

    /// Up a floor: a hop.
    func hop() {
        kid.run(.sequence([.moveBy(x: 0, y: 18, duration: 0.16), .moveBy(x: 0, y: -18, duration: 0.2)]))
    }

    /// Water two cells off: the kid fidgets until it falls back.
    func worry(_ isWorried: Bool) {
        guard isWorried != (kid.action(forKey: "worry") != nil) else { return }
        if isWorried {
            let shake = SKAction.sequence([.rotate(toAngle: 0.08, duration: 0.08),
                                           .rotate(toAngle: -0.08, duration: 0.16),
                                           .rotate(toAngle: 0, duration: 0.08), .wait(forDuration: 0.5)])
            kid.run(.repeatForever(shake), withKey: "worry")
        } else {
            kid.removeAction(forKey: "worry")
            kid.zRotation = 0
        }
    }

    /// The water got there.
    func drown() {
        kid.removeAction(forKey: "worry")
        kid.run(.sequence([.moveBy(x: 0, y: 10, duration: 0.15), .group([.moveBy(x: 0, y: -24, duration: 0.6),
                                                                          .fadeAlpha(to: 0.45, duration: 0.6)])]))
    }
}
