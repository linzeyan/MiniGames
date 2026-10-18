import SpriteKit
import UIKit

/// One sweet on the board. The node's own scale is for popping in and out;
/// `content` carries the landing squash, so the two never fight.
final class SweetNode: SKNode {
    private(set) var sweet: SweetsRules.Sweet
    private let side: CGFloat
    private let content = SKNode()

    init(_ sweet: SweetsRules.Sweet, side: CGFloat) {
        self.sweet = sweet
        self.side = side
        super.init()
        addChild(content)
        show(sweet)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Redraws as `sweet`. A stripe is white bands clipped to the sweet's
    /// own outline; a wrapped sweet sits on cellophane whose twisted ends
    /// stick out either side.
    func show(_ sweet: SweetsRules.Sweet) {
        self.sweet = sweet
        content.removeAllChildren()
        let fill = side * SweetsStyle.fill(for: sweet)
        let size = CGSize(width: fill, height: fill)
        let texture = SweetsStyle.texture(for: sweet)
        switch sweet {
        case .plain, .bomb:
            content.addChild(SKSpriteNode(texture: texture, size: size))
        case .striped(_, let axis):
            content.addChild(SKSpriteNode(texture: texture, size: size))
            let crop = SKCropNode()
            crop.maskNode = SKSpriteNode(texture: texture, size: size)
            let bands = SKSpriteNode(texture: SweetsStyle.stripes, size: size)
            bands.zRotation = axis == .row ? 0 : .pi / 2
            crop.addChild(bands)
            content.addChild(crop)
        case .wrapped:
            let wrap = SKSpriteNode(texture: SweetsStyle.wrap, size: CGSize(width: side * 1.18, height: side * 1.18))
            content.addChild(wrap)
            content.addChild(SKSpriteNode(texture: texture, size: CGSize(width: fill * 0.78, height: fill * 0.78)))
            let shine = SKSpriteNode(texture: SweetsStyle.wrap, size: wrap.size)
            shine.alpha = 0.3
            content.addChild(shine)
        }
    }

    /// Lands from a fall: a quick squash and spring back.
    func squash() {
        content.run(.sequence([.scaleX(to: 1.14, y: 0.84, duration: 0.05),
                               .scaleX(to: 0.96, y: 1.05, duration: 0.06),
                               .scale(to: 1, duration: 0.05)]))
    }

    /// Shrinks away and leaves the board.
    func vanish(after delay: TimeInterval, duration: TimeInterval) {
        run(.sequence([.wait(forDuration: delay),
                       .group([.scale(to: 0.1, duration: duration), .fadeOut(withDuration: duration)]),
                       .removeFromParent()]))
    }

    /// Arrives with a little overshoot: a special just made, or a shuffle.
    func popIn(after delay: TimeInterval = 0) {
        setScale(0.2)
        run(.sequence([.wait(forDuration: delay), .scale(to: 1.18, duration: 0.1), .scale(to: 1, duration: 0.07)]))
    }
}

/// Moves left, score, and the next score goal, top-left clear of the pause
/// button and below the Dynamic Island.
final class SweetsHUD: SKNode {
    private let movesLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let scoreLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let goalLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let bar: SKSpriteNode
    private let barWidth: CGFloat

