import SpriteKit
import UIKit

/// The wooden board on the stone table, and everything drawn on it: grid,
/// stones, the finger's preview and crosshair, the computer's glow, the
/// forbidden ✕ marks and the red line through a five. Built in scene
/// coordinates; `origin` is the bottom-left point.
final class GomokuBoard: SKNode {
    typealias Stone = GomokuRules.Stone

    /// The wood round the grid, in point spacings: room for an edge stone
    /// (0.46) and the rim, and no more, so the board fits a 402 pt screen.
    static let frameMargin: CGFloat = 0.6

    let origin: CGPoint
    let spacing: CGFloat
    /// The wood, a margin round the grid.
    let rect: CGRect
    /// Hidden while the picker's cards lie on the board.
    let grid: SKSpriteNode
    private let stones = SKNode()
    private let marks = SKNode()
    private let preview = SKSpriteNode()
    private let crosshair = SKShapeNode()
    private let glow: SKShapeNode
    private let winLine = SKShapeNode()
    private let textures: [Stone: SKTexture]
    private let stoneSize: CGSize
    private var placed: [Int: SKSpriteNode] = [:]

    init(origin: CGPoint, spacing: CGFloat) {
        self.origin = origin
        self.spacing = spacing
        let side = spacing * CGFloat(GomokuRules.size - 1)
        let margin = spacing * Self.frameMargin
        rect = CGRect(x: origin.x - margin, y: origin.y - margin, width: side + 2 * margin, height: side + 2 * margin)
        let radius = spacing * 0.46
        textures = [.black: GomokuStyle.stoneTexture(.black, radius: radius),
                    .white: GomokuStyle.stoneTexture(.white, radius: radius)]
        stoneSize = GomokuStyle.stoneCanvas(radius: radius)
        glow = SKShapeNode(circleOfRadius: radius + 3)
        grid = GomokuStyle.grid(rect, origin: origin, spacing: spacing)
        super.init()
        addChild(GomokuStyle.wood(rect))
        addChild(grid)
        crosshair.strokeColor = GomokuStyle.accent.withAlphaComponent(0.45)
        crosshair.lineWidth = 2
        crosshair.zPosition = 1
        crosshair.isHidden = true
        addChild(crosshair)
        marks.zPosition = 2
        addChild(marks)
        stones.zPosition = 3
        addChild(stones)
        glow.strokeColor = GomokuStyle.glow
        glow.lineWidth = 3.5
        glow.glowWidth = 4
        glow.zPosition = 4
        glow.isHidden = true
        // The computer's last stone breathes, so a move made in a blink is
        // still found at a glance.
        glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.35, duration: 0.5), .fadeAlpha(to: 1, duration: 0.5)])))
        addChild(glow)
        preview.size = stoneSize
        preview.alpha = 0.5
        preview.zPosition = 5
        preview.isHidden = true
        addChild(preview)
        winLine.strokeColor = GomokuStyle.accent
        winLine.lineWidth = 5
        winLine.lineCap = .round
        winLine.zPosition = 6
        addChild(winLine)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func position(of point: Int) -> CGPoint {
        CGPoint(x: origin.x + CGFloat(point % GomokuRules.size) * spacing,
                y: origin.y + CGFloat(point / GomokuRules.size) * spacing)
    }

    /// A scene point in point spacings from the bottom-left point, as the
    /// rules measure a finger.
    func points(at location: CGPoint) -> (x: Double, y: Double) {
        (Double((location.x - origin.x) / spacing), Double((location.y - origin.y) / spacing))
    }

    /// A stone set down with a small settle.
    func place(_ point: Int, _ stone: Stone) {
        let node = SKSpriteNode(texture: textures[stone])
        node.size = stoneSize
        node.position = position(of: point)
        node.setScale(1.18)
        node.run(.scale(to: 1, duration: 0.08))
        stones.addChild(node)
        placed[point] = node
    }

    /// The faint stone under a finger and the lines through it, across the
    /// whole board: the finger hides the stone, the lines reach past it.
    func showPreview(_ point: Int?, _ stone: Stone) {
        preview.isHidden = point == nil
        crosshair.isHidden = point == nil
        guard let point else { return }
        let center = position(of: point)
        preview.texture = textures[stone]
        preview.position = center
        let far = spacing * CGFloat(GomokuRules.size - 1)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: origin.x, y: center.y))
        path.addLine(to: CGPoint(x: origin.x + far, y: center.y))
        path.move(to: CGPoint(x: center.x, y: origin.y))
        path.addLine(to: CGPoint(x: center.x, y: origin.y + far))
        crosshair.path = path
    }

    func showGlow(_ point: Int?) {
        glow.isHidden = point == nil
        if let point { glow.position = position(of: point) }
    }

    /// A small ✕ on each point black may not play.
    func showForbidden(_ points: [Int]) {
        marks.removeAllChildren()
        let size = spacing * 0.2
        for point in points {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -size, y: -size))
            path.addLine(to: CGPoint(x: size, y: size))
            path.move(to: CGPoint(x: -size, y: size))
            path.addLine(to: CGPoint(x: size, y: -size))
            let mark = SKShapeNode(path: path)
            mark.strokeColor = GomokuStyle.accent
            mark.lineWidth = 2.5
            mark.lineCap = .round
            mark.position = position(of: point)
            marks.addChild(mark)
        }
    }

    /// The red pen line through a five, drawn from one end to the other.
    func drawWin(_ row: [Int]) {
        guard let first = row.first, let last = row.last else { return }
        let start = position(of: first)
        let end = position(of: last)
        // Past the end stones' centers, so the line reads as through them.
        let reach = spacing * 0.35 / max(1, hypot(end.x - start.x, end.y - start.y))
        let from = CGPoint(x: start.x - (end.x - start.x) * reach, y: start.y - (end.y - start.y) * reach)
        let to = CGPoint(x: end.x + (end.x - start.x) * reach, y: end.y + (end.y - start.y) * reach)
        if !UIAccessibility.isReduceMotionEnabled {
            for (step, point) in row.enumerated() {
                placed[point]?.run(.sequence([.wait(forDuration: 0.3 + 0.07 * Double(step)),
                                              .scale(to: 1.2, duration: 0.09), .scale(to: 1, duration: 0.14)]))
            }
        }
        winLine.run(.customAction(withDuration: 0.3) { node, elapsed in
            let step = min(1, elapsed / 0.3)
            let path = CGMutablePath()
            path.move(to: from)
            path.addLine(to: CGPoint(x: from.x + (to.x - from.x) * step, y: from.y + (to.y - from.y) * step))
            (node as? SKShapeNode)?.path = path
        })
    }

    /// An empty board: what the opponent cards are laid on.
    func clear() {
        stones.removeAllChildren()
        placed = [:]
        marks.removeAllChildren()
        winLine.removeAllActions()
        winLine.path = nil
        showPreview(nil, .black)
        showGlow(nil)
    }
}

