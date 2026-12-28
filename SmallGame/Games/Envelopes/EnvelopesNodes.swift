import SpriteKit
import UIKit

/// One envelope on the table, its amount painted into its texture.
final class EnvelopeNode: SKSpriteNode {
    private(set) var value: Int

    init(value: Int, size: CGSize) {
        self.value = value
        super.init(texture: EnvelopesStyle.texture(value), color: .clear, size: size)
        zPosition = 3
        addShadow()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Lies flat on the tray: a soft shadow just below and right of it.
    func addShadow() {
        let shadow = Chrome.shadow(width: size.width * 1.12, height: size.height * 1.06, alpha: 0.42)
        shadow.position = CGPoint(x: size.width * 0.04, y: -size.height * 0.05)
        shadow.zPosition = -1
        addChild(shadow)
    }

    func show(_ value: Int) {
        guard value != self.value else { return }
        self.value = value
        texture = EnvelopesStyle.texture(value)
    }
}

/// Score (coin) and best (star), top-left: the pause button has the top-right corner.
final class EnvelopesHUD: SKNode {
    private let score = ChromePlate(icon: .coin, fill: EnvelopesStyle.lacquer, height: 44, minWidth: 150)
    private let best = ChromePlate(icon: .star, fill: EnvelopesStyle.lacquer, height: 44, minWidth: 150)

    init(size: CGSize) {
        super.init()
        let y = size.height - 89
        score.position = CGPoint(x: 14, y: y)
        best.position = CGPoint(x: 14 + 150 + 12, y: y)
        for plate in [score, best] {
            plate.zPosition = 10
            addChild(plate)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(score: Int, best: Int) {
        self.score.text = score.formatted()
        self.best.text = best.formatted()
    }
}

/// Envelope textures, the table under them, and the New Year effects.
enum EnvelopesStyle {
    static let goldText = UIColor(red: 1, green: 0.84, blue: 0.4, alpha: 1)
    static let lacquer = UIColor(red: 0.62, green: 0.07, blue: 0.1, alpha: 1)
    private static let darkGold = UIColor(red: 0.55, green: 0.34, blue: 0.04, alpha: 1)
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
            cg.setStrokeColor(Chrome.ink.cgColor)
            cg.setLineWidth(6)
            cg.stroke(rect.insetBy(dx: 3, dy: 3))
            drawRims(isGold ? 2 : min(3, (tier - 1) / 3), in: rect, context: cg, isGold: isGold)
            drawAmount(value, in: rect, ink: isGold || tier < 3 ? deepRed : goldText)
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
        context.setStrokeColor((isGold ? darkGold : gold).cgColor)
        for index in 0..<count {
            // Hugging the edge, so even three rims leave the amount its width.
            let inset = 11 + CGFloat(index) * 7
            let rim = UIBezierPath(roundedRect: rect.insetBy(dx: inset, dy: inset), cornerRadius: 8)
            context.setLineWidth(index == 0 ? (isGold ? 4.5 : 3.5) : 2.5)
            context.addPath(rim.cgPath)
            context.strokePath()
        }
    }

    /// The amount, as large as fits across the envelope.
    private static func drawAmount(_ value: Int, in rect: CGRect, ink: UIColor) {
        let text = "\(value)"
        let width = rect.width - 56
        var size: CGFloat = 92
        var attributes = amountAttributes(size: size, ink: ink)
        var measured = (text as NSString).size(withAttributes: attributes)
        if measured.width > width {
            size *= width / measured.width
            attributes = amountAttributes(size: size, ink: ink)
            measured = (text as NSString).size(withAttributes: attributes)
        }
        let origin = CGPoint(x: rect.midX - measured.width / 2, y: rect.midY - measured.height / 2 + 8)
        (text as NSString).draw(at: origin, withAttributes: attributes)
    }

    private static func amountAttributes(size: CGFloat, ink: UIColor) -> [NSAttributedString.Key: Any] {
        let base = UIFont.systemFont(ofSize: size, weight: .heavy)
        let font = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? base
        let shadow = NSShadow()
        shadow.shadowColor = UIColor(white: 0, alpha: ink == deepRed ? 0.15 : 0.45)
        shadow.shadowOffset = CGSize(width: 0, height: 3)
        shadow.shadowBlurRadius = 2
        return [.font: font, .foregroundColor: ink, .shadow: shadow]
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

    /// The lacquer tray the envelopes lie on: an ink-outlined red lacquer
    /// slab with a thick lower edge, a gold inner rim, a sheen across its top
    /// and a sunken slot for every cell, so empty cells read.
    static func board(_ rect: CGRect, cell: CGFloat) -> SKNode {
        let lip: CGFloat = 10
        let edge: CGFloat = 6
        let outer = rect.insetBy(dx: -lip, dy: -lip)
        let canvas = CGSize(width: outer.width + 16, height: outer.height + edge + 16)
        let image = UIGraphicsImageRenderer(size: canvas).image { context in
            let cg = context.cgContext
            let top = CGRect(x: 8, y: 8, width: outer.width, height: outer.height)
            let side = UIBezierPath(roundedRect: top.offsetBy(dx: 0, dy: edge), cornerRadius: 18)
            cg.setFillColor(UIColor(red: 0.24, green: 0.02, blue: 0.04, alpha: 1).cgColor)
            cg.addPath(side.cgPath)
            cg.fillPath()
            cg.setStrokeColor(Chrome.ink.cgColor)
            cg.setLineWidth(Chrome.outline)
            cg.addPath(side.cgPath)
            cg.strokePath()
            let face = UIBezierPath(roundedRect: top, cornerRadius: 18)
            cg.saveGState()
            cg.addPath(face.cgPath)
            cg.clip()
            let colors = [UIColor(red: 0.62, green: 0.08, blue: 0.1, alpha: 1).cgColor,
                          UIColor(red: 0.38, green: 0.03, blue: 0.06, alpha: 1).cgColor] as CFArray
            let space = CGColorSpaceCreateDeviceRGB()
            if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: top.minY), end: CGPoint(x: 0, y: top.maxY),
                                      options: [])
            }
            cg.setFillColor(UIColor(white: 1, alpha: 0.1).cgColor)
            cg.fill(CGRect(x: top.minX, y: top.minY, width: top.width, height: top.height * 0.3))
            cg.restoreGState()
            cg.setStrokeColor(gold.cgColor)
            cg.setLineWidth(2.5)
            cg.addPath(UIBezierPath(roundedRect: top.insetBy(dx: 5, dy: 5), cornerRadius: 14).cgPath)
            cg.strokePath()
            cg.setStrokeColor(Chrome.ink.cgColor)
            cg.setLineWidth(Chrome.outline)
            cg.addPath(face.cgPath)
            cg.strokePath()
            drawSlots(in: top.insetBy(dx: lip, dy: lip), cell: cell, context: cg)
        }
        let tray = SKNode()
        tray.zPosition = 1
        let shadow = Chrome.shadow(width: outer.width * 1.12, height: outer.height * 1.1, alpha: 0.4)
        shadow.position = CGPoint(x: outer.midX + 4, y: outer.midY - 10)
        shadow.zPosition = -1
        tray.addChild(shadow)
        let sprite = SKSpriteNode(texture: SKTexture(image: image), size: canvas)
        sprite.position = CGPoint(x: outer.midX, y: outer.midY - edge / 2)
        tray.addChild(sprite)
        return tray
    }

