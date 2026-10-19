import SpriteKit
import UIKit

/// The page of the math exercise book the game is played on: graph paper,
/// the dots, the pen lines and the marks in won boxes. Built in scene
/// coordinates; `origin` is the bottom-left dot.
final class BoxesPage: SKNode {
    let origin: CGPoint
    let spacing: CGFloat
    /// The paper, a margin round the dots.
    let sheet: CGRect
    /// Lines and marks drawn this game; `clear(showingDots:)` empties it.
    private let ink = SKNode()
    private let preview = SKShapeNode()
    private let glow = SKShapeNode()
    private let dots = SKNode()

    init(origin: CGPoint, spacing: CGFloat) {
        self.origin = origin
        self.spacing = spacing
        let side = spacing * CGFloat(BoxesRules.size)
        let margin = spacing * 0.3
        sheet = CGRect(x: origin.x - margin, y: origin.y - margin, width: side + 2 * margin, height: side + 2 * margin)
        super.init()
        addChild(BoxesStyle.paper(sheet, spacing: spacing, origin: origin))
        addChild(ink)
        for (node, width) in [(preview, BoxesStyle.lineWidth), (glow, BoxesStyle.lineWidth * 3)] {
            node.lineWidth = width
            node.lineCap = .round
            node.isHidden = true
            addChild(node)
        }
        glow.zPosition = 1
        preview.zPosition = 2
        // The computer's last line breathes, so a move made in a blink is
        // still found at a glance.
        glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.25, duration: 0.5), .fadeAlpha(to: 0.6, duration: 0.5)])))
        dots.zPosition = 4
        for row in 0...BoxesRules.size {
            for column in 0...BoxesRules.size {
                let dot = SKShapeNode(circleOfRadius: 4.5)
                dot.fillColor = BoxesStyle.ink
                dot.strokeColor = .clear
                dot.position = point(x: column, y: row)
                dots.addChild(dot)
            }
        }
        addChild(dots)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func point(x: Int, y: Int) -> CGPoint {
        CGPoint(x: origin.x + CGFloat(x) * spacing, y: origin.y + CGFloat(y) * spacing)
    }

    /// A scene point in dot spacings from the bottom-left dot, as the rules
    /// measure a finger.
    func dots(at point: CGPoint) -> (x: Double, y: Double) {
        (Double((point.x - origin.x) / spacing), Double((point.y - origin.y) / spacing))
    }

    /// A pen stroke from one dot to the other.
    func draw(_ line: Int, by player: BoxesRules.Player) {
        let (start, end) = ends(of: line)
        let stroke = SKShapeNode()
        stroke.strokeColor = BoxesStyle.pen(player)
        stroke.lineWidth = BoxesStyle.lineWidth
        stroke.lineCap = .round
        stroke.zPosition = 3
        ink.addChild(stroke)
        stroke.run(.customAction(withDuration: 0.12) { node, elapsed in
            let step = min(1, elapsed / 0.12)
            let path = CGMutablePath()
            path.move(to: start)
            path.addLine(to: CGPoint(x: start.x + (end.x - start.x) * step, y: start.y + (end.y - start.y) * step))
            (node as? SKShapeNode)?.path = path
        })
    }

    /// The winner's mark written into `box`, once the closing stroke is down.
    func claim(_ box: Int, by player: BoxesRules.Player) {
        let center = BoxesRules.center(of: box)
        let position = CGPoint(x: origin.x + CGFloat(center.x) * spacing, y: origin.y + CGFloat(center.y) * spacing)
        let tint = SKSpriteNode(color: BoxesStyle.pen(player).withAlphaComponent(0.13),
                                size: CGSize(width: spacing - 6, height: spacing - 6))
        tint.position = position
        tint.alpha = 0
        tint.run(.sequence([.wait(forDuration: 0.12), .fadeIn(withDuration: 0.2)]))
        ink.addChild(tint)
        let mark = BoxesStyle.mark(player, size: spacing * 0.27, progress: 0)
        // Nothing until the pen moves: a zero-length stroke with round caps
        // would show as a dot.
        mark.path = nil
        mark.position = position
        mark.zPosition = 5
        ink.addChild(mark)
        mark.run(.sequence([.wait(forDuration: 0.12), BoxesStyle.write(player, size: spacing * 0.27)]))
    }

    /// The faint line a finger is on, in the pen of whoever is drawing.
    func showPreview(_ line: Int?, by player: BoxesRules.Player) {
        show(preview, line: line, color: BoxesStyle.pen(player).withAlphaComponent(0.35))
    }

    func showGlow(_ line: Int?, by player: BoxesRules.Player) {
        show(glow, line: line, color: BoxesStyle.pen(player))
    }

    /// Wipes this game's lines and marks. A blank page, dots and all, is
    /// what the opponent cards are laid on.
    func clear(showingDots: Bool) {
        ink.removeAllChildren()
        preview.isHidden = true
        glow.isHidden = true
        dots.isHidden = !showingDots
    }

    private func show(_ node: SKShapeNode, line: Int?, color: UIColor) {
        node.isHidden = line == nil
        guard let line else { return }
        let (start, end) = ends(of: line)
        let path = CGMutablePath()
        path.move(to: start)
        path.addLine(to: end)
        node.path = path
        node.strokeColor = color
    }

    private func ends(of line: Int) -> (CGPoint, CGPoint) {
        let (start, end) = BoxesRules.ends(of: line)
        return (point(x: start.x, y: start.y), point(x: end.x, y: end.y))
    }
}

