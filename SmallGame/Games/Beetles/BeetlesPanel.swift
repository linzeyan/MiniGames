import SpriteKit

/// The upgrade panel along the bottom. Folded, it's one row: each line's
/// beetle with its level, tapped to level it up. Unfolded, each line also
/// gets its evolve and favor buttons, and a last row holds the hatch
/// upgrade, emerging and the beetle book.
final class BeetlesPanel: SKNode {
    enum Action: Hashable {
        case level(BeetlesRules.Line)
        case evolve(BeetlesRules.Line)
        case favor(BeetlesRules.Line)
        case hatch
        case emerge
        case dex
        case fold
    }

    private enum T {
        static let margin: CGFloat = 8
        static let headRow: CGFloat = 80
        static let row: CGFloat = 40
        static let footRow: CGFloat = 46
        static let gap: CGFloat = 4
        static let tab = CGSize(width: 92, height: 30)
    }

    private(set) var isOpen = false
    private let width: CGFloat
    private let bottom: CGFloat
    private let backing = SKShapeNode()
    private let tab = SKShapeNode(rectOf: T.tab, cornerRadius: 12)
    private let tabLabel = ChromeLabel()
    private var buttons: [(action: Action, node: SKShapeNode)] = []
    private var icons: [BeetlesRules.Line: SKSpriteNode] = [:]
    private var labels: [Action: [SKLabelNode]] = [:]

