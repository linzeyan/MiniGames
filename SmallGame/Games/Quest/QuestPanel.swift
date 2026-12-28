import SpriteKit

/// The panel along the bottom: one level-up button per party hero, and a
/// row opening the class (stars, who's out) and the bag (gear).
final class QuestPanel: SKNode {
    enum Action: Hashable {
        case level(QuestRules.Hero)
        case team
        case bag
    }

    private enum T {
        static let margin: CGFloat = 8
        static let headRow: CGFloat = 62
        static let footRow: CGFloat = 44
        static let gap: CGFloat = 6
    }

    private let width: CGFloat
    private let bottom: CGFloat
    private var buttons: [(action: Action, node: SKShapeNode)] = []
    private var labels: [Action: [SKLabelNode]] = [:]
    private var coinIcons: [Action: SKSpriteNode] = [:]
    private var plates: [Action: (sprite: SKSpriteNode, lit: Bool?)] = [:]
    private var badges: [Action: SKShapeNode] = [:]
    private var shownParty: [QuestRules.Hero] = []

    init(width: CGFloat, bottom: CGFloat) {
        self.width = width
        self.bottom = bottom
        super.init()
        zPosition = 30
        let frame = CGRect(x: 2, y: bottom - 40, width: width - 4, height: top - bottom + 46)
        let wood = Chrome.plateNode(size: frame.size, fill: QuestStyle.wood, radius: 20)
        wood.position = CGPoint(x: frame.midX, y: frame.midY)
        addChild(wood)
        let board = Chrome.plateNode(size: CGSize(width: frame.width - 14, height: frame.height - 14),
                                     fill: QuestStyle.board, radius: 14)
        board.position = wood.position
        board.zPosition = 0.5
        addChild(board)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Top edge of the panel: where the hero bar sits.
    var top: CGFloat { bottom + T.footRow + T.headRow + T.gap * 3 }

    private func build(_ party: [QuestRules.Hero]) {
        buttons.forEach { $0.node.removeFromParent() }
        buttons = []
        labels = [:]
        badges = [:]
        coinIcons = [:]
        plates = [:]
        shownParty = party
        let half = (width - 2 * T.margin - T.gap) / 2
        for (index, action) in [Action.team, .bag].enumerated() {
            let rect = CGRect(x: T.margin + CGFloat(index) * (half + T.gap), y: bottom + T.gap, width: half,
                              height: T.footRow)
            addButton(action, rect, lines: 1)
            let badge = SKShapeNode(circleOfRadius: 7)
            badge.fillColor = QuestStyle.danger
            badge.strokeColor = Chrome.ink
            badge.lineWidth = 2
            badge.position = CGPoint(x: rect.maxX - 12, y: rect.maxY - 10)
            badge.zPosition = 3
            badge.isHidden = true
            buttons.last?.node.addChild(badge)
            badges[action] = badge
        }
        let column = (width - 2 * T.margin) / CGFloat(QuestRules.partySize)
        for (index, hero) in party.enumerated() {
            let rect = CGRect(x: T.margin + CGFloat(index) * column + T.gap / 2, y: bottom + T.footRow + T.gap * 2,
                              width: column - T.gap, height: T.headRow)
            addButton(.level(hero), rect, lines: 2)
        }
    }

    private func addButton(_ action: Action, _ rect: CGRect, lines: Int) {
        let node = SKShapeNode(rect: rect, cornerRadius: 12)
        node.fillColor = .clear
        node.strokeColor = .clear
        node.zPosition = 1
        let plate = SKSpriteNode()
        plate.position = CGPoint(x: rect.midX, y: rect.midY)
        node.addChild(plate)
        plates[action] = (plate, nil)
        var made: [SKLabelNode] = []
        for index in 0..<lines {
            let label = ChromeLabel()
            label.verticalAlignmentMode = .center
            label.zPosition = 2
            let step = rect.height / CGFloat(lines + 1)
            label.position = CGPoint(x: rect.midX, y: rect.maxY - step * CGFloat(index + 1) + (lines > 1 ? 2 : 0))
            node.addChild(label)
            made.append(label)
        }
        if lines > 1 {
            let coin = Chrome.iconNode(.coin, size: 13)
            coin.zPosition = 2
            node.addChild(coin)
            coinIcons[action] = coin
        }
        addChild(node)
        buttons.append((action, node))
        labels[action] = made
    }

    func action(at point: CGPoint) -> Action? {
        buttons.first { $0.node.contains(point) }?.action
    }

    func contains(point: CGPoint) -> Bool { point.y < top }

    func show(_ game: QuestRules.Game) {
        let party = game.save.partyHeroes
        if party != shownParty { build(party) }
        for (action, node) in buttons {
            let texts: [String]
            var ready = false
            switch action {
            case let .level(hero):
                let level = game.save.hero(hero)?.level ?? 1
                let cost = game.save.levelCost(hero) ?? 0
                ready = cost <= game.save.coins
                texts = [QuestStyle.name(hero) + " " + String(localized: "quest.level \(level)"),
                         IdleNumber.format(cost)]
            case .team:
                texts = [String(localized: "quest.team")]
                badges[action]?.isHidden = !game.save.joined.contains { game.save.canStarUp($0) }
            case .bag:
                texts = [String(localized: "quest.bag") + " " + String(game.save.bag.values.reduce(0, +))]
                badges[action]?.isHidden = !(game.save.canMerge || Self.hasUpgrade(game.save))
            }
            let restyle = plates[action]?.lit != ready
            for (index, (label, text)) in zip(labels[action] ?? [], texts).enumerated()
            where restyle || label.attributedText?.string != text {
                label.attributedText = index == 0 ? Chrome.text(text, font: Chrome.textFont(size: 14))
                    : QuestStyle.number(text, size: 15, color: ready ? .white : QuestStyle.gold)
                if index == 1, let coin = coinIcons[action] {
                    let shift = (coin.size.width + 4) / 2
                    label.position.x = node.frame.midX + shift
                    coin.position = CGPoint(x: label.position.x - label.frame.width / 2 - shift, y: label.position.y)
                }
            }
            if restyle, let plate = plates[action] {
                let size = node.frame.size
                plate.sprite.texture = Chrome.plate(size: size, fill: ready ? QuestStyle.lit : QuestStyle.slate,
                                                    radius: 12)
                plate.sprite.size = CGSize(width: size.width + 2 * (Chrome.outline + Chrome.drop),
                                           height: size.height + 2 * (Chrome.outline + Chrome.drop))
                plates[action] = (plate.sprite, ready)
            }
        }
    }

    /// Whether "wear the best" would change anything.
    static func hasUpgrade(_ save: QuestSave) -> Bool {
        var trial = save
        return trial.equipBest()
    }
}
