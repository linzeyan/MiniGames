import SpriteKit

/// Screen-fixed controls on the camera, on the shared sticker plates: the
/// store top left with the backpack under it, the day and a day/night dial
/// top right under the pause button, the Build button at the bottom (bright
/// and bobbing when something can be built) and the lantern button beside it.
final class CampHUD: SKNode {
    enum Control {
        case build, lanterns
    }

    private var amounts: [CampRules.Item: CampTag] = [:]
    private let bag = CampTag(size: 17)
    private let dayLabel = CampTag(size: 17)
    private let hand = SKShapeNode()
    private let buildButton = SKNode()
    private let buildReady: SKSpriteNode
    private let buildIdle: SKSpriteNode
    private let lanternButton = SKNode()
    private let lanternOff: SKSpriteNode
    private let lanternOn: SKSpriteNode
    private let lanternCount = CampTag(size: 13)
    private static let buildSize = CGSize(width: 164, height: 56)
    private let buildY: CGFloat
    private let calm = UIAccessibility.isReduceMotionEnabled

    init(size: CGSize, insets: UIEdgeInsets) {
        let top = size.height / 2 - max(insets.top, 12)
        let bottom = -size.height / 2 + max(insets.bottom, 12) + 8
        buildY = bottom + 28
        buildReady = Chrome.plateNode(size: Self.buildSize, fill: UIColor(red: 0.9, green: 0.48, blue: 0.16, alpha: 1))
        buildIdle = Chrome.plateNode(size: Self.buildSize, fill: GameID.camp.plateColor)
        lanternOff = Chrome.plateNode(size: CGSize(width: 56, height: 56), fill: GameID.camp.plateColor, radius: 28)
        lanternOn = Chrome.plateNode(size: CGSize(width: 56, height: 56),
                                     fill: UIColor(red: 0.8, green: 0.22, blue: 0.18, alpha: 1), radius: 28)
        super.init()
        zPosition = 200
        addStore(top: top, left: -size.width / 2 + 12)
        addClock(top: top, right: size.width / 2 - 12)

        buildButton.position = CGPoint(x: 0, y: buildY)
        buildButton.addChild(buildIdle)
        buildButton.addChild(buildReady)
        let word = Chrome.label(String(localized: "camp.build"), font: Chrome.textFont(size: 22))
        word.zPosition = 2
        buildButton.addChild(word)
        addChild(buildButton)

        lanternButton.position = CGPoint(x: -size.width / 2 + 46, y: bottom + 28)
        lanternButton.addChild(lanternOff)
        lanternButton.addChild(lanternOn)
        let lanternIcon = SKSpriteNode(texture: CampStyle.lantern, size: CGSize(width: 34, height: 34))
        lanternIcon.position = CGPoint(x: 0, y: 5)
        lanternIcon.zPosition = 2
        lanternButton.addChild(lanternIcon)
        lanternCount.position = CGPoint(x: 0, y: -18)
        lanternCount.zPosition = 3
        lanternButton.addChild(lanternCount)
        addChild(lanternButton)
    }

    /// The three items in store on one plate, the backpack on a plate below.
    private func addStore(top: CGFloat, left: CGFloat) {
        let store = Chrome.plateNode(size: CGSize(width: 306, height: 42), fill: GameID.camp.plateColor)
        store.position = CGPoint(x: left + 153, y: top - 21)
        addChild(store)
        for (index, item) in CampRules.Item.allCases.enumerated() {
            let x = left + 24 + CGFloat(index) * 100
            let icon = SKSpriteNode(texture: CampStyle.icon(item), size: CGSize(width: 30, height: 30))
            icon.position = CGPoint(x: x, y: top - 21)
            icon.zPosition = 2
            addChild(icon)
            let amount = CampTag(size: 17, align: .left)
            amount.position = CGPoint(x: x + 18, y: top - 21)
            amount.zPosition = 2
            addChild(amount)
            amounts[item] = amount
        }
        let pack = Chrome.plateNode(size: CGSize(width: 120, height: 36), fill: GameID.camp.plateColor)
        pack.position = CGPoint(x: left + 60, y: top - 68)
        addChild(pack)
        let packIcon = SKSpriteNode(texture: CampStyle.backpack, size: CGSize(width: 28, height: 28))
        packIcon.position = CGPoint(x: left + 22, y: top - 68)
        packIcon.zPosition = 2
        addChild(packIcon)
        bag.align = .left
        bag.position = CGPoint(x: left + 40, y: top - 68)
        bag.zPosition = 2
        addChild(bag)
    }

