import SpriteKit

/// A battle on stage: the table of four, the hero with the weapon in hand,
/// and the moves in hand along the bottom.
extension PuppetsScene {
    // MARK: - Battle

    /// The table's middle: under the status bar and the battle's caption.
    var tableY: CGFloat { top - 170 }
    var handY: CGFloat { bottom + 12 + T.handSize.height / 2 }

    func tableSlot(_ index: Int, count: Int) -> CGPoint {
        let gap = (contentWidth - 4 * T.cardSize.width) / 3
        return CGPoint(x: T.margin + T.cardSize.width / 2 + CGFloat(index) * (T.cardSize.width + gap), y: tableY)
    }

    func drawBattle(_ battle: PuppetsBattle, node: Int) {
        guard let run = ongoing else { return }
        statusBar(run, hp: battle.hp, silver: battle.silver)
        let isBoss = run.node(node).kind == .boss
        let boss = run.node(node).cards?.first(where: \.isBoss)?.id ?? ""
        let caption = isBoss
            ? String(localized: "puppets.boss_battle \(PuppetsText.name(boss))")
            : String(localized: "puppets.battle \(run.act + 1)")
        add(PuppetsStyle.label(caption, size: 16, color: PuppetsStyle.gold), at: CGPoint(x: width / 2, y: top - 64))
        let instruction = battle.outcome == .ongoing
            ? String(localized: "puppets.take_more \(battle.remaining) \(battle.pile.count)")
            : ""
        add(PuppetsStyle.label(instruction, size: 14, color: .white), at: CGPoint(x: width / 2, y: top - 88))
        drawTable(battle)
        drawHero(battle, run: run)
        drawHand(battle)
    }

    func drawTable(_ battle: PuppetsBattle) {
        let fresh = battle.turn != shownTurn
        shownTurn = battle.turn
        for (index, card) in battle.table.enumerated() {
            let point = tableSlot(index, count: battle.table.count)
            let node = PuppetsCards.field(card, size: T.cardSize)
            node.position = point
            if fresh {
                node.setScale(0.5)
                node.alpha = 0
                node.run(.sequence([.wait(forDuration: 0.06 * Double(index)),
                                    .group([.scale(to: 1, duration: 0.16), .fadeIn(withDuration: 0.12)])]))
            }
            add(node)
            let (text, color) = preview(card, battle)
            let badge = PuppetsStyle.label(text, size: 15, color: color)
            add(badge, at: CGPoint(x: point.x, y: point.y - T.cardSize.height / 2 - 14))
            target(CGRect(x: point.x - T.cardSize.width / 2, y: point.y - T.cardSize.height / 2 - 26,
                          width: T.cardSize.width, height: T.cardSize.height + 26), .take(index))
        }
        if fresh, battle.turn > 1 { AudioManager.shared.play("sfx_card", volume: 0.5) }
    }

    /// What taking a card would do now, under it: the blood a monster would
    /// cost, a potion's healing (or that it would go to waste), the silver.
    func preview(_ card: FieldCard, _ battle: PuppetsBattle) -> (String, UIColor) {
        let fighter = battle.fighter
        switch card.kind {
        case .monster:
            let damage = max(0, fighter.damage(from: card) - fighter.shield)
            return (damage == 0 ? String(localized: "puppets.no_harm") : "−\(damage)",
                    damage == 0 ? PuppetsStyle.gold : UIColor(red: 1, green: 0.45, blue: 0.4, alpha: 1))
        case .weapon:
            return (String(localized: "puppets.equip"), UIColor(red: 0.7, green: 0.82, blue: 1, alpha: 1))
        case .potion:
            let heal = fighter.healing(from: card)
            return heal > 0 ? ("+\(heal)", UIColor(red: 0.5, green: 0.95, blue: 0.6, alpha: 1))
                : (String(localized: "puppets.wasted"), .lightGray)
        case .silver:
            return ("+\(card.value + fighter.silverBonus)", PuppetsStyle.gold)
        }
    }

