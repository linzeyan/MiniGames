import SpriteKit

/// The boat, the waves, the far fish and bubbles, and the words that pop up.
extension FishingScene {
    func setUpBoat() {
        rig.removeAllChildren()
        rig.removeAllActions()
        rig.position = .zero
        rig.zPosition = 2
        addChild(rig)
        let aspect = FishingStyle.boat.size().height / max(1, FishingStyle.boat.size().width)
        let boat = SKSpriteNode(texture: FishingStyle.boat,
                                size: CGSize(width: FishingStyle.boatWidth, height: FishingStyle.boatWidth * aspect))
        boat.position = CGPoint(x: size.width / 2 - 14, y: waterTop + boat.size.height * 0.12)
        boat.zPosition = 1
        rig.addChild(boat)

        fisher.position = CGPoint(x: size.width / 2 - 36,
                                  y: boat.position.y + boat.size.height * 0.22 + FishingStyle.fisherSize.height / 2 - 6)
        fisher.zPosition = 0
        fisher.removeFromParent()
        rig.addChild(fisher)

        let rod = SKSpriteNode(texture: FishingStyle.rod)
        let tip = CGPoint(x: hookRest.x, y: waterTop + 104)
        let length = hypot(tip.x - hand.x, tip.y - hand.y) + 14
        let rodAspect = FishingStyle.rod.size().height / max(1, FishingStyle.rod.size().width)
        rod.size = CGSize(width: length, height: max(8, length * rodAspect))
        rod.anchorPoint = CGPoint(x: 0.08, y: 0.5)
        rod.position = hand
        rod.zRotation = atan2(tip.y - hand.y, tip.x - hand.x)
        rod.zPosition = 2
        rig.addChild(rod)

        if !UIAccessibility.isReduceMotionEnabled {
            let bob = SKAction.sequence([.moveBy(x: 0, y: 2.5, duration: 1.1), .moveBy(x: 0, y: -2.5, duration: 1.1)])
            bob.timingMode = .easeInEaseOut
            rig.run(.repeatForever(bob))
        }
    }

    /// The waterline in front of and behind the boat, the far fish and the
    /// seam between sky and sea hidden under the wave band.
    func setUpWater() {
        let back = FishingStyle.surface(width: size.width, front: false)
        back.position = CGPoint(x: 0, y: waterTop + 10)
        back.zPosition = 1
        addChild(back)
        let front = FishingStyle.surface(width: size.width, front: true)
        front.position = CGPoint(x: 0, y: waterTop + 2)
        front.zPosition = 3
        addChild(front)
        for index in 0..<7 {
            let species = FishingRules.randomSpecies(rng: &rng)
            guard !species.isJunk else { continue }
            let fish = FishingStyle.distantFish(species: species)
            fish.position = CGPoint(x: CGFloat(rng.unit()) * size.width,
                                    y: waterTop * (0.2 + 0.65 * CGFloat(index) / 7))
            fish.xScale = index.isMultiple(of: 2) ? 1 : -1
            addChild(fish)
            distant.append(fish)
        }
    }

    func moveScenery(dt: TimeInterval, now: TimeInterval) {
        for fish in distant {
            fish.position.x += fish.xScale * 14 * dt
            if fish.position.x > size.width + 30 { fish.position.x = -30 }
            if fish.position.x < -30 { fish.position.x = size.width + 30 }
        }
        guard !UIAccessibility.isReduceMotionEnabled, now >= nextBubble else { return }
        nextBubble = now + 0.5 + rng.unit() * 0.7
        let bubble = SKSpriteNode(texture: FishingStyle.bubble)
        let side = 6 + CGFloat(rng.unit()) * 8
        bubble.size = CGSize(width: side, height: side)
        bubble.position = CGPoint(x: CGFloat(rng.unit()) * size.width, y: 30 + CGFloat(rng.unit()) * 80)
        bubble.zPosition = -5
        bubble.alpha = 0.8
        let rise = waterTop - bubble.position.y - 10
        bubble.run(.sequence([.group([.moveBy(x: 0, y: rise, duration: TimeInterval(rise / 60)),
                                      .sequence([.wait(forDuration: TimeInterval(rise / 60) * 0.7),
                                                 .fadeOut(withDuration: TimeInterval(rise / 60) * 0.3)])]),
                              .removeFromParent()]))
        addChild(bubble)
    }

    func moveHook(toward target: CGPoint, speed: CGFloat, dt: TimeInterval) {
        let dx = target.x - hook.position.x
        let dy = target.y - hook.position.y
        let length = max(0.001, (dx * dx + dy * dy).squareRoot())
        let step = min(speed * dt, length)
        hook.position.x += dx / length * step
        hook.position.y += dy / length * step
    }

    func showHint(_ text: String) {
        addChild(PlateHint.make(text, fill: FishingStyle.plate, width: size.width - 40,
                                at: CGPoint(x: size.width / 2, y: waterTop - 90), duration: 3.5))
    }

    func showCombo() {
        guard combo > 1 else { return }
        comboLabel?.removeFromParent()
        let label = Chrome.label(String(localized: "fishing.combo \(combo)"), font: Chrome.textFont(size: 18),
                                 color: UIColor(red: 1, green: 0.8, blue: 0.3, alpha: 1))
        label.horizontalAlignmentMode = .left
        label.position = CGPoint(x: 16, y: pauseRowY - 44)
        label.zPosition = 100
        label.run(.sequence([
            .wait(forDuration: FishingRules.comboDisplayDuration),
            .fadeOut(withDuration: 0.25),
            .removeFromParent()
        ]))
        addChild(label)
        comboLabel = label
    }

    func showBanner(_ text: String) {
        addChild(Chrome.banner(text, fill: FishingStyle.plate, at: CGPoint(x: size.width / 2, y: size.height * 0.5),
                               duration: 1.6))
    }

    func showFloat(_ text: String, color: UIColor) {
        let label = Chrome.label(text, font: Chrome.textFont(size: 20), color: color)
        label.position = CGPoint(x: min(max(hook.position.x, 90), size.width - 90),
                                 y: min(hook.position.y + 30, size.height - 150))
        label.zPosition = 90
        let rise = SKAction.moveBy(x: 0, y: UIAccessibility.isReduceMotionEnabled ? 0 : 40, duration: 1.0)
        rise.timingMode = .easeOut
        let fade = SKAction.sequence([.wait(forDuration: 0.7), .fadeOut(withDuration: 0.3), .removeFromParent()])
        label.run(.group([rise, fade]))
        addChild(label)
    }
}
