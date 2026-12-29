import SpriteKit

/// Colors, textures, names and small node factories for Paddy Patrol: the
/// sticker plates in field green, straw gold for coins and calls to act, barn
/// red for the barn and for selling.
enum PaddyStyle {
    static let plate = GameID.paddy.plateColor
    static let straw = UIColor(red: 0.91, green: 0.76, blue: 0.35, alpha: 1)
    static let barnRed = UIColor(red: 0.78, green: 0.27, blue: 0.2, alpha: 1)
    static let alarm = UIColor(red: 1, green: 0.45, blue: 0.38, alpha: 1)
    nonisolated static let cream = UIColor(red: 0.97, green: 0.93, blue: 0.82, alpha: 1)
    static let teal = UIColor(red: 0.44, green: 0.72, blue: 0.66, alpha: 1)
    nonisolated static let path = UIColor(red: 0.73, green: 0.58, blue: 0.38, alpha: 1)
    nonisolated static let pathEdge = UIColor(red: 0.45, green: 0.33, blue: 0.19, alpha: 1)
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

    static func text(_ string: String, size: CGFloat, color: UIColor = .white) -> SKNode {
        Chrome.label(string, font: Chrome.textFont(size: size), color: color)
    }

    static func number(_ string: String, size: CGFloat, color: UIColor = .white) -> SKNode {
        Chrome.label(string, font: Chrome.numberFont(size: size), color: color)
    }

    static func banner(_ text: String, at position: CGPoint, fill: UIColor = plate) -> SKNode {
        let duration: TimeInterval = 1.8
        let banner = Chrome.banner(text, fill: fill, at: .zero, duration: duration)
        let holder = SKNode()
        holder.addChild(banner)
        holder.position = position
        holder.zPosition = 60
        holder.setScale(min(1, 370 / max(1, banner.frame.width)))
        holder.run(.sequence([.wait(forDuration: duration + 0.5), .removeFromParent()]))
        return holder
    }

    static func floating(_ text: String, at position: CGPoint, color: UIColor = straw) -> SKNode {
        let label = number(text, size: 17, color: color)
        label.position = position
        label.zPosition = 55
        label.run(.sequence([.group([.moveBy(x: 0, y: 30, duration: 0.7), .fadeOut(withDuration: 0.7)]),
                             .removeFromParent()]))
        return label
    }

    /// A padlock in the sticker style: straw body, ink shackle and keyhole.
    static func lock(height: CGFloat) -> SKSpriteNode {
        let size = CGSize(width: height * 0.8, height: height)
        let ink = UIColor(red: 0.11, green: 0.12, blue: 0.17, alpha: 1)
        let gold = straw
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let cg = context.cgContext
            let line = height * 0.11
            let body = CGRect(x: line / 2, y: size.height * 0.42, width: size.width - line,
                              height: size.height * 0.58 - line / 2)
            let shackle = UIBezierPath(arcCenter: CGPoint(x: size.width / 2, y: body.minY),
                                       radius: size.width * 0.27, startAngle: .pi, endAngle: 0, clockwise: true)
            shackle.addLine(to: CGPoint(x: size.width / 2 + size.width * 0.27, y: body.minY + line))
            shackle.move(to: CGPoint(x: size.width / 2 - size.width * 0.27, y: body.minY))
            shackle.addLine(to: CGPoint(x: size.width / 2 - size.width * 0.27, y: body.minY + line))
            cg.setStrokeColor(ink.cgColor)
            cg.setLineWidth(line * 1.6)
            cg.setLineCap(.round)
            cg.addPath(shackle.cgPath)
            cg.strokePath()
            let box = UIBezierPath(roundedRect: body, cornerRadius: line * 1.4)
            gold.setFill()
            box.fill()
            ink.setStroke()
            box.lineWidth = line
            box.stroke()
            ink.setFill()
            UIBezierPath(ovalIn: CGRect(x: size.width / 2 - line * 0.8, y: body.midY - line, width: line * 1.6,
                                        height: line * 1.6)).fill()
        }
        return SKSpriteNode(texture: SKTexture(image: image), size: size)
    }
}

