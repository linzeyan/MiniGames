import SpriteKit

/// The care buttons, the capsule machine, the book and the farewell, and
/// how the room answers what time did to the pet.
extension PetScene {
    func care(_ action: PetRules.Action) {
        if let refusal = PetRules.refusal(action, save.pet, daytime: daytime) {
            Haptics.impact(.light)
            announce(PetText.refusal(refusal), color: PetStyle.gold)
            return
        }
        switch action {
        case .feed: screen = .feed
        case .train: screen = .trainPick
        case .play: startPlaying()
        case .fight: openArena()
        case .snack: feed(snack: true)
        case .clean:
            _ = PetRules.clean(&save.pet)
            AudioManager.shared.play("sfx_flush")
            Haptics.impact(.medium)
            announce(String(localized: "pet.cleaned"), color: PetStyle.leaf)
            cheer()
        case .medicine:
            _ = PetRules.medicine(&save.pet)
            poke("pet_syringe")
            AudioManager.shared.play("sfx_pop")
            announce(String(localized: "pet.cured"), color: PetStyle.leaf)
        case .lights:
            _ = PetRules.lights(&save.pet, daytime: daytime)
            AudioManager.shared.play("sfx_tile", volume: 0.6)
            Haptics.impact(.light)
        }
        persist()
    }

    func feed(snack: Bool) {
        let outcome = snack ? PetRules.snack(&save.pet, daytime: daytime) : PetRules.feed(&save.pet, daytime: daytime)
        screen = .room
        guard outcome != .refused(.asleep), outcome != .refused(.egg) else { return }
        poke(snack ? "pet_snack" : "pet_food")
        AudioManager.shared.play("sfx_eat")
        Haptics.impact(.light)
        switch outcome {
        case .overfed: announce(String(localized: "pet.overfed"), color: PetStyle.gold)
        case .gotSick:
            AudioManager.shared.play("sfx_sick")
            announce(String(localized: "pet.too_fat"), color: PetStyle.capsule)
        default: announce(String(localized: snack ? "pet.yum_snack" : "pet.yum"), color: .white)
        }
        persist()
    }

    /// A food, a treat or the syringe flies to the pet and is gone.
    func poke(_ picture: String) {
        let item = PetStyle.picture(picture, fitting: CGSize(width: 64, height: 64))
        item.position = CGPoint(x: petNode.position.x - 90, y: petNode.position.y + 40)
        item.zPosition = 30
        effects.addChild(item)
        let mouth = CGPoint(x: petNode.position.x, y: petNode.position.y + 10)
        item.run(.sequence([.group([.move(to: mouth, duration: 0.35), .scale(to: 0.5, duration: 0.35)]),
                            .fadeOut(withDuration: 0.15), .removeFromParent()]))
        petNode.run(.sequence([.wait(forDuration: 0.3), .scaleY(to: 1.08, duration: 0.08),
                               .scaleY(to: 1, duration: 0.12)]))
        cheer(after: 0.35)
    }

    /// The pet beams in its happy pose and hops for joy twice; with Reduce
    /// Motion it holds the pose without hopping.
    func cheer(after delay: TimeInterval = 0) {
        let pet = save.pet
        guard pet.exists, pet.stage != .egg, !pet.sick, !daytime.isAsleep else { return }
        let happy = PetContent.picture(pet.form) + "_happy"
        let beam = SKAction.run { [weak self] in self?.wear(happy) }
        let settle = SKAction.run { [weak self] in
            guard let self, let shown = petNode.name else { return }
            wear(shown)
        }
        let hop = SKAction.sequence([.moveBy(x: 0, y: 18, duration: 0.12), .moveBy(x: 0, y: -18, duration: 0.14)])
        hop.timingMode = .easeOut
        let joy: SKAction = UIAccessibility.isReduceMotionEnabled
            ? .sequence([beam, .wait(forDuration: 1.2), settle])
            : .sequence([beam, hop, hop, .wait(forDuration: 0.5), settle])
        petNode.run(.sequence([.wait(forDuration: delay), joy]), withKey: "cheer")
    }