    /// Under the pause button, which takes the corner's top 56 pt.
    private func addClock(top: CGFloat, right: CGFloat) {
        let clock = Chrome.plateNode(size: CGSize(width: 132, height: 42), fill: GameID.camp.plateColor)
        clock.position = CGPoint(x: right - 66, y: top - 84)
        addChild(clock)
        let dial = Self.dial(radius: 14)
        dial.position = CGPoint(x: right - 108, y: top - 84)
        dial.zPosition = 2
        addChild(dial)
        hand.path = CGPath(roundedRect: CGRect(x: -1.25, y: 0, width: 2.5, height: 12), cornerWidth: 1.25,
                           cornerHeight: 1.25, transform: nil)
        hand.fillColor = Chrome.ink
        hand.strokeColor = .clear
        hand.position = dial.position
        hand.zPosition = 3
        addChild(hand)
        dayLabel.align = .left
        dayLabel.position = CGPoint(x: right - 88, y: top - 84)
        dayLabel.zPosition = 2
        addChild(dayLabel)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// A clock face: the day's share of the circle in gold, the night's in
    /// navy, in the sprites' dark outline.
    private static func dial(radius: CGFloat) -> SKNode {
        let face = SKNode()
        let dayShare = CampRules.dayLength / CampRules.cycle
        let start = CGFloat.pi / 2
        for (from, to, color) in [(0.0, dayShare, CampStyle.glow),
                                  (dayShare, 1.0, UIColor(red: 0.2, green: 0.25, blue: 0.55, alpha: 1))] {
            let path = CGMutablePath()
            path.move(to: .zero)
            path.addArc(center: .zero, radius: radius, startAngle: start - CGFloat(from) * 2 * .pi,
                        endAngle: start - CGFloat(to) * 2 * .pi, clockwise: true)
            path.closeSubpath()
            let wedge = SKShapeNode(path: path)
            wedge.fillColor = color
            wedge.strokeColor = .clear
            face.addChild(wedge)
        }
        let rim = SKShapeNode(circleOfRadius: radius)
        rim.strokeColor = Chrome.ink
        rim.lineWidth = Chrome.outline
        face.addChild(rim)
        return face
    }

    func show(_ game: CampGame, lanternMode: Bool) {
        for (item, tag) in amounts {
            tag.text = IdleNumber.format(Double(game.storage[item, default: 0]))
        }
        bag.text = "\(IdleNumber.format(Double(game.carried)))/\(IdleNumber.format(Double(game.capacity)))"
        bag.color = game.carried >= game.capacity ? CampStyle.glow : .white
        dayLabel.text = String(localized: "camp.day \(game.day)")
        hand.zRotation = -CGFloat(game.clock / CampRules.cycle) * 2 * .pi
        let canBuild = CampRules.Building.allCases.contains { game.check($0) == .ready }
        buildReady.isHidden = !canBuild
        buildIdle.isHidden = canBuild
        if canBuild, !calm, buildButton.action(forKey: "bob") == nil {
            let bob = SKAction.sequence([.moveBy(x: 0, y: 3, duration: 0.45), .moveBy(x: 0, y: -3, duration: 0.45)])
            bob.timingMode = .easeInEaseOut
            buildButton.run(.repeatForever(bob), withKey: "bob")
        } else if !canBuild, buildButton.action(forKey: "bob") != nil {
            buildButton.removeAction(forKey: "bob")
            buildButton.position.y = buildY
        }
        let limit = game.lanternLimit
        lanternButton.isHidden = limit == 0
        lanternOn.isHidden = !lanternMode
        lanternOff.isHidden = lanternMode
        lanternCount.text = "\(game.lanterns.count)/\(limit)"
    }

    func control(at point: CGPoint) -> Control? {
        let build = CGRect(x: buildButton.position.x - Self.buildSize.width / 2,
                           y: buildButton.position.y - Self.buildSize.height / 2 - 4,
                           width: Self.buildSize.width, height: Self.buildSize.height + 8)
        if build.contains(point) { return .build }
        if !lanternButton.isHidden, hypot(point.x - lanternButton.position.x, point.y - lanternButton.position.y) < 34 {
            return .lanterns
        }
        return nil
    }
}

/// Outlined HUD text that re-renders only when its words or color change.
final class CampTag: SKNode {
    private let size: CGFloat
    private var drawn: SKNode?
    var align = SKLabelHorizontalAlignmentMode.center {
        didSet { redraw() }
    }

    init(size: CGFloat, align: SKLabelHorizontalAlignmentMode = .center) {
        self.size = size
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
        let label = Chrome.label(text, font: Chrome.numberFont(size: size), color: color)
        let width = label.frame.width
        label.position.x = align == .left ? width / 2 : align == .right ? -width / 2 : 0
        addChild(label)
        drawn = label
    }
}
