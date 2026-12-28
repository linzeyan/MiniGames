import SpriteKit
import UIKit

/// One tile on the board: its kind's colored square, the thing on it (or the
/// special it became), and the mark stuck on its corner. The node's own
/// scale is for popping in and out; `content` carries the landing squash.
final class FloodTileNode: SKNode {
    private(set) var tile: FloodRules.Tile
    private let side: CGFloat
    private let content = SKNode()

    init(_ tile: FloodRules.Tile, side: CGFloat) {
        self.tile = tile
        self.side = side
        super.init()
        addChild(content)
        show(tile)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ tile: FloodRules.Tile) {
        self.tile = tile
        content.removeAllChildren()
        content.addChild(SKSpriteNode(texture: FloodStyle.base(for: tile), size: CGSize(width: side, height: side)))
        let icon = SKSpriteNode(texture: FloodStyle.icon(for: tile))
        let iconSide = side * (tile.special == nil ? 0.78 : 0.86)
        icon.size = CGSize(width: iconSide, height: iconSide)
        if case .flashlight(.column)? = tile.special {
            icon.zRotation = .pi / 2
        }
        content.addChild(icon)
        if let mark = tile.mark {
            let badge = FloodStyle.badge(mark, side: side * 0.56)
            badge.position = CGPoint(x: side * 0.27, y: side * 0.27)
            badge.zPosition = 3
            content.addChild(badge)
            if !UIAccessibility.isReduceMotionEnabled {
                let pulse = SKAction.sequence([.scale(to: 1.1, duration: 0.5), .scale(to: 1, duration: 0.5),
                                               .wait(forDuration: 0.8)])
                pulse.timingMode = .easeInEaseOut
                badge.run(.repeatForever(pulse))
            }
        }
    }

    /// Lands from a fall: a quick squash and spring back.
    func squash() {
        content.run(.sequence([.scaleX(to: 1.12, y: 0.86, duration: 0.05),
                               .scaleX(to: 0.97, y: 1.04, duration: 0.06),
                               .scale(to: 1, duration: 0.05)]))
    }

    /// Shrinks away and leaves the board.
    func vanish(after delay: TimeInterval, duration: TimeInterval) {
        run(.sequence([.wait(forDuration: delay), .run { [weak self] in self?.burst() },
                       .group([.scale(to: 0.1, duration: duration), .fadeOut(withDuration: duration)]),
                       .removeFromParent()]))
    }

    /// A clear: a white flash and shards of the tile's color flying out.
    private func burst() {
        guard let parent else { return }
        let flash = SKSpriteNode(texture: FloodStyle.flash, size: CGSize(width: side * 1.3, height: side * 1.3))
        flash.position = position
        flash.zPosition = zPosition + 5
        flash.blendMode = .add
        parent.addChild(flash)
        flash.run(.sequence([.group([.scale(to: 1.4, duration: 0.22), .fadeOut(withDuration: 0.22)]),
                             .removeFromParent()]))
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let color = FloodStyle.color(of: tile)
        for index in 0..<7 {
            let piece = SKShapeNode(rectOf: CGSize(width: side * 0.16, height: side * 0.16), cornerRadius: 2)
            piece.fillColor = index.isMultiple(of: 3) ? .white : color
            piece.strokeColor = Chrome.ink
            piece.lineWidth = 1.5
            piece.position = position
            piece.zPosition = zPosition + 6
            parent.addChild(piece)
            let angle = CGFloat(index) / 7 * .pi * 2 + CGFloat.random(in: -0.3...0.3)
            let reach = side * CGFloat.random(in: 0.55...0.9)
            let fly = SKAction.moveBy(x: cos(angle) * reach, y: sin(angle) * reach, duration: 0.32)
            fly.timingMode = .easeOut
            piece.run(.sequence([.group([fly, .rotate(byAngle: 3, duration: 0.32),
                                         .sequence([.wait(forDuration: 0.16), .fadeOut(withDuration: 0.16)]),
                                         .scale(to: 0.5, duration: 0.32)]), .removeFromParent()]))
        }
    }

