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
    private var badges: [Action: SKShapeNode] = [:]
    private var shownParty: [QuestRules.Hero] = []

    init(width: CGFloat, bottom: CGFloat) {
        self.width = width
        self.bottom = bottom
        super.init()
        zPosition = 30
        let backing = SKShapeNode(rect: CGRect(x: 2, y: bottom - 40, width: width - 4, height: top - bottom + 40),
                                  cornerRadius: 18)
        backing.fillColor = QuestStyle.night
        backing.strokeColor = UIColor(red: 0.5, green: 0.45, blue: 0.85, alpha: 1)
        backing.lineWidth = 2
        addChild(backing)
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
        shownParty = party
        let half = (width - 2 * T.margin - T.gap) / 2
        for (index, action) in [Action.team, .bag].enumerated() {
            let rect = CGRect(x: T.margin + CGFloat(index) * (half + T.gap), y: bottom + T.gap, width: half,
                              height: T.footRow)
            addButton(action, rect, lines: 1)
            let badge = SKShapeNode(circleOfRadius: 6)
            badge.fillColor = QuestStyle.danger
            badge.strokeColor = .white
            badge.position = CGPoint(x: rect.maxX - 12, y: rect.maxY - 10)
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
        node.lineWidth = 2
        var made: [SKLabelNode] = []
        for index in 0..<lines {
            let label = QuestStyle.label(index == 0 ? 14 : 13,
                                         font: index == 0 ? QuestStyle.font : QuestStyle.numberFont)
            let step = rect.height / CGFloat(lines + 1)
            label.position = CGPoint(x: rect.midX, y: rect.maxY - step * CGFloat(index + 1))
            node.addChild(label)
            made.append(label)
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
                         "▲ " + IdleNumber.format(cost)]
            case .team:
                texts = [String(localized: "quest.team")]
                badges[action]?.isHidden = !game.save.joined.contains { game.save.canStarUp($0) }
            case .bag:
                texts = [String(localized: "quest.bag") + " " + String(game.save.bag.values.reduce(0, +))]
                badges[action]?.isHidden = !(game.save.canMerge || Self.hasUpgrade(game.save))
            }
            for (label, text) in zip(labels[action] ?? [], texts) where label.text != text {
                label.text = text
            }
            node.fillColor = ready ? QuestStyle.ready : UIColor(white: 0, alpha: 0.3)
            node.strokeColor = ready ? QuestStyle.gold : UIColor(white: 1, alpha: 0.18)
        }
    }

    /// Whether "wear the best" would change anything.
    static func hasUpgrade(_ save: QuestSave) -> Bool {
        var trial = save
        return trial.equipBest()
    }
}