/// Outlined text that re-renders only when its words or color change.
final class PaddyTag: SKNode {
    private let font: UIFont
    private var drawn: SKNode?
    private let align: SKLabelHorizontalAlignmentMode

    init(size: CGFloat, numbers: Bool = true, align: SKLabelHorizontalAlignmentMode = .center) {
        font = numbers ? Chrome.numberFont(size: size) : Chrome.textFont(size: size)
        self.align = align
        super.init()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var text = "" {
        didSet { if text != oldValue { redraw() } }
    }

    var color = UIColor.white {
        didSet { if color != oldValue { redraw() } }
    }

    private func redraw() {
        drawn?.removeFromParent()
        let label = Chrome.label(text, font: font, color: color)
        let width = label.frame.width
        label.position.x = align == .left ? width / 2 : align == .right ? -width / 2 : 0
        addChild(label)
        drawn = label
    }
}

/// The signboard across the top: barn health, coins and the wave. The
/// top-right corner stays clear for the pause button.
final class PaddyHUD: SKNode {
    static let height: CGFloat = 44
    private let barn = PaddyTag(size: 21, align: .left)
    private let coins = PaddyTag(size: 21, align: .left)
    private let wave = PaddyTag(size: 18, numbers: false, align: .right)

    init(top: CGFloat, width: CGFloat) {
        super.init()
        let y = top - Self.height / 2
        let boardWidth = width - 108
        let board = Chrome.plateNode(size: CGSize(width: boardWidth, height: Self.height), fill: PaddyStyle.plate)
        board.position = CGPoint(x: 10 + boardWidth / 2, y: y)
        addChild(board)
        let barnIcon = SKSpriteNode(texture: PaddyStyle.barn, size: CGSize(width: 32, height: 32))
        barnIcon.position = CGPoint(x: 34, y: y + 1)
        let coinIcon = Chrome.iconNode(.coin, size: 24)
        coinIcon.position = CGPoint(x: 112, y: y)
        barn.position = CGPoint(x: 54, y: y)
        coins.position = CGPoint(x: 128, y: y)
        coins.color = PaddyStyle.straw
        wave.position = CGPoint(x: 10 + boardWidth - 16, y: y)
        for node in [barnIcon, coinIcon, barn, coins, wave] as [SKNode] {
            node.zPosition = 1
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
        barn.color = game.barn <= 5 ? PaddyStyle.alarm : .white
        coins.text = "\(game.coins)"
        wave.text = String(localized: "paddy.wave \(max(1, game.wave))")
    }

    func bumpBarn() {
        barn.removeAction(forKey: "bump")
        barn.run(.sequence([.scale(to: 1.35, duration: 0.08), .scale(to: 1, duration: 0.18)]), withKey: "bump")
    }
}

/// The thumb row: "Next wave" with its countdown and the early-call bonus,
/// and the ×2 speed switch. While a wave is still marching in, the call
/// button turns to a field-green plate with the wave's progress along it.
final class PaddyControls: SKNode {
    static let height: CGFloat = 52
    private let callButton = SKNode()
    private let callReady: SKSpriteNode
    private let callIdle: SKSpriteNode
    private let progress: SKSpriteNode
    private let callLabel = PaddyTag(size: 19, numbers: false)
    private let bonusLabel = PaddyTag(size: 13)
    private let speedButton = SKNode()
    private let speedOff: SKSpriteNode
    private let speedOn: SKSpriteNode
    private let speedLabel = PaddyTag(size: 22)
    private let callRect: CGRect
    private let speedRect: CGRect
    private(set) var isFast = false

