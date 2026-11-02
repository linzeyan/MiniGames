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
            let badge = FloodStyle.badge(mark, side: side * 0.46)
            badge.position = CGPoint(x: side * 0.3, y: side * 0.3)
            content.addChild(badge)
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
        run(.sequence([.wait(forDuration: delay),
                       .group([.scale(to: 0.1, duration: duration), .fadeOut(withDuration: duration)]),
                       .removeFromParent()]))
    }

    /// Arrives with a little overshoot: a special just made, or a shuffle.
    func popIn(after delay: TimeInterval = 0) {
        setScale(0.2)
        run(.sequence([.wait(forDuration: delay), .scale(to: 1.16, duration: 0.1), .scale(to: 1, duration: 0.07)]))
    }
}

/// Floor, stairs toward the next floor, and the water level: three pills
/// top-left, clear of the pause button and below the Dynamic Island.
final class FloodHUD: SKNode {
    private let floorLabel = SKLabelNode(fontNamed: FloodStyle.font)
    private let stairsLabel = SKLabelNode(fontNamed: FloodStyle.font)
    private let waterLabel = SKLabelNode(fontNamed: FloodStyle.font)
    private(set) var stairsSpot = CGPoint.zero

    init(size: CGSize) {
        super.init()
        let top = size.height - 64
        let widths: [CGFloat] = [76, 96, 104]
        let captions = [String(localized: "flood.floor"), String(localized: "flood.stairs"),
                        String(localized: "flood.water")]
        var x: CGFloat = 12
        for (index, (width, label)) in zip(widths, [floorLabel, stairsLabel, waterLabel]).enumerated() {
            addChild(FloodStyle.pill(CGRect(x: x, y: top - 56, width: width, height: 56), cornerRadius: 18))
            let caption = Self.label(captions[index], size: 12, color: UIColor(white: 1, alpha: 0.72))
            caption.position = CGPoint(x: x + width / 2, y: top - 15)
            addChild(caption)
            label.fontSize = index == 0 ? 24 : 20
            label.fontColor = .white
            label.verticalAlignmentMode = .center
            label.position = CGPoint(x: x + width / 2, y: top - 37)
            label.zPosition = 11
            addChild(label)
            if index == 1 {
                stairsSpot = label.position
            }
            x += width + 8
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Below zero the water is still downstairs: no number to worry about.
    func show(floor: Int, stairs: Int, needed: Int, water: Double) {
        floorLabel.text = "\(floor)F"
        stairsLabel.text = "\(min(stairs, needed)) / \(needed)"
        waterLabel.text = water < 0 ? String(localized: "flood.downstairs")
            : String(format: "%.1f / %.0f", water, FloodRules.floodLine)
        waterLabel.fontColor = water >= FloodRules.floodLine - 2 ? FloodStyle.danger : .white
    }

    /// The floor number jumps when the kid gets there.
    func cheerFloor() {
        floorLabel.run(.sequence([.scale(to: 1.35, duration: 0.12), .scale(to: 1, duration: 0.18)]))
    }

    func cheerStairs() {
        stairsLabel.run(.sequence([.scale(to: 1.25, duration: 0.08), .scale(to: 1, duration: 0.12)]))
    }

    private static func label(_ text: String, size: CGFloat, color: UIColor) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: FloodStyle.font)
        label.text = text
        label.fontSize = size
        label.fontColor = color
        label.verticalAlignmentMode = .center
        label.zPosition = 11
        return label
    }
}

/// Textures and effect nodes for the typhoon-night match-3.
enum FloodStyle {
    static let font = "AvenirNext-Bold"
    static let danger = UIColor(red: 1, green: 0.5, blue: 0.45, alpha: 1)
    static let waterColor = UIColor(red: 0.2, green: 0.5, blue: 0.85, alpha: 1)

    /// Slipper blue, umbrella red, candle yellow, noodle-cup purple, radio
    /// green: five hues far apart, so the kinds read before the icons do.
    private static let colors: [UIColor] = [
        UIColor(red: 0.3, green: 0.56, blue: 0.93, alpha: 1),
        UIColor(red: 0.9, green: 0.33, blue: 0.35, alpha: 1),
        UIColor(red: 0.97, green: 0.77, blue: 0.24, alpha: 1),
        UIColor(red: 0.63, green: 0.43, blue: 0.87, alpha: 1),
        UIColor(red: 0.33, green: 0.71, blue: 0.46, alpha: 1)
    ]
    private static let pumpColor = UIColor(red: 0.13, green: 0.21, blue: 0.38, alpha: 1)
    private static let bases = colors.map { square($0, ring: false) }
    private static let specialBases = colors.map { square($0, ring: true) }
    private static let pumpBase = square(pumpColor, ring: true)
    private static let icons = ["flood_slipper", "flood_umbrella", "flood_candle", "flood_noodles", "flood_radio"]
        .map { SKTexture(imageNamed: $0) }
    private static let flashlight = SKTexture(imageNamed: "flood_flashlight")
    private static let sandbag = SKTexture(imageNamed: "flood_sandbag")
    private static let pump = SKTexture(imageNamed: "flood_pump")
    static let stairs = SKTexture(imageNamed: "flood_stairs")
    static let bucket = SKTexture(imageNamed: "flood_bucket")