/// "○ You 3 : 5 ✕ Class Leader" on a paper label; whoever's turn it is
/// gets their half circled in their pen.
final class BoxesHUD: SKNode {
    private let halves = [SKShapeNode(), SKShapeNode()]
    private let scores = [BoxesStyle.label(size: 24), BoxesStyle.label(size: 24)]
    private let names = [BoxesStyle.label(size: 14), BoxesStyle.label(size: 14)]
    private let marks: [SKShapeNode]
    /// Width a name may take between its mark and a two-digit score.
    private let nameRoom: CGFloat

    init(width: CGFloat, centerY: CGFloat) {
        let pillWidth = min(width - 32, 370)
        let middle = width / 2
        let left = middle - pillWidth / 2
        let right = middle + pillWidth / 2
        marks = [BoxesStyle.mark(.circle, size: 9, progress: 1), BoxesStyle.mark(.cross, size: 7, progress: 1)]
        nameRoom = pillWidth / 2 - 102
        super.init()
        let pill = BoxesStyle.card(CGRect(x: left, y: centerY - 26, width: pillWidth, height: 52))
        pill.zPosition = 20
        addChild(pill)
        let colon = BoxesStyle.label(size: 22)
        colon.text = ":"
        colon.position = CGPoint(x: middle, y: centerY + 1)
        let half = pillWidth / 2 - 14
        halves[0].path = CGPath(roundedRect: CGRect(x: left + 5, y: centerY - 21, width: half, height: 42),
                                cornerWidth: 21, cornerHeight: 21, transform: nil)
        halves[1].path = CGPath(roundedRect: CGRect(x: right - 5 - half, y: centerY - 21, width: half, height: 42),
                                cornerWidth: 21, cornerHeight: 21, transform: nil)
        for (side, x) in [(0, left + 22), (1, right - 22)] {
            halves[side].lineWidth = 2.5
            marks[side].position = CGPoint(x: x, y: centerY)
            names[side].position = CGPoint(x: side == 0 ? x + 18 : x - 18, y: centerY)
            names[side].horizontalAlignmentMode = side == 0 ? .left : .right
            scores[side].position = CGPoint(x: side == 0 ? middle - 22 : middle + 22, y: centerY)
            scores[side].horizontalAlignmentMode = side == 0 ? .right : .left
        }
        for node in [colon] + names + scores {
            node.zPosition = 21
            addChild(node)
        }
        for node in halves + marks {
            node.zPosition = 21
            addChild(node)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// `crossName` nil is two players: no names, just the marks.
    func show(_ board: BoxesRules.Board, crossName: String?, isPlaying: Bool) {
        let players: [BoxesRules.Player] = [.circle, .cross]
        names[0].text = crossName == nil ? nil : String(localized: "boxes.you")
        names[1].text = crossName
        // "Class Leader" runs longer than any Chinese name: squeeze it to fit.
        for name in names {
            name.setScale(1)
            name.setScale(min(1, nameRoom / max(1, name.frame.width)))
        }
        for (side, player) in players.enumerated() {
            let isTurn = isPlaying && board.turn == player
            scores[side].text = "\(board.score(player))"
            halves[side].fillColor = isTurn ? BoxesStyle.pen(player).withAlphaComponent(0.16) : .clear
            halves[side].strokeColor = isTurn ? BoxesStyle.pen(player) : .clear
            for node in [scores[side], names[side], marks[side]] {
                node.alpha = isTurn || !isPlaying ? 1 : 0.5
            }
        }
    }
}

/// Pens, paper and the paper-label HUD pieces.
enum BoxesStyle {
    static let lineWidth: CGFloat = 5
    static let ink = UIColor(red: 0.2, green: 0.2, blue: 0.25, alpha: 1)
    static let paperColor = UIColor(red: 0.99, green: 0.97, blue: 0.91, alpha: 1)
    private static let red = UIColor(red: 0.86, green: 0.18, blue: 0.2, alpha: 1)
    private static let blue = UIColor(red: 0.13, green: 0.36, blue: 0.84, alpha: 1)

    static func pen(_ player: BoxesRules.Player) -> UIColor {
        player == .circle ? red : blue
    }

    /// The sheet the dots sit on: cream graph paper whose faint blue grid
    /// runs at half the dot spacing through every dot, and a soft shadow on
    /// the desk. Drawn here, not painted into the backdrop, because the
    /// grid has to line up with the dots.
    static func paper(_ rect: CGRect, spacing: CGFloat, origin: CGPoint) -> SKNode {
        let node = SKNode()
        let shadow = SKShapeNode(rect: rect.offsetBy(dx: 2, dy: -4), cornerRadius: 6)
        shadow.fillColor = UIColor(white: 0, alpha: 0.22)
        shadow.strokeColor = .clear
        node.addChild(shadow)
        let step = spacing / 2
        let image = UIGraphicsImageRenderer(size: rect.size).image { context in
            paperColor.setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: rect.size), cornerRadius: 6).fill()
            let grid = context.cgContext
            grid.setStrokeColor(UIColor(red: 0.5, green: 0.68, blue: 0.9, alpha: 0.4).cgColor)
            grid.setLineWidth(1)
            // The margin is the same on every side, so the grid lines up
            // with the dots from either edge (UIKit counts y downward).
            var offset = (origin.x - rect.minX).truncatingRemainder(dividingBy: step)
            while offset < rect.width {
                grid.move(to: CGPoint(x: offset, y: 0))
                grid.addLine(to: CGPoint(x: offset, y: rect.height))
                grid.move(to: CGPoint(x: 0, y: offset))
                grid.addLine(to: CGPoint(x: rect.width, y: offset))
                offset += step
            }
            grid.strokePath()
        }
        let sprite = SKSpriteNode(texture: SKTexture(image: image), size: rect.size)
        sprite.position = CGPoint(x: rect.midX, y: rect.midY)
        node.addChild(sprite)
        return node
    }

