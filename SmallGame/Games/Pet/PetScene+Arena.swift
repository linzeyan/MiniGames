import SpriteKit

/// The temple-square arena: the pet at the front left, the opponent up on
/// the stage, three moves along the bottom. Each turn both moves show at
/// once, then the blows land one by one.
extension PetScene {
    private var petSpot: CGPoint { CGPoint(x: width * 0.3, y: bottom + 250) }
    private var foeSpot: CGPoint { CGPoint(x: width * 0.7, y: size.height * 0.56) }

    func openArena(anyTime: Bool = false) {
        if let refusal = PetRules.refusal(.fight, save.pet, daytime: anyTime ? .day : daytime) {
            announce(PetText.refusal(refusal), color: PetStyle.gold)
            screen = .room
            return
        }
        battle = PetArena.Battle(pet: save.pet, number: save.pet.wins + 1, seed: rng.next())
        boutStarted = false
        screen = .arena
    }

    func startBout() {
        guard battle != nil, !boutStarted else { return }
        boutStarted = true
        AudioManager.shared.play("sfx_gong")
        Haptics.impact(.heavy)
        announce(String(localized: "pet.arena.fight"), color: PetStyle.gold, high: true)
    }

    func leaveArena() {
        battle = nil
        boutStarted = false
        screen = .room
    }

    func drawArena() {
        guard let battle else { return }
        let title = PetStyle.label(String(localized: "pet.arena.title \(battle.number)"), size: 20, color: .white)
        title.horizontalAlignmentMode = .left
        title.position = CGPoint(x: T.margin, y: top - 26)
        ui.addChild(title)
        let best = PetStyle.label(String(localized: "pet.arena.best \(save.arenaBest)"), size: 13,
                                  color: UIColor(white: 1, alpha: 0.8))
        best.horizontalAlignmentMode = .left
        best.position = CGPoint(x: T.margin, y: top - 50)
        ui.addChild(best)
        drawFighter(battle.foe, at: foeSpot, name: "foe", label: PetText.name(battle.foe.form), height: 130)
        drawFighter(battle.pet, at: petSpot, name: "pet", label: PetText.name(save.pet.form), height: 150)
        // While a turn's blows replay, the result waits for the last one.
        if let won = battle.won, !isBusy {
            drawResult(won)
        } else if boutStarted {
            drawMoves(battle.pet)
        } else {
            drawIntro()
        }
    }

    private func drawFighter(_ fighter: PetArena.Fighter, at spot: CGPoint, name: String, label: String,
                             height: CGFloat) {
        let sprite = PetStyle.picture(PetContent.picture(fighter.form), fitting: CGSize(width: height, height: height))
        sprite.position = spot
        sprite.name = name
        if name == "foe" { sprite.xScale = -1 }
        ui.addChild(sprite)
        let card = CGRect(x: spot.x - 80, y: spot.y + height / 2 + 6, width: 160, height: 54)
        ui.addChild(PetStyle.panel(card, radius: 12))
        let caption = PetStyle.label(label, size: 14)
        caption.position = CGPoint(x: card.midX, y: card.maxY - 14)
        PetStyle.fit(caption, width: card.width - 12)
        ui.addChild(caption)
        let track = SKShapeNode(rect: CGRect(x: card.minX + 10, y: card.minY + 18, width: card.width - 20, height: 10),
                                cornerRadius: 5)
        track.fillColor = UIColor(white: 0.85, alpha: 1)
        track.strokeColor = .clear
        ui.addChild(track)
        let share = CGFloat(fighter.hp) / CGFloat(max(1, fighter.maxHp))
        let fill = SKShapeNode(rect: CGRect(x: 0, y: 0, width: card.width - 20, height: 10), cornerRadius: 5)
        fill.fillColor = share > 0.3 ? PetStyle.leaf : PetStyle.capsule
        fill.strokeColor = .clear
        fill.position = CGPoint(x: card.minX + 10, y: card.minY + 18)
        fill.xScale = max(0.001, share)
        fill.name = name + ".hp"
        fill.userData = ["max": fighter.maxHp]
        ui.addChild(fill)
        let pips = PetStyle.label(String(repeating: "●", count: fighter.charge)
                                  + String(repeating: "○", count: PetArena.maxCharge - fighter.charge)
                                  + "  \(fighter.hp)/\(fighter.maxHp)", size: 11, color: PetStyle.faded)
        pips.position = CGPoint(x: card.midX, y: card.minY + 8)
        ui.addChild(pips)
    }

    private var moveRow: (y: CGFloat, width: CGFloat) {
        (bottom + 16, (width - 2 * T.margin - 20) / 3)
    }

    private func drawIntro() {
        let note = PetStyle.label(String(localized: "pet.arena.cost"), size: 14, color: .white)
        note.position = CGPoint(x: width / 2, y: bottom + 140)
        ui.addChild(note)
        let half = (width - 2 * T.margin - 12) / 2
        button(String(localized: "pet.arena.home"), CGRect(x: T.margin, y: bottom + 60, width: half, height: 56),
               .leaveArena, primary: false)
        button(String(localized: "pet.arena.start"), CGRect(x: width - T.margin - half, y: bottom + 60, width: half,
                                                           height: 56), .startBout)
    }