    func spin() {
        guard !save.pet.exists else { return }
        isBusy = true
        AudioManager.shared.play("sfx_coin")
        Haptics.impact(.medium)
        let shake = SKAction.sequence([.rotate(toAngle: 0.06, duration: 0.06), .rotate(toAngle: -0.06, duration: 0.12),
                                       .rotate(toAngle: 0, duration: 0.06)])
        petNode.run(.sequence([.repeat(shake, count: 3), .run { [weak self] in
            guard let self else { return }
            PetRules.spin(&save, now: clock())
            isBusy = false
            persist()
            AudioManager.shared.play("sfx_pop")
            announce(String(localized: "pet.got_egg"), color: PetStyle.gold, high: true)
            render()
        }]))
    }

    func release() {
        let name = PetText.name(save.pet.form)
        PetRules.release(&save)
        screen = .room
        persist()
        AudioManager.shared.play("sfx_rustle")
        announce(String(localized: "pet.released \(name)"), color: PetStyle.leaf, high: true)
    }

    func showForm(_ form: String) {
        let stage = String(localized: String.LocalizationValue("pet.stage." + PetContent.stage(of: form).rawValue))
        onShowText?(TextCard(title: PetText.name(form), body: PetText.about(form), source: stage))
    }

    /// What time did, told by sounds, haptics and a banner.
    func react(to events: [PetRules.Event], quietly: Bool) {
        for event in events {
            switch event {
            case .hatched:
                AudioManager.shared.play("sfx_hatch")
                Haptics.notify(.success)
                announce(String(localized: "pet.hatched"), color: PetStyle.gold, high: true)
            case .evolved(_, let form):
                evolveFlash()
                AudioManager.shared.play("sfx_evolve")
                Haptics.notify(.success)
                announce(String(localized: "pet.evolved \(PetText.name(form))"), color: PetStyle.gold, high: true)
            case .pooped where !quietly:
                AudioManager.shared.play("sfx_poop", volume: 0.7)
            case .fellSick where !quietly:
                AudioManager.shared.play("sfx_sick")
                Haptics.notify(.warning)
                announce(String(localized: "pet.fell_sick"), color: PetStyle.capsule)
            case .mistake(let cause) where !quietly:
                announce(String(localized: "pet.mistake \(PetText.cause(cause))"), color: PetStyle.capsule)
            case .fellAsleep where !quietly:
                announce(String(localized: "pet.asleep"))
            case .wokeUp where !quietly:
                announce(String(localized: "pet.morning"), color: PetStyle.gold)
            default:
                break
            }
        }
    }

    private func evolveFlash() {
        let flash = SKShapeNode(rect: CGRect(origin: .zero, size: size))
        flash.fillColor = .white
        flash.strokeColor = .clear
        flash.zPosition = 50
        flash.alpha = 0
        effects.addChild(flash)
        flash.run(.sequence([.fadeAlpha(to: 0.85, duration: 0.15), .fadeOut(withDuration: 0.6), .removeFromParent()]))
        petNode.run(.sequence([.scale(to: 1.25, duration: 0.15), .scale(to: 1, duration: 0.3)]))
    }

    // MARK: - Cards over the room

    /// A card in the middle of the room, over a dimmed scrim that closes it.
    func sheet(height: CGFloat, title: String) -> CGRect {
        let scrim = SKShapeNode(rect: CGRect(origin: .zero, size: size))
        scrim.fillColor = UIColor(white: 0, alpha: 0.35)
        scrim.strokeColor = .clear
        ui.addChild(scrim)
        target(CGRect(origin: .zero, size: size), .close)
        let rect = CGRect(x: T.margin + 6, y: (size.height - height) / 2 - 20, width: width - 2 * T.margin - 12,
                          height: height)
        ui.addChild(PetStyle.panel(rect))
        target(rect, .nothing)
        let heading = PetStyle.label(title, size: 21)
        heading.position = CGPoint(x: rect.midX, y: rect.maxY - 30)
        ui.addChild(heading)
        return rect
    }

