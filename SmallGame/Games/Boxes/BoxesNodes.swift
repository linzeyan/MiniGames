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
    private var tints: [Int: SKSpriteNode] = [:]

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

    /// A pen stroke from one dot to the other, by hand: a slight bow, heavier
    /// where the pen lands and thinning as it lifts, the same every time for
    /// the same line.
    func draw(_ line: Int, by player: BoxesRules.Player) {
        let (start, end) = ends(of: line)
        let hand = BoxesStyle.Hand(seed: line)
        let stroke = SKShapeNode()
        stroke.fillColor = BoxesStyle.pen(player)
        stroke.strokeColor = .clear
        stroke.zPosition = 3
        let bleed = SKShapeNode()
        bleed.fillColor = BoxesStyle.pen(player).withAlphaComponent(0.18)
        bleed.strokeColor = .clear
        bleed.zPosition = -0.1
        stroke.addChild(bleed)
        ink.addChild(stroke)
        stroke.run(.customAction(withDuration: 0.12) { node, elapsed in
            let step = min(1, elapsed / 0.12)
            (node as? SKShapeNode)?.path = hand.line(from: start, to: end, width: BoxesStyle.lineWidth, upTo: step)
            bleed.path = hand.line(from: start, to: end, width: BoxesStyle.lineWidth + 3, upTo: step)
        })
    }

    /// The winner's mark written into `box`, once the closing stroke is down:
    /// the square takes the pen's tint with a little bounce, the mark is
    /// written, and a few drops of ink fly off the pen.
    func claim(_ box: Int, by player: BoxesRules.Player) {
        let center = BoxesRules.center(of: box)
        let position = CGPoint(x: origin.x + CGFloat(center.x) * spacing, y: origin.y + CGFloat(center.y) * spacing)
        let tint = SKSpriteNode(color: BoxesStyle.pen(player).withAlphaComponent(0.16),
                                size: CGSize(width: spacing - 6, height: spacing - 6))
        tint.position = position
        tint.alpha = 0
        let still = UIAccessibility.isReduceMotionEnabled
        tint.setScale(still ? 1 : 1.18)
        tint.run(.sequence([.wait(forDuration: 0.12),
                            .group([.fadeIn(withDuration: 0.15), .scale(to: 1, duration: 0.15)])]))
        ink.addChild(tint)
        tints[box] = tint
        let size = spacing * 0.27
        let mark = BoxesStyle.mark(player, size: size, progress: 0, seed: box)
        // Nothing until the pen moves: a zero-length stroke with round caps
        // would show as a dot.
        mark.path = nil
        mark.position = position
        mark.zPosition = 5
        ink.addChild(mark)
        mark.run(.sequence([.wait(forDuration: 0.12), BoxesStyle.write(player, size: size, seed: box)]))
        guard !still else { return }
        for index in 0..<4 {
            let drop = SKShapeNode(circleOfRadius: CGFloat(1.5 + Double(index % 2)))
            drop.fillColor = BoxesStyle.pen(player)
            drop.strokeColor = .clear
            drop.position = position
            drop.zPosition = 5
            drop.alpha = 0
            let angle = CGFloat(index) * .pi / 2 + CGFloat(box % 5) * 0.4
            let fly = SKAction.moveBy(x: cos(angle) * size * 1.4, y: sin(angle) * size * 1.4, duration: 0.18)
            fly.timingMode = .easeOut
            drop.run(.sequence([.wait(forDuration: 0.34), .fadeIn(withDuration: 0.01), fly,
                                .fadeOut(withDuration: 0.25), .removeFromParent()]))
            ink.addChild(drop)
        }
    }

    /// The winner's boxes light up one after another at the end of a game.
    func cheer(_ boxes: [Int]) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        for (index, box) in boxes.enumerated() {
            guard let tint = tints[box] else { continue }
            let flash = SKSpriteNode(color: tint.color.withAlphaComponent(0.45), size: tint.size)
            flash.position = tint.position
            flash.alpha = 0
            flash.zPosition = 4
            ink.addChild(flash)
            let delay = SKAction.wait(forDuration: 0.05 * Double(index))
            flash.run(.sequence([delay, .fadeIn(withDuration: 0.06), .fadeOut(withDuration: 0.3), .removeFromParent()]))
            tint.run(.sequence([delay, .scale(to: 1.12, duration: 0.08), .scale(to: 1, duration: 0.14)]))
        }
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
        tints = [:]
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