    init(size: CGSize) {
        let top = size.height - 64
        let movesWidth: CGFloat = 72
        let scoreX: CGFloat = 12 + movesWidth + 8
        // Stops short of the pause button's corner.
        let scoreWidth = size.width - 88 - scoreX
        barWidth = scoreWidth - 28
        bar = SKSpriteNode(color: SweetsStyle.goalColor, size: CGSize(width: barWidth, height: 8))
        super.init()
        addChild(SweetsStyle.pill(CGRect(x: 12, y: top - 60, width: movesWidth, height: 60), cornerRadius: 18))
        addChild(SweetsStyle.pill(CGRect(x: scoreX, y: top - 60, width: scoreWidth, height: 60), cornerRadius: 18))
        let caption = Self.label(String(localized: "sweets.moves"), size: 12, color: UIColor(white: 1, alpha: 0.75))
        caption.position = CGPoint(x: 12 + movesWidth / 2, y: top - 16)
        movesLabel.position = CGPoint(x: 12 + movesWidth / 2, y: top - 40)
        scoreLabel.position = CGPoint(x: scoreX + 14, y: top - 20)
        scoreLabel.horizontalAlignmentMode = .left
        goalLabel.position = CGPoint(x: scoreX + scoreWidth - 14, y: top - 20)
        goalLabel.horizontalAlignmentMode = .right
        for (label, fontSize) in [(movesLabel, CGFloat(24)), (scoreLabel, 20), (goalLabel, 12)] {
            label.fontSize = fontSize
            label.fontColor = label === goalLabel ? UIColor(white: 1, alpha: 0.75) : .white
            label.verticalAlignmentMode = .center
            label.zPosition = 11
        }
        [caption, movesLabel, scoreLabel, goalLabel].forEach(addChild)
        let track = SKShapeNode(rect: CGRect(x: scoreX + 14, y: top - 47, width: barWidth, height: 8), cornerRadius: 4)
        track.fillColor = UIColor(white: 1, alpha: 0.18)
        track.strokeColor = .clear
        track.zPosition = 11
        addChild(track)
        bar.anchorPoint = CGPoint(x: 0, y: 0.5)
        bar.position = CGPoint(x: scoreX + 14, y: top - 43)
        bar.zPosition = 12
        addChild(bar)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// `progress` runs 0…1 from the last goal to the next.
    func show(score: Int, moves: Int, goal: Int, progress: CGFloat) {
        // Grouped like the goal beside it and the results card: 5,540.
        scoreLabel.text = score.formatted()
        movesLabel.text = "\(moves)"
        movesLabel.fontColor = moves <= 3 ? UIColor(red: 1, green: 0.55, blue: 0.5, alpha: 1) : .white
        goalLabel.text = String(localized: "sweets.goal \(goal)")
        bar.xScale = max(0.02, min(1, progress))
    }

    private static func label(_ text: String, size: CGFloat, color: UIColor) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = text
        label.fontSize = size
        label.fontColor = color
        label.verticalAlignmentMode = .center
        label.zPosition = 11
        return label
    }
}

/// Textures and effect nodes for the candy-shop match-3.
enum SweetsStyle {
    private static let kinds = ["sweet_red", "sweet_orange", "sweet_yellow", "sweet_blue", "sweet_purple",
                                "sweet_pink"].map { SKTexture(imageNamed: $0) }
    private static let bomb = SKTexture(imageNamed: "sweet_bomb")
    static let wrap = SKTexture(imageNamed: "sweet_wrap")
    static let goalColor = UIColor(red: 1, green: 0.62, blue: 0.75, alpha: 1)

    static func texture(for sweet: SweetsRules.Sweet) -> SKTexture {
        sweet.kind.map { kinds[$0] } ?? bomb
    }

    /// Share of the sweet's square to draw it at. The caramel block fills
    /// its whole square, and full size it outweighed every round or narrow
    /// sweet on the board.
    static func fill(for sweet: SweetsRules.Sweet) -> CGFloat {
        sweet.kind == 2 ? 0.86 : 1
    }

    /// Three white bands with a soft dark edge, so they read on the pale
    /// caramel as well as the dark grape.
    static let stripes = render(CGSize(width: 64, height: 64)) { context in
        for center in [18.0, 32.0, 46.0] {
            let band = CGRect(x: -4, y: center - 4, width: 72, height: 8)
            context.setFillColor(UIColor(white: 0, alpha: 0.3).cgColor)
            context.fill(band.insetBy(dx: 0, dy: -1.5))
            context.setFillColor(UIColor(white: 1, alpha: 0.95).cgColor)
            context.fill(band)
        }
    }

