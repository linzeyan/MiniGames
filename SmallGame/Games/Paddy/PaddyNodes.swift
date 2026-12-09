import SpriteKit

/// Colors, textures, names and small node factories for Paddy Patrol: dusk
/// paddy green panels, straw gold for coins and calls to act, barn red for
/// the barn and for selling, rice-paper cream for text.
enum PaddyStyle {
    static let font = "PingFangTC-Semibold"
    static let numberFont = "Menlo-Bold"
    static let panel = UIColor(red: 0.14, green: 0.22, blue: 0.11, alpha: 0.88)
    static let straw = UIColor(red: 0.91, green: 0.76, blue: 0.35, alpha: 1)
    static let barnRed = UIColor(red: 0.78, green: 0.27, blue: 0.2, alpha: 1)
    static let cream = UIColor(red: 0.97, green: 0.93, blue: 0.82, alpha: 1)
    static let mud = UIColor(red: 0.43, green: 0.29, blue: 0.16, alpha: 1)
    static let teal = UIColor(red: 0.44, green: 0.72, blue: 0.66, alpha: 1)
    static let path = UIColor(red: 0.73, green: 0.58, blue: 0.38, alpha: 1)
    static let pathEdge = UIColor(red: 0.47, green: 0.36, blue: 0.2, alpha: 0.9)
    static let coin = SKTexture(imageNamed: "item_coin")

    private static var textures: [String: SKTexture] = [:]

    static func texture(_ tower: PaddyRules.Tower, level: Int) -> SKTexture {
        cached("paddy_" + tower.rawValue + "_" + String(min(max(level, 1), PaddyRules.maxLevel)))
    }

    static func texture(_ critter: PaddyRules.Critter) -> SKTexture { cached("paddy_" + critter.rawValue) }
    static var goose: SKTexture { cached("paddy_goose") }
    static var barn: SKTexture { cached("paddy_barn") }
    static var plot: SKTexture { cached("paddy_plot") }

    private static func cached(_ name: String) -> SKTexture {
        if let texture = textures[name] { return texture }
        let texture = SKTexture(imageNamed: name)
        textures[name] = texture
        return texture
    }

    static func backdrop(_ map: String) -> String { "bg_paddy_" + map + ".jpg" }

    // Keys are built as Strings first: an interpolated literal would be read
    // as a format, `paddy.tower.%@`.
    static func localized(_ key: String) -> String { String(localized: String.LocalizationValue(key)) }
    static func name(_ tower: PaddyRules.Tower) -> String { localized("paddy.tower." + tower.rawValue) }
    static func name(map: String) -> String { localized("paddy.map." + map) }

    static func label(_ size: CGFloat, color: UIColor = cream, font: String = font) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: font)
        label.fontSize = size
        label.fontColor = color
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        return label
    }

    static func pill(_ rect: CGRect, fill: UIColor = panel, stroke: UIColor = .clear) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: min(rect.height / 2, 18))
        pill.fillColor = fill
        pill.strokeColor = stroke
        pill.lineWidth = stroke == .clear ? 0 : 1.5
        return pill
    }

    static func banner(_ text: String, at position: CGPoint, color: UIColor = cream) -> SKNode {
        let label = Self.label(18, color: color)
        label.text = text
        let width = label.frame.width + 36
        let banner = pill(CGRect(x: -width / 2, y: -22, width: width, height: 44))
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 60
        banner.setScale(0.9)
        banner.alpha = 0
        banner.run(.sequence([.group([.fadeIn(withDuration: 0.15), .scale(to: 1, duration: 0.15)]),
                              .wait(forDuration: 1.8), .fadeOut(withDuration: 0.3), .removeFromParent()]))
        return banner
    }

    static func floating(_ text: String, at position: CGPoint, color: UIColor = straw) -> SKLabelNode {
        let label = Self.label(15, color: color, font: numberFont)
        label.text = text
        label.position = position
        label.zPosition = 55
        label.run(.sequence([.group([.moveBy(x: 0, y: 30, duration: 0.7), .fadeOut(withDuration: 0.7)]),
                             .removeFromParent()]))
        return label
    }
}

/// The signboard across the top: barn health, coins and the wave. The
/// top-right corner stays clear for the pause button.
final class PaddyHUD: SKNode {
    static let height: CGFloat = 44
    private let barn = PaddyStyle.label(17, font: PaddyStyle.numberFont)
    private let coins = PaddyStyle.label(17, color: PaddyStyle.straw, font: PaddyStyle.numberFont)
    private let wave = PaddyStyle.label(16)