    /// The hero puppet, the weapon in hand and how blunt it is, inner
    /// strength, what's still in effect, and the retreat.
    func drawHero(_ battle: PuppetsBattle, run: PuppetsRun) {
        let rowY = tableY - T.cardSize.height / 2 - 120
        let hero = PuppetsStyle.picture(PuppetsStyle.puppet(run.hero), fitting: CGSize(width: 96, height: 128))
        add(hero, at: CGPoint(x: T.margin + 48, y: rowY))
        let weaponPoint = CGPoint(x: T.margin + 96 + 12 + T.cardSize.width / 2, y: rowY)
        let fighter = battle.fighter
        if let value = fighter.weapon, let weapon = currentWeapon(battle, value: value) {
            add(PuppetsCards.field(weapon, size: T.cardSize), at: weaponPoint)
            let edge = fighter.limit.map { String(localized: "puppets.blunt \($0)") }
                ?? String(localized: "puppets.sharp")
            let note = PuppetsStyle.label(edge, size: 12, color: .white)
            add(note, at: CGPoint(x: weaponPoint.x, y: rowY - T.cardSize.height / 2 - 12))
        } else {
            let rect = CGRect(x: weaponPoint.x - T.cardSize.width / 2, y: rowY - T.cardSize.height / 2,
                              width: T.cardSize.width, height: T.cardSize.height)
            let empty = SKShapeNode(rect: rect, cornerRadius: 10)
            empty.strokeColor = UIColor(white: 1, alpha: 0.4)
            empty.lineWidth = 1.5
            empty.fillColor = UIColor(white: 0, alpha: 0.25)
            add(empty)
            add(PuppetsStyle.label(String(localized: "puppets.bare_hands"), size: 13, color: .white), at: weaponPoint)
        }
        var lines = [String(localized: "puppets.stat.qi") + " " + qiPips(battle.qi)]
        if fighter.shield > 0 { lines.append(String(localized: "puppets.shield_left \(fighter.shield)")) }
        if fighter.nextWeaken > 0 { lines.append(String(localized: "puppets.fx.weaken \(fighter.nextWeaken)")) }
        if fighter.turnWeaken > 0 { lines.append(String(localized: "puppets.fx.weaken_turn \(fighter.turnWeaken)")) }
        if fighter.everyPotion { lines.append(String(localized: "puppets.fx.every_potion")) }
        let statusX = weaponPoint.x + T.cardSize.width / 2 + 12
        for (index, line) in lines.enumerated() {
            let label = PuppetsStyle.label(line, size: 13, color: index == 0 ? PuppetsStyle.gold : .white)
            label.horizontalAlignmentMode = .left
            label.position = CGPoint(x: statusX, y: rowY + 50 - CGFloat(index) * 20)
            PuppetsStyle.fit(label, width: width - statusX - 8)
            add(label)
        }
        let retreat = CGRect(x: statusX, y: rowY - 60, width: width - statusX - 14, height: 42)
        button(String(localized: "puppets.retreat \(battle.retreatsLeft)"), retreat, .retreat, primary: false,
               enabled: battle.canRetreat)
    }

    /// The weapon in hand as a card, honing included; its name goes by the
    /// card it came from.
    func currentWeapon(_ battle: PuppetsBattle, value: Int) -> FieldCard? {
        FieldCard(kind: .weapon, id: PuppetsContent.weapon(for: value), value: value)
    }

    func qiPips(_ qi: Int) -> String {
        String(repeating: "●", count: qi) + String(repeating: "○", count: max(0, PuppetsRules.Tuning.qi - qi))
    }

    func drawHand(_ battle: PuppetsBattle) {
        let count = battle.hand.count
        let gap: CGFloat = 8
        let total = CGFloat(count) * T.handSize.width + CGFloat(max(0, count - 1)) * gap
        for (index, card) in battle.hand.enumerated() {
            let node = PuppetsCards.skill(card, size: T.handSize, showsText: false)
            let x = width / 2 - total / 2 + T.handSize.width / 2 + CGFloat(index) * (T.handSize.width + gap)
            node.position = CGPoint(x: x, y: handY + (selectedSkill == index ? 10 : 0))
            if selectedSkill == index {
                node.strokeColor = PuppetsStyle.gold
                node.lineWidth = 4
            }
            node.alpha = battle.canPlay(index) ? 1 : 0.55
            add(node)
            target(CGRect(x: x - T.handSize.width / 2, y: handY - T.handSize.height / 2, width: T.handSize.width,
                          height: T.handSize.height + 10), .skill(index))
        }
        let stripY = handY + T.handSize.height / 2 + 22
        let strip = CGRect(x: T.margin - 6, y: stripY, width: contentWidth + 12, height: 70)
        add(PuppetsStyle.panel(strip))
        guard let index = selectedSkill, battle.hand.indices.contains(index),
              let skill = PuppetsContent.skill(battle.hand[index]) else {
            let hint = PuppetsStyle.paragraph(String(localized: count == 0 ? "puppets.hint_no_moves" : "puppets.hint"),
                                              width: strip.width - 24, size: 13, color: PuppetsStyle.faded)
            hint.horizontalAlignmentMode = .center
            add(hint, at: CGPoint(x: strip.midX, y: strip.maxY - 14))
            return
        }
        let name = PuppetsStyle.label(PuppetsText.name(skill.id), size: 16, color: PuppetsStyle.lacquer)
        name.horizontalAlignmentMode = .left
        name.position = CGPoint(x: strip.minX + 14, y: strip.maxY - 18)
        add(name)
        let text = PuppetsStyle.paragraph(PuppetsText.describe(skill), width: strip.width - 130, size: 12)
        text.horizontalAlignmentMode = .left
        text.position = CGPoint(x: strip.minX + 14, y: strip.maxY - 32)
        add(text)
        let playable = battle.canPlay(index)
        let use = CGRect(x: strip.maxX - 104, y: strip.midY - 20, width: 92, height: 40)
        button(String(localized: playable ? "puppets.use" : "puppets.cannot_use"), use, .useSkill, enabled: playable)
    }
}
