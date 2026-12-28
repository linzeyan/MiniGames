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
            let base = SKSpriteNode(texture: PrismStyle.base(side: side - 10, fixed: piece.isFixed))
            base.size = CGSize(width: side - 10 + 2 * (Chrome.outline + Chrome.drop),
                               height: side - 10 + 2 * (Chrome.outline + Chrome.drop))
            base.zPosition = -0.5
            addChild(base)
        } else {
            addContactShadow(width: side * 0.7, below: side * 0.36, alpha: 0.4)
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
        case .prism: art.addChild(sprite("prism_prism", side * 0.8))
        case .filter(let color): art.addChild(PrismStyle.cellophane(color, side: side * 0.72))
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
    static let stone = UIColor(red: 0.43, green: 0.45, blue: 0.52, alpha: 1)
    static let wood = UIColor(red: 0.55, green: 0.36, blue: 0.2, alpha: 1)
    static let curb = UIColor(red: 0.24, green: 0.25, blue: 0.33, alpha: 1)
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

    private static var bases: [String: SKTexture] = [:]

    /// The block a turnable piece or a filter stands on: grey stone when
    /// fixed, wood when it can move, as a small plate in the kit's outline.
    static func base(side: CGFloat, fixed: Bool) -> SKTexture {
        let key = "\(side)-\(fixed)"
        if let texture = bases[key] { return texture }
        let texture = Chrome.plate(size: CGSize(width: side, height: side), fill: fixed ? stone : wood, radius: 10)
        bases[key] = texture
        return texture
    }

    /// A sheet of colored cellophane in a paper frame, its dots naming the color.
    static func cellophane(_ light: PrismRules.Light, side: CGFloat) -> SKNode {
        let sheet = SKSpriteNode(texture: SKTexture(imageNamed: "prism_cellophane"),
                                 size: CGSize(width: side, height: side))
        sheet.color = color(light)
        sheet.colorBlendFactor = 0.7
        let pips = pips(light, side: side * 1.3)
        pips.position.y = -side * 0.08
        pips.zPosition = 1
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
            dot.fillColor = isOn ? color(primary) : UIColor(white: 0.85, alpha: 1)
            dot.strokeColor = Chrome.ink
            dot.lineWidth = 1.5
            dot.position = CGPoint(x: CGFloat(index - 1) * radius * 2.8, y: -side * 0.42)
            node.addChild(dot)
        }
        return node
    }

    /// The HUD's row of lanterns on a plate: each dot rimmed in the color
    /// it wants, filled once it glows.
    static func status(_ lanterns: [(target: PrismRules.Light, isLit: Bool)]) -> SKNode {
        let width = 20 + CGFloat(lanterns.count) * 22
        let node = Chrome.plateNode(size: CGSize(width: width, height: 40), fill: GameID.prism.plateColor)
        node.position.x = width / 2
        for (order, lantern) in lanterns.enumerated() {
            let dot = SKShapeNode(circleOfRadius: 7.5)
            dot.fillColor = lantern.isLit ? color(lantern.target) : night
            dot.strokeColor = lantern.isLit ? Chrome.ink : color(lantern.target)
            dot.lineWidth = lantern.isLit ? 2 : 2.5
            dot.position = CGPoint(x: -width / 2 + 21 + CGFloat(order) * 22, y: 0)
            dot.zPosition = 1
            node.addChild(dot)
        }
        let holder = SKNode()
        holder.addChild(node)
        return holder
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

    /// Centered announcement on a plate.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval) -> SKNode {
        Chrome.banner(text, fill: GameID.prism.plateAccent, at: position, duration: duration)
    }

    /// A round HUD button: a night plate with a white glyph.
    static func button(_ glyph: Chrome.Glyph) -> SKNode {
        Chrome.roundButton(glyph, fill: GameID.prism.plateColor, diameter: 56)
    }
}