/// Wood, stones, temple red and the paper pieces.
enum GomokuStyle {
    static let ink = UIColor(red: 0.24, green: 0.16, blue: 0.1, alpha: 1)
    static let accent = UIColor(red: 0.78, green: 0.16, blue: 0.13, alpha: 1)
    static let glow = UIColor(red: 1, green: 0.78, blue: 0.3, alpha: 1)
    /// The HUD plate of the side that isn't moving: dark board wood.
    static let wait = UIColor(red: 0.42, green: 0.27, blue: 0.15, alpha: 1)
    private static let paper = UIColor(red: 0.98, green: 0.95, blue: 0.87, alpha: 1)

    static let versus = VersusStyle(ink: ink, paper: paper, accent: accent, cardFill: .white,
                                    plate: GameID.gomoku.plateColor)

    /// The board: a painted kaya top (bg_gomoku_board) clipped to a rounded
    /// square with an ink outline and a darker side edge below it, lying on
    /// the stone with a soft shadow. Grid and stones are drawn over it,
    /// because they have to line up.
    static func wood(_ rect: CGRect) -> SKNode {
        let node = SKNode()
        let edge: CGFloat = 7
        let shadow = Chrome.shadow(width: rect.width * 1.14, height: rect.height * 1.12, alpha: 0.42)
        shadow.position = CGPoint(x: rect.midX + 4, y: rect.midY - edge - 6)
        node.addChild(shadow)
        let top = UIImage(named: "bg_gomoku_board.jpg") ?? UIImage()
        let pad = Chrome.outline
        let canvas = CGSize(width: rect.width + 2 * pad, height: rect.height + edge + 2 * pad)
        let image = UIGraphicsImageRenderer(size: canvas).image { context in
            let cg = context.cgContext
            let face = CGRect(x: pad, y: pad, width: rect.width, height: rect.height)
            let corner: CGFloat = 10
            let side = UIBezierPath(roundedRect: face.offsetBy(dx: 0, dy: edge), cornerRadius: corner)
            cg.setFillColor(UIColor(red: 0.5, green: 0.3, blue: 0.13, alpha: 1).cgColor)
            cg.addPath(side.cgPath)
            cg.fillPath()
            cg.setStrokeColor(Chrome.ink.cgColor)
            cg.setLineWidth(Chrome.outline)
            cg.addPath(side.cgPath)
            cg.strokePath()
            let path = UIBezierPath(roundedRect: face, cornerRadius: corner)
            cg.saveGState()
            cg.addPath(path.cgPath)
            cg.clip()
            top.draw(in: face)
            cg.setFillColor(UIColor(white: 1, alpha: 0.08).cgColor)
            cg.fill(CGRect(x: face.minX, y: face.minY, width: face.width, height: face.height * 0.35))
            cg.setStrokeColor(UIColor(red: 0.45, green: 0.25, blue: 0.08, alpha: 0.35).cgColor)
            cg.setLineWidth(5)
            cg.addPath(UIBezierPath(roundedRect: face.insetBy(dx: 2.5, dy: 2.5), cornerRadius: corner).cgPath)
            cg.strokePath()
            cg.restoreGState()
            cg.setStrokeColor(Chrome.ink.cgColor)
            cg.setLineWidth(Chrome.outline)
            cg.addPath(path.cgPath)
            cg.strokePath()
        }
        let sprite = SKSpriteNode(texture: SKTexture(image: image), size: canvas)
        sprite.position = CGPoint(x: rect.midX, y: rect.midY - edge / 2)
        node.addChild(sprite)
        return node
    }

