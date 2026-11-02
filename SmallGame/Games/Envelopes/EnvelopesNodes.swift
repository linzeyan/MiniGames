import SpriteKit
import UIKit

/// One envelope on the table, its amount painted into its texture.
final class EnvelopeNode: SKSpriteNode {
    private(set) var value: Int

    init(value: Int, size: CGSize) {
        self.value = value
        super.init(texture: EnvelopesStyle.texture(value), color: .clear, size: size)
        zPosition = 3
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ value: Int) {
        guard value != self.value else { return }
        self.value = value
        texture = EnvelopesStyle.texture(value)
    }
}

/// Score and best, top-left: the pause button has the top-right corner.
final class EnvelopesHUD: SKNode {
    private let scoreLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let bestLabel = SKLabelNode(fontNamed: "Menlo-Bold")

    init(size: CGSize) {
        super.init()
        let top = size.height - 64
        // Two equal pills stopping short of the pause button's corner.
        let width = (size.width - 88 - 12 - 8) / 2
        let pairs = [(scoreLabel, String(localized: "envelopes.score")),
                     (bestLabel, String(localized: "envelopes.best"))]
        for (index, (label, caption)) in pairs.enumerated() {
            let rect = CGRect(x: 12 + CGFloat(index) * (width + 8), y: top - 60, width: width, height: 60)
            addChild(EnvelopesStyle.pill(rect, cornerRadius: 18))
            let title = SKLabelNode(fontNamed: "Menlo-Bold")
            title.text = caption
            title.fontSize = 12
            title.fontColor = EnvelopesStyle.goldText.withAlphaComponent(0.8)
            title.verticalAlignmentMode = .center
            title.position = CGPoint(x: rect.midX, y: rect.maxY - 16)
            title.zPosition = 11
            addChild(title)
            label.fontSize = 22
            label.fontColor = .white
            label.verticalAlignmentMode = .center
            label.position = CGPoint(x: rect.midX, y: rect.maxY - 40)
            label.zPosition = 11
            addChild(label)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(score: Int, best: Int) {
        scoreLabel.text = score.formatted()
        bestLabel.text = best.formatted()
    }
}

/// Envelope textures, the table under them, and the New Year effects.
enum EnvelopesStyle {
    static let goldText = UIColor(red: 1, green: 0.84, blue: 0.4, alpha: 1)
    private static let gold = UIColor(red: 0.98, green: 0.78, blue: 0.3, alpha: 1)
    private static let deepRed = UIColor(red: 0.55, green: 0.04, blue: 0.08, alpha: 1)
    /// Drawn at 3× of the envelope on a 393 pt phone's 86 pt cell. The blank
    /// is stretched to this shape: a real envelope's slimmer one leaves too
    /// little width for a five-digit amount to read at a glance.
    private static let canvas = CGSize(width: 198, height: 246)
    private static let blank = UIImage(named: "envelope_blank").flatMap { cropToOpaque($0) } ?? UIImage()
    private static var textures: [Int: SKTexture] = [:]

    /// The envelope's share of its cell: a little air between neighbors.
    static func envelopeSize(cell: CGFloat) -> CGSize {
        CGSize(width: cell * 0.76, height: cell * 0.76 * canvas.height / canvas.width)
    }

    /// The red deepens and the gold rims multiply up the ladder; from the
    /// gold envelope on, the whole envelope is gold.
    static func texture(_ value: Int) -> SKTexture {
        if let texture = textures[value] { return texture }
        let tier = max(1, value.trailingZeroBitCount)
        let isGold = value >= EnvelopesRules.goldValue
        let rect = CGRect(origin: .zero, size: canvas)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: canvas, format: format).image { context in
            let cg = context.cgContext
            blank.draw(in: rect)
            if isGold {
                // Gray first, then lifted and warmed: the paper's folds and
                // shine survive as gold. Recoloring the red straight to gold
                // keeps the red's low light and reads as khaki.
                fill(cg, rect, UIColor.gray, .saturation)
                fill(cg, rect, UIColor(red: 0.85, green: 0.65, blue: 0.15, alpha: 1), .screen)
                fill(cg, rect, UIColor(red: 1, green: 0.95, blue: 0.5, alpha: 1), .multiply)
            } else if tier < 3 {
                // 2 and 4 are paler than the blank's own red (which 8 keeps),
                // so the smallest amounts step apart too.
                let lift = 0.14 * CGFloat(3 - tier)
                fill(cg, rect, UIColor(red: lift, green: lift, blue: lift, alpha: 1), .screen)
            } else {
                // From 8 on, each tier is a step toward crimson, 1024 deepest.
                let depth = CGFloat(tier - 3) / 7
                fill(cg, rect, UIColor(red: 1 - 0.56 * depth, green: 1 - 0.84 * depth,
                                       blue: 1 - 0.68 * depth, alpha: 1), .multiply)
            }
            // Keep the blank's own outline.
            blank.draw(in: rect, blendMode: .destinationIn, alpha: 1)
            cg.setBlendMode(.normal)
            drawRims(isGold ? 3 : min(3, (tier - 1) / 3), in: rect, context: cg, isGold: isGold)
            drawAmount(value, in: rect, isGold: isGold)
        }
        let texture = SKTexture(image: image)
        textures[value] = texture
        return texture
    }

    private static func fill(_ context: CGContext, _ rect: CGRect, _ color: UIColor, _ mode: CGBlendMode) {
        context.setBlendMode(mode)
        context.setFillColor(color.cgColor)
        context.fill(rect)
    }

    private static func drawRims(_ count: Int, in rect: CGRect, context: CGContext, isGold: Bool) {
        context.setStrokeColor((isGold ? deepRed.withAlphaComponent(0.7) : gold).cgColor)
        for index in 0..<count {
            // Hugging the edge, so even three rims leave the amount its width.
            let inset = 9 + CGFloat(index) * 7
            let rim = UIBezierPath(roundedRect: rect.insetBy(dx: inset, dy: inset), cornerRadius: 8)
            context.setLineWidth(index == 0 ? 3.5 : 2.5)
            context.addPath(rim.cgPath)
            context.strokePath()
        }
    }

    /// The amount, as large as fits across the envelope.
    private static func drawAmount(_ value: Int, in rect: CGRect, isGold: Bool) {
        let text = "\(value)"
        let width = rect.width - 56
        var size: CGFloat = 92
        var attributes = amountAttributes(size: size, isGold: isGold)
        var measured = (text as NSString).size(withAttributes: attributes)
        if measured.width > width {
            size *= width / measured.width
            attributes = amountAttributes(size: size, isGold: isGold)
            measured = (text as NSString).size(withAttributes: attributes)
        }
        let origin = CGPoint(x: rect.midX - measured.width / 2, y: rect.midY - measured.height / 2 + 8)
        (text as NSString).draw(at: origin, withAttributes: attributes)
    }

    private static func amountAttributes(size: CGFloat, isGold: Bool) -> [NSAttributedString.Key: Any] {
        let base = UIFont.systemFont(ofSize: size, weight: .heavy)
        let font = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
        let shadow = NSShadow()
        shadow.shadowColor = UIColor(white: 0, alpha: isGold ? 0.15 : 0.45)
        shadow.shadowOffset = CGSize(width: 0, height: 3)
        shadow.shadowBlurRadius = 2
        return [.font: font, .foregroundColor: isGold ? deepRed : goldText, .shadow: shadow]
    }

    /// The painted envelope sits centered on a square canvas with clear
    /// margins; only the envelope itself gets stretched over a cell.
    private static func cropToOpaque(_ image: UIImage) -> UIImage? {
        // Redrawn into a known RGBA layout: the PNG decoder's own byte order
        // varies, and guessing where alpha sits would crop the wrong pixels.
        guard let cg = image.cgImage,
              let rgba = CGContext(data: nil, width: cg.width, height: cg.height, bitsPerComponent: 8,
                                   bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        rgba.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        guard let data = rgba.data else { return image }
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        var minX = cg.width, minY = cg.height, maxX = -1, maxY = -1
        // Row 0 of the buffer is the image's top row, as cropping expects.
        for y in 0..<cg.height {
            for x in 0..<cg.width where bytes[y * cg.width * 4 + x * 4 + 3] > 128 {
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY,
              let cropped = cg.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
        else { return image }
        return UIImage(cgImage: cropped)
    }

    /// The lacquer tray the envelopes lie on: a dark red panel with a gold
    /// edge and a pale slot for every cell, so empty cells read.
    static func board(_ rect: CGRect, cell: CGFloat) -> SKNode {
        let panel = SKShapeNode(rect: rect.insetBy(dx: -8, dy: -8), cornerRadius: 16)
        panel.fillColor = UIColor(red: 0.3, green: 0.04, blue: 0.05, alpha: 0.72)
        panel.strokeColor = gold.withAlphaComponent(0.75)
        panel.lineWidth = 2.5
        panel.zPosition = 1
        for cellIndex in 0..<(EnvelopesRules.side * EnvelopesRules.side) {
            let column = cellIndex % EnvelopesRules.side, row = cellIndex / EnvelopesRules.side
            let slot = SKShapeNode(rect: CGRect(x: rect.minX + CGFloat(column) * cell + 4,
                                                y: rect.minY + CGFloat(row) * cell + 4,
                                                width: cell - 8, height: cell - 8), cornerRadius: 10)
            slot.fillColor = UIColor(red: 1, green: 0.8, blue: 0.6, alpha: 0.09)
            slot.strokeColor = UIColor(red: 1, green: 0.8, blue: 0.5, alpha: 0.12)
            slot.lineWidth = 1
            panel.addChild(slot)
        }
        return panel
    }

    static func pill(_ rect: CGRect, cornerRadius: CGFloat? = nil) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: cornerRadius ?? rect.height / 2)
        pill.fillColor = UIColor(red: 0.36, green: 0.04, blue: 0.06, alpha: 0.82)
        pill.strokeColor = gold.withAlphaComponent(0.35)
        pill.lineWidth = 1
        pill.zPosition = 10
        return pill
    }

    /// Centered announcement on a pill: the gold envelope's blessing, the end.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval, fontSize: CGFloat = 26) -> SKNode {
        let label = SKLabelNode(fontNamed: "PingFangTC-Semibold")
        label.text = text
        label.fontSize = fontSize
        label.fontColor = goldText
        label.verticalAlignmentMode = .center
        let width = label.frame.width + 44
        let height = fontSize + 26
        let banner = pill(CGRect(x: -width / 2, y: -height / 2, width: width, height: height))
        banner.lineWidth = 2
        banner.strokeColor = gold
        banner.addChild(label)
        label.zPosition = 1
        banner.position = position
        banner.zPosition = 40
        banner.setScale(0.6)
        banner.run(.sequence([.scale(to: 1.1, duration: 0.14), .scale(to: 1, duration: 0.1),
                              .wait(forDuration: duration), .fadeOut(withDuration: 0.3), .removeFromParent()]))
        return banner
    }

    /// A string of firecrackers hanging down from `top`, going off from the
    /// bottom up: each cracker flashes, throws sparks and red paper, and is
    /// gone. About 1.3 s for the whole string.
    static func firecrackers(hangingFrom top: CGPoint, length: CGFloat) -> SKNode {
        let string = SKNode()
        string.position = top
        string.zPosition = 45
        let count = 9
        let spacing = length / CGFloat(count)
        let cord = SKSpriteNode(color: UIColor(red: 0.55, green: 0.32, blue: 0.12, alpha: 1),
                                size: CGSize(width: 2, height: length))
        cord.anchorPoint = CGPoint(x: 0.5, y: 1)
        string.addChild(cord)
        for index in 0..<count {
            let cracker = SKShapeNode(rect: CGRect(x: -5, y: -9, width: 10, height: 18), cornerRadius: 2)
            cracker.fillColor = UIColor(red: 0.86, green: 0.1, blue: 0.1, alpha: 1)
            cracker.strokeColor = gold
            cracker.lineWidth = 1
            // Alternating tilt, the way a braided string hangs.
            cracker.zRotation = index % 2 == 0 ? 0.5 : -0.5
            cracker.position = CGPoint(x: index % 2 == 0 ? -6 : 6, y: -spacing * (CGFloat(index) + 0.5))
            string.addChild(cracker)
            let delay = Double(count - 1 - index) * 0.12
            cracker.run(.sequence([.wait(forDuration: delay), .run { [weak string, weak cracker] in
                guard let string, let cracker else { return }
                string.addChild(bang(at: cracker.position))
            }, .removeFromParent()]))
        }
        cord.run(.sequence([.wait(forDuration: Double(count) * 0.12), .fadeOut(withDuration: 0.2)]))
        string.run(.sequence([.wait(forDuration: Double(count) * 0.12 + 1), .removeFromParent()]))
        return string
    }

    /// One cracker going off: a flash, sparks flying out, and shreds of red
    /// paper fluttering down.
    private static func bang(at point: CGPoint) -> SKNode {
        let node = SKNode()
        node.position = point
        let flash = SKSpriteNode(texture: dot, size: CGSize(width: 34, height: 34))
        flash.color = UIColor(red: 1, green: 0.95, blue: 0.7, alpha: 1)
        flash.colorBlendFactor = 1
        flash.setScale(0.3)
        flash.run(.sequence([.group([.scale(to: 1.3, duration: 0.12), .fadeOut(withDuration: 0.18)]),
                             .removeFromParent()]))
        node.addChild(flash)
        for index in 0..<7 {
            let angle = CGFloat(index) / 7 * 2 * .pi + CGFloat.random(in: -0.3...0.3)
            let reach = CGFloat.random(in: 18...34)
            let spark = SKSpriteNode(texture: dot, size: CGSize(width: 5, height: 5))
            spark.color = goldText
            spark.colorBlendFactor = 1
            let fly = SKAction.moveBy(x: cos(angle) * reach, y: sin(angle) * reach, duration: 0.25)
            fly.timingMode = .easeOut
            spark.run(.sequence([.group([fly, .fadeOut(withDuration: 0.25)]), .removeFromParent()]))
            node.addChild(spark)
        }
        for _ in 0..<3 {
            let shred = SKSpriteNode(color: UIColor(red: 0.9, green: 0.12, blue: 0.12, alpha: 1),
                                     size: CGSize(width: 6, height: 4))
            let fall = SKAction.moveBy(x: CGFloat.random(in: -30...30), y: -CGFloat.random(in: 50...90), duration: 0.9)
            fall.timingMode = .easeIn
            shred.run(.sequence([.group([fall, .rotate(byAngle: .pi * 4, duration: 0.9),
                                         .sequence([.wait(forDuration: 0.5), .fadeOut(withDuration: 0.4)])]),
                                 .removeFromParent()]))
            node.addChild(shred)
        }
        node.run(.sequence([.wait(forDuration: 1), .removeFromParent()]))
        return node
    }

    private static let dot = SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image {
        $0.cgContext.setFillColor(UIColor.white.cgColor)
        $0.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: 20, height: 20))
    })
}
