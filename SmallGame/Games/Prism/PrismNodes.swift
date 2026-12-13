import SpriteKit
import UIKit

/// One piece on a square `side` points wide: a base (gray stone when it's
/// fixed, wood when it can move), the piece's art turned to its heading, and
/// for a lantern the glow and the dots naming the color it wants.
final class PrismPieceNode: SKNode {
    let piece: PrismRules.Piece
    private(set) var turn: Int
    private let art = SKNode()
    private var lantern: SKSpriteNode?
    private var halo: SKSpriteNode?
    private(set) var isLit = false

    init(piece: PrismRules.Piece, side: CGFloat) {
        self.piece = piece
        turn = piece.turn
        super.init()
        if piece.kind.isRotatable || Self.isFilter(piece.kind) {
            let base = SKShapeNode(rectOf: CGSize(width: side - 8, height: side - 8), cornerRadius: 9)
            base.fillColor = piece.isFixed ? PrismStyle.stone : PrismStyle.wood
            base.strokeColor = UIColor(white: piece.isFixed ? 1 : 0, alpha: 0.18)
            base.lineWidth = 1
            addChild(base)
        }
        art.zRotation = Self.angle(piece.kind, turn: turn)
        addChild(art)
        draw(side: side)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func isFilter(_ kind: PrismRules.Kind) -> Bool {
        if case .filter = kind { true } else { false }
    }

    /// Art drawn level and turned here: a mirror at turn 0 is `/`, a prism
    /// and a flashlight point along their heading.
    private static func angle(_ kind: PrismRules.Kind, turn: Int) -> CGFloat {
        switch kind {
        case .mirror, .splitter: .pi / 4 - .pi / 2 * CGFloat(turn)
        case .source: .pi / 2 - .pi / 2 * CGFloat(turn)
        default: -.pi / 2 * CGFloat(turn)
        }
    }

    private func draw(side: CGFloat) {
        switch piece.kind {
        case .wall: art.addChild(sprite("prism_pot", side * 0.9))
        case .source: art.addChild(sprite("prism_flashlight", side * 0.95))
        case .mirror: art.addChild(sprite("prism_mirror", side * 1.05))
        case .splitter: art.addChild(sprite("prism_splitter", side * 1.05))
        case .prism: art.addChild(PrismStyle.prism(side: side * 0.62))
        case .filter(let color): art.addChild(PrismStyle.cellophane(color, side: side * 0.66))
        case .lantern(let color): drawLantern(color, side: side)
        }
    }

    private func sprite(_ name: String, _ side: CGFloat) -> SKSpriteNode {
        SKSpriteNode(texture: SKTexture(imageNamed: name), size: CGSize(width: side, height: side))
    }

    private func drawLantern(_ color: PrismRules.Light, side: CGFloat) {
        let halo = SKSpriteNode(texture: PrismStyle.glow, size: CGSize(width: side * 2.2, height: side * 2.2))
        halo.color = PrismStyle.color(color)
        halo.colorBlendFactor = 1
        halo.blendMode = .add
        halo.alpha = 0
        halo.zPosition = -1
        addChild(halo)
        self.halo = halo
        let body = sprite("prism_lantern_off", side * 0.95)
        body.position.y = side * 0.04
        body.color = PrismStyle.unlit(color)
        body.colorBlendFactor = 0.6
        art.addChild(body)
        lantern = body
        addChild(PrismStyle.pips(color, side: side))
        if !UIAccessibility.isReduceMotionEnabled {
            let sway = SKAction.sequence([.rotate(toAngle: 0.05, duration: 1.6),
                                          .rotate(toAngle: -0.05, duration: 1.6)])
            sway.timingMode = .easeInEaseOut
            art.run(.repeatForever(sway))
        }
    }

    /// Turns to `turn` the short way round, always clockwise, as a tap does.
    func setTurn(_ turn: Int, animated: Bool) {
        guard turn != self.turn else { return }
        self.turn = turn
        let target = Self.angle(piece.kind, turn: turn)
        art.removeAction(forKey: "turn")
        guard animated else {
            art.zRotation = target
            return
        }
        let period: CGFloat = piece.kind.turns == 2 ? .pi : 2 * .pi
        let gap = (art.zRotation - target).truncatingRemainder(dividingBy: period)
        let swing = SKAction.rotate(byAngle: -(gap < 0 ? gap + period : gap), duration: 0.16)
        swing.timingMode = .easeOut
        art.run(.sequence([swing, .rotate(toAngle: target, duration: 0)]), withKey: "turn")
    }

    /// A lantern's glow for the light reaching it: full in its own color
    /// when it's exactly right, a faint wash of the wrong color otherwise.
    /// Returns whether it just lit.
    @discardableResult
    func show(received: PrismRules.Light) -> Bool {
        guard case .lantern(let target) = piece.kind, let lantern, let halo else { return false }
        let lit = received == target
        defer { isLit = lit }
        lantern.texture = SKTexture(imageNamed: lit ? "prism_lantern_on" : "prism_lantern_off")
        lantern.color = lit ? PrismStyle.color(target) : PrismStyle.unlit(target)
        lantern.colorBlendFactor = lit ? (target == .white ? 0 : 0.4) : 0.6
        halo.removeAction(forKey: "glow")
        if !received.isEmpty, !lit {
            halo.color = PrismStyle.color(received)
        } else {
            halo.color = PrismStyle.color(target)
        }
        let alpha: CGFloat = lit ? 0.85 : received.isEmpty ? 0 : 0.28
        halo.run(.fadeAlpha(to: alpha, duration: lit ? 0.25 : 0.15), withKey: "glow")
        guard lit, !isLit else { return false }
        if !UIAccessibility.isReduceMotionEnabled {
            let pop = SKAction.sequence([.scale(to: 1.14, duration: 0.12), .scale(to: 1, duration: 0.18)])
            pop.timingMode = .easeOut
            art.run(pop, withKey: "pop")
        }
        return true
    }

    /// A refused tap: a quick no-shake.
    func shake() {
        run(.sequence([.moveBy(x: -4, y: 0, duration: 0.04), .moveBy(x: 8, y: 0, duration: 0.08),
                       .moveBy(x: -4, y: 0, duration: 0.04)]), withKey: "shake")
    }
}

/// Palette, light and HUD factories for the lantern alley.
enum PrismStyle {
    static let stone = UIColor(red: 0.43, green: 0.45, blue: 0.52, alpha: 0.95)
    static let wood = UIColor(red: 0.55, green: 0.36, blue: 0.2, alpha: 0.95)
    static let amber = UIColor(red: 1, green: 0.78, blue: 0.4, alpha: 1)
    static let night = UIColor(red: 0.06, green: 0.07, blue: 0.16, alpha: 1)