    private static let glow = render(CGSize(width: 64, height: 64)) { context in
        let colors = [UIColor.white, UIColor(red: 1, green: 0.85, blue: 0.95, alpha: 0.8),
                      UIColor(red: 1, green: 0.6, blue: 0.8, alpha: 0)].map(\.cgColor)
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray,
                                        locations: [0, 0.4, 1]) else { return }
        let center = CGPoint(x: 32, y: 32)
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                   endCenter: center, endRadius: 32, options: [])
    }

    /// A stripe's sweep: a bright bar across `rect` that flares and thins out.
    static func beam(_ rect: CGRect, vertical: Bool) -> SKNode {
        let node = SKSpriteNode(color: .white, size: rect.size)
        node.position = CGPoint(x: rect.midX, y: rect.midY)
        node.zPosition = 30
        node.alpha = 0.9
        node.setScale(1)
        let thin = vertical ? SKAction.scaleX(to: 0.1, duration: 0.25) : SKAction.scaleY(to: 0.1, duration: 0.25)
        node.run(.sequence([.group([thin, .fadeOut(withDuration: 0.25)]), .removeFromParent()]))
        return node
    }

    /// A wrapped sweet's blast: a glow swelling over `side` points.
    static func burst(at point: CGPoint, side: CGFloat) -> SKNode {
        let node = SKSpriteNode(texture: glow, size: CGSize(width: side, height: side))
        node.position = point
        node.zPosition = 30
        node.setScale(0.3)
        node.run(.sequence([.group([.scale(to: 1.2, duration: 0.25), .fadeOut(withDuration: 0.3)]),
                            .removeFromParent()]))
        return node
    }

    /// A color bomb reaching for every sweet it takes.
    static func rays(from origin: CGPoint, to targets: [CGPoint]) -> SKNode {
        let path = CGMutablePath()
        for target in targets {
            path.move(to: origin)
            path.addLine(to: target)
        }
        let node = SKShapeNode(path: path)
        node.strokeColor = UIColor(red: 1, green: 0.95, blue: 0.75, alpha: 1)
        node.lineWidth = 3
        node.glowWidth = 3
        node.zPosition = 29
        node.run(.sequence([.wait(forDuration: 0.12), .fadeOut(withDuration: 0.2), .removeFromParent()]))
        return node
    }

    static func flash(_ rect: CGRect) -> SKNode {
        let node = SKSpriteNode(color: .white, size: rect.size)
        node.position = CGPoint(x: rect.midX, y: rect.midY)
        node.zPosition = 30
        node.alpha = 0.85
        node.run(.sequence([.fadeOut(withDuration: 0.4), .removeFromParent()]))
        return node
    }

    /// The counter-top tray under the sweets: a dark wooden panel with a
    /// faint checker so empty cells and columns read mid-cascade.
    static func board(_ rect: CGRect, cell: CGFloat) -> SKNode {
        let panel = SKShapeNode(rect: rect.insetBy(dx: -6, dy: -6), cornerRadius: 14)
        panel.fillColor = UIColor(red: 0.24, green: 0.12, blue: 0.09, alpha: 0.62)
        panel.strokeColor = UIColor(red: 1, green: 0.88, blue: 0.72, alpha: 0.55)
        panel.lineWidth = 2
        panel.zPosition = 1
        let columns = Int((rect.width / cell).rounded())
        let rows = Int((rect.height / cell).rounded())
        let light = UIColor(white: 1, alpha: 0.07)
        for row in 0..<rows {
            for column in 0..<columns where (row + column) % 2 == 0 {
                let square = SKSpriteNode(color: light, size: CGSize(width: cell, height: cell))
                square.position = CGPoint(x: rect.minX + (CGFloat(column) + 0.5) * cell,
                                          y: rect.minY + (CGFloat(row) + 0.5) * cell)
                panel.addChild(square)
            }
        }
        return panel
    }

    static func pill(_ rect: CGRect, cornerRadius: CGFloat? = nil) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: cornerRadius ?? rect.height / 2)
        pill.fillColor = UIColor(red: 0.2, green: 0.1, blue: 0.08, alpha: 0.55)
        pill.strokeColor = .clear
        pill.zPosition = 10
        return pill
    }

    /// "+120" rising off the sweets that earned it.
    static func floatingText(_ text: String, at position: CGPoint) -> SKNode {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = text
        label.fontSize = 18
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        let shadow = label.copy() as? SKLabelNode ?? SKLabelNode()
        shadow.fontColor = UIColor(red: 0.45, green: 0.12, blue: 0.25, alpha: 0.8)
        shadow.position = CGPoint(x: 1.5, y: -1.5)
        shadow.zPosition = -1
        label.addChild(shadow)
        label.position = position
        label.zPosition = 35
        label.run(.sequence([.group([.moveBy(x: 0, y: 34, duration: 0.8),
                                     .sequence([.wait(forDuration: 0.4), .fadeOut(withDuration: 0.4)])]),
                             .removeFromParent()]))
        return label
    }

    /// Centered announcement on a pill: cascade cheers, bonus moves, shuffle.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval,
                       color: UIColor = .white, fontSize: CGFloat = 20) -> SKNode {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = text
        label.fontSize = fontSize
        label.fontColor = color
        label.verticalAlignmentMode = .center
        let width = label.frame.width + 36
        let banner = pill(CGRect(x: -width / 2, y: -22, width: width, height: 44))
        banner.addChild(label)
        label.zPosition = 1
        banner.position = position
        banner.zPosition = 40
        banner.setScale(0.6)
        banner.run(.sequence([.scale(to: 1.08, duration: 0.12), .scale(to: 1, duration: 0.08),
                              .wait(forDuration: duration), .fadeOut(withDuration: 0.3), .removeFromParent()]))
        return banner
    }

    private static func render(_ size: CGSize, draw: (CGContext) -> Void) -> SKTexture {
        SKTexture(image: UIGraphicsImageRenderer(size: size).image { draw($0.cgContext) })
    }
}
