import SpriteKit

/// The two little games behind "train" and "play": stop a swinging needle
/// in the green, and guess which way the pet will look.
extension PetScene {
    static let needlePeriod: TimeInterval = 1.6
    static let trainingLimit: TimeInterval = 10
    static let barWidth: CGFloat = 280

    // MARK: - Training

    func startTraining(_ stat: PetContent.Stat) {
        guard PetRules.refusal(.train, save.pet, daytime: daytime) == nil else {
            screen = .room
            return
        }
        trainingStat = stat
        trainingResult = nil
        needleStart = frameTime
        screen = .training
    }

    func drawTraining() {
        let rect = sheet(height: 250, title: String(localized: "pet.training \(PetText.stat(trainingStat))"))
        let hint = PetStyle.label(String(localized: "pet.training.hint"), size: 14, color: PetStyle.faded)
        hint.position = CGPoint(x: rect.midX, y: rect.maxY - 62)
        ui.addChild(hint)
        let barY = rect.midY - 6
        for (fraction, color) in [(1.0, PetStyle.capsule), (0.32, PetStyle.gold), (0.12, PetStyle.leaf)] {
            let zone = SKShapeNode(rectOf: CGSize(width: Self.barWidth * fraction, height: 30), cornerRadius: 8)
            zone.fillColor = color
            zone.strokeColor = fraction == 1 ? PetStyle.edge : .clear
            zone.lineWidth = 2
            zone.position = CGPoint(x: rect.midX, y: barY)
            ui.addChild(zone)
        }
        let pointer = SKShapeNode(rectOf: CGSize(width: 6, height: 50), cornerRadius: 3)
        pointer.fillColor = PetStyle.ink
        pointer.strokeColor = .white
        pointer.lineWidth = 1.5
        pointer.position = CGPoint(x: rect.midX + CGFloat(needleOffset) * Self.barWidth / 2, y: barY)
        ui.addChild(pointer)
        needle = pointer
        if let points = trainingResult {
            let result = PetStyle.label("+\(points) " + PetText.stat(trainingStat), size: 26, color: PetStyle.capsule)
            result.position = CGPoint(x: rect.midX, y: rect.minY + 36)
            ui.addChild(result)
        } else {
            let tap = PetStyle.label(String(localized: "pet.training.tap"), size: 16)
            tap.position = CGPoint(x: rect.midX, y: rect.minY + 36)
            tap.run(.repeatForever(.sequence([.fadeAlpha(to: 0.4, duration: 0.5), .fadeAlpha(to: 1, duration: 0.5)])))
            ui.addChild(tap)
        }
    }

    func moveNeedle(_ now: TimeInterval) {
        guard trainingResult == nil, let needle else { return }
        let elapsed = now - needleStart
        needleOffset = sin(2 * .pi * elapsed / Self.needlePeriod)
        needle.position.x = size.width / 2 + CGFloat(needleOffset) * Self.barWidth / 2
        if elapsed > Self.trainingLimit, !isHeld { handle(.stopNeedle) }
    }

    /// Stops the needle where it is; past the time limit it's one point.
    func stopNeedle() {
        guard screen == .training, trainingResult == nil else { return }
        let late = frameTime - needleStart > Self.trainingLimit
        let points = late ? 1 : PetRules.trainPoints(offset: needleOffset)
        trainingResult = points
        _ = PetRules.train(&save.pet, trainingStat, points: points, daytime: daytime)
        persist()
        AudioManager.shared.play(points == 3 ? "sfx_right" : "sfx_coin")
        Haptics.impact(points == 3 ? .heavy : .light)
        isBusy = true
        run(.sequence([.wait(forDuration: 1), .run { [weak self] in
            guard let self else { return }
            isBusy = false
            screen = .room
            render()
        }]))
    }

    // MARK: - The guessing game

    func startPlaying() {
        guesses = []
        lastLook = nil
        screen = .playing
    }

    func drawPlaying() {
        let rect = sheet(height: 330, title: String(localized: "pet.play.title"))
        let picture = PetStyle.picture(PetContent.picture(save.pet.form), fitting: CGSize(width: 120, height: 120))
        picture.position = CGPoint(x: rect.midX, y: rect.midY + 30)
        if let look = lastLook {
            picture.xScale = look ? -1 : 1
            picture.zRotation = look ? 0.25 : -0.25
            picture.position.x += look ? -40 : 40
            let mark = PetStyle.label(guesses.last == true ? "⭕️" : "❌", size: 34)
            mark.position = CGPoint(x: rect.midX + (look ? 60 : -60), y: rect.midY + 60)
            ui.addChild(mark)
        }
        ui.addChild(picture)
        for index in 0..<PetRules.playRounds {
            let dot = SKShapeNode(circleOfRadius: 9)
            let result: Bool? = index < guesses.count ? guesses[index] : nil
            dot.fillColor = result.map { $0 ? PetStyle.leaf : PetStyle.capsule } ?? UIColor(white: 0.8, alpha: 1)
            dot.strokeColor = PetStyle.edge
            dot.position = CGPoint(x: rect.midX + CGFloat(index - 2) * 28, y: rect.minY + 96)
            ui.addChild(dot)
        }
        let half = (rect.width - 48) / 2
        let done = guesses.count >= PetRules.playRounds
        let left = CGRect(x: rect.minX + 16, y: rect.minY + 18, width: half, height: 52)
        button(String(localized: "pet.play.left"), left, .guess(left: true), primary: false, enabled: !done)
        button(String(localized: "pet.play.right"), left.offsetBy(dx: half + 16, dy: 0), .guess(left: false),
               primary: false, enabled: !done)
    }

    func guess(left: Bool) {
        guard screen == .playing, guesses.count < PetRules.playRounds else { return }
        let looksLeft = rng.unit() < 0.5
        lastLook = looksLeft
        guesses.append(looksLeft == left)
        AudioManager.shared.play(looksLeft == left ? "sfx_right" : "sfx_wrong", volume: 0.7)
        isBusy = true
        run(.sequence([.wait(forDuration: 0.8), .run { [weak self] in
            guard let self else { return }
            isBusy = false
            lastLook = nil
            if guesses.count >= PetRules.playRounds { finishPlaying() }
            render()
        }]))
    }

    private func finishPlaying() {
        let right = guesses.filter { $0 }.count
        _ = PetRules.play(&save.pet, rightGuesses: right, daytime: daytime)
        persist()
        screen = .room
        if right >= PetRules.playToWin {
            Haptics.notify(.success)
            announce(String(localized: "pet.play.won \(right)"), color: PetStyle.gold)
        } else {
            announce(String(localized: "pet.play.lost \(right)"))
        }
    }
}