    /// A sunken slot for every cell. UIKit's y runs down; the grid is
    /// symmetric, so rows can be laid top-first.
    private static func drawSlots(in grid: CGRect, cell: CGFloat, context cg: CGContext) {
        for cellIndex in 0..<(EnvelopesRules.side * EnvelopesRules.side) {
            let column = cellIndex % EnvelopesRules.side, row = cellIndex / EnvelopesRules.side
            let slot = CGRect(x: grid.minX + CGFloat(column) * cell + 5, y: grid.minY + CGFloat(row) * cell + 5,
                              width: cell - 10, height: cell - 10)
            let path = UIBezierPath(roundedRect: slot, cornerRadius: 10)
            cg.setFillColor(UIColor(red: 0.2, green: 0.01, blue: 0.03, alpha: 0.55).cgColor)
            cg.addPath(path.cgPath)
            cg.fillPath()
            cg.saveGState()
            cg.addPath(path.cgPath)
            cg.clip()
            cg.setStrokeColor(UIColor(white: 0, alpha: 0.45).cgColor)
            cg.setLineWidth(6)
            cg.addPath(UIBezierPath(roundedRect: slot.offsetBy(dx: 0, dy: 2), cornerRadius: 10).cgPath)
            cg.strokePath()
            cg.restoreGState()
            cg.setStrokeColor(UIColor(red: 1, green: 0.78, blue: 0.4, alpha: 0.22).cgColor)
            cg.setLineWidth(1)
            cg.addPath(path.cgPath)
            cg.strokePath()
        }
    }
}
