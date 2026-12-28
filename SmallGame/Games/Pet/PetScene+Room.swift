import SpriteKit

/// The room: the pet on the floor of a child's room, its card of needs at
/// the top and six care buttons at the bottom. The UI layer is redrawn
/// whole from the state (a few dozen nodes), so what's shown and what's
/// tappable never drift apart; the pet itself stays one sprite so its walk
/// isn't cut short by every redraw.
extension PetScene {
    static let careButtons: [(action: PetRules.Action, picture: String)] = [
        (.feed, "pet_food"), (.play, "pet_icon_play"), (.train, "pet_icon_train"),
        (.clean, "pet_icon_clean"), (.medicine, "pet_syringe"), (.lights, "pet_icon_lamp_on")
    ]

    var width: CGFloat { size.width }
    var floorY: CGFloat { bottom + 2 * T.buttonHeight + 64 }
    var petHome: CGPoint { CGPoint(x: width * 0.56, y: floorY + T.petHeight / 2) }

    /// What the room shows; a tick redraws only when this changes.
    var roomSignature: String {
        let pet = save.pet
        let egg = pet.stage == .egg ? Int(max(0, PetTuning.hatch - pet.stageAge)) : 0
        return [pet.form, "\(pet.hunger.level)", "\(pet.mood.level)", "\(pet.poop)", "\(pet.sick)",
                "\(pet.lightsOff)", "\(daytime)", "\(Int(pet.age / 60))", "\(egg)", "\(pet.weight)"]
            .joined(separator: "|")
    }

    func render() {
        shownSignature = roomSignature
        ui.removeAllChildren()
        targets = []
        arenaBackdrop?.isHidden = screen != .arena
        room.isHidden = screen == .arena
        syncRoom()
        switch screen {
        case .arena:
            drawArena()
            return
        case .room, .feed, .trainPick, .training, .playing, .dex, .release:
            break
        }
        drawStatus()
        drawPills()
        if save.pet.exists { drawCareButtons() } else { drawSpinButton() }
        switch screen {
        case .feed: drawFeedMenu()
        case .trainPick: drawTrainPick()
        case .training: drawTraining()
        case .playing: drawPlaying()
        case .dex: drawDex()
        case .release: drawRelease()
        case .room, .arena: break
        }
    }

    func target(_ frame: CGRect, _ tap: Tap) {
        targets.append((frame, tap))
    }

    func button(_ text: String, _ rect: CGRect, _ tap: Tap, primary: Bool = true, enabled: Bool = true) {
        ui.addChild(PetStyle.button(text, in: rect, primary: primary, enabled: enabled))
        if enabled { target(rect.insetBy(dx: -4, dy: -6), tap) }
    }

    // MARK: - The room's sprites

    func layOutRoom() {
        let house = PetStyle.picture("pet_house", fitting: CGSize(width: 130, height: 130))
        house.position = CGPoint(x: 76, y: floorY + 52)
        house.zPosition = -1
        house.addContactShadow(width: 120, below: 56, alpha: 0.3)
        room.addChild(house)
        petNode.zPosition = 2
        room.addChild(petNode)
        darkness = SKShapeNode(rect: CGRect(origin: .zero, size: size))
        darkness.fillColor = PetStyle.night
        darkness.strokeColor = .clear
        darkness.zPosition = 10
        darkness.alpha = 0
        room.addChild(darkness)
    }

    /// Puts the pet, its poop, its mood and the lamp in step with the save.
    func syncRoom() {
        room.childNode(withName: "poops")?.removeFromParent()
        room.childNode(withName: "bubble")?.removeFromParent()
        let pet = save.pet
        let asleep = pet.exists && pet.stage != .egg && daytime.isAsleep
        let picture = petPicture(pet, asleep: asleep)
        if petNode.name != picture {
            let moved = petNode.name.map { $0.hasPrefix(PetContent.picture(pet.form)) } ?? false
            petNode.name = picture
            wear(picture)
            petNode.addContactShadow(width: T.petHeight * 0.6, below: T.petHeight / 2 - 4, alpha: 0.3)
            if !moved {
                petNode.removeAllActions()
                petNode.position = petHome
                petNode.zRotation = 0
                petNode.xScale = 1
            }
        }
        darkness.run(.fadeAlpha(to: asleep ? (pet.lightsOff ? 0.62 : 0.22) : 0, duration: 0.4))
        drawPoops(pet.poop)
        if let mood = moodMark(pet, asleep: asleep) {
            let bubble = Chrome.plateNode(size: CGSize(width: 54, height: 54), fill: PetStyle.card, radius: 27)
            bubble.name = "bubble"
            let icon = PetStyle.picture(mood, fitting: CGSize(width: 38, height: 38))
            icon.zPosition = 1
            bubble.addChild(icon)
            bubble.position = CGPoint(x: petNode.position.x + petNode.size.width * 0.42,
                                      y: petNode.position.y + petNode.size.height * 0.55)
            bubble.zPosition = 12
            if !UIAccessibility.isReduceMotionEnabled {
                bubble.run(.repeatForever(.sequence([.moveBy(x: 0, y: 6, duration: 0.6),
                                                     .moveBy(x: 0, y: -6, duration: 0.6)])))
            }
            room.addChild(bubble)
        }
        animatePet(asleep: asleep)
    }

