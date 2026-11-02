import SpriteKit

/// The panel's buttons, and the two cards that hold the fight: the class
/// (stars, passives, who's out) and the bag (gear to wear and merge).
extension QuestScene {
    func perform(_ action: QuestPanel.Action) {
        switch action {
        case let .level(hero):
            guard game.levelUp(hero) else {
                Haptics.notify(.warning)
                return
            }
            AudioManager.shared.play("sfx_coin", volume: 0.5)
            Haptics.impact(.light)
        case .team:
            showTeam()
        case .bag:
            showBag()
        }
        refresh()
        persist()
    }

    // MARK: - Cards

    private func card(height: CGFloat, title: String) -> (layer: SKNode, card: SKShapeNode) {
        let layer = SKNode()
        layer.zPosition = 50
        let dim = SKSpriteNode(color: UIColor(white: 0, alpha: 0.55), size: size)
        dim.position = CGPoint(x: size.width / 2, y: size.height / 2)
        layer.addChild(dim)
        let width = size.width - 24
        let card = SKShapeNode(rect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height),
                               cornerRadius: 20)
        card.fillColor = QuestStyle.night.withAlphaComponent(0.97)
        card.strokeColor = QuestStyle.gold
        card.lineWidth = 2
        card.position = CGPoint(x: size.width / 2, y: size.height / 2)
        layer.addChild(card)
        let heading = QuestStyle.label(20)
        heading.text = title
        heading.position = CGPoint(x: 0, y: height / 2 - 28)
        card.addChild(heading)
        let close = QuestStyle.label(13, color: UIColor(white: 1, alpha: 0.65))
        close.text = String(localized: "quest.tap_close")
        close.position = CGPoint(x: 0, y: -height / 2 + 18)
        card.addChild(close)
        return (layer, card)
    }

    private func button(_ text: String, name: String, size: CGSize, on: Bool) -> SKShapeNode {
        let button = SKShapeNode(rectOf: size, cornerRadius: 10)
        button.fillColor = on ? QuestStyle.ready : UIColor(white: 0, alpha: 0.35)
        button.strokeColor = on ? QuestStyle.gold : UIColor(white: 1, alpha: 0.25)
        button.lineWidth = 1.5
        button.name = name
        let label = QuestStyle.label(13)
        label.text = text
        button.addChild(label)
        return button
    }

    /// Every class leader: level, stars and the passive the third star
    /// brings, the gear they wear, and who's out fighting.
    func showTeam() {
        let row: CGFloat = 92
        let heroes = QuestRules.Hero.allCases
        let (layer, card) = card(height: row * CGFloat(heroes.count) + 84,
                                 title: String(localized: "quest.team") + "  "
                                     + String(game.save.party.count) + "/" + String(QuestRules.partySize))
        for (index, hero) in heroes.enumerated() {
            teamRow(hero, y: card.frame.height / 2 - 62 - row * (CGFloat(index) + 0.5), in: card)
        }
        layer.name = "team"
        present(layer)
    }

    private func teamRow(_ hero: QuestRules.Hero, y: CGFloat, in card: SKNode) {
        let width = size.width - 24
        let left = -width / 2 + 80
        let face = SKSpriteNode(texture: QuestStyle.texture(hero), size: CGSize(width: 64, height: 64))
        face.position = CGPoint(x: -width / 2 + 42, y: y)
        card.addChild(face)
        addText(QuestStyle.role(hero) + " " + QuestStyle.name(hero), size: 15, at: CGPoint(x: left, y: y + 26),
                in: card)
        guard let state = game.save.hero(hero) else {
            face.color = .black
            face.colorBlendFactor = 1
            face.alpha = 0.45
            addText(String(localized: "quest.joins_after \(hero.joinsAfter)"), size: 13,
                    color: UIColor(white: 1, alpha: 0.6), at: CGPoint(x: left, y: y), in: card)
            return
        }
        let stars = String(repeating: "★", count: state.stars)
            + String(repeating: "☆", count: QuestRules.maxStars - state.stars)
        addText(String(localized: "quest.level \(state.level)") + "  " + stars, size: 13, color: QuestStyle.gold,
                at: CGPoint(x: left, y: y + 5), in: card)
        // The worn pair sits just left of the buttons, on the level line,
        // which is short in every language; the passive below gets the
        // whole width up to the buttons, wrapping to a second line.
        let buttonsLeft = width / 2 - 104
        for (slotIndex, slot) in QuestRules.Slot.allCases.enumerated() {
            let tile = gearSlot(game.save.gear(hero, slot), side: 28)
            tile.position = CGPoint(x: buttonsLeft - 52 + CGFloat(slotIndex) * 32, y: y + 2)
            card.addChild(tile)
        }
        let passive = game.hasPassive(hero)
        let lock = passive ? "" : String(localized: "quest.passive_locked") + " "
        let line = addText(lock + QuestStyle.passive(hero), size: 11,
                           color: UIColor(white: 1, alpha: passive ? 0.9 : 0.5), at: CGPoint(x: left, y: y - 14),
                           in: card)
        line.verticalAlignmentMode = .top
        line.numberOfLines = 2
        line.preferredMaxLayoutWidth = buttonsLeft - 8 - left
        let starText = game.save.starCost(hero).map { String(localized: "quest.star_up \(state.shards) \($0)") }
            ?? String(localized: "quest.max")
        let star = button(starText, name: "star." + hero.rawValue, size: CGSize(width: 96, height: 30),
                          on: game.save.canStarUp(hero))
        star.position = CGPoint(x: width / 2 - 56, y: y + 16)
        card.addChild(star)
        let isOut = game.save.party.contains(hero.rawValue)
        let toggle = button(String(localized: isOut ? "quest.in_party" : "quest.benched"),
                            name: "party." + hero.rawValue, size: CGSize(width: 96, height: 30), on: isOut)
        toggle.position = CGPoint(x: width / 2 - 56, y: y - 20)
        card.addChild(toggle)
    }

    @discardableResult
    private func addText(_ text: String, size: CGFloat, color: UIColor = .white, at point: CGPoint,
                         in card: SKNode) -> SKLabelNode {
        let label = QuestStyle.label(size, color: color)
        label.horizontalAlignmentMode = .left
        label.text = text
        label.position = point
        card.addChild(label)
        return label
    }

    /// A worn piece, or an empty dashed slot.
    private func gearSlot(_ id: String?, side: CGFloat) -> SKNode {
        if let id { return QuestStyle.gearTile(id, side: side) }
        let empty = SKShapeNode(rectOf: CGSize(width: side, height: side), cornerRadius: side * 0.18)
        empty.strokeColor = UIColor(white: 1, alpha: 0.2)
        return empty
    }

    /// What each party hero wears, every piece in the bag with its bonus,
    /// and the two buttons that do the sorting: wear the best, merge.
    func showBag() {
        let columns = 6
        let items = game.save.bag.keys.sorted { lhs, rhs in
            let left = QuestRules.parseGear(lhs), right = QuestRules.parseGear(rhs)
            return (left?.gear.slot == .weapon ? 0 : 1, -(left?.rarity ?? 0), lhs)
                < (right?.gear.slot == .weapon ? 0 : 1, -(right?.rarity ?? 0), rhs)
        }
        let shown = Array(items.prefix(columns * 5))
        let rows = max(1, (shown.count + columns - 1) / columns)
        let width = size.width - 24
        let cell = (width - 32) / CGFloat(columns)
        let worn: CGFloat = 70
        let height = worn + CGFloat(rows) * (cell + 16) + 150
        let (layer, card) = card(height: height, title: String(localized: "quest.bag"))
        let top = height / 2 - 56
        wornRow(at: top - 24, in: card)
        for (index, id) in shown.enumerated() {
            let center = CGPoint(x: -width / 2 + 16 + cell * (CGFloat(index % columns) + 0.5),
                                 y: top - worn - (cell + 16) * (CGFloat(index / columns) + 0.5))
            let tile = QuestStyle.gearTile(id, side: cell - 10, count: game.save.bag[id])
            tile.position = CGPoint(x: center.x, y: center.y + 6)
            card.addChild(tile)
            let bonus = QuestStyle.label(10, color: UIColor(white: 1, alpha: 0.8))
            bonus.text = QuestStyle.bonusText(id)
            bonus.position = CGPoint(x: center.x, y: center.y - cell / 2 - 2)
            card.addChild(bonus)
        }
        if shown.isEmpty {
            let empty = QuestStyle.label(14, color: UIColor(white: 1, alpha: 0.6))
            empty.text = String(localized: "quest.bag_empty")
            empty.position = CGPoint(x: 0, y: top - worn - cell / 2)
            card.addChild(empty)
        }
        let equip = button(String(localized: "quest.equip_best"), name: "equip", size: CGSize(width: 140, height: 40),
                           on: QuestPanel.hasUpgrade(game.save))
        equip.position = CGPoint(x: -78, y: -height / 2 + 58)
        card.addChild(equip)
        let merge = button(String(localized: "quest.merge"), name: "merge", size: CGSize(width: 140, height: 40),
                           on: game.save.canMerge)
        merge.position = CGPoint(x: 78, y: -height / 2 + 58)
        card.addChild(merge)
        layer.name = "bag"
        present(layer)
    }

    /// Each party hero's face and the two pieces they wear.
    private func wornRow(at y: CGFloat, in card: SKNode) {
        let width = size.width - 24
        let party = game.save.partyHeroes
        let slotWidth = width / CGFloat(max(1, party.count))
        for (index, hero) in party.enumerated() {
            let x = -width / 2 + slotWidth * (CGFloat(index) + 0.5)
            let face = SKSpriteNode(texture: QuestStyle.texture(hero), size: CGSize(width: 34, height: 34))
            face.position = CGPoint(x: x - 31, y: y)
            card.addChild(face)
            for (slotIndex, slot) in QuestRules.Slot.allCases.enumerated() {
                let tile = gearSlot(game.save.gear(hero, slot), side: 26)
                tile.position = CGPoint(x: x + 1 + CGFloat(slotIndex) * 29, y: y)
                card.addChild(tile)
            }
        }
    }

    private func present(_ layer: SKNode) {
        overlay?.removeFromParent()
        addChild(layer)
        overlay = layer
    }

    private func close() {
        overlay?.removeFromParent()
        overlay = nil
        refresh()
    }

    func overlayTapped(at point: CGPoint) {
        guard let overlay else { return }
        let hit = overlay.nodes(at: point).compactMap(\.name)
            .first { $0.contains(".") || $0 == "equip" || $0 == "merge" }
        guard let hit else {
            close()
            return
        }
        let parts = hit.split(separator: ".").map(String.init)
        var changed = false
        switch parts.first {
        case "star":
            if let hero = parts.last.flatMap(QuestRules.Hero.init(rawValue:)) { changed = game.starUp(hero) }
        case "party":
            if let hero = parts.last.flatMap(QuestRules.Hero.init(rawValue:)) { changed = game.toggleParty(hero) }
        case "equip":
            changed = game.equipBest()
        case "merge":
            changed = game.mergeGear()
        default:
            break
        }
        guard changed else {
            Haptics.notify(.warning)
            return
        }
        AudioManager.shared.play(parts.first == "star" || parts.first == "merge" ? "sfx_loot" : "sfx_coin", volume: 0.5)
        Haptics.impact(.light)
        persist()
        // Redrawn in place with the new numbers.
        if overlay.name == "team" { showTeam() } else { showBag() }
        refresh()
    }
}