    private func drawMoves(_ pet: PetArena.Fighter) {
        let row = moveRow
        for (index, move) in PetArena.Move.allCases.enumerated() {
            let rect = CGRect(x: T.margin + CGFloat(index) * (row.width + 10), y: row.y, width: row.width, height: 84)
            let enabled = pet.moves.contains(move) && !isBusy
            ui.addChild(PetStyle.panel(rect, fill: move == .special ? PetStyle.capsule : PetStyle.card, radius: 16))
            let name = PetStyle.label(PetText.move(move), size: 19, color: move == .special ? .white : PetStyle.ink)
            name.position = CGPoint(x: rect.midX, y: rect.midY + 12)
            ui.addChild(name)
            let key = "pet.move." + move.rawValue + ".hint"
            let hint = PetStyle.label(String(localized: String.LocalizationValue(key)), size: 11,
                                      color: move == .special ? .white : PetStyle.faded)
            hint.position = CGPoint(x: rect.midX, y: rect.midY - 16)
            PetStyle.fit(hint, width: rect.width - 8)
            ui.addChild(hint)
            ui.children.suffix(3).forEach { $0.alpha = enabled ? 1 : 0.4 }
            if enabled { target(rect, .move(move)) }
        }
    }

    private func drawResult(_ won: Bool) {
        let text = PetStyle.label(String(localized: won ? "pet.arena.won" : "pet.arena.lost"), size: 32,
                                  color: won ? PetStyle.gold : .white)
        text.position = CGPoint(x: width / 2, y: bottom + 150)
        ui.addChild(text)
        button(String(localized: "pet.arena.home"), CGRect(x: width / 2 - 100, y: bottom + 60, width: 200, height: 56),
               .leaveArena)
    }

    // MARK: - A turn

    func playTurn(_ move: PetArena.Move) {
        guard var current = battle, current.won == nil, boutStarted, !isBusy else { return }
        let before = (pet: current.pet.hp, foe: current.foe.hp)
        let turn = current.play(move)
        battle = current
        isBusy = true
        render()
        // The redraw shows the turn's end; the blows replay over it.
        setHP("pet", before.pet)
        setHP("foe", before.foe)
        var hp = before
        say(PetText.move(turn.petMove), over: "pet")
        say(PetText.move(turn.foeMove), over: "foe")
        var steps: [SKAction] = [.wait(forDuration: 0.6)]
        for hit in turn.hits {
            if hit.byPet { hp.foe = max(0, hp.foe - hit.damage) } else { hp.pet = max(0, hp.pet - hit.damage) }
            let after = hit.byPet ? hp.foe : hp.pet
            steps.append(.run { [weak self] in self?.land(hit, leaving: after) })
            steps.append(.wait(forDuration: 0.5))
        }
        steps.append(.run { [weak self] in self?.endTurn() })
        run(.sequence(steps))
    }

    private func endTurn() {
        isBusy = false
        if let won = battle?.won { finishBout(won) }
        render()
    }

    private func finishBout(_ won: Bool) {
        let evolved = PetRules.fought(&save, won: won)
        persist()
        if won {
            AudioManager.shared.play("sfx_frenzy")
            Haptics.notify(.success)
        } else {
            AudioManager.shared.play("sfx_gameover")
            Haptics.notify(.warning)
        }
        if let evolved {
            onRecord?(save.record)
            react(to: [evolved], quietly: false)
        }
    }

    private func land(_ hit: PetArena.Hit, leaving hp: Int) {
        let attacker = hit.byPet ? "pet" : "foe", target = hit.byPet ? "foe" : "pet"
        guard let from = ui.childNode(withName: attacker), let to = ui.childNode(withName: target) else { return }
        let dx = (to.position.x - from.position.x) * 0.25, dy = (to.position.y - from.position.y) * 0.25
        from.run(.sequence([.moveBy(x: dx, y: dy, duration: 0.1), .moveBy(x: -dx, y: -dy, duration: 0.15)]))
        to.run(.sequence([.wait(forDuration: 0.1), .moveBy(x: 8, y: 0, duration: 0.04),
                          .moveBy(x: -16, y: 0, duration: 0.08), .moveBy(x: 8, y: 0, duration: 0.04)]))
        AudioManager.shared.play("sfx_hit", volume: hit.move == .special ? 1 : 0.7)
        if hit.move == .special { Haptics.impact(.heavy) } else { Haptics.impact(.light) }
        let damage = PetStyle.label("−\(hit.damage)", size: hit.move == .special ? 30 : 24, color: PetStyle.capsule)
        damage.position = CGPoint(x: to.position.x, y: to.position.y + 40)
        damage.zPosition = 40
        effects.addChild(damage)
        damage.run(.sequence([.group([.moveBy(x: 0, y: 36, duration: 0.6), .fadeOut(withDuration: 0.6)]),
                              .removeFromParent()]))
        setHP(target, hp)
    }

    private func setHP(_ name: String, _ hp: Int) {
        guard let fill = ui.childNode(withName: name + ".hp") as? SKShapeNode,
              let maxHp = fill.userData?["max"] as? Int else { return }
        let share = CGFloat(hp) / CGFloat(max(1, maxHp))
        fill.xScale = max(0.001, share)
        fill.fillColor = share > 0.3 ? PetStyle.leaf : PetStyle.capsule
    }

    /// A word bubble over a fighter: the move it chose.
    private func say(_ text: String, over name: String) {
        guard let fighter = ui.childNode(withName: name) else { return }
        let bubble = PetStyle.label(text, size: 18, color: .white)
        let back = SKShapeNode(rectOf: CGSize(width: bubble.frame.width + 20, height: 30), cornerRadius: 15)
        back.fillColor = UIColor(white: 0, alpha: 0.6)
        back.strokeColor = .white
        back.position = CGPoint(x: fighter.position.x + (name == "pet" ? 70 : -70), y: fighter.position.y + 10)
        back.zPosition = 35
        back.addChild(bubble)
        effects.addChild(back)
        back.run(.sequence([.wait(forDuration: 1.1), .fadeOut(withDuration: 0.2), .removeFromParent()]))
    }
}
