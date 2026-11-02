import SpriteKit
import UIKit

/// The wooden board on the stone table, and everything drawn on it: grid,
/// stones, the finger's preview and crosshair, the computer's glow, the
/// forbidden ✕ marks and the red line through a five. Built in scene
/// coordinates; `origin` is the bottom-left point.
final class GomokuBoard: SKNode {
    typealias Stone = GomokuRules.Stone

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

    init(origin: CGPoint, spacing: CGFloat) {
        self.origin = origin
        self.spacing = spacing
        let side = spacing * CGFloat(GomokuRules.size - 1)
        let margin = spacing * 0.8
        rect = CGRect(x: origin.x - margin, y: origin.y - margin, width: side + 2 * margin, height: side + 2 * margin)
        let radius = spacing * 0.46
        textures = [.black: GomokuStyle.stoneTexture(.black, radius: radius),
                    .white: GomokuStyle.stoneTexture(.white, radius: radius)]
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
        preview.size = CGSize(width: radius * 2, height: radius * 2)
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
        node.size = preview.size
        node.position = position(of: point)
        node.setScale(1.18)
        node.run(.scale(to: 1, duration: 0.08))
        stones.addChild(node)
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
        marks.removeAllChildren()
        winLine.removeAllActions()
        winLine.path = nil
        showPreview(nil, .black)
        showGlow(nil)
    }
}

/// "● You vs Grandpa ○" on a paper label; whoever's turn it is gets their
/// half ringed in red.
final class GomokuHUD: SKNode {
    typealias Stone = GomokuRules.Stone

    private let halves = [SKShapeNode(), SKShapeNode()]
    private let names = [GomokuStyle.versus.label(size: 16), GomokuStyle.versus.label(size: 16)]
    private let stones: [SKSpriteNode]
    private let textures: [Stone: SKTexture]
    private let nameRoom: CGFloat