    static func base(for tile: FloodRules.Tile) -> SKTexture {
        guard let kind = tile.kind else { return pumpBase }
        return tile.special == nil ? bases[kind] : specialBases[kind]
    }

    static func icon(for tile: FloodRules.Tile) -> SKTexture {
        switch tile.special {
        case .flashlight?: flashlight
        case .sandbag?: sandbag
        case .pump?: pump
        case nil: icons[tile.kind ?? 0]
        }
    }

    /// A mark stuck on a tile's corner: its picture on a white disc.
    static func badge(_ mark: FloodRules.Mark, side: CGFloat) -> SKNode {
        let disc = SKSpriteNode(texture: badgeDisc, size: CGSize(width: side, height: side))
        let picture = SKSpriteNode(texture: mark == .stairs ? stairs : bucket,
                                   size: CGSize(width: side * 0.8, height: side * 0.8))
        picture.zPosition = 1
        disc.addChild(picture)
        disc.zPosition = 2
        return disc
    }

    private static let badgeDisc = render(CGSize(width: 48, height: 48)) { context in
        context.setFillColor(UIColor(white: 0, alpha: 0.28).cgColor)
        context.fillEllipse(in: CGRect(x: 2, y: 4, width: 44, height: 44))
        context.setFillColor(UIColor.white.cgColor)
        context.fillEllipse(in: CGRect(x: 2, y: 1, width: 44, height: 44))
        context.setStrokeColor(UIColor(red: 0.95, green: 0.7, blue: 0.2, alpha: 1).cgColor)
        context.setLineWidth(3)
        context.strokeEllipse(in: CGRect(x: 3.5, y: 2.5, width: 41, height: 41))
    }