    init(bottom: CGFloat, width: CGFloat) {
        let speedWidth: CGFloat = 72
        let callWidth = width - 32 - speedWidth - 12
        let height = Self.height
        let callSize = CGSize(width: callWidth, height: height)
        callReady = Chrome.plateNode(size: callSize, fill: PaddyStyle.straw)
        callIdle = Chrome.plateNode(size: callSize, fill: PaddyStyle.plate)
        let barWidth = callWidth - 36
        progress = SKSpriteNode(color: PaddyStyle.straw, size: CGSize(width: barWidth, height: 5))
        let speedSize = CGSize(width: speedWidth, height: height)
        speedOff = Chrome.plateNode(size: speedSize, fill: PaddyStyle.plate)
        speedOn = Chrome.plateNode(size: speedSize, fill: PaddyStyle.teal)
        callRect = CGRect(x: 16, y: bottom, width: callWidth, height: height)
        speedRect = CGRect(x: width - 16 - speedWidth, y: bottom, width: speedWidth, height: height)
        super.init()
        callButton.position = CGPoint(x: callRect.midX, y: callRect.midY)
        let track = SKSpriteNode(color: UIColor(white: 0, alpha: 0.35), size: CGSize(width: barWidth, height: 5))
        track.position = CGPoint(x: 0, y: -height / 2 + 9)
        track.zPosition = 1
        progress.anchorPoint = CGPoint(x: 0, y: 0.5)
        progress.position = CGPoint(x: -barWidth / 2, y: 0)
        track.addChild(progress)
        callIdle.addChild(track)
        bonusLabel.position = CGPoint(x: 0, y: -12)
        callLabel.zPosition = 1
        bonusLabel.zPosition = 1
        for node in [callReady, callIdle, callLabel, bonusLabel] as [SKNode] {
            callButton.addChild(node)
        }
        speedButton.position = CGPoint(x: speedRect.midX, y: speedRect.midY)
        speedLabel.text = "×2"
        speedLabel.zPosition = 1
        for node in [speedOff, speedOn, speedLabel] as [SKNode] {
            speedButton.addChild(node)
        }
        addChild(callButton)
        addChild(speedButton)
        zPosition = 40
        setFast(false)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var top: CGFloat { callRect.maxY }

    enum Action { case callWave, toggleSpeed }

    /// Rows a few points taller than drawn, so a thumb landing on the edge counts.
    func action(at point: CGPoint) -> Action? {
        if callRect.insetBy(dx: -4, dy: -6).contains(point) { return .callWave }
        if speedRect.insetBy(dx: -6, dy: -6).contains(point) { return .toggleSpeed }
        return nil
    }

    func setFast(_ fast: Bool) {
        isFast = fast
        speedOn.isHidden = !fast
        speedOff.isHidden = fast
        speedLabel.color = fast ? .white : PaddyStyle.teal
    }

    func show(_ game: PaddyRules.Game) {
        let ready = game.secondsToNextWave != nil
        if let seconds = game.secondsToNextWave {
            callLabel.text = String(localized: "paddy.call \(game.nextWave) \(Int(seconds.rounded(.up)))")
            let bonus = Int(seconds.rounded(.down)) * PaddyRules.earlyBonusPerSecond
            bonusLabel.text = bonus > 0 ? String(localized: "paddy.call_bonus \(bonus)") : ""
        } else {
            callLabel.text = String(localized: "paddy.incoming \(game.wave)")
            bonusLabel.text = ""
            progress.xScale = CGFloat(game.waveProgress)
        }
        callReady.isHidden = !ready
        callIdle.isHidden = ready
        callLabel.position.y = bonusLabel.text.isEmpty ? (ready ? 0 : 3) : 7
    }

    func press(_ action: Action) {
        let button = action == .callWave ? callButton : speedButton
        button.removeAction(forKey: "press")
        button.run(.sequence([.scale(to: 0.96, duration: 0.05), .scale(to: 1, duration: 0.12)]), withKey: "press")
    }
}