    private func moodMark(_ pet: PetState, asleep: Bool) -> String? {
        guard pet.exists, pet.stage != .egg else { return nil }
        if asleep { return "pet_mood_sleep" }
        if pet.sick { return "pet_mood_sick" }
        if pet.hunger.level == 0 || pet.mood.level == 0 { return "pet_mood_sad" }
        if pet.hunger.level <= 1 { return "pet_food" }
        if pet.mood.level <= 1 { return "pet_mood_grumpy" }
        return nil
    }

    /// The form's drawing for how it is: curled up asleep, droopy with a
    /// towel on its head when sick, its stand otherwise; the machine or the
    /// egg before it hatches.
    func petPicture(_ pet: PetState, asleep: Bool) -> String {
        guard pet.exists else { return "pet_gacha" }
        let stand = PetContent.picture(pet.form)
        guard pet.stage != .egg else { return stand }
        if asleep { return stand + "_sleep" }
        if pet.sick { return stand + "_sick" }
        return stand
    }

    /// Puts a drawing on the pet without changing which one the room thinks
    /// it shows (`petNode.name`), so a pose can come and go.
    func wear(_ picture: String) {
        let sprite = PetStyle.picture(picture, fitting: CGSize(width: T.petHeight, height: T.petHeight))
        petNode.texture = sprite.texture
        petNode.size = sprite.size
    }

    private func drawPoops(_ count: Int) {
        guard count > 0 else { return }
        let poops = SKNode()
        poops.name = "poops"
        poops.zPosition = 3
        let spots: [(at: CGPoint, turn: CGFloat, scale: CGFloat)] = [
            (CGPoint(x: 0.86, y: 6), 0.08, 1), (CGPoint(x: 0.72, y: -10), -0.12, 0.9),
            (CGPoint(x: 0.93, y: 34), -0.05, 0.95), (CGPoint(x: 0.62, y: 18), 0.14, 1.08)
        ]
        for index in 0..<min(count, spots.count) {
            let spot = spots[index]
            let poop = PetStyle.picture("pet_poop", fitting: CGSize(width: 40 * spot.scale, height: 40 * spot.scale))
            poop.position = CGPoint(x: width * spot.at.x, y: floorY + spot.at.y)
            poop.zRotation = spot.turn
            poop.addContactShadow(width: 34 * spot.scale, below: 16 * spot.scale, alpha: 0.3)
            poops.addChild(poop)
        }
        room.addChild(poops)
    }

    /// Walks about when well, shivers when sick, lies still asleep; an egg
    /// wobbles, the capsule machine waits.
    private func animatePet(asleep: Bool) {
        let pet = save.pet
        let state = !pet.exists ? "machine" : pet.stage == .egg ? "egg" : asleep ? "asleep"
            : pet.sick ? "sick" : "awake"
        guard petNode.userData?["state"] as? String != state || !petNode.hasActions() else { return }
        petNode.removeAllActions()
        petNode.userData = ["state": state]
        petNode.zRotation = 0
        switch state {
        case "egg":
            petNode.position = petHome
            petNode.run(.repeatForever(.sequence([.rotate(toAngle: 0.12, duration: 0.15),
                                                  .rotate(toAngle: -0.12, duration: 0.3),
                                                  .rotate(toAngle: 0, duration: 0.15), .wait(forDuration: 0.8)])))
        case "asleep":
            petNode.run(.repeatForever(.sequence([.scaleY(to: 0.96, duration: 1.2), .scaleY(to: 1, duration: 1.2)])))
        case "sick":
            petNode.run(.repeatForever(.sequence([.rotate(toAngle: 0.05, duration: 0.08),
                                                  .rotate(toAngle: -0.05, duration: 0.16),
                                                  .rotate(toAngle: 0, duration: 0.08), .wait(forDuration: 0.6)])))
        case "awake":
            wander()
        default:
            petNode.position = petHome
            petNode.setScale(1)
        }
    }

    private func wander() {
        let lowest = width * 0.32, highest = width * 0.8
        let walk = SKAction.run { [weak self] in
            guard let self else { return }
            let x = CGFloat.random(in: lowest...highest)
            petNode.xScale = x < petNode.position.x ? -1 : 1
            petNode.run(.moveTo(x: x, duration: TimeInterval(abs(x - petNode.position.x) / 60)))
        }
        petNode.run(.repeatForever(.sequence([walk, .wait(forDuration: 4, withRange: 3)])))
    }

    /// Each frame: the walk `wander` moves the pet along, drawn as steps.
    func stepPet(dt: TimeInterval) {
        petGait.move(to: CGPoint(x: petNode.position.x, y: petHome.y), dt: dt)
        guard !petGait.isSettled else { return }
        let pose = petGait.pose
        // The pet squashes about its middle; sink it by as much so its feet
        // stay on the floor.
        let sink = (1 - pose.scaleY) * petNode.size.height / 2
        petNode.wear(pose, at: CGPoint(x: petNode.position.x, y: petHome.y - sink),
                     facing: petNode.xScale < 0 ? -1 : 1)
    }