    /// A tile's square: its color lighter at the top, a dark rim; a special's
    /// gets a bright inner ring so it stands out from its plain neighbors.
    private static func square(_ color: UIColor, ring: Bool) -> SKTexture {
        render(CGSize(width: 64, height: 64)) { context in
            let rect = CGRect(x: 2, y: 2, width: 60, height: 60)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 14)
            var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
            color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
            let light = UIColor(hue: hue, saturation: saturation * 0.7, brightness: min(1, brightness * 1.15), alpha: 1)
            let dark = UIColor(hue: hue, saturation: saturation, brightness: brightness * 0.78, alpha: 1)
            context.saveGState()
            path.addClip()
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: [light.cgColor, dark.cgColor] as CFArray, locations: [0, 1]) {
                context.drawLinearGradient(gradient, start: CGPoint(x: 32, y: 2), end: CGPoint(x: 32, y: 62),
                                           options: [])
            }
            context.restoreGState()
            context.setStrokeColor(UIColor(hue: hue, saturation: saturation, brightness: brightness * 0.5,
                                           alpha: 0.9).cgColor)
            context.setLineWidth(2.5)
            context.addPath(path.cgPath)
            context.strokePath()
            if ring {
                context.setStrokeColor(UIColor(white: 1, alpha: 0.85).cgColor)
                context.setLineWidth(3)
                context.addPath(UIBezierPath(roundedRect: rect.insetBy(dx: 4, dy: 4), cornerRadius: 10).cgPath)
                context.strokePath()
            }
        }
    }

    /// The panel the tiles sit on: a dark, wet-looking floor with a faint
    /// checker so empty cells and columns read mid-cascade.
    static func board(_ rect: CGRect, cell: CGFloat) -> SKNode {
        let panel = SKShapeNode(rect: rect.insetBy(dx: -5, dy: -5), cornerRadius: 12)
        panel.fillColor = UIColor(red: 0.07, green: 0.1, blue: 0.18, alpha: 0.62)
        panel.strokeColor = UIColor(red: 0.75, green: 0.85, blue: 1, alpha: 0.45)
        panel.lineWidth = 2
        panel.zPosition = 1
        let columns = Int((rect.width / cell).rounded())
        let rows = Int((rect.height / cell).rounded())
        let light = UIColor(white: 1, alpha: 0.06)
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
        pill.fillColor = UIColor(red: 0.05, green: 0.08, blue: 0.16, alpha: 0.62)
        pill.strokeColor = .clear
        pill.zPosition = 10
        return pill
    }

    // MARK: - Effects

    private static let glow = render(CGSize(width: 64, height: 64)) { context in
        let colors = [UIColor(red: 1, green: 0.98, blue: 0.85, alpha: 1),
                      UIColor(red: 1, green: 0.9, blue: 0.5, alpha: 0.7),
                      UIColor(red: 1, green: 0.8, blue: 0.3, alpha: 0)].map(\.cgColor)
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray,
                                        locations: [0, 0.45, 1]) else { return }
        let center = CGPoint(x: 32, y: 32)
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                   endCenter: center, endRadius: 32, options: [])
    }

    /// A flashlight's beam: warm light along `rect` that flares and thins.
    static func beam(_ rect: CGRect, vertical: Bool) -> SKNode {
        let node = SKSpriteNode(color: UIColor(red: 1, green: 0.95, blue: 0.7, alpha: 1), size: rect.size)
        node.position = CGPoint(x: rect.midX, y: rect.midY)
        node.zPosition = 30
        node.alpha = 0.9
        node.blendMode = .add
        let thin = vertical ? SKAction.scaleX(to: 0.1, duration: 0.3) : SKAction.scaleY(to: 0.1, duration: 0.3)
        node.run(.sequence([.group([thin, .fadeOut(withDuration: 0.3)]), .removeFromParent()]))
        return node
    }

    /// A sandbag bursting: a puff of sand-colored dust over the 3×3.
    static func burst(at point: CGPoint, side: CGFloat) -> SKNode {
        let node = SKSpriteNode(texture: glow, size: CGSize(width: side, height: side))
        node.color = UIColor(red: 0.85, green: 0.7, blue: 0.45, alpha: 1)
        node.colorBlendFactor = 0.6
        node.position = point
        node.zPosition = 30
        node.setScale(0.3)
        node.run(.sequence([.group([.scale(to: 1.15, duration: 0.25), .fadeOut(withDuration: 0.32)]),
                            .removeFromParent()]))
        return node
    }

    /// A pump sucking up every tile of a kind: a jet of water to each.
    static func jets(from origin: CGPoint, to targets: [CGPoint]) -> SKNode {
        let path = CGMutablePath()
        for target in targets {
            path.move(to: origin)
            path.addLine(to: target)
        }
        let node = SKShapeNode(path: path)
        node.strokeColor = UIColor(red: 0.6, green: 0.85, blue: 1, alpha: 1)
        node.lineWidth = 4
        node.glowWidth = 3
        node.zPosition = 29
        node.run(.sequence([.wait(forDuration: 0.14), .fadeOut(withDuration: 0.2), .removeFromParent()]))
        return node
    }

    /// A collected mark flying off the board: stairs to the HUD, a bucket
    /// to the water it bails.
    static func flyingMark(_ mark: FloodRules.Mark, from start: CGPoint, to end: CGPoint, side: CGFloat) -> SKNode {
        let node = badge(mark, side: side)
        node.position = start
        node.zPosition = 45
        let fly = SKAction.move(to: end, duration: 0.42)
        fly.timingMode = .easeIn
        node.run(.sequence([.scale(to: 1.4, duration: 0.1), .group([fly, .scale(to: 0.8, duration: 0.42)]),
                            .removeFromParent()]))
        return node
    }

    /// Centered announcement on a pill: a floor climbed, a shuffle, the end.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval,
                       color: UIColor = .white, fontSize: CGFloat = 22) -> SKNode {
        let label = SKLabelNode(fontNamed: font)
        label.text = text
        label.fontSize = fontSize
        label.fontColor = color
        label.verticalAlignmentMode = .center
        let width = label.frame.width + 40
        let height = fontSize + 26
        let banner = pill(CGRect(x: -width / 2, y: -height / 2, width: width, height: height))
        banner.addChild(label)
        label.zPosition = 1
        banner.position = position
        banner.zPosition = 40
        banner.setScale(0.6)
        banner.run(.sequence([.scale(to: 1.08, duration: 0.12), .scale(to: 1, duration: 0.08),
                              .wait(forDuration: duration), .fadeOut(withDuration: 0.3), .removeFromParent()]))
        return banner
    }

    static func render(_ size: CGSize, draw: (CGContext) -> Void) -> SKTexture {
        SKTexture(image: UIGraphicsImageRenderer(size: size).image { draw($0.cgContext) })
    }
}
