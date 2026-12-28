import SpriteKit

/// The Build sheet: one row per building with its level, what the next
/// level does, and its price. A row that can be built now glows and builds
/// on a tap; one that can't says what's missing — how many of which item, or
/// the workbench level it waits for.
final class CampBuildPanel: SKNode {
    private static let rowHeight: CGFloat = 66
    private static let header: CGFloat = 54
    private let card: SKShapeNode
    private let title = CampStyle.label(size: 20, color: CampStyle.ink)
    private let close = SKShapeNode(circleOfRadius: 18)
    private var rows: [(building: CampRules.Building, node: SKShapeNode)] = []
    private let width: CGFloat

    init(size: CGSize) {
        width = min(size.width - 24, 380)
        let height = Self.header + CGFloat(CampRules.Building.allCases.count) * Self.rowHeight + 16
        card = SKShapeNode(rect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height), cornerRadius: 20)
        super.init()
        zPosition = 300
        let dim = SKSpriteNode(color: UIColor(white: 0, alpha: 0.45), size: size)
        addChild(dim)
        card.fillColor = UIColor(red: 0.98, green: 0.94, blue: 0.84, alpha: 1)
        card.strokeColor = Chrome.ink
        card.lineWidth = Chrome.outline
        let drop = SKShapeNode(rect: card.frame.offsetBy(dx: 0, dy: -Chrome.drop * 1.5), cornerRadius: 20)
        drop.fillColor = Chrome.ink
        drop.strokeColor = .clear
        addChild(drop)
        addChild(card)
        title.position = CGPoint(x: 0, y: height / 2 - Self.header / 2)
        card.addChild(title)
        close.fillColor = GameID.camp.plateColor
        close.strokeColor = Chrome.ink
        close.lineWidth = Chrome.outline
        close.position = CGPoint(x: width / 2 - 30, y: height / 2 - Self.header / 2)
        let cross = CGMutablePath()
        for (from, to) in [(CGPoint(x: -6, y: -6), CGPoint(x: 6, y: 6)), (CGPoint(x: -6, y: 6), CGPoint(x: 6, y: -6))] {
            cross.move(to: from)
            cross.addLine(to: to)
        }
        let mark = SKShapeNode(path: cross)
        mark.strokeColor = .white
        mark.lineWidth = 3
        mark.lineCap = .round
        close.addChild(mark)
        card.addChild(close)
        for (index, building) in CampRules.Building.allCases.enumerated() {
            let row = SKShapeNode(rect: CGRect(x: -width / 2 + 10, y: -Self.rowHeight / 2 + 3,
                                               width: width - 20, height: Self.rowHeight - 6), cornerRadius: 12)
            row.position = CGPoint(x: 0, y: height / 2 - Self.header - (CGFloat(index) + 0.5) * Self.rowHeight)
            card.addChild(row)
            rows.append((building, row))
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ game: CampGame) {
        title.text = String(localized: "menu.camp_level \(game.campLevel)")
        for (building, row) in rows {
            row.removeAllChildren()
            row.removeAllActions()
            row.position.x = 0
            let level = game.levels[building, default: 0]
            let check = game.check(building)
            row.fillColor = check == .ready ? UIColor(red: 1, green: 0.9, blue: 0.62, alpha: 1)
                                            : UIColor(white: 1, alpha: 0.55)
            row.strokeColor = check == .ready ? CampStyle.glow : .clear
            row.lineWidth = 3
            row.glowWidth = check == .ready ? 4 : 0
            let left = -width / 2 + 10
            let icon = SKSpriteNode(texture: CampStyle.icon(building), size: CGSize(width: 44, height: 44))
            icon.position = CGPoint(x: left + 32, y: 0)
            row.addChild(icon)
            let name = CampStyle.label("\(CampStyle.name(building))  Lv \(level)", size: 16, color: CampStyle.ink)
            name.horizontalAlignmentMode = .left
            name.position = CGPoint(x: left + 62, y: 11)
            row.addChild(name)
            let now = CampStyle.effect(building, level: level)
            let effect = check == .maxed ? now : "\(now) → \(CampStyle.effect(building, level: level + 1))"
            let detail = CampStyle.label(effect, size: 12, bold: false, color: CampStyle.ink.withAlphaComponent(0.8))
            detail.horizontalAlignmentMode = .left
            detail.position = CGPoint(x: left + 62, y: -12)
            row.addChild(detail)
            addPrice(to: row, building: building, level: level, check: check)
        }
    }

    /// The right-hand column: each item's price, or what's missing in red;
    /// "Max", or the workbench level it waits for.
    private func addPrice(to row: SKShapeNode, building: CampRules.Building, level: Int,
                          check: CampRules.UpgradeCheck) {
        let right = width / 2 - 18
        switch check {
        case .maxed, .locked:
            let text = if case let .locked(bench) = check {
                String(localized: "camp.locked \(bench)")
            } else {
                String(localized: "camp.maxed")
            }
            let note = CampStyle.label(text, size: 13, color: CampStyle.ink.withAlphaComponent(0.6))
            note.horizontalAlignmentMode = .right
            note.position = CGPoint(x: right, y: 0)
            row.addChild(note)
        case .ready, .short:
            let missing = if case let .short(short) = check { short } else { [CampRules.Item: Int]() }
            let cost = CampRules.cost(building, from: level)
            let items = CampRules.Item.allCases.filter { cost[$0] != nil }
            for (index, item) in items.enumerated() {
                let y = (CGFloat(items.count - 1) / 2 - CGFloat(index)) * 19
                let short = missing[item]
                let text = short.map { String(localized: "camp.short \(IdleNumber.format(Double($0)))") }
                    ?? IdleNumber.format(Double(cost[item] ?? 0))
                let amount = CampStyle.label(text, size: 13,
                                             color: short == nil ? CampStyle.ink : UIColor(red: 0.8, green: 0.15,
                                                                                           blue: 0.1, alpha: 1))
                amount.horizontalAlignmentMode = .right
                amount.position = CGPoint(x: right, y: y)
                row.addChild(amount)
                let icon = SKSpriteNode(texture: CampStyle.icon(item), size: CGSize(width: 18, height: 18))
                icon.position = CGPoint(x: right - amount.frame.width - 12, y: y)
                row.addChild(icon)
            }
        }
    }

    enum Hit {
        case close
        case building(CampRules.Building)
        case nothing
    }

    /// `point` in the panel's own space (it sits at the camera's center).
    func hit(_ point: CGPoint) -> Hit {
        let inCard = convert(point, to: card)
        if hypot(inCard.x - close.position.x, inCard.y - close.position.y) < 26 { return .close }
        if !card.contains(point) { return .close }
        for (building, row) in rows where row.contains(inCard) {
            return .building(building)
        }
        return .nothing
    }

    /// A row that can't be built yet gives a little shake instead.
    func shake(_ building: CampRules.Building) {
        guard let row = rows.first(where: { $0.building == building })?.node else { return }
        row.run(.sequence([.moveBy(x: 6, y: 0, duration: 0.05), .moveBy(x: -12, y: 0, duration: 0.1),
                           .moveBy(x: 6, y: 0, duration: 0.05)]))
    }
}
