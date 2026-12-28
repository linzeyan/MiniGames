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
    private let calm = UIAccessibility.isReduceMotionEnabled
    private var level = -Double.infinity

    init(size: CGSize, boardRect: CGRect, cell: CGFloat) {
        self.boardRect = boardRect
        self.cell = cell
        sceneSize = size
        super.init()
        zPosition = 20
        let depth = size.height + 60
        let body = SKSpriteNode(texture: FloodStyle.waterBody, size: CGSize(width: size.width, height: depth))
        body.anchorPoint = CGPoint(x: 0, y: 1)
        swell.addChild(body)
        addCaustics(width: size.width)
        addWaves(width: size.width)
        addDebris(width: size.width)
        if !calm {
            let bob = SKAction.moveBy(x: 0, y: 3, duration: 1.1)
            bob.timingMode = .easeInEaseOut
            swell.run(.repeatForever(.sequence([bob, bob.reversed()])))
        }
        addChild(swell)
        // Where the next move's rise will bring the surface: a dashed line
        // across the board, red once that's the kid's feet.
        let line = CGMutablePath()
        line.move(to: CGPoint(x: boardRect.minX, y: 0))
        line.addLine(to: CGPoint(x: boardRect.maxX, y: 0))
        nextLine.path = line.copy(dashingWithPhase: 0, lengths: [8, 6])
        nextLine.lineWidth = 3
        addChild(nextLine)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func addCaustics(width: CGFloat) {
        let caustics = SKNode()
        caustics.alpha = 0.5
        for index in 0..<2 {
            let sheet = SKSpriteNode(texture: FloodStyle.caustics, size: CGSize(width: 256, height: 256))
            sheet.anchorPoint = CGPoint(x: 0, y: 1)
            sheet.blendMode = .add
            sheet.position = CGPoint(x: CGFloat(index) * 256, y: -10)
            caustics.addChild(sheet)
            let more = sheet.copy() as? SKSpriteNode ?? sheet
            more.position.y -= 256
            caustics.addChild(more)
        }
        let causticCrop = SKCropNode()
        let mask = SKSpriteNode(color: .white, size: CGSize(width: width, height: 512))
        mask.anchorPoint = CGPoint(x: 0, y: 1)
        causticCrop.maskNode = mask
        causticCrop.addChild(caustics)
        swell.addChild(causticCrop)
        if !calm {
            caustics.run(.repeatForever(.sequence([.moveBy(x: -256, y: 0, duration: 14),
                                                   .moveBy(x: 256, y: 0, duration: 0)])))
        }
    }

    private func addWaves(width: CGFloat) {
        let span = (ceil(width / FloodStyle.waveLength) + 2) * FloodStyle.waveLength
        for (front, speed, rise) in [(false, 1.0, 5.0), (true, -1.0, 0.0)] {
            let wave = SKSpriteNode(texture: FloodStyle.wave(front: front, width: span))
            wave.anchorPoint = CGPoint(x: 0, y: 1 - FloodStyle.waveCrest / FloodStyle.waveHeight)
            wave.size = CGSize(width: span, height: FloodStyle.waveHeight)
            wave.position = CGPoint(x: -FloodStyle.waveLength, y: rise)
            wave.zPosition = front ? 1 : 0
            swell.addChild(wave)
            guard !calm else { continue }
            let travel = speed * FloodStyle.waveLength
            let slide = SKAction.moveBy(x: travel, y: 0, duration: front ? 2.6 : 3.8)
            wave.run(.repeatForever(.sequence([slide, .moveBy(x: -travel, y: 0, duration: 0)])))
        }
    }

    private func addDebris(width: CGFloat) {
        for (name, x, tilt) in [("flood_slipper", 22.0, 0.3), ("flood_umbrella", width - 24, -0.4)] {
            let debris = SKSpriteNode(texture: SKTexture(imageNamed: name), size: CGSize(width: 30, height: 30))
            debris.position = CGPoint(x: x, y: 4)
            debris.zRotation = tilt
            debris.zPosition = 2
            swell.addChild(debris)
            guard !calm else { continue }
            let bob = SKAction.group([.moveBy(x: 0, y: 4, duration: 0.9), .rotate(byAngle: -0.16, duration: 0.9)])
            bob.timingMode = .easeInEaseOut
            debris.run(.repeatForever(.sequence([bob, bob.reversed()])))
        }
    }

    func surfaceY(_ level: Double) -> CGFloat {
        min(sceneSize.height, max(-40, boardRect.minY + CGFloat(level) * cell))
    }

    func show(_ level: Double, duration: TimeInterval) {
        removeAction(forKey: "level")
        let move = SKAction.moveTo(y: surfaceY(level), duration: duration)
        move.timingMode = .easeInEaseOut
        let rising = level > self.level && duration > 0
        self.level = level
        run(move, withKey: "level")
        guard rising, !calm, surfaceY(level) > 0, surfaceY(level) < sceneSize.height else { return }
        run(.sequence([.wait(forDuration: duration * 0.6), .run { [weak self] in self?.splash() }]))
    }

    /// A rise lands: rings spread on the surface and drops jump off it.
    private func splash() {
        for x in [boardRect.minX + boardRect.width * 0.25, boardRect.midX + boardRect.width * 0.22] {
            let ring = SKShapeNode(ellipseOf: CGSize(width: 30, height: 8))
            ring.strokeColor = UIColor(white: 1, alpha: 0.85)
            ring.lineWidth = 2
            ring.position = CGPoint(x: x, y: 0)
            ring.zPosition = 3
            addChild(ring)
            ring.run(.sequence([.group([.scale(to: 3, duration: 0.6), .fadeOut(withDuration: 0.6)]),
                                .removeFromParent()]))
            for index in 0..<5 {
                let drop = SKShapeNode(circleOfRadius: 3)
                drop.fillColor = UIColor(red: 0.75, green: 0.9, blue: 1, alpha: 1)
                drop.strokeColor = FloodStyle.deep
                drop.lineWidth = 1
                drop.position = CGPoint(x: x, y: 2)
                drop.zPosition = 3
                addChild(drop)
                let dx = CGFloat(index - 2) * 9
                let up = SKAction.moveBy(x: dx, y: CGFloat.random(in: 14...26), duration: 0.2)
                up.timingMode = .easeOut
                let down = SKAction.moveBy(x: dx * 0.5, y: -24, duration: 0.25)
                down.timingMode = .easeIn
                drop.run(.sequence([up, .group([down, .fadeOut(withDuration: 0.25)]), .removeFromParent()]))
            }
        }
    }

    /// The dashed line `rise` cells over `level`; hidden while it would sit
    /// below the board, and once the water is over the kid. Drawn no higher
    /// than the kid's feet: past them it ran up over the HUD, and "this move
    /// reaches the kid" is all a higher line could say.
    func preview(from level: Double, rise: Double) {
        let target = level + rise
        nextLine.position = CGPoint(x: 0, y: surfaceY(min(target, FloodRules.floodLine)) - surfaceY(level))
        nextLine.isHidden = target <= 0 || level >= FloodRules.floodLine
        nextLine.strokeColor = target >= FloodRules.floodLine ? FloodStyle.danger : UIColor(white: 1, alpha: 0.7)
    }
}