    /// ○ or ✕, `progress` of the way through writing it: the circle runs
    /// round from just left of the top, the cross is two strokes, one after
    /// the other.
    static func markPath(_ player: BoxesRules.Player, size: CGFloat, progress: CGFloat) -> CGPath {
        let path = CGMutablePath()
        switch player {
        case .circle:
            let start = CGFloat.pi / 2 + 0.3
            path.addArc(center: .zero, radius: size, startAngle: start,
                        endAngle: start + 2 * .pi * progress, clockwise: false)
        case .cross:
            let first = min(1, progress * 2)
            let second = max(0, progress * 2 - 1)
            path.move(to: CGPoint(x: -size, y: size))
            path.addLine(to: CGPoint(x: -size + 2 * size * first, y: size - 2 * size * first))
            if second > 0 {
                path.move(to: CGPoint(x: size, y: size))
                path.addLine(to: CGPoint(x: size - 2 * size * second, y: size - 2 * size * second))
            }
        }
        return path
    }

    static func mark(_ player: BoxesRules.Player, size: CGFloat, progress: CGFloat) -> SKShapeNode {
        let node = SKShapeNode(path: markPath(player, size: size, progress: progress))
        node.strokeColor = pen(player)
        node.lineWidth = max(2.5, size / 4.5)
        node.lineCap = .round
        return node
    }

    /// Writes a mark node out stroke by stroke.
    static func write(_ player: BoxesRules.Player, size: CGFloat) -> SKAction {
        let duration = 0.22
        return .customAction(withDuration: duration) { node, elapsed in
            (node as? SKShapeNode)?.path = markPath(player, size: size, progress: min(1, elapsed / duration))
        }
    }

    /// A paper label: cream card with a soft shadow, for the HUD, the
    /// opponent cards and the result.
    static func card(_ rect: CGRect, cornerRadius: CGFloat? = nil) -> SKShapeNode {
        let radius = cornerRadius ?? rect.height / 2
        let card = SKShapeNode(rect: rect, cornerRadius: radius)
        card.fillColor = paperColor
        card.strokeColor = UIColor(white: 0, alpha: 0.12)
        card.lineWidth = 1
        let shadow = SKShapeNode(rect: rect.offsetBy(dx: 0, dy: -3), cornerRadius: radius)
        shadow.fillColor = UIColor(white: 0, alpha: 0.22)
        shadow.strokeColor = .clear
        shadow.zPosition = -1
        card.addChild(shadow)
        return card
    }

    static func label(size: CGFloat, color: UIColor = ink) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.fontSize = size
        label.fontColor = color
        label.verticalAlignmentMode = .center
        return label
    }

    /// A pill button: red-pen filled for the main action, paper otherwise.
    static func button(_ text: String, in rect: CGRect, isPrimary: Bool) -> SKShapeNode {
        let button = card(rect)
        if isPrimary {
            button.fillColor = red
            button.strokeColor = .clear
        }
        let caption = label(size: 18, color: isPrimary ? .white : ink)
        caption.text = text
        caption.position = CGPoint(x: rect.midX, y: rect.midY)
        button.addChild(caption)
        button.zPosition = 20
        return button
    }
}