    /// The grid and star points, a sprite of their own so the picker can
    /// lay its cards on bare wood: lines through the title made 一 read as
    /// one more grid line.
    static func grid(_ rect: CGRect, origin: CGPoint, spacing: CGFloat) -> SKSpriteNode {
        let image = UIGraphicsImageRenderer(size: rect.size).image { context in
            let cg = context.cgContext
            // UIKit counts y downward; the grid is symmetric, so only the
            // offset of the first line matters.
            let start = CGPoint(x: origin.x - rect.minX, y: origin.y - rect.minY)
            let span = spacing * CGFloat(GomokuRules.size - 1)
            cg.setStrokeColor(ink.withAlphaComponent(0.8).cgColor)
            for line in 0..<GomokuRules.size {
                let offset = CGFloat(line) * spacing
                cg.setLineWidth(line == 0 || line == GomokuRules.size - 1 ? 2 : 1)
                cg.move(to: CGPoint(x: start.x + offset, y: start.y))
                cg.addLine(to: CGPoint(x: start.x + offset, y: start.y + span))
                cg.move(to: CGPoint(x: start.x, y: start.y + offset))
                cg.addLine(to: CGPoint(x: start.x + span, y: start.y + offset))
                cg.strokePath()
            }
            ink.setFill()
            for (x, y) in [(3, 3), (11, 3), (7, 7), (3, 11), (11, 11)] {
                let center = CGPoint(x: start.x + CGFloat(x) * spacing, y: start.y + CGFloat(y) * spacing)
                cg.fillEllipse(in: CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6))
            }
        }
        let sprite = SKSpriteNode(texture: SKTexture(image: image), size: rect.size)
        sprite.position = CGPoint(x: rect.midX, y: rect.midY)
        return sprite
    }

    /// The canvas a stone of `radius` is drawn on: room for its shadow.
    static func stoneCanvas(radius: CGFloat) -> CGSize {
        let side = ceil(radius * 2 + radius * 0.7)
        return CGSize(width: side, height: side)
    }

    /// A round stone lit from the top left, its rim a shade darker, casting a
    /// soft shadow down and to the right onto the board.
    static func stoneTexture(_ stone: GomokuRules.Stone, radius: CGFloat) -> SKTexture {
        let canvas = stoneCanvas(radius: radius)
        let image = UIGraphicsImageRenderer(size: canvas).image { context in
            let cg = context.cgContext
            let side = radius * 2
            let bounds = CGRect(x: (canvas.width - side) / 2, y: (canvas.height - side) / 2, width: side, height: side)
                .insetBy(dx: 0.5, dy: 0.5)
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: radius * 0.12, height: radius * 0.2), blur: radius * 0.3,
                         color: UIColor(white: 0, alpha: 0.55).cgColor)
            cg.setFillColor(UIColor(white: stone == .black ? 0.1 : 0.85, alpha: 1).cgColor)
            cg.fillEllipse(in: bounds)
            cg.restoreGState()
            let colors = stone == .black
                ? [UIColor(white: 0.46, alpha: 1).cgColor, UIColor(white: 0.07, alpha: 1).cgColor]
                : [UIColor(white: 1, alpha: 1).cgColor, UIColor(red: 0.82, green: 0.8, blue: 0.75, alpha: 1).cgColor]
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                            colors: colors as CFArray, locations: [0, 1]) else { return }
            cg.saveGState()
            cg.addEllipse(in: bounds)
            cg.clip()
            let light = CGPoint(x: bounds.minX + side * 0.35, y: bounds.minY + side * 0.3)
            cg.drawRadialGradient(gradient, startCenter: light, startRadius: 0,
                                  endCenter: CGPoint(x: bounds.midX, y: bounds.midY), endRadius: side * 0.62,
                                  options: [])
            cg.setFillColor(UIColor(white: 1, alpha: stone == .black ? 0.28 : 0.7).cgColor)
            cg.fillEllipse(in: CGRect(x: bounds.minX + side * 0.2, y: bounds.minY + side * 0.14,
                                      width: side * 0.28, height: side * 0.16))
            cg.restoreGState()
            cg.setStrokeColor(UIColor(white: 0, alpha: stone == .black ? 0.7 : 0.4).cgColor)
            cg.setLineWidth(1.2)
            cg.strokeEllipse(in: bounds)
        }
        return SKTexture(image: image)
    }

    /// The neighbor's face on an opponent card.
    static func cardFace(_ opponent: GomokuRules.Opponent) -> SKNode {
        guard let face = face(of: opponent) else { return cardIcon([.black, .white]) }
        let sprite = SKSpriteNode(imageNamed: face)
        sprite.size = CGSize(width: 50, height: 50)
        sprite.position = CGPoint(x: 0, y: -2)
        return sprite
    }

    /// The stone pair or single stone on an opponent card.
    static func cardIcon(_ stones: [GomokuRules.Stone]) -> SKNode {
        let icon = SKNode()
        for (index, stone) in stones.enumerated() {
            let sprite = SKSpriteNode(texture: stoneTexture(stone, radius: 14))
            sprite.size = stoneCanvas(radius: 14)
            sprite.position = CGPoint(x: CGFloat(index) * 34 - CGFloat(stones.count - 1) * 17, y: 0)
            icon.addChild(sprite)
        }
        return icon
    }
}

extension GomokuStyle {
    /// The sprite of a computer opponent's face; nil for a friend.
    static func face(of opponent: GomokuRules.Opponent) -> String? {
        switch opponent {
        case .kid: "gomoku_kid"
        case .grocer: "gomoku_grocer"
        case .grandpa: "gomoku_grandpa"
        case .friend: nil
        }
    }

    static func name(of opponent: GomokuRules.Opponent) -> String {
        switch opponent {
        case .kid: String(localized: "gomoku.opponent.kid")
        case .grocer: String(localized: "gomoku.opponent.grocer")
        case .grandpa: String(localized: "gomoku.opponent.grandpa")
        case .friend: String(localized: "gomoku.opponent.friend")
        }
    }

    static func level(of opponent: GomokuRules.Opponent) -> String {
        switch opponent {
        case .kid: String(localized: "versus.level.easy")
        case .grocer: String(localized: "versus.level.normal")
        case .grandpa: String(localized: "versus.level.hard")
        case .friend: String(localized: "versus.level.two_players")
        }
    }
}
