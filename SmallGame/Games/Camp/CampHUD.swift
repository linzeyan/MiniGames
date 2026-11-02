import SpriteKit

/// Screen-fixed controls on the camera: the store top left with the
/// backpack under it, the day and a day/night dial top right under the pause
/// button, the Build button at the bottom (glowing when something can be
/// built) and the lantern button beside it.
final class CampHUD: SKNode {
    enum Control {
        case build, lanterns
    }

    private var amounts: [CampRules.Item: SKLabelNode] = [:]
    private let bag = CampStyle.label(size: 15)
    private let dayLabel = CampStyle.label(size: 15)
    private let hand = SKShapeNode()
    private let buildButton: SKShapeNode
    private let lanternButton: SKShapeNode
    private let lanternCount = CampStyle.label(size: 12)

    init(size: CGSize, insets: UIEdgeInsets) {
        let top = size.height / 2 - max(insets.top, 12)
        let bottom = -size.height / 2 + max(insets.bottom, 12) + 8
        buildButton = SKShapeNode(rect: CGRect(x: -78, y: -27, width: 156, height: 54), cornerRadius: 27)
        lanternButton = SKShapeNode(circleOfRadius: 28)
        super.init()
        zPosition = 200
        addStore(top: top, left: -size.width / 2 + 12)
        addClock(top: top, right: size.width / 2 - 12)

        buildButton.position = CGPoint(x: 0, y: bottom + 27)
        buildButton.fillColor = UIColor(red: 0.86, green: 0.5, blue: 0.2, alpha: 0.95)
        buildButton.strokeColor = .white
        buildButton.lineWidth = 2
        addChild(buildButton)
        buildButton.addChild(CampStyle.label(String(localized: "camp.build"), size: 20))

        lanternButton.position = CGPoint(x: -size.width / 2 + 46, y: bottom + 27)
        lanternButton.strokeColor = .white
        lanternButton.lineWidth = 2
        addChild(lanternButton)
        let lanternIcon = SKSpriteNode(texture: CampStyle.lantern, size: CGSize(width: 34, height: 34))
        lanternIcon.position = CGPoint(x: 0, y: 4)
        lanternButton.addChild(lanternIcon)
        lanternCount.position = CGPoint(x: 0, y: -20)
        lanternButton.addChild(lanternCount)
    }

    /// The three items in store on one pill, the backpack on a pill below.
    private func addStore(top: CGFloat, left: CGFloat) {
        let store = CampStyle.pill(CGRect(x: left, y: top - 40, width: 270, height: 40))
        addChild(store)
        for (index, item) in CampRules.Item.allCases.enumerated() {
            let x = left + 22 + CGFloat(index) * 88
            let icon = SKSpriteNode(texture: CampStyle.icon(item), size: CGSize(width: 28, height: 28))
            icon.position = CGPoint(x: x, y: top - 20)
            store.addChild(icon)
            let amount = CampStyle.label(size: 15)
            amount.horizontalAlignmentMode = .left
            amount.position = CGPoint(x: x + 17, y: top - 20)
            store.addChild(amount)
            amounts[item] = amount
        }
        let pack = CampStyle.pill(CGRect(x: left, y: top - 84, width: 112, height: 36))
        addChild(pack)
        let packIcon = SKSpriteNode(texture: CampStyle.backpack, size: CGSize(width: 26, height: 26))
        packIcon.position = CGPoint(x: left + 22, y: top - 66)
        pack.addChild(packIcon)
        bag.horizontalAlignmentMode = .left
        bag.position = CGPoint(x: left + 40, y: top - 66)
        pack.addChild(bag)
    }

    /// Under the pause button, which takes the corner's top 56 pt.
    private func addClock(top: CGFloat, right: CGFloat) {
        let clock = CampStyle.pill(CGRect(x: right - 128, y: top - 104, width: 128, height: 40))
        addChild(clock)
        let dial = Self.dial(radius: 14)
        dial.position = CGPoint(x: right - 104, y: top - 84)
        clock.addChild(dial)
        hand.path = CGPath(rect: CGRect(x: -1, y: 0, width: 2, height: 12), transform: nil)
        hand.fillColor = .white
        hand.strokeColor = .clear
        hand.position = dial.position
        clock.addChild(hand)
        dayLabel.horizontalAlignmentMode = .left
        dayLabel.position = CGPoint(x: right - 84, y: top - 84)
        clock.addChild(dayLabel)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// A clock face: the day's share of the circle in gold, the night's in navy.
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
        rim.strokeColor = .white
        rim.lineWidth = 1.5
        face.addChild(rim)
        return face
    }

    func show(_ game: CampGame, lanternMode: Bool) {
        for (item, label) in amounts {
            Self.set(label, IdleNumber.format(Double(game.storage[item, default: 0])))
        }
        Self.set(bag, "\(IdleNumber.format(Double(game.carried)))/\(IdleNumber.format(Double(game.capacity)))")
        bag.fontColor = game.carried >= game.capacity ? CampStyle.glow : .white
        Self.set(dayLabel, String(localized: "camp.day \(game.day)"))
        hand.zRotation = -CGFloat(game.clock / CampRules.cycle) * 2 * .pi
        let canBuild = CampRules.Building.allCases.contains { game.check($0) == .ready }
        buildButton.glowWidth = canBuild ? 6 : 0
        buildButton.strokeColor = canBuild ? CampStyle.glow : .white
        if canBuild, buildButton.action(forKey: "pulse") == nil {
            buildButton.run(.repeatForever(.sequence([.scale(to: 1.06, duration: 0.5), .scale(to: 1, duration: 0.5)])),
                            withKey: "pulse")
        } else if !canBuild {
            buildButton.removeAction(forKey: "pulse")
            buildButton.setScale(1)
        }
        let limit = game.lanternLimit
        lanternButton.isHidden = limit == 0
        lanternButton.fillColor = lanternMode ? UIColor(red: 0.85, green: 0.25, blue: 0.2, alpha: 0.9)
                                              : UIColor(white: 0, alpha: 0.45)
        Self.set(lanternCount, "\(game.lanterns.count)/\(limit)")
    }

    /// Shown every frame: a label is only re-rendered when its text changes.
    private static func set(_ label: SKLabelNode, _ text: String) {
        if label.text != text { label.text = text }
    }

    func control(at point: CGPoint) -> Control? {
        if buildButton.contains(point) { return .build }
        if !lanternButton.isHidden, hypot(point.x - lanternButton.position.x, point.y - lanternButton.position.y) < 34 {
            return .lanterns
        }
        return nil
    }
}
