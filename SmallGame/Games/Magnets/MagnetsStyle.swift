import SpriteKit
import UIKit

/// The science-class desk: a sheet of graph paper taped to the wood, school
/// navy for the HUD, the bar magnet's red and blue for pull and push.
enum MagnetsStyle {
    static let navy = UIColor(red: 0.12, green: 0.23, blue: 0.39, alpha: 1)
    static let pull = UIColor(red: 0.18, green: 0.44, blue: 0.78, alpha: 1)
    static let push = UIColor(red: 0.85, green: 0.25, blue: 0.18, alpha: 1)
    static let paper = UIColor(red: 0.99, green: 0.97, blue: 0.9, alpha: 1)
    static let grid = UIColor(red: 0.37, green: 0.66, blue: 0.63, alpha: 1)
    static let tape = UIColor(red: 0.98, green: 0.92, blue: 0.62, alpha: 0.75)
    static let brass = UIColor(red: 0.96, green: 0.76, blue: 0.24, alpha: 1)
    static let pencil = UIColor(red: 0.3, green: 0.3, blue: 0.36, alpha: 1)

    static var calm: Bool { UIAccessibility.isReduceMotionEnabled }

    /// Rounded system type with equal-width digits, so counts don't shift.
    static func font(_ size: CGFloat, _ weight: UIFont.Weight = .bold) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        let rounded = base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor
        let digits = rounded.addingAttributes([.featureSettings: [[
            UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
            UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector
        ]]])
        return UIFont(descriptor: digits, size: size)
    }

    static func label(_ text: String, size: CGFloat, color: UIColor = .white, weight: UIFont.Weight = .bold,
                      width: CGFloat? = nil) -> SKLabelNode {
        let label = SKLabelNode()
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineSpacing = 2
        label.attributedText = NSAttributedString(string: text, attributes: [
            .font: font(size, weight), .foregroundColor: color, .paragraphStyle: style
        ])
        if let width {
            label.numberOfLines = 0
            label.preferredMaxLayoutWidth = width
        }
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        return label
    }

    /// A navy plate in the kit's outline, centered on `rect`.
    static func pill(_ rect: CGRect, fill: UIColor = navy) -> SKSpriteNode {
        let plate = Chrome.plateNode(size: rect.size, fill: fill)
        plate.position = CGPoint(x: rect.midX, y: rect.midY)
        plate.zPosition = 10
        return plate
    }

    /// A round HUD button: a navy plate with a white glyph.
    static func button(_ glyph: Chrome.Glyph, radius: CGFloat = 26) -> SKNode {
        Chrome.roundButton(glyph, fill: navy, diameter: radius * 2)
    }

    /// The launch button: a red plate, or a navy stop plate while the ball rolls.
    static func launchButton(size: CGSize, rolling: Bool) -> SKNode {
        let node = Chrome.plateNode(size: size, fill: rolling ? navy : push)
        let icon = Chrome.glyphNode(rolling ? .stop : .play, size: 20)
        let text = Chrome.label(String(localized: rolling ? "magnets.stop" : "magnets.launch"),
                                font: Chrome.textFont(size: 22))
        let total = icon.size.width + 6 + text.frame.width
        icon.position = CGPoint(x: -total / 2 + icon.size.width / 2 + (rolling ? 0 : 1.5), y: 0)
        text.position = CGPoint(x: -total / 2 + icon.size.width + 6 + text.frame.width / 2, y: 0)
        icon.zPosition = 1
        text.zPosition = 1
        node.addChild(icon)
        node.addChild(text)
        return node
    }

    /// A soft shadow under something lying on the desk, off to the lower
    /// right of the window light: round for discs, a rounded slab otherwise.
    static func dropShadow(under node: SKNode, size: CGSize, round: Bool) {
        let shadow: SKNode
        if round {
            shadow = Chrome.shadow(width: size.width * 1.04, height: size.height * 1.04, alpha: 0.32)
        } else {
            let slab = SKShapeNode(rectOf: size, cornerRadius: min(size.width, size.height) * 0.25)
            slab.fillColor = Chrome.ink.withAlphaComponent(0.2)
            slab.strokeColor = .clear
            shadow = slab
        }
        shadow.position = CGPoint(x: max(1.5, size.width * 0.05), y: -max(2, size.height * 0.08))
        shadow.zPosition = -1
        node.addChild(shadow)
    }

    static func castShadow(_ sprite: SKSpriteNode) -> SKSpriteNode {
        let shadow = SKSpriteNode(texture: sprite.texture, size: sprite.size)
        shadow.color = Chrome.ink
        shadow.colorBlendFactor = 1
        shadow.alpha = 0.25
        shadow.position = CGPoint(x: max(1.5, sprite.size.width * 0.05), y: -max(2, sprite.size.height * 0.08))
        shadow.zPosition = -1
        sprite.addChild(shadow)
        return sprite
    }

    /// The power bar: a magnet badge, then what's left in magnet blue, a
    /// hold's draw carved off its end in pale blue, on a navy plate with a
    /// tick every quarter. Inner corners sit concentric with the track.
    static func powerBar(width: CGFloat, budget: Double, left: Double, drawing: Double) -> SKNode {
        let node = SKNode()
        let height: CGFloat = 24, inset: CGFloat = 4, badge: CGFloat = 34
        let barWidth = width - badge + 6
        let track = Chrome.plateNode(size: CGSize(width: barWidth, height: height), fill: navy)
        track.position = CGPoint(x: (width - barWidth) / 2, y: 0)
        node.addChild(track)
        let magnet = SKSpriteNode(imageNamed: "magnets_player")
        magnet.size = CGSize(width: badge, height: badge)
        magnet.position = CGPoint(x: -width / 2 + badge / 2, y: 0)
        magnet.zPosition = 3
        node.addChild(magnet)
        let content = SKNode()
        content.position = track.position
        content.zPosition = 1
        node.addChild(content)
        let inner = barWidth - inset * 2 - 10, innerHeight = height - inset * 2
        let scale = budget > 0 ? inner / CGFloat(budget) : 0
        let full = CGFloat(left) * scale
        let after = max(0, full - CGFloat(drawing) * scale)
        if full > 0.5 {
            let reserved = SKShapeNode(rect: CGRect(x: -inner / 2, y: -innerHeight / 2, width: max(full, innerHeight),
                                                    height: innerHeight), cornerRadius: innerHeight / 2)
            reserved.fillColor = UIColor(red: 0.62, green: 0.8, blue: 1, alpha: 1)
            reserved.strokeColor = .clear
            reserved.position.x = 5
            content.addChild(reserved)
        }
        if after > 0.5 {
            let fill = SKShapeNode(rect: CGRect(x: -inner / 2, y: -innerHeight / 2, width: max(after, innerHeight),
                                                height: innerHeight), cornerRadius: innerHeight / 2)
            fill.fillColor = pull
            fill.strokeColor = .clear
            fill.position.x = 5
            content.addChild(fill)
        }
        let ticks = CGMutablePath()
        for quarter in 1...3 {
            let x = 5 - inner / 2 + inner * CGFloat(quarter) / 4
            ticks.addLines(between: [CGPoint(x: x, y: -innerHeight / 2), CGPoint(x: x, y: innerHeight / 2)])
        }
        let tickNode = SKShapeNode(path: ticks)
        tickNode.strokeColor = navy.withAlphaComponent(0.5)
        tickNode.lineWidth = 1.5
        tickNode.zPosition = 1
        content.addChild(tickNode)
        return node
    }

    /// A sticky note pinned over the desk: the debut hint, or why a roll ended.
    static func note(_ text: String, width: CGFloat, color: UIColor = paper) -> SKNode {
        let label = label(text, size: 16, color: navy, weight: .semibold, width: width - 36)
        let height = max(46, label.frame.height + 24)
        let card = SKShapeNode(rect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height),
                               cornerRadius: 12)
        card.fillColor = color
        card.strokeColor = navy.withAlphaComponent(0.18)
        card.lineWidth = 1
        let shadow = SKShapeNode(rect: CGRect(x: -width / 2, y: -height / 2 - 3, width: width, height: height),
                                 cornerRadius: 12)
        shadow.fillColor = UIColor(white: 0, alpha: 0.18)
        shadow.strokeColor = .clear
        let node = SKNode()
        node.zPosition = 40
        node.addChild(shadow)
        node.addChild(card)
        node.addChild(label)
        return node
    }

    /// Shows `note` for `duration`, sliding in a few points and fading out.
    static func flash(_ note: SKNode, at position: CGPoint, duration: TimeInterval) {
        note.position = CGPoint(x: position.x, y: position.y - (calm ? 0 : 8))
        note.alpha = 0
        let enter = SKAction.group([.fadeIn(withDuration: 0.18), .moveBy(x: 0, y: calm ? 0 : 8, duration: 0.18)])
        enter.timingMode = .easeOut
        let exit = SKAction.fadeOut(withDuration: 0.2)
        exit.timingMode = .easeOut
        note.run(.sequence([enter, .wait(forDuration: duration), exit, .removeFromParent()]))
    }

    /// Iron filings round a magnet: rings of short dashes, fainter outward.
    static func field(radius: CGFloat, color: UIColor, strength: CGFloat) -> SKNode {
        let node = SKNode()
        for (ring, scale) in [1.55, 2.2, 3.0].enumerated() {
            let ringRadius = radius * CGFloat(scale)
            let circle = CGPath(ellipseIn: CGRect(x: -ringRadius, y: -ringRadius, width: ringRadius * 2,
                                                  height: ringRadius * 2), transform: nil)
            let dashes = SKShapeNode(path: circle.copy(dashingWithPhase: CGFloat(ring) * 2, lengths: [3, 4]))
            dashes.strokeColor = color.withAlphaComponent(min(0.6, 0.18 + 0.32 * strength) * (1 - CGFloat(ring) * 0.28))
            dashes.lineWidth = 1.6
            dashes.lineCap = .round
            node.addChild(dashes)
        }
        return node
    }

    /// A sheet of graph paper the size of the desk, its corners taped down.
    static func mat(size: CGSize, cell: CGFloat) -> SKNode {
        let node = SKNode()
        let rect = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        let shadow = SKShapeNode(rect: rect.offsetBy(dx: 0, dy: -3), cornerRadius: 6)
        shadow.fillColor = UIColor(white: 0, alpha: 0.2)
        shadow.strokeColor = .clear
        node.addChild(shadow)
        let sheet = SKShapeNode(rect: rect, cornerRadius: 6)
        sheet.fillColor = paper
        sheet.strokeColor = Chrome.ink
        sheet.lineWidth = Chrome.outline
        node.addChild(sheet)
        let lines = CGMutablePath()
        let bold = CGMutablePath()
        var index = 1
        var x = rect.minX + cell
        while x < rect.maxX - 1 {
            let target = index % 5 == 0 ? bold : lines
            target.addLines(between: [CGPoint(x: x, y: rect.minY), CGPoint(x: x, y: rect.maxY)])
            x += cell
            index += 1
        }
        index = 1
        var y = rect.minY + cell
        while y < rect.maxY - 1 {
            let target = index % 5 == 0 ? bold : lines
            target.addLines(between: [CGPoint(x: rect.minX, y: y), CGPoint(x: rect.maxX, y: y)])
            y += cell
            index += 1
        }
        for (path, alpha, width) in [(lines, 0.16, 0.5), (bold, 0.3, 0.8)] as [(CGPath, CGFloat, CGFloat)] {
            let grid = SKShapeNode(path: path)
            grid.strokeColor = MagnetsStyle.grid.withAlphaComponent(alpha)
            grid.lineWidth = width
            node.addChild(grid)
        }
        let corners: [(CGPoint, CGFloat)] = [
            (CGPoint(x: rect.minX, y: rect.maxY), -0.75), (CGPoint(x: rect.maxX, y: rect.maxY), 0.75),
            (CGPoint(x: rect.minX, y: rect.minY), 0.75), (CGPoint(x: rect.maxX, y: rect.minY), -0.75)
        ]
        for (corner, angle) in corners {
            let strip = SKShapeNode(rectOf: CGSize(width: 44, height: 15), cornerRadius: 2)
            strip.fillColor = tape
            strip.strokeColor = .clear
            strip.position = corner
            strip.zRotation = angle
            node.addChild(strip)
        }
        return node
    }

    /// An open textbook: cover, two cream pages, ruled grey lines, never words.
    static func book(size: CGSize) -> SKNode {
        let node = SKNode()
        let cover = SKShapeNode(rectOf: CGSize(width: size.width + 8, height: size.height + 8), cornerRadius: 5)
        cover.fillColor = UIColor(red: 0.2, green: 0.5, blue: 0.47, alpha: 1)
        cover.strokeColor = Chrome.ink
        cover.lineWidth = 2
        node.addChild(cover)
        for side in [-1.0, 1.0] as [CGFloat] {
            let page = SKShapeNode(rectOf: CGSize(width: size.width / 2 - 2, height: size.height - 2), cornerRadius: 3)
            page.fillColor = UIColor(red: 0.98, green: 0.96, blue: 0.9, alpha: 1)
            page.strokeColor = .clear
            page.position = CGPoint(x: side * size.width / 4, y: 0)
            node.addChild(page)
            let ruled = CGMutablePath()
            var y = size.height / 2 - 14
            while y > -size.height / 2 + 10 {
                let start = side * size.width / 4 - size.width / 4 + 8
                ruled.addLines(between: [CGPoint(x: start, y: y), CGPoint(x: start + size.width / 2 - 20, y: y)])
                y -= 9
            }
            let lines = SKShapeNode(path: ruled)
            lines.strokeColor = UIColor(white: 0.55, alpha: 0.35)
            lines.lineWidth = 1.2
            lines.lineCap = .round
            node.addChild(lines)
        }
        let spine = SKShapeNode(rectOf: CGSize(width: 2, height: size.height))
        spine.fillColor = UIColor(white: 0, alpha: 0.18)
        spine.strokeColor = .clear
        node.addChild(spine)
        return node
    }

    /// A straw hole: a dark hole in a striped straw ring, the pair sharing a color.
    static func hole(radius: CGFloat, color: UIColor) -> SKNode {
        let node = SKNode()
        let ring = SKShapeNode(circleOfRadius: radius)
        ring.fillColor = .white
        ring.strokeColor = Chrome.ink
        ring.lineWidth = 2
        node.addChild(ring)
        let inner = radius * 0.82
        let band = CGPath(ellipseIn: CGRect(x: -inner, y: -inner, width: inner * 2, height: inner * 2), transform: nil)
        let stripes = SKShapeNode(path: band.copy(dashingWithPhase: 0, lengths: [4, 4]))
        stripes.strokeColor = color
        stripes.lineWidth = radius * 0.3
        node.addChild(stripes)
        let hole = SKShapeNode(circleOfRadius: radius * 0.55)
        hole.fillColor = UIColor(white: 0.1, alpha: 1)
        hole.strokeColor = .clear
        node.addChild(hole)
        return node
    }

    static func mix(_ lhs: UIColor, _ rhs: UIColor, _ amount: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        lhs.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        rhs.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * amount, green: g1 + (g2 - g1) * amount, blue: b1 + (b2 - b1) * amount,
                       alpha: a1 + (a2 - a1) * amount)
    }
}