    // MARK: - Status and buttons

    private func drawStatus() {
        let rect = CGRect(x: T.margin, y: top - 56 - T.statusHeight, width: width - 2 * T.margin,
                          height: T.statusHeight)
        ui.addChild(PetStyle.panel(rect))
        let pet = save.pet
        let left = rect.minX + 16
        func line(_ text: String, y: CGFloat, size: CGFloat = 15, color: UIColor = PetStyle.ink) {
            let label = PetStyle.label(text, size: size, color: color)
            label.horizontalAlignmentMode = .left
            label.position = CGPoint(x: left, y: y)
            PetStyle.fit(label, width: rect.width - 32)
            ui.addChild(label)
        }
        guard pet.exists else {
            line(String(localized: "pet.machine.title"), y: rect.maxY - 24, size: 19)
            line(String(localized: "pet.machine.note"), y: rect.maxY - 54, size: 14, color: PetStyle.faded)
            line(String(localized: "pet.dex_count \(save.dex.count) \(PetContent.dex.count)"), y: rect.minY + 20,
                 size: 14, color: PetStyle.faded)
            return
        }
        let age = pet.stage == .egg
            ? String(localized: "pet.hatching \(Int(max(0, PetTuning.hatch - pet.stageAge)))")
            : PetText.span(pet.age)
        line(PetText.name(pet.form) + "　" + age, y: rect.maxY - 22, size: 18)
        guard pet.stage != .egg else {
            line(String(localized: "pet.egg.note"), y: rect.maxY - 54, size: 14, color: PetStyle.faded)
            return
        }
        for (index, (key, gauge)) in [("pet.hunger", pet.hunger), ("pet.mood", pet.mood)].enumerated() {
            let x = left + CGFloat(index) * (rect.width - 32) / 2
            let label = PetStyle.label(String(localized: String.LocalizationValue(key)), size: 14)
            label.horizontalAlignmentMode = .left
            label.position = CGPoint(x: x, y: rect.midY + 2)
            ui.addChild(label)
            let hearts = PetStyle.hearts(gauge.level)
            hearts.position = CGPoint(x: x + 44, y: rect.midY + 2)
            ui.addChild(hearts)
        }
        let stats = PetContent.Stat.allCases.map { PetText.short($0) + " \(pet.stat($0))" }.joined(separator: "  ")
        line(stats + "　" + String(localized: "pet.weight \(pet.weight)")
             + "　" + String(localized: "pet.mistakes \(pet.mistakes)"),
             y: rect.minY + 18, size: 13, color: PetStyle.faded)
    }

    /// The arena, the book and (for a grown pet) the way back to the
    /// mountains, along the top beside the pause button.
    private func drawPills() {
        var x = T.margin
        let y = top - 29
        func pill(_ icon: Chrome.Icon?, _ text: String, _ tap: Tap, enabled: Bool = true) {
            let chip = PetStyle.chip(icon, text)
            chip.position = CGPoint(x: x, y: y)
            chip.alpha = enabled ? 1 : 0.5
            ui.addChild(chip)
            let rect = CGRect(x: x, y: y - chip.size.height / 2, width: chip.size.width, height: chip.size.height)
            if enabled { target(rect.insetBy(dx: -2, dy: -6), tap) }
            x += chip.size.width + 8
        }
        if save.pet.exists {
            pill(.flag, String(localized: "pet.arena"), .care(.fight),
                 enabled: PetRules.refusal(.fight, save.pet, daytime: daytime) != .tooYoung
                    && PetRules.refusal(.fight, save.pet, daytime: daytime) != .egg)
        }
        pill(.layers, String(localized: "pet.dex_count \(save.dex.count) \(PetContent.dex.count)"), .dex)
        if PetRules.canRelease(save.pet) {
            pill(nil, String(localized: "pet.release"), .release)
        }
    }

    private func drawCareButtons() {
        let columns = 3
        let gap: CGFloat = 10
        let buttonWidth = (width - 2 * T.margin - CGFloat(columns - 1) * gap) / CGFloat(columns)
        for (index, item) in Self.careButtons.enumerated() {
            let row = index / columns, column = index % columns
            let rect = CGRect(x: T.margin + CGFloat(column) * (buttonWidth + gap),
                              y: bottom + 6 + CGFloat(1 - row) * (T.buttonHeight + gap),
                              width: buttonWidth, height: T.buttonHeight)
            let refusal = PetRules.refusal(item.action, save.pet, daytime: daytime)
            let lit = item.action == .lights && save.pet.lightsOff
            ui.addChild(PetStyle.careButton(lit ? "pet_icon_lamp_off" : item.picture, PetText.action(item.action),
                                            in: rect, enabled: refusal == nil))
            target(rect, .care(item.action))
        }
    }

    private func drawSpinButton() {
        button(String(localized: "pet.spin"), CGRect(x: width / 2 - 110, y: bottom + 40, width: 220, height: 56), .spin)
    }
}
