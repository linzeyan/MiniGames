import SpriteKit

/// What the player does in a battle, an event, a temple or a shop, and the
/// little flourishes that answer it.
extension PuppetsScene {
    // MARK: - Battle

    func take(_ index: Int) {
        guard case .battle(var battle, let node) = phase, battle.table.indices.contains(index) else { return }
        let card = battle.table[index]
        let at = tableSlot(index, count: battle.table.count)
        guard let taken = battle.take(index) else { return }
        selectedSkill = nil
        phase = .battle(battle, node: node)
        react(to: taken, card: card, at: at)
        if battle.outcome != .ongoing { finishBattle() }
    }

    func useSkill() {
        guard case .battle(var battle, let node) = phase, let index = selectedSkill,
              battle.canPlay(index) else { return }
        battle.play(index)
        selectedSkill = nil
        phase = .battle(battle, node: node)
        AudioManager.shared.play("sfx_card")
        Haptics.impact(.light)
        floatText(String(localized: "puppets.move_used"), at: CGPoint(x: size.width / 2, y: handY + 90),
                  color: PuppetsStyle.gold)
        if battle.outcome != .ongoing { finishBattle() }
    }

    func retreat() {
        guard case .battle(var battle, let node) = phase, battle.retreat() else { return }
        selectedSkill = nil
        phase = .battle(battle, node: node)
        AudioManager.shared.play("sfx_card")
        showBanner(String(localized: "puppets.retreat_done"))
    }

    func react(to taken: Fighter.Taken, card: FieldCard, at point: CGPoint) {
        switch taken {
        case let .fought(damage, _, blocked):
            AudioManager.shared.play("sfx_hit")
            stageFight(card, damage: damage)
            if damage > 0 {
                Haptics.impact(.medium)
                floatText("−\(damage)", at: point, color: PuppetsStyle.blood)
                stage.run(.sequence([.moveBy(x: 6, y: 0, duration: 0.04), .moveBy(x: -12, y: 0, duration: 0.06),
                                     .moveBy(x: 6, y: 0, duration: 0.04)]))
            } else {
                floatText(blocked > 0 ? String(localized: "puppets.blocked") : String(localized: "puppets.felled"),
                          at: point, color: PuppetsStyle.gold)
            }
        case .armed:
            AudioManager.shared.play("sfx_card")
            pose("win", hold: 0.6)
            glow(UIColor(red: 0.7, green: 0.82, blue: 1, alpha: 1))
            floatText(PuppetsText.name(card.id), at: point, color: .white)
        case .healed(let amount):
            AudioManager.shared.play(amount > 0 ? "sfx_right" : "sfx_wrong", volume: 0.6)
            if amount > 0 { glow(UIColor(red: 0.5, green: 0.95, blue: 0.6, alpha: 1)) }
            floatText(amount > 0 ? "+\(amount)" : String(localized: "puppets.wasted"), at: point,
                      color: amount > 0 ? UIColor(red: 0.5, green: 0.95, blue: 0.6, alpha: 1) : .lightGray)
        case .looted(let amount):
            AudioManager.shared.play("sfx_coin")
            glow(PuppetsStyle.gold)
            floatText("+\(amount)", at: point, color: PuppetsStyle.gold)
        }
    }

    func finishBattle() {
        guard case .battle(let battle, let node) = phase else { return }
        isBusy = true
        let won = battle.outcome == .won
        if won {
            AudioManager.shared.play("sfx_gong")
            showBanner(String(localized: "puppets.battle_won"))
            pose("win", hold: 0)
        }
        run(.sequence([.wait(forDuration: T.battleEnd), .run { [weak self] in
            guard let self, var run = ongoing else { return }
            isBusy = false
            let step = run.finish(battle, at: node)
            self.ongoing = run
            arrive(step)
            render()
        }]), withKey: "battleEnd")
    }

    // MARK: - Events, temples, shops

    func choose(_ option: Int) {
        guard case .event(let node) = phase, var run = ongoing else { return }
        let step = run.choose(option, at: node)
        guard step != nil else { return }
        self.ongoing = run
        AudioManager.shared.play("sfx_card")
        arrive(step)
    }

    func pray() {
        guard case .temple(let node, _) = phase, var run = ongoing else { return }
        let healed = run.prayerHeal
        guard let step = run.pray(at: node) else { return }
        self.ongoing = run
        AudioManager.shared.play("sfx_gong", volume: 0.5)
        if healed > 0 {
            floatText("+\(healed)", at: CGPoint(x: size.width / 2, y: size.height / 2),
                      color: UIColor(red: 0.5, green: 0.95, blue: 0.6, alpha: 1))
        }
        arrive(step)
    }

    func removeCard(_ card: Int) {
        guard case .temple(let node, true) = phase, var run = ongoing,
              let step = run.removeCard(card, at: node) else { return }
        self.ongoing = run
        AudioManager.shared.play("sfx_gong", volume: 0.5)
        arrive(step)
    }

    func buy(_ offer: Int) {
        guard case .shop(let node) = phase, var run = ongoing, run.buy(offer, at: node) else { return }
        self.ongoing = run
        persist()
        AudioManager.shared.play("sfx_coin")
        Haptics.impact(.light)
    }

    func buyPotion() {
        guard case .shop(let node) = phase, var run = ongoing, run.buyPotion(at: node) else { return }
        self.ongoing = run
        persist()
        AudioManager.shared.play("sfx_right", volume: 0.6)
    }

    func leaveShop() {
        guard case .shop(let node) = phase, var run = ongoing else { return }
        let step = run.leaveShop(at: node)
        self.ongoing = run
        arrive(step)
    }

    // MARK: - Effects

    func floatText(_ text: String, at point: CGPoint, color: UIColor) {
        let label = Chrome.label(text, font: Chrome.numberFont(size: 28), color: color)
        label.position = point
        effects.addChild(label)
        guard !calm else {
            label.run(.sequence([.wait(forDuration: 0.7), .fadeOut(withDuration: 0.2), .removeFromParent()]))
            return
        }
        label.setScale(0.6)
        let pop = SKAction.scale(to: 1, duration: 0.14)
        pop.timingMode = .easeOut
        label.run(.sequence([pop, .group([.moveBy(x: 0, y: 40, duration: 0.7),
                                          .sequence([.wait(forDuration: 0.4), .fadeOut(withDuration: 0.3)])]),
                             .removeFromParent()]))
    }

    /// A gold-on-red title across the stage for a moment: curtain up, the
    /// next act, the next round.
    func showBanner(_ text: String) {
        effects.childNode(withName: "banner")?.removeFromParent()
        let banner = Chrome.banner(text, fill: PuppetsStyle.lacquer,
                                   at: CGPoint(x: size.width / 2, y: size.height * 0.55), duration: 1.3)
        banner.name = "banner"
        effects.addChild(banner)
    }
}