/// The building's cross-section beside the board: a ladder up the side with
/// a rung per cell of water, and the kid on the landing at its top — where
/// the water must not reach.
final class FloodLadder: SKNode {
    private let kid: SKSpriteNode
    private let rect: CGRect
    private static let standing = SKTexture(imageNamed: "flood_kid")
    private static let floating = SKTexture(imageNamed: "flood_kid_float")

    init(rect: CGRect, cell: CGFloat) {
        self.rect = rect
        kid = SKSpriteNode(texture: Self.standing, size: CGSize(width: 58, height: 58))
        super.init()
        zPosition = 3
        let wall = SKShapeNode(rect: rect.insetBy(dx: -2, dy: -5), cornerRadius: 8)
        wall.fillColor = UIColor(red: 0.07, green: 0.1, blue: 0.18, alpha: 0.62)
        wall.strokeColor = .clear
        addChild(wall)
        let segment = SKTexture(imageNamed: "flood_ladder")
        let aspect = segment.size().height / max(1, segment.size().width)
        let width = rect.width - 2
        let height = width * aspect
        var y = rect.minY
        while y < rect.maxY {
            let piece = SKSpriteNode(texture: segment, size: CGSize(width: width, height: height))
            piece.anchorPoint = CGPoint(x: 0.5, y: 0)
            piece.position = CGPoint(x: rect.midX, y: y)
            addChild(piece)
            y += height
        }
        let crop = SKCropNode()
        let mask = SKSpriteNode(color: .white, size: CGSize(width: rect.width + 20, height: rect.height))
        mask.anchorPoint = CGPoint(x: 0.5, y: 0)
        mask.position = CGPoint(x: rect.midX, y: rect.minY)
        crop.maskNode = mask
        for piece in children where piece is SKSpriteNode {
            piece.removeFromParent()
            crop.addChild(piece)
        }
        addChild(crop)
        let landing = SKSpriteNode(texture: SKTexture(imageNamed: "flood_landing"),
                                   size: CGSize(width: rect.width + 20, height: 16))
        landing.anchorPoint = CGPoint(x: 0.5, y: 1)
        landing.position = CGPoint(x: rect.midX, y: rect.maxY + 6)
        landing.zPosition = 1
        addChild(landing)
        kid.anchorPoint = CGPoint(x: 0.5, y: 0)
        kid.zPosition = 2
        kid.addContactShadow(width: 34, below: 0, alpha: 0.32).position.y = 2
        addChild(kid)
        reset()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func reset() {
        kid.removeAllActions()
        kid.texture = Self.standing
        kid.alpha = 1
        kid.zRotation = 0
        kid.childNode(withName: "contactShadow")?.isHidden = false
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

    /// The water got there: the kid is swept up in a swim ring, bobbing
    /// on the flood over the board.
    func drown() {
        kid.removeAction(forKey: "worry")
        kid.zRotation = 0
        kid.childNode(withName: "contactShadow")?.isHidden = true
        let lift = SKAction.moveBy(x: 46, y: 64, duration: 0.7)
        lift.timingMode = .easeOut
        kid.run(.sequence([.moveBy(x: 0, y: 10, duration: 0.15),
                           .run { [weak self] in
                               self?.kid.texture = Self.floating
                               self?.kid.zPosition = 30
                           },
                           lift]))
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let bob = SKAction.group([.moveBy(x: 0, y: 5, duration: 0.6), .rotate(byAngle: 0.1, duration: 0.6)])
        bob.timingMode = .easeInEaseOut
        kid.run(.sequence([.wait(forDuration: 1), .repeatForever(.sequence([bob, bob.reversed()]))]))
    }
}