/// "○ You 3 : 5 Class Leader ✕" on a paper plate with the opponent's face
/// beside their name; whoever's turn it is gets their half circled in
/// their pen.
final class BoxesHUD: SKNode {
    private static let faceSize: CGFloat = 46
    private let halves = [SKShapeNode(), SKShapeNode()]
    private let scores = [ChromeLabel(), ChromeLabel()]
    /// Ink on the paper plate: no outline.
    private let names = [SKLabelNode(), SKLabelNode()]
    private let marks: [SKShapeNode]
    private let face = SKSpriteNode(texture: nil, size: CGSize(width: faceSize, height: faceSize))
    private let right: CGFloat
    private let middle: CGFloat
    /// Width a name may take between its mark and a two-digit score.
    private let nameRoom: CGFloat

    init(width: CGFloat, centerY: CGFloat) {
        let plateWidth = min(width - 28, 374)
        middle = width / 2
        let left = middle - plateWidth / 2
        right = middle + plateWidth / 2
        marks = [BoxesStyle.mark(.circle, size: 10, progress: 1), BoxesStyle.mark(.cross, size: 8, progress: 1)]
        nameRoom = plateWidth / 2 - 98
        super.init()
        let plate = Chrome.plateNode(size: CGSize(width: plateWidth, height: 58),
                                     fill: BoxesStyle.paperColor, radius: 22)
        plate.position = CGPoint(x: middle, y: centerY)
        plate.zPosition = 20
        addChild(plate)
        let colon = SKLabelNode()
        colon.attributedText = Chrome.text(":", font: Chrome.numberFont(size: 24), color: BoxesStyle.ink)
        colon.verticalAlignmentMode = .center
        colon.position = CGPoint(x: middle, y: centerY + 1)
        let half = plateWidth / 2 - 12
        halves[0].path = CGPath(roundedRect: CGRect(x: left + 6, y: centerY - 22, width: half, height: 44),
                                cornerWidth: 22, cornerHeight: 22, transform: nil)
        halves[1].path = CGPath(roundedRect: CGRect(x: right - 6 - half, y: centerY - 22, width: half, height: 44),
                                cornerWidth: 22, cornerHeight: 22, transform: nil)
        for (side, x) in [(0, left + 26), (1, right - 24)] {
            halves[side].lineWidth = 2.5
            marks[side].position = CGPoint(x: x, y: centerY)
            names[side].position = CGPoint(x: side == 0 ? x + 18 : x - 18, y: centerY)
            scores[side].position = CGPoint(x: side == 0 ? middle - 18 : middle + 18, y: centerY)
            scores[side].horizontalAlignmentMode = side == 0 ? .right : .left
            names[side].horizontalAlignmentMode = side == 0 ? .left : .right
            for label in [scores[side], names[side]] {
                label.verticalAlignmentMode = .center
            }
        }
        face.position = CGPoint(x: right - 30, y: centerY + 4)
        face.zPosition = 22
        addChild(face)
        for node in [colon] + names + scores as [SKNode] {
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

    /// `opponent` nil is two players: no names, just the marks.
    func show(_ board: BoxesRules.Board, opponent: BoxesRules.Opponent?, isPlaying: Bool) {
        let players: [BoxesRules.Player] = [.circle, .cross]
        face.texture = opponent.flatMap(BoxesStyle.face)
        face.isHidden = face.texture == nil
        // With a face, the ✕ moves in beside it and the name beside that.
        marks[1].position.x = face.isHidden ? right - 24 : right - 66
        names[1].position.x = marks[1].position.x - 16
        let nameFont = Chrome.textFont(size: 15)
        names[0].attributedText = Chrome.text(opponent == nil ? "" : String(localized: "boxes.you"), font: nameFont,
                                              color: BoxesStyle.ink)
        names[1].attributedText = Chrome.text(opponent.map(BoxesStyle.name) ?? "",
                                              font: nameFont, color: BoxesStyle.ink)
        // "Class Leader" runs longer than any Chinese name: squeeze it to fit.
        let room = face.isHidden ? nameRoom : nameRoom - 42
        for (index, name) in names.enumerated() {
            name.setScale(1)
            name.setScale(min(1, (index == 0 ? nameRoom : room) / max(1, name.frame.width)))
        }
        for (side, player) in players.enumerated() {
            let isTurn = isPlaying && board.turn == player
            scores[side].attributedText = Chrome.text("\(board.score(player))", font: Chrome.numberFont(size: 28),
                                                      color: BoxesStyle.pen(player))
            halves[side].fillColor = isTurn ? BoxesStyle.pen(player).withAlphaComponent(0.14) : .clear
            halves[side].strokeColor = isTurn ? BoxesStyle.pen(player) : .clear
            var parts: [SKNode] = [scores[side], names[side], marks[side]]
            if side == 1 { parts.append(face) }
            for node in parts {
                node.alpha = isTurn || !isPlaying ? 1 : 0.5
            }
        }
    }
}