    init(top: CGFloat, width: CGFloat) {
        super.init()
        let y = top - Self.height / 2
        let board = PaddyStyle.pill(CGRect(x: 10, y: top - Self.height, width: width - 108, height: Self.height))
        addChild(board)
        let barnIcon = SKSpriteNode(texture: PaddyStyle.barn, size: CGSize(width: 30, height: 30))
        barnIcon.position = CGPoint(x: 32, y: y)
        let coinIcon = SKSpriteNode(texture: PaddyStyle.coin, size: CGSize(width: 22, height: 22))
        coinIcon.position = CGPoint(x: 98, y: y)
        for (label, x) in [(barn, 50.0), (coins, 112.0)] {
            label.horizontalAlignmentMode = .left
            label.position = CGPoint(x: x, y: y)
        }
        wave.horizontalAlignmentMode = .right
        wave.position = CGPoint(x: width - 112, y: y)
        for node in [barnIcon, coinIcon, barn, coins, wave] as [SKNode] {
            addChild(node)
        }
        zPosition = 40
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ game: PaddyRules.Game) {
        barn.text = "\(game.barn)"
        barn.fontColor = game.barn <= 5 ? PaddyStyle.barnRed : PaddyStyle.cream
        coins.text = "\(game.coins)"
        wave.text = String(localized: "paddy.wave \(max(1, game.wave))")
    }

    func bumpBarn() {
        barn.removeAction(forKey: "bump")
        barn.run(.sequence([.scale(to: 1.35, duration: 0.08), .scale(to: 1, duration: 0.18)]), withKey: "bump")
    }
}

/// The thumb row: "Next wave" with its countdown and the early-call bonus,
/// and the ×2 speed switch.
final class PaddyControls: SKNode {
    static let height: CGFloat = 52
    private let callButton: SKShapeNode
    private let callLabel = PaddyStyle.label(17, color: PaddyStyle.mud)
    private let bonusLabel = PaddyStyle.label(12, color: PaddyStyle.mud, font: PaddyStyle.numberFont)
    private let speedButton: SKShapeNode
    private let speedLabel = PaddyStyle.label(18, font: PaddyStyle.numberFont)
    private(set) var isFast = false

    init(bottom: CGFloat, width: CGFloat) {
        let speedWidth: CGFloat = 72
        let callWidth = width - 32 - speedWidth - 12
        let height = Self.height
        callButton = PaddyStyle.pill(CGRect(x: -callWidth / 2, y: -height / 2, width: callWidth, height: height))
        speedButton = PaddyStyle.pill(CGRect(x: -speedWidth / 2, y: -height / 2, width: speedWidth, height: height),
                                      stroke: PaddyStyle.teal)
        super.init()
        callButton.position = CGPoint(x: 16 + callWidth / 2, y: bottom + height / 2)
        callButton.fillColor = PaddyStyle.straw
        bonusLabel.position = CGPoint(x: 0, y: -12)
        callButton.addChild(callLabel)
        callButton.addChild(bonusLabel)
        speedButton.position = CGPoint(x: width - 16 - speedWidth / 2, y: bottom + height / 2)
        speedLabel.text = "×2"
        speedButton.addChild(speedLabel)
        addChild(callButton)
        addChild(speedButton)
        zPosition = 40
        setFast(false)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var top: CGFloat { callButton.position.y + Self.height / 2 }

    enum Action { case callWave, toggleSpeed }

    /// Rows a few points taller than drawn, so a thumb landing on the edge counts.
    func action(at point: CGPoint) -> Action? {
        if callButton.frame.insetBy(dx: -4, dy: -6).contains(point) { return .callWave }
        if speedButton.frame.insetBy(dx: -6, dy: -6).contains(point) { return .toggleSpeed }
        return nil
    }

    func setFast(_ fast: Bool) {
        isFast = fast
        speedButton.fillColor = fast ? PaddyStyle.teal : PaddyStyle.panel
        speedLabel.fontColor = fast ? PaddyStyle.panel.withAlphaComponent(1) : PaddyStyle.teal
    }

    func show(_ game: PaddyRules.Game) {
        if let seconds = game.secondsToNextWave {
            callLabel.text = String(localized: "paddy.call \(game.nextWave) \(Int(seconds.rounded(.up)))")
            let bonus = Int(seconds.rounded(.down)) * PaddyRules.earlyBonusPerSecond
            bonusLabel.text = bonus > 0 ? String(localized: "paddy.call_bonus \(bonus)") : ""
            callButton.alpha = 1
        } else {
            callLabel.text = String(localized: "paddy.incoming \(game.wave)")
            bonusLabel.text = ""
            callButton.alpha = 0.55
        }
        callLabel.position.y = bonusLabel.text?.isEmpty == false ? 7 : 0
    }

    func press(_ action: Action) {
        let button = action == .callWave ? callButton : speedButton
        button.removeAction(forKey: "press")
        button.run(.sequence([.scale(to: 0.96, duration: 0.05), .scale(to: 1, duration: 0.12)]), withKey: "press")
    }
}