    func drawFeedMenu() {
        let rect = sheet(height: 250, title: String(localized: "pet.feed.title"))
        let half = (rect.width - 48) / 2
        let foods = [("pet_food", "pet.meal", "pet.meal.note", Tap.meal),
                     ("pet_snack", "pet.snack", "pet.snack.note", Tap.snack)]
        for (index, (picture, title, note, tap)) in foods.enumerated() {
            let box = CGRect(x: rect.minX + 16 + CGFloat(index) * (half + 16), y: rect.minY + 20, width: half,
                             height: 170)
            ui.addChild(PetStyle.panel(box, fill: .white, radius: 14))
            let image = PetStyle.picture(picture, fitting: CGSize(width: 76, height: 76))
            image.position = CGPoint(x: box.midX, y: box.maxY - 52)
            ui.addChild(image)
            let name = PetStyle.label(String(localized: String.LocalizationValue(title)), size: 18)
            name.position = CGPoint(x: box.midX, y: box.minY + 52)
            ui.addChild(name)
            let line = PetStyle.label(String(localized: String.LocalizationValue(note)), size: 12,
                                      color: PetStyle.faded)
            line.position = CGPoint(x: box.midX, y: box.minY + 24)
            PetStyle.fit(line, width: box.width - 10)
            ui.addChild(line)
            target(box, tap)
        }
    }

    func drawTrainPick() {
        let rect = sheet(height: 300, title: String(localized: "pet.train.title"))
        let note = PetStyle.label(String(localized: "pet.train.note"), size: 13, color: PetStyle.faded)
        note.position = CGPoint(x: rect.midX, y: rect.maxY - 58)
        PetStyle.fit(note, width: rect.width - 24)
        ui.addChild(note)
        let half = (rect.width - 48) / 2
        for (index, stat) in PetContent.Stat.allCases.enumerated() {
            let box = CGRect(x: rect.minX + 16 + CGFloat(index % 2) * (half + 16),
                             y: rect.minY + 20 + CGFloat(1 - index / 2) * 94, width: half, height: 82)
            ui.addChild(PetStyle.panel(box, fill: .white, radius: 14))
            let name = PetStyle.label(PetText.stat(stat), size: 18)
            name.position = CGPoint(x: box.midX, y: box.midY + 14)
            ui.addChild(name)
            let line = PetStyle.label(String(localized: String.LocalizationValue("pet.leads." + stat.rawValue))
                                      + "　\(save.pet.stat(stat))", size: 12, color: PetStyle.faded)
            line.position = CGPoint(x: box.midX, y: box.midY - 16)
            PetStyle.fit(line, width: box.width - 10)
            ui.addChild(line)
            target(box, .stat(stat))
        }
    }

    func drawDex() {
        let count = String(localized: "pet.dex_count \(save.dex.count) \(PetContent.dex.count)")
        let rect = sheet(height: 520, title: count)
        let columns = 4
        let cell = CGSize(width: (rect.width - 24) / CGFloat(columns), height: 104)
        for (index, form) in PetContent.dex.enumerated() {
            let column = index % columns, row = index / columns
            let center = CGPoint(x: rect.minX + 12 + cell.width * (CGFloat(column) + 0.5),
                                 y: rect.maxY - 62 - cell.height * (CGFloat(row) + 0.5))
            let seen = save.dex.contains(form)
            let picture = PetStyle.picture(PetContent.picture(form), fitting: CGSize(width: 64, height: 64))
            picture.position = CGPoint(x: center.x, y: center.y + 12)
            if !seen {
                picture.color = .black
                picture.colorBlendFactor = 1
                picture.alpha = 0.55
            }
            ui.addChild(picture)
            let name = PetStyle.label(seen ? PetText.name(form) : "？？？", size: 11)
            name.position = CGPoint(x: center.x, y: center.y - 34)
            PetStyle.fit(name, width: cell.width - 4)
            ui.addChild(name)
            if seen { target(CGRect(x: center.x - cell.width / 2, y: center.y - cell.height / 2,
                                    width: cell.width, height: cell.height), .dexForm(form)) }
        }
    }

    func drawRelease() {
        let rect = sheet(height: 240, title: String(localized: "pet.release.title"))
        let body = PetStyle.paragraph(String(localized: "pet.release.body \(PetText.name(save.pet.form))"),
                                      width: rect.width - 40, size: 15)
        body.position = CGPoint(x: rect.midX, y: rect.maxY - 56)
        ui.addChild(body)
        let half = (rect.width - 48) / 2
        let cancel = CGRect(x: rect.minX + 16, y: rect.minY + 18, width: half, height: 48)
        button(String(localized: "common.cancel"), cancel, .close, primary: false)
        button(String(localized: "pet.release.yes"), cancel.offsetBy(dx: half + 16, dy: 0), .confirmRelease)
    }
}