    /// Arrives with a little overshoot: a special just made, or a shuffle.
    func popIn(after delay: TimeInterval = 0) {
        setScale(0.2)
        run(.sequence([.wait(forDuration: delay), .scale(to: 1.16, duration: 0.1), .scale(to: 1, duration: 0.07)]))
    }
}

/// Floor, stairs toward the next floor, and the water level: three plates
/// top-left, clear of the pause button and below the Dynamic Island.
final class FloodHUD: SKNode {
    private let floorLabel = ChromeLabel()
    private let stairsLabel = ChromeLabel()
    private let waterLabel = ChromeLabel()
    private var waterPlate = SKSpriteNode()
    private var waterSize = CGSize.zero
    private(set) var stairsSpot = CGPoint.zero
    private static let font = Chrome.numberFont(size: 20)

    init(size: CGSize) {
        super.init()
        let top = size.height - 64
        let widths: [CGFloat] = [96, 100, 116]
        let captions = [String(localized: "flood.floor"), String(localized: "flood.stairs"),
                        String(localized: "flood.water")]
        let icons: [SKNode] = [Chrome.iconNode(.layers, size: 22),
                               SKSpriteNode(texture: FloodStyle.stairs, size: CGSize(width: 30, height: 30)),
                               SKSpriteNode(texture: FloodStyle.drop, size: CGSize(width: 26, height: 26))]
        var x: CGFloat = 12
        for (index, label) in [floorLabel, stairsLabel, waterLabel].enumerated() {
            let width = widths[index]
            let center = CGPoint(x: x + width / 2, y: top - 38)
            let plate = Chrome.plateNode(size: CGSize(width: width, height: 44), fill: FloodStyle.plate)
            plate.position = center
            plate.zPosition = 10
            addChild(plate)
            if index == 2 {
                waterPlate = plate
                waterSize = CGSize(width: width, height: 44)
            }
            let caption = Chrome.label(captions[index], font: Chrome.numberFont(size: 12))
            caption.position = CGPoint(x: center.x, y: top - 8)
            caption.zPosition = 11
            addChild(caption)
            let icon = icons[index]
            icon.position = CGPoint(x: x + 22, y: center.y)
            icon.zPosition = 11
            addChild(icon)
            label.horizontalAlignmentMode = .center
            label.verticalAlignmentMode = .center
            label.position = CGPoint(x: x + 36 + (width - 44) / 2, y: center.y)
            label.zPosition = 11
            addChild(label)
            if index == 1 { stairsSpot = label.position }
            x += width + 8
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Below zero the water is still downstairs: no number to worry about.
    func show(floor: Int, stairs: Int, needed: Int, water: Double) {
        floorLabel.attributedText = Chrome.text("\(floor)F", font: Self.font)
        stairsLabel.attributedText = Chrome.text("\(min(stairs, needed))/\(needed)", font: Self.font)
        let danger = water >= FloodRules.floodLine - 2
        let text = water < 0 ? String(localized: "flood.downstairs")
            : String(format: "%.1f/%.0f", water, FloodRules.floodLine)
        waterLabel.attributedText = Chrome.text(text, font: water < 0 ? Chrome.numberFont(size: 17) : Self.font)
        let fill = danger ? FloodStyle.alarm : FloodStyle.plate
        if waterPlate.userData?["danger"] as? Bool != danger {
            waterPlate.texture = Chrome.plate(size: waterSize, fill: fill)
            waterPlate.userData = ["danger": danger]
        }
    }

    /// The floor number jumps when the kid gets there.
    func cheerFloor() {
        floorLabel.run(.sequence([.scale(to: 1.3, duration: 0.12), .scale(to: 1, duration: 0.18)]))
    }

    func cheerStairs() {
        stairsLabel.run(.sequence([.scale(to: 1.25, duration: 0.08), .scale(to: 1, duration: 0.12)]))
    }
}
