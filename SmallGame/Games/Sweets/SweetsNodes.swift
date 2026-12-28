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
        addContactShadow(width: side * 0.74, below: side * 0.42, alpha: 0.22)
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
        let body = SKNode()
        content.addChild(body)
        switch sweet {
        case .plain, .bomb:
            body.addChild(SKSpriteNode(texture: texture, size: size))
        case .striped(_, let axis):
            body.addChild(SKSpriteNode(texture: texture, size: size))
            let crop = SKCropNode()
            crop.maskNode = SKSpriteNode(texture: texture, size: size)
            let bands = SKSpriteNode(texture: SweetsStyle.stripes, size: size)
            bands.zRotation = axis == .row ? 0 : .pi / 2
            crop.addChild(bands)
            body.addChild(crop)
        case .wrapped:
            let wrap = SKSpriteNode(texture: SweetsStyle.wrap, size: CGSize(width: side * 1.18, height: side * 1.18))
            body.addChild(wrap)
            body.addChild(SKSpriteNode(texture: texture, size: CGSize(width: fill * 0.78, height: fill * 0.78)))
            let shine = SKSpriteNode(texture: SweetsStyle.wrap, size: wrap.size)
            shine.alpha = 0.3
            body.addChild(shine)
        }
        // Specials breathe, so they stand out from plain sweets at a glance.
        if sweet.isSpecial, !UIAccessibility.isReduceMotionEnabled {
            let swell = SKAction.scale(to: 1.07, duration: 0.6)
            swell.timingMode = .easeInEaseOut
            let settle = SKAction.scale(to: 1, duration: 0.6)
            settle.timingMode = .easeInEaseOut
            body.run(.repeatForever(.sequence([swell, settle])))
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

/// Moves left, score, and the next score goal on sticker plates, level with
/// the pause button and clear of it: a square plate for the moves, a wide
/// one for the score with the goal's progress bar under it.
final class SweetsHUD: SKNode {
    private static let plateHeight: CGFloat = 66
    private static let movesWidth: CGFloat = 74
    private let movesLabel = ChromeLabel()
    private let scoreLabel = ChromeLabel()
    private let goalLabel = ChromeLabel()
    private let bar = SKShapeNode()
    private let barRect: CGRect
    private struct Shown: Equatable {
        let score: Int, moves: Int, goal: Int, progress: CGFloat
    }
    private var shown: Shown?

    /// The plates' lower edge: the wall band below it is free.
    let bottom: CGFloat

    init(size: CGSize) {
        let middle = size.height - 90
        bottom = middle - Self.plateHeight / 2
        let left: CGFloat = 14
        let scoreX = left + Self.movesWidth + 10
        // Stops short of the pause button's corner.
        let scoreWidth = size.width - 92 - scoreX
        barRect = CGRect(x: scoreX + 14, y: middle - 22, width: scoreWidth - 28, height: 13)
        super.init()
        let moves = Chrome.plateNode(size: CGSize(width: Self.movesWidth, height: Self.plateHeight),
                                     fill: SweetsStyle.plate, radius: 18)
        moves.position = CGPoint(x: left + Self.movesWidth / 2, y: middle)
        let score = Chrome.plateNode(size: CGSize(width: scoreWidth, height: Self.plateHeight),
                                     fill: SweetsStyle.plate, radius: 18)
        score.position = CGPoint(x: scoreX + scoreWidth / 2, y: middle)
        for plate in [moves, score] {
            plate.zPosition = 10
            addChild(plate)
        }
        let caption = Chrome.label(String(localized: "sweets.moves"), font: Chrome.textFont(size: 12),
                                   color: UIColor(white: 1, alpha: 0.9))
        scoreLabel.horizontalAlignmentMode = .left
        goalLabel.horizontalAlignmentMode = .right
        caption.position = CGPoint(x: left + Self.movesWidth / 2, y: middle + 18)
        movesLabel.position = CGPoint(x: left + Self.movesWidth / 2, y: middle - 7)
        scoreLabel.position = CGPoint(x: scoreX + 14, y: middle + 11)
        goalLabel.position = CGPoint(x: scoreX + scoreWidth - 14, y: middle + 10)
        for label in [caption, movesLabel, scoreLabel, goalLabel] {
            label.verticalAlignmentMode = .center
            label.zPosition = 11
            addChild(label)
        }
        let track = SKShapeNode(rect: barRect, cornerRadius: barRect.height / 2)
        track.fillColor = UIColor(white: 0, alpha: 0.32)
        track.strokeColor = Chrome.ink
        track.lineWidth = 2
        track.zPosition = 11
        addChild(track)
        bar.fillColor = SweetsStyle.goalColor
        bar.strokeColor = .clear
        bar.zPosition = 12
        addChild(bar)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// `progress` runs 0…1 from the last goal to the next.
    func show(score: Int, moves: Int, goal: Int, progress: CGFloat) {
        let progress = max(0, min(1, progress))
        let next = Shown(score: score, moves: moves, goal: goal, progress: progress)
        if shown == next { return }
        shown = next
        // Grouped like the goal beside it and the results card: 5,540.
        scoreLabel.attributedText = Chrome.text(score.formatted(), font: Chrome.numberFont(size: 24))
        let low = UIColor(red: 1, green: 0.62, blue: 0.55, alpha: 1)
        movesLabel.attributedText = Chrome.text("\(moves)", font: Chrome.numberFont(size: 28),
                                                color: moves <= 3 ? low : .white)
        goalLabel.attributedText = Chrome.text(String(localized: "sweets.goal \(goal)"),
                                               font: Chrome.textFont(size: 12),
                                               color: UIColor(white: 1, alpha: 0.9))
        let inset = barRect.insetBy(dx: 2, dy: 2)
        let width = max(inset.height, inset.width * progress)
        let fill = CGRect(x: inset.minX, y: inset.minY, width: width, height: inset.height)
        let path = CGMutablePath()
        path.addRoundedRect(in: fill, cornerWidth: inset.height / 2, cornerHeight: inset.height / 2)
        bar.path = path
        bar.isHidden = progress <= 0
        bar.removeAllChildren()
        let shine = SKShapeNode(rect: CGRect(x: fill.minX + 4, y: fill.midY + 0.5, width: max(0, fill.width - 8),
                                             height: 2.5), cornerRadius: 1.25)
        shine.fillColor = UIColor(white: 1, alpha: 0.55)
        shine.strokeColor = .clear
        bar.addChild(shine)
    }
}

/// Textures and effect nodes for the candy-shop match-3.
enum SweetsStyle {
    private static let kinds = ["sweet_red", "sweet_orange", "sweet_yellow", "sweet_blue", "sweet_purple",
                                "sweet_pink"].map { SKTexture(imageNamed: $0) }
    private static let bomb = SKTexture(imageNamed: "sweet_bomb")
    static let wrap = SKTexture(imageNamed: "sweet_wrap")
    static let goalColor = UIColor(red: 1, green: 0.62, blue: 0.75, alpha: 1)
    static let plate = GameID.sweets.plateColor

    static func texture(for sweet: SweetsRules.Sweet) -> SKTexture {
        sweet.kind.map { kinds[$0] } ?? bomb
    }

    /// Share of the sweet's square to draw it at. The caramel block fills
    /// its whole square, and full size it outweighed every round or narrow
    /// sweet on the board.
    static func fill(for sweet: SweetsRules.Sweet) -> CGFloat {
        sweet.kind == 2 ? 0.86 : 1
    }

    /// Three white bands edged in the sprites' ink, so they read on the pale
    /// caramel as well as the dark grape.
    static let stripes = render(CGSize(width: 64, height: 64)) { context in
        for center in [18.0, 32.0, 46.0] {
            let band = CGRect(x: -4, y: center - 4, width: 72, height: 8)
            context.setFillColor(Chrome.ink.withAlphaComponent(0.85).cgColor)
            context.fill(band.insetBy(dx: 0, dy: -2))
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

    /// The counter-top tray under the sweets, drawn like the sprites: a
    /// polished wooden rim with a lit top edge and the shared dark outline,
    /// a soft shadow on the counter, and an opaque checker of cream and
    /// caramel squares inside, so nothing behind the board shows through and
    /// empty cells read mid-cascade.
    static func board(_ rect: CGRect, cell: CGFloat) -> SKNode {
        let rim: CGFloat = 11
        let pad: CGFloat = 8
        let outer = rect.insetBy(dx: -rim, dy: -rim)
        let canvas = outer.insetBy(dx: -pad, dy: -pad)
        let columns = Int((rect.width / cell).rounded())
        let rows = Int((rect.height / cell).rounded())
        let image = UIGraphicsImageRenderer(size: canvas.size).image { context in
            let cg = context.cgContext
            let frame = CGRect(x: pad, y: pad, width: outer.width, height: outer.height)
            let well = frame.insetBy(dx: rim, dy: rim)
            cg.setFillColor(Chrome.ink.withAlphaComponent(0.4).cgColor)
            cg.addPath(CGPath(roundedRect: frame.offsetBy(dx: 0, dy: 6), cornerWidth: 20, cornerHeight: 20,
                              transform: nil))
            cg.fillPath()
            let body = CGPath(roundedRect: frame, cornerWidth: 20, cornerHeight: 20, transform: nil)
            cg.setFillColor(UIColor(red: 0.62, green: 0.33, blue: 0.2, alpha: 1).cgColor)
            cg.addPath(body)
            cg.fillPath()
            cg.saveGState()
            cg.addPath(body)
            cg.clip()
            cg.setFillColor(UIColor(red: 0.8, green: 0.5, blue: 0.3, alpha: 1).cgColor)
            cg.fill(CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: rim * 0.55))
            cg.setFillColor(UIColor(red: 0.45, green: 0.22, blue: 0.13, alpha: 1).cgColor)
            cg.fill(CGRect(x: frame.minX, y: frame.maxY - rim * 0.45, width: frame.width, height: rim * 0.45))
            cg.restoreGState()
            cg.setStrokeColor(Chrome.ink.cgColor)
            cg.setLineWidth(Chrome.outline)
            cg.addPath(body)
            cg.strokePath()
            drawWell(well, cell: cell, columns: columns, rows: rows, on: cg)
        }
        let tray = SKSpriteNode(texture: SKTexture(image: image), size: canvas.size)
        tray.position = CGPoint(x: canvas.midX, y: canvas.midY)
        tray.zPosition = 1
        return tray
    }

    /// The checker of cream and caramel squares, shaded under the rim.
    private static func drawWell(_ well: CGRect, cell: CGFloat, columns: Int, rows: Int, on cg: CGContext) {
        let cream = UIColor(red: 1, green: 0.95, blue: 0.86, alpha: 1)
        let caramel = UIColor(red: 0.98, green: 0.85, blue: 0.68, alpha: 1)
        for row in 0..<rows {
            for column in 0..<columns {
                cg.setFillColor(((row + column) % 2 == 0 ? cream : caramel).cgColor)
                // UIKit counts rows down; row 0 is the board's bottom.
                cg.fill(CGRect(x: well.minX + CGFloat(column) * cell, y: well.maxY - CGFloat(row + 1) * cell,
                               width: cell, height: cell))
            }
        }
        let shade = [Chrome.ink.withAlphaComponent(0.28).cgColor, Chrome.ink.withAlphaComponent(0).cgColor]
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: shade as CFArray,
                                     locations: [0, 1]) {
            cg.saveGState()
            cg.clip(to: well)
            cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: well.minY),
                                  end: CGPoint(x: 0, y: well.minY + 10), options: [])
            cg.drawLinearGradient(gradient, start: CGPoint(x: well.minX, y: 0),
                                  end: CGPoint(x: well.minX + 6, y: 0), options: [])
            cg.restoreGState()
        }
        cg.setStrokeColor(Chrome.ink.cgColor)
        cg.setLineWidth(2)
        cg.stroke(well)
    }

    /// "+120" rising off the sweets that earned it.
    static func floatingText(_ text: String, at position: CGPoint) -> SKNode {
        let label = Chrome.label(text, font: Chrome.numberFont(size: 22))
        label.position = position
        label.zPosition = 35
        label.run(.sequence([.group([.moveBy(x: 0, y: 34, duration: 0.8),
                                     .sequence([.wait(forDuration: 0.4), .fadeOut(withDuration: 0.4)])]),
                             .removeFromParent()]))
        return label
    }

    /// Centered announcement on a sticker plate: cascade cheers, bonus
    /// moves, shuffle, the end.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval,
                       fill: UIColor = plate) -> SKNode {
        let banner = Chrome.banner(text, fill: fill, at: position, duration: duration)
        banner.zPosition = 40
        return banner
    }

    private static func render(_ size: CGSize, draw: (CGContext) -> Void) -> SKTexture {
        SKTexture(image: UIGraphicsImageRenderer(size: size).image { draw($0.cgContext) })
    }
}