    init(width: CGFloat, centerY: CGFloat) {
        let pillWidth = min(width - 32, 370)
        let middle = width / 2
        let left = middle - pillWidth / 2
        let right = middle + pillWidth / 2
        textures = [.black: GomokuStyle.stoneTexture(.black, radius: 11),
                    .white: GomokuStyle.stoneTexture(.white, radius: 11)]
        stones = [SKSpriteNode(texture: textures[.black]), SKSpriteNode(texture: textures[.white])]
        nameRoom = pillWidth / 2 - 72
        super.init()
        let pill = GomokuStyle.versus.card(CGRect(x: left, y: centerY - 26, width: pillWidth, height: 52))
        pill.zPosition = 20
        addChild(pill)
        let versus = GomokuStyle.versus.label(size: 14, color: GomokuStyle.ink.withAlphaComponent(0.5))
        versus.text = "vs"
        versus.position = CGPoint(x: middle, y: centerY)
        let half = pillWidth / 2 - 24
        halves[0].path = CGPath(roundedRect: CGRect(x: left + 5, y: centerY - 21, width: half, height: 42),
                                cornerWidth: 21, cornerHeight: 21, transform: nil)
        halves[1].path = CGPath(roundedRect: CGRect(x: right - 5 - half, y: centerY - 21, width: half, height: 42),
                                cornerWidth: 21, cornerHeight: 21, transform: nil)
        for (side, x) in [(0, left + 26), (1, right - 26)] {
            halves[side].lineWidth = 2.5
            stones[side].size = CGSize(width: 22, height: 22)
            stones[side].position = CGPoint(x: x, y: centerY)
            names[side].position = CGPoint(x: side == 0 ? x + 20 : x - 20, y: centerY)
            names[side].horizontalAlignmentMode = side == 0 ? .left : .right
        }
        for node in [versus] + names + halves + stones {
            node.zPosition = 21
            addChild(node)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The left half is the player (black, for two players), the right the
    /// opponent; `turn` nil once the game is over.
    func show(left: (stone: Stone, name: String), right: (stone: Stone, name: String), turn: Stone?) {
        for (side, entry) in [left, right].enumerated() {
            stones[side].texture = textures[entry.stone]
            names[side].text = entry.name
            names[side].setScale(1)
            names[side].setScale(min(1, nameRoom / max(1, names[side].frame.width)))
            let isTurn = turn == entry.stone
            halves[side].fillColor = isTurn ? GomokuStyle.accent.withAlphaComponent(0.12) : .clear
            halves[side].strokeColor = isTurn ? GomokuStyle.accent : .clear
            for node in [names[side], stones[side]] as [SKNode] {
                node.alpha = isTurn || turn == nil ? 1 : 0.5
            }
        }
    }
}

/// Wood, stones, temple red and the paper pieces.
enum GomokuStyle {
    static let ink = UIColor(red: 0.24, green: 0.16, blue: 0.1, alpha: 1)
    static let accent = UIColor(red: 0.78, green: 0.16, blue: 0.13, alpha: 1)
    static let glow = UIColor(red: 1, green: 0.78, blue: 0.3, alpha: 1)
    private static let paper = UIColor(red: 0.98, green: 0.95, blue: 0.87, alpha: 1)

    static let versus = VersusStyle(font: "PingFangTC-Semibold", ink: ink, paper: paper, accent: accent,
                                    cardFill: .white)

    /// The board: warm wood with faint grain and a darker rim. Drawn here,
    /// not painted into the backdrop, because the grid has to line up with
    /// the stones.
    static func wood(_ rect: CGRect) -> SKNode {
        let node = SKNode()
        let shadow = SKShapeNode(rect: rect.offsetBy(dx: 3, dy: -6), cornerRadius: 8)
        shadow.fillColor = UIColor(white: 0, alpha: 0.3)
        shadow.strokeColor = .clear
        node.addChild(shadow)
        let image = UIGraphicsImageRenderer(size: rect.size).image { context in
            let cg = context.cgContext
            let bounds = CGRect(origin: .zero, size: rect.size)
            UIColor(red: 0.86, green: 0.66, blue: 0.4, alpha: 1).setFill()
            UIBezierPath(roundedRect: bounds, cornerRadius: 8).fill()
            // Grain: long soft stripes, a little wavy.
            cg.setLineWidth(1.5)
            for index in 0..<Int(rect.height / 7) {
                let y = CGFloat(index) * 7 + 3
                let shade = index % 3 == 0 ? 0.09 : 0.04
                cg.setStrokeColor(UIColor(red: 0.55, green: 0.33, blue: 0.15, alpha: shade).cgColor)
                cg.move(to: CGPoint(x: 0, y: y))
                var x: CGFloat = 0
                while x < rect.width {
                    x += 12
                    cg.addLine(to: CGPoint(x: x, y: y + sin(x / 37 + CGFloat(index)) * 1.6))
                }
                cg.strokePath()
            }
            cg.setStrokeColor(UIColor(red: 0.45, green: 0.27, blue: 0.12, alpha: 0.6).cgColor)
            cg.setLineWidth(3)
            cg.stroke(bounds.insetBy(dx: 1.5, dy: 1.5))
        }
        let sprite = SKSpriteNode(texture: SKTexture(image: image), size: rect.size)
        sprite.position = CGPoint(x: rect.midX, y: rect.midY)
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

    /// A round stone lit from the top left, its rim a shade darker.
    static func stoneTexture(_ stone: GomokuRules.Stone, radius: CGFloat) -> SKTexture {
        let side = ceil(radius * 2)
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let cg = context.cgContext
            let bounds = CGRect(x: 0, y: 0, width: side, height: side).insetBy(dx: 0.5, dy: 0.5)
            let colors = stone == .black
                ? [UIColor(white: 0.42, alpha: 1).cgColor, UIColor(white: 0.08, alpha: 1).cgColor]
                : [UIColor(white: 1, alpha: 1).cgColor, UIColor(red: 0.84, green: 0.82, blue: 0.78, alpha: 1).cgColor]
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                            colors: colors as CFArray, locations: [0, 1]) else { return }
            cg.addEllipse(in: bounds)
            cg.clip()
            let light = CGPoint(x: side * 0.35, y: side * 0.3)
            cg.drawRadialGradient(gradient, startCenter: light, startRadius: 0,
                                  endCenter: CGPoint(x: side / 2, y: side / 2), endRadius: side * 0.62, options: [])
            cg.resetClip()
            cg.setStrokeColor(UIColor(white: 0, alpha: stone == .black ? 0.5 : 0.25).cgColor)
            cg.setLineWidth(1)
            cg.strokeEllipse(in: bounds)
        }
        return SKTexture(image: image)
    }

    /// The stone pair or single stone on an opponent card.
    static func cardIcon(_ stones: [GomokuRules.Stone]) -> SKNode {
        let icon = SKNode()
        for (index, stone) in stones.enumerated() {
            let sprite = SKSpriteNode(texture: stoneTexture(stone, radius: 14))
            sprite.size = CGSize(width: 28, height: 28)
            sprite.position = CGPoint(x: CGFloat(index) * 34 - CGFloat(stones.count - 1) * 17, y: 0)
            icon.addChild(sprite)
        }
        return icon
    }
}

extension GomokuStyle {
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