    init(width: CGFloat, bottom: CGFloat) {
        self.width = width
        self.bottom = bottom
        super.init()
        zPosition = 30
        backing.fillColor = BeetlesStyle.plate
        backing.strokeColor = Chrome.ink
        backing.lineWidth = Chrome.outline
        addChild(backing)
        tab.fillColor = BeetlesStyle.plate
        tab.strokeColor = Chrome.ink
        tab.lineWidth = Chrome.outline
        tabLabel.verticalAlignmentMode = .center
        tab.addChild(tabLabel)
        addChild(tab)
        build()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Top edge of the panel, tab excluded: where the nest sits.
    var top: CGFloat {
        bottom + T.headRow + T.gap * 2 + (isOpen ? 2 * (T.row + T.gap) + T.footRow + T.gap : 0)
    }

    func toggle() {
        isOpen.toggle()
        build()
    }

    private var column: CGFloat { (width - 2 * T.margin) / CGFloat(BeetlesRules.Line.allCases.count) }

    /// Lays the buttons out bottom-up, so folding only drops the upper rows.
    private func build() {
        buttons.forEach { $0.node.removeFromParent() }
        buttons = []
        labels = [:]
        icons = [:]
        var y = bottom + T.gap
        if isOpen {
            let third = (width - 2 * T.margin - 2 * T.gap) / 3
            for (index, action) in [Action.hatch, .emerge, .dex].enumerated() {
                let x = T.margin + CGFloat(index) * (third + T.gap)
                addButton(action, CGRect(x: x, y: y, width: third, height: T.footRow), lines: 2)
            }
            y += T.footRow + T.gap
            for isFavor in [true, false] {
                for (index, line) in BeetlesRules.Line.allCases.enumerated() {
                    let rect = CGRect(x: T.margin + CGFloat(index) * column + T.gap / 2, y: y,
                                      width: column - T.gap, height: T.row)
                    addButton(isFavor ? .favor(line) : .evolve(line), rect, lines: 2)
                }
                y += T.row + T.gap
            }
        }
        for (index, line) in BeetlesRules.Line.allCases.enumerated() {
            let rect = CGRect(x: T.margin + CGFloat(index) * column + T.gap / 2, y: y,
                              width: column - T.gap, height: T.headRow)
            let button = addButton(.level(line), rect, lines: 2, textTop: 40)
            let icon = SKSpriteNode()
            icon.size = CGSize(width: 34, height: 34)
            icon.position = CGPoint(x: rect.midX, y: rect.maxY - 21)
            button.addChild(icon)
            icons[line] = icon
        }
        backing.path = CGPath(roundedRect: CGRect(x: 2, y: bottom - 40, width: width - 4, height: top - bottom + 40),
                              cornerWidth: 18, cornerHeight: 18, transform: nil)
        tab.position = CGPoint(x: width - T.margin - T.tab.width / 2, y: top + T.tab.height / 2 - 4)
        tabLabel.attributedText = Chrome.text(String(localized: isOpen ? "beetles.fold" : "beetles.unfold"),
                                              font: Chrome.textFont(size: 14))
    }

    /// A rounded button with `lines` centered labels, filled in by `show`.
    @discardableResult
    private func addButton(_ action: Action, _ rect: CGRect, lines: Int, textTop: CGFloat = 0) -> SKShapeNode {
        let node = SKShapeNode(rect: rect, cornerRadius: 10)
        node.lineWidth = 2
        node.strokeColor = Chrome.ink
        var made: [SKLabelNode] = []
        let usable = rect.height - textTop
        for index in 0..<lines {
            let label = ChromeLabel()
            label.verticalAlignmentMode = .center
            let step = usable / CGFloat(lines + 1)
            label.position = CGPoint(x: rect.midX, y: rect.minY + usable - step * CGFloat(index + 1) + 2)
            node.addChild(label)
            made.append(label)
        }
        addChild(node)
        buttons.append((action, node))
        labels[action] = made
        return node
    }

    func action(at point: CGPoint) -> Action? {
        if tab.contains(point) { return .fold }
        return buttons.first { $0.node.contains(point) }?.action
    }

    func contains(point: CGPoint) -> Bool {
        point.y < top || tab.contains(point)
    }

    // MARK: - Showing the state

    func show(_ game: BeetlesRules.Game) {
        let honey = game.save.honey
        for (action, node) in buttons {
            let texts: [String]
            let cost: Double?
            switch action {
            case let .level(line):
                let state = game.save.line(line)
                icons[line]?.texture = BeetlesStyle.texture(species: BeetlesRules.species(line, tier: state.tier))
                cost = game.save.levelCost(line)
                texts = [String(localized: "beetles.level \(state.level)"), IdleNumber.format(cost ?? 0)]
            case let .evolve(line):
                (texts, cost) = evolveTexts(line, game)
            case let .favor(line):
                cost = game.save.favorCost(line)
                texts = [String(localized: cost == nil ? "beetles.favored" : "beetles.favor"),
                         cost.map(IdleNumber.format) ?? "×\(BeetlesRules.favoredWeight)"]
            case .hatch:
                cost = game.save.hatchUpgradeCost
                texts = [String(localized: "beetles.hatch_taps \(game.save.hatchCost)"),
                         cost.map(IdleNumber.format) ?? String(localized: "beetles.max")]
            case .emerge:
                let sap = game.save.sapOnEmerging
                cost = sap > 0 ? 0 : nil
                texts = [String(localized: "beetles.emerge"),
                         sap > 0 ? "+\(sap)" : String(localized: "beetles.emerge_at \(BeetlesRules.rebirthStage)")]
            case .dex:
                cost = 0
                texts = [String(localized: "beetles.dex"),
                         "\(game.save.dex.count)/\(BeetlesRules.allSpecies.count)"]
            case .fold:
                continue
            }
            let ready = cost.map { $0 <= honey } ?? false
            let restyle = node.fillColor != (ready ? BeetlesStyle.moss : Self.idle)
            for (index, (label, text)) in zip(labels[action] ?? [], texts).enumerated()
            where restyle || label.attributedText?.string != text {
                label.attributedText = index == 0 ? Chrome.text(text, font: Chrome.textFont(size: 13))
                    : Chrome.text(text, font: Chrome.numberFont(size: 13), color: ready ? .white : BeetlesStyle.gold)
            }
            node.fillColor = ready ? BeetlesStyle.moss : Self.idle
            node.alpha = cost == nil && action != .dex ? 0.55 : 1
        }
    }

    private static let idle = UIColor(red: 0.2, green: 0.13, blue: 0.08, alpha: 1)

    private func evolveTexts(_ line: BeetlesRules.Line, _ game: BeetlesRules.Game) -> ([String], Double?) {
        guard let cost = game.save.evolveCost(line) else {
            return ([String(localized: "beetles.evolve"), String(localized: "beetles.max")], nil)
        }
        if let stage = game.save.evolveLock(line) {
            return ([String(localized: "beetles.evolve"), String(localized: "beetles.locked \(stage)")], nil)
        }
        return ([String(localized: "beetles.evolve"), IdleNumber.format(cost)], cost)
    }
}