    /// Moonlight warm rather than paper white; the primaries bright enough to
    /// glow on the night board and to add up where beams cross.
    static func color(_ light: PrismRules.Light) -> UIColor {
        switch light {
        case .red: UIColor(red: 1, green: 0.27, blue: 0.2, alpha: 1)
        case .green: UIColor(red: 0.3, green: 0.95, blue: 0.4, alpha: 1)
        case .blue: UIColor(red: 0.32, green: 0.52, blue: 1, alpha: 1)
        case [.red, .green]: UIColor(red: 1, green: 0.88, blue: 0.25, alpha: 1)
        case [.red, .blue]: UIColor(red: 1, green: 0.35, blue: 0.9, alpha: 1)
        case [.green, .blue]: UIColor(red: 0.3, green: 0.95, blue: 1, alpha: 1)
        default: UIColor(red: 1, green: 0.94, blue: 0.76, alpha: 1)
        }
    }

    /// An unlit lantern's paper: its color, dimmed toward the night.
    static func unlit(_ light: PrismRules.Light) -> UIColor {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color(light).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return UIColor(red: red * 0.5 + 0.08, green: green * 0.5 + 0.08, blue: blue * 0.5 + 0.14, alpha: 1)
    }

    /// A soft round falloff, white, tinted per use.
    static let glow: SKTexture = {
        let side: CGFloat = 128
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let colors = [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0.35).cgColor,
                          UIColor(white: 1, alpha: 0).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
                                            locations: [0, 0.35, 1]) else { return }
            let center = CGPoint(x: side / 2, y: side / 2)
            context.cgContext.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center,
                                                 endRadius: side / 2, options: [])
        }
        return SKTexture(image: image)
    }()

    /// One beam: a wide soft halo under a bright core, both added onto
    /// whatever light is already there, so crossing beams mix.
    static func beam(from start: CGPoint, to end: CGPoint, light: PrismRules.Light, width: CGFloat) -> SKNode {
        let path = CGMutablePath()
        path.move(to: start)
        path.addLine(to: end)
        let node = SKNode()
        for (lineWidth, alpha) in [(width, 0.22), (width * 0.4, 0.35), (2.5, 0.95)] as [(CGFloat, CGFloat)] {
            let line = SKShapeNode(path: path)
            line.strokeColor = color(light).withAlphaComponent(alpha)
            line.lineWidth = lineWidth
            line.lineCap = .round
            line.blendMode = .add
            node.addChild(line)
        }
        return node
    }

    /// The glass prism: a triangle pointing along its heading, a rainbow
    /// glinting off the front edges.
    static func prism(side: CGFloat) -> SKNode {
        let height = side * sqrt(3) / 2
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: height * 2 / 3))
        path.addLine(to: CGPoint(x: side / 2, y: -height / 3))
        path.addLine(to: CGPoint(x: -side / 2, y: -height / 3))
        path.closeSubpath()
        let glass = SKShapeNode(path: path)
        glass.fillColor = UIColor(red: 0.8, green: 0.92, blue: 1, alpha: 0.35)
        glass.strokeColor = UIColor(white: 1, alpha: 0.9)
        glass.lineWidth = 2
        glass.lineJoin = .round
        for (index, light) in [PrismRules.Light.blue, .green, .red].enumerated() {
            let edge = CGMutablePath()
            let inset = CGFloat(index + 1) * 3
            edge.move(to: CGPoint(x: 0, y: height * 2 / 3 - inset * 1.6))
            edge.addLine(to: CGPoint(x: side / 2 - inset * 1.4, y: -height / 3 + inset * 0.8))
            let stripe = SKShapeNode(path: edge)
            stripe.strokeColor = color(light).withAlphaComponent(0.8)
            stripe.lineWidth = 1.5
            glass.addChild(stripe)
        }
        return glass
    }

    /// A sheet of colored cellophane in a paper frame, its dot naming the color.
    static func cellophane(_ light: PrismRules.Light, side: CGFloat) -> SKNode {
        let sheet = SKShapeNode(rectOf: CGSize(width: side, height: side), cornerRadius: 5)
        sheet.fillColor = color(light).withAlphaComponent(0.55)
        sheet.strokeColor = UIColor(red: 0.96, green: 0.9, blue: 0.78, alpha: 1)
        sheet.lineWidth = 3
        let shine = SKShapeNode(rectOf: CGSize(width: side * 0.5, height: 3), cornerRadius: 1.5)
        shine.fillColor = UIColor(white: 1, alpha: 0.45)
        shine.strokeColor = .clear
        shine.position = CGPoint(x: -side * 0.12, y: side * 0.28)
        shine.zRotation = 0.5
        sheet.addChild(shine)
        let pips = pips(light, side: side * 1.3)
        pips.position.y = -side * 0.08
        sheet.addChild(pips)
        return sheet
    }

    /// Three dots for red, green and blue, always in that order: the color a
    /// lantern wants reads by position as well as by hue.
    static func pips(_ light: PrismRules.Light, side: CGFloat) -> SKNode {
        let node = SKNode()
        let radius = max(2.5, side * 0.055)
        for (index, primary) in PrismRules.Light.primaries.enumerated() {
            let dot = SKShapeNode(circleOfRadius: radius)
            let isOn = light.contains(primary)
            dot.fillColor = isOn ? color(primary) : UIColor(white: 0, alpha: 0.35)
            dot.strokeColor = UIColor(white: 1, alpha: isOn ? 0.9 : 0.45)
            dot.lineWidth = 1
            dot.position = CGPoint(x: CGFloat(index - 1) * radius * 2.8, y: -side * 0.42)
            node.addChild(dot)
        }
        return node
    }

    /// The HUD's row of lanterns: each dot rimmed in the color it wants,
    /// filled once it glows.
    static func status(_ lanterns: [(target: PrismRules.Light, isLit: Bool)]) -> SKNode {
        let node = pill(CGRect(x: 0, y: -18, width: 18 + CGFloat(lanterns.count) * 22, height: 36))
        for (order, lantern) in lanterns.enumerated() {
            let dot = SKShapeNode(circleOfRadius: 7)
            dot.fillColor = lantern.isLit ? color(lantern.target) : UIColor(white: 0, alpha: 0.3)
            dot.strokeColor = color(lantern.target).withAlphaComponent(lantern.isLit ? 1 : 0.7)
            dot.lineWidth = 1.5
            dot.position = CGPoint(x: 20 + CGFloat(order) * 22, y: 0)
            node.addChild(dot)
        }
        return node
    }

    static func pill(_ rect: CGRect) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: rect.height / 2)
        pill.fillColor = UIColor(white: 0, alpha: 0.4)
        pill.strokeColor = UIColor(white: 1, alpha: 0.1)
        pill.lineWidth = 1
        pill.zPosition = 10
        return pill
    }

    /// A dashed amber ring round a piece the board still needs: in the
    /// tray, or out of the light.
    static func needRing(side: CGFloat) -> SKNode {
        let rect = CGRect(x: -side / 2, y: -side / 2, width: side, height: side)
        let path = CGPath(roundedRect: rect, cornerWidth: 12, cornerHeight: 12, transform: nil)
        let ring = SKShapeNode(path: path.copy(dashingWithPhase: 0, lengths: [6, 4]))
        ring.strokeColor = amber
        ring.lineWidth = 2.5
        ring.lineCap = .round
        ring.zPosition = 4
        ring.alpha = 0
        let appear = SKAction.fadeIn(withDuration: 0.2)
        appear.timingMode = .easeOut
        if UIAccessibility.isReduceMotionEnabled {
            ring.run(appear)
        } else {
            let pulse = SKAction.sequence([.fadeAlpha(to: 0.45, duration: 0.7), .fadeAlpha(to: 1, duration: 0.7)])
            pulse.timingMode = .easeInEaseOut
            ring.run(.sequence([appear, .repeatForever(pulse)]))
        }
        return ring
    }

    /// Centered announcement on a pill.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval, size: CGFloat = 18) -> SKNode {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = text
        label.fontSize = size
        label.fontColor = amber
        label.verticalAlignmentMode = .center
        let width = label.frame.width + 40
        let banner = pill(CGRect(x: -width / 2, y: -22, width: width, height: 44))
        banner.fillColor = UIColor(red: 0.1, green: 0.06, blue: 0.08, alpha: 0.75)
        banner.strokeColor = amber.withAlphaComponent(0.4)
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 20
        banner.alpha = 0
        banner.run(.sequence([.fadeIn(withDuration: 0.2), .wait(forDuration: duration),
                              .fadeOut(withDuration: 0.3), .removeFromParent()]))
        return banner
    }

    /// A round HUD button showing an SF Symbol.
    static func button(_ symbol: String) -> SKShapeNode {
        let disc = SKShapeNode(circleOfRadius: 28)
        disc.fillColor = UIColor(white: 0, alpha: 0.38)
        disc.strokeColor = UIColor(white: 1, alpha: 0.25)
        disc.lineWidth = 1
        disc.zPosition = 10
        let config = UIImage.SymbolConfiguration(pointSize: 21, weight: .bold)
        if let symbol = UIImage(systemName: symbol, withConfiguration: config)?
            .withTintColor(.white, renderingMode: .alwaysOriginal) {
            // Redrawn at screen scale; a symbol's own image can come out soft as a texture.
            let image = UIGraphicsImageRenderer(size: symbol.size).image { _ in symbol.draw(at: .zero) }
            disc.addChild(SKSpriteNode(texture: SKTexture(image: image), size: symbol.size))
        }
        return disc
    }
}
