import SpriteKit

/// "Gone Fishing" — tap anywhere in the water to cast the hook to that spot,
/// tap again to reel it back. Only the reel-up catches: every creature the
/// hook touches on the way up is hauled in together. Score attack with time
/// extensions for good play; deep fish pay more, junk costs points.
final class FishingScene: MiniGameScene {
    private enum T {
        static let waterLine: CGFloat = 0.72   // fraction of scene height
        static let sinkSpeed: CGFloat = 160
        static let reelSpeed: CGFloat = 220
        static let fishSize = CGSize(width: 34, height: 16)
    }

    // FishNode / HookState / FishingStyle live in FishingNodes.swift.

    let fisher = SKSpriteNode(texture: FishingStyle.fisher, size: FishingStyle.fisherSize)
    let hook = SKNode()
    private let line = SKShapeNode()
    let rig = SKNode()
    private let timePlate = ChromePlate(icon: .clock, fill: FishingStyle.plate, minWidth: 88)
    private let scorePlate = ChromePlate(icon: .star, fill: FishingStyle.plate, minWidth: 88)
    var comboLabel: SKLabelNode?
    var distant: [SKSpriteNode] = []
    var nextBubble: TimeInterval = 0
    private var timeRunningOut = false

    var tuning = FishingRules.tuning
    private(set) var fishes: [FishNode] = []
    private var hookedFish: [FishNode] = []
    private(set) var state = HookState.idle
    private(set) var score = 0
    private var catches: [String: Int] = [:]
    var combo = 0
    private var comboExpiry: TimeInterval = 0
    private var timeLeft = FishingRules.sessionDuration
    private var lastUpdate: TimeInterval = 0
    private var gameEnded = false
    var rng = SeededRandom(seed: UInt64.random(in: 1...UInt64.max))

    private var fishScale: CGFloat { FishingRules.fishScale(whoppers: isSecretOn) }
    override var isSecretOn: Bool { didSet { fishes.forEach { $0.grow(to: fishScale) } } }

    var waterTop: CGFloat { size.height * T.waterLine }
    /// The idle hook hangs where it always has, so casts and reels are as
    /// long as before; the bigger fisher stands left of it and his rod
    /// reaches out over it.
    var hookRest: CGPoint { CGPoint(x: size.width / 2 + 44, y: waterTop + 42) }
    private var rodTip: CGPoint {
        CGPoint(x: hookRest.x, y: waterTop + 104 + rig.position.y)
    }
    var hand: CGPoint { CGPoint(x: size.width / 2 - 22, y: waterTop + 44) }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.55, green: 0.78, blue: 0.92, alpha: 1)
        setUp()
    }

    override func restart() {
        removeAllChildren()
        fishes = []
        hookedFish = []
        distant = []
        nextBubble = 0
        comboLabel = nil
        timeRunningOut = false
        timePlate.textColor = .white
        state = .idle
        hintShown = true // returning player, no need to re-show
        score = 0
        catches = [:]
        combo = 0
        comboExpiry = 0
        timeLeft = FishingRules.sessionDuration
        lastUpdate = 0
        gameEnded = false
        nextFrenzy = 0
        frenzyUntil = 0
        isPaused = false
        setUp()
    }

    private func setUp() {
        // Separate sky and water images: generated art can't be told where
        // the horizon goes, but the waterline is a fixed fraction of height.
        addBackdrop("bg_fishing_water.jpg", in: CGRect(x: 0, y: 0, width: size.width, height: waterTop))
        addBackdrop("bg_fishing_sky.jpg",
                    in: CGRect(x: 0, y: waterTop, width: size.width, height: size.height - waterTop))

        setUpBoat()
        setUpWater()

        hook.removeAllChildren()
        let hookSprite = SKSpriteNode(texture: FishingStyle.hook)
        let hookAspect = FishingStyle.hook.size().height / max(1, FishingStyle.hook.size().width)
        hookSprite.size = CGSize(width: 16, height: 16 * hookAspect)
        hookSprite.position = CGPoint(x: 0, y: -hookSprite.size.height * 0.2)
        hook.addChild(hookSprite)
        hook.position = hookRest
        hook.zPosition = 5
        addChild(hook)

        line.strokeColor = Chrome.ink.withAlphaComponent(0.75)
        line.lineWidth = 1.5
        line.lineCap = .round
        line.zPosition = 4
        addChild(line)

        // Along the top-left: the top-right corner belongs to the pause
        // button, and centred text lands under the Dynamic Island.
        timePlate.position = CGPoint(x: 14, y: pauseRowY)
        scorePlate.position = CGPoint(x: 14 + 96, y: pauseRowY)
        for plate in [timePlate, scorePlate] {
            plate.zPosition = 100
            addChild(plate)
        }

        for _ in 0..<tuning.fishCount {
            spawnFish(anywhere: true)
        }
        updateHUD()
        drawLine()
    }

    // Deferred to the first live frame so it doesn't fade away while the
    // instructions overlay is holding the scene.
    private var hintShown = false

    private func spawnFish(anywhere: Bool = false) {
        let species = FishingRules.randomSpecies(rng: &rng)
        let fish = FishingStyle.makeNode(for: species,
                                         direction: rng.unit() < 0.5 ? 1 : -1)
        fish.grow(to: fishScale)
        let depth = species.depthRange.lowerBound
            + rng.unit() * (species.depthRange.upperBound - species.depthRange.lowerBound)
        let y = waterTop - 30 - CGFloat(depth) * (waterTop - 60)
        let x: CGFloat = anywhere
            ? CGFloat(rng.unit()) * size.width
            : (fish.direction > 0 ? -T.fishSize.width : size.width + T.fishSize.width)
        fish.position = CGPoint(x: x, y: y)
        addChild(fish)
        fishes.append(fish)
    }

    override func update(_ currentTime: TimeInterval) {
        guard !gameEnded else { return }
        if isHeld {
            lastUpdate = currentTime
            return
        }
        if !hintShown {
            hintShown = true
            showHint(String(localized: "hint.fishing"))
        }
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 1.0 / 30.0)
        lastUpdate = currentTime
        guard dt > 0 else { return }

        timeLeft -= dt
        if timeLeft <= 0 {
            endGame()
            return
        }

        expireCombo(now: currentTime)
        updateFrenzy(now: currentTime)
        moveFishes(dt: dt)
        moveScenery(dt: dt, now: currentTime)
        advanceHook(dt: dt)
        drawLine()
        updateHUD()
    }

    // MARK: - Frenzy: every so often a school of fish floods the water.

    private var nextFrenzy: TimeInterval = 0
    private var frenzyUntil: TimeInterval = 0

    private func updateFrenzy(now: TimeInterval) {
        if nextFrenzy == 0 {
            nextFrenzy = now + FishingRules.frenzyInterval * (0.8 + rng.unit() * 0.4)
            return
        }
        guard now >= nextFrenzy else { return }
        nextFrenzy = now + FishingRules.frenzyInterval * (0.8 + rng.unit() * 0.4)
        frenzyUntil = now + FishingRules.frenzyDuration
        for _ in 0..<tuning.frenzyBurst {
            spawnFish(anywhere: true)
        }
        Haptics.impact(.medium)
        AudioManager.shared.play("sfx_frenzy")
        showBanner(String(localized: "fishing.frenzy"))
    }

    // MARK: - Combo: a chain across hauls, shown as a brief flash.

    /// Go quiet for longer than the window and the chain starts over.
    private func expireCombo(now: TimeInterval) {
        guard combo > 0, now > comboExpiry else { return }
        combo = 0
    }

    private func moveFishes(dt: TimeInterval) {
        for fish in fishes {
            // Hooked fish are dragged by the line, not swimming.
            if fish.hooked { continue }
            fish.position.x += fish.direction * CGFloat(fish.species.swimSpeed) * dt
            if fish.position.x < -60 || fish.position.x > size.width + 60 {
                fish.removeFromParent()
            }
        }
        fishes.removeAll { $0.parent == nil }
        // Refill toward the target population; during a frenzy the water
        // temporarily holds far more fish, then decays back to normal.
        let target = lastUpdate < frenzyUntil
            ? tuning.fishCount + tuning.frenzyBurst
            : tuning.fishCount
        for _ in 0..<max(0, target - fishes.count) {
            spawnFish()
        }
    }

    private func advanceHook(dt: TimeInterval) {
        switch state {
        case .idle:
            hook.position = hookRest
        case .casting(let target):
            // Dropping the line never catches — fish only hook while the
            // hook rests in place or on the reel back up.
            moveHook(toward: target, speed: T.sinkSpeed, dt: dt)
            if hook.position.distance(to: target) < 3 {
                state = .waiting
            }
        case .waiting:
            break // the resting hook never catches — only the reel-up does
        case .reeling:
            moveHook(toward: hookRest, speed: T.reelSpeed, dt: dt)
            checkContact()
            if hook.position.distance(to: hookRest) < 3 {
                resolveCatch()
            }
        }
        // The whole string of hooked fish trails below the hook.
        for (index, fish) in hookedFish.enumerated() {
            fish.position = CGPoint(x: hook.position.x,
                                    y: hook.position.y - (12 + CGFloat(index) * 16) * fishScale)
        }
    }

    /// Anything within reach of the hook gets caught — but only during the
    /// reel-up. Everything touched accumulates on the line.
    private func checkContact() {
        for fish in fishes where !fish.hooked && fish.position.y < waterTop {
            guard abs(fish.position.x - hook.position.x) < tuning.reachX * fishScale,
                  abs(fish.position.y - hook.position.y) < tuning.reachY * fishScale else { continue }
            fish.hooked = true
            fish.removeAction(forKey: "swim")
            fish.zRotation = fish.xScale > 0 ? 1.2 : -1.2
            hookedFish.append(fish)
            if fish.species.isJunk {
                Haptics.impact(.rigid)
                AudioManager.shared.play("sfx_land")
            } else {
                Haptics.impact(.medium) // the bite cue — the game's key moment
                AudioManager.shared.play("sfx_jump")
                showFloat(String(localized: "fishing.bite"), color: UIColor(red: 1, green: 0.8, blue: 0.3, alpha: 1))
            }
        }
    }

    /// The hook is back at the surface — settle every fish on the line.
    private func resolveCatch() {
        state = .idle
        hook.position = hookRest
        let haul = hookedFish
        hookedFish = []
        guard !haul.isEmpty else { return }
        addChild(BitBurst.make(at: CGPoint(x: hookRest.x, y: waterTop + 6),
                               colors: [.white, UIColor(red: 0.55, green: 0.85, blue: 0.98, alpha: 1)],
                               count: 9, size: 8, reach: 34))

        var netPoints = 0
        for fish in haul {
            if fish.species.isJunk {
                netPoints += fish.species.points
                combo = 0
                removeFish(fish)
            } else {
                netPoints += fish.species.points + combo * FishingRules.comboBonus
                catches[fish.species.sprite, default: 0] += 1
                combo += 1
                comboExpiry = lastUpdate + FishingRules.comboWindow
                removeFish(fish, caught: true)
            }
        }
        showCombo()
        let previousScore = score
        score = max(0, score + netPoints)
        if netPoints > 0 {
            Haptics.notify(.success)
            AudioManager.shared.play("sfx_catch")
            showFloat(String(localized: "fishing.caught \(netPoints)"),
                      color: UIColor(red: 0.6, green: 1, blue: 0.5, alpha: 1))
        } else {
            showFloat(String(localized: "fishing.junk \(netPoints)"),
                      color: UIColor(red: 1, green: 0.5, blue: 0.45, alpha: 1))
        }
        let bonus = FishingRules.timeBonus(from: previousScore, to: score)
        if bonus > 0 {
            timeLeft += bonus
            showBanner(String(localized: "fishing.time_bonus \(Int(bonus))"))
        }
    }

    private func removeFish(_ fish: FishNode, caught: Bool = false) {
        fishes.removeAll { $0 === fish }
        if caught {
            // Fly the fish up to the fisher so the catch reads instantly.
            let landing = rig.convert(fisher.position, to: self)
            fish.run(.sequence([
                .group([.move(to: landing, duration: 0.35),
                        .scale(to: 0.4, duration: 0.35)]),
                .removeFromParent()
            ]))
        } else {
            fish.run(.sequence([.fadeOut(withDuration: 0.2), .removeFromParent()]))
        }
        // moveFishes() replenishes toward the population target next frame.
    }

    private func drawLine() {
        // Slack while the hook sinks or waits, drawn tight while reeling.
        let path = CGMutablePath()
        let tip = rodTip
        path.move(to: tip)
        let sag: CGFloat
        switch state {
        case .reeling: sag = 0
        case .idle: sag = 0
        case .casting, .waiting: sag = min(40, abs(hook.position.x - tip.x) * 0.25 + 10)
        }
        let middle = CGPoint(x: (tip.x + hook.position.x) / 2 + sag * 0.3,
                             y: (tip.y + hook.position.y) / 2 - sag)
        path.addQuadCurve(to: hook.position, control: middle)
        line.path = path
    }

    override var overTally: [TallyItem] { FishingRules.tally(catches) }

    private func endGame() {
        guard !gameEnded else { return }
        gameEnded = true
        AudioManager.shared.play("sfx_gameover")
        onGameOver?(max(0, score))
    }

    private func updateHUD() {
        let seconds = max(0, Int(timeLeft.rounded(.up)))
        timePlate.text = "\(seconds)"
        if (seconds <= 10) != timeRunningOut {
            timeRunningOut = seconds <= 10
            timePlate.textColor = timeRunningOut ? UIColor(red: 1, green: 0.55, blue: 0.5, alpha: 1) : .white
        }
        scorePlate.text = "\(score)"
        scorePlate.position.x = timePlate.position.x + timePlate.size.width + 8
    }

    // MARK: - Touch: tap where the hook should go; tap again to reel back.

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        // Never act on the pause button's corner: stealing those near-misses
        // is what made pause feel unresponsive.
        guard !isUnderPauseButton(touch.location(in: self)) else { return }
        tap(at: touch.location(in: self))
    }

    func tap(at location: CGPoint) {
        switch state {
        case .idle:
            // The line is exactly as long as the tap is deep: clamp the
            // target into the water body so the hook always submerges.
            let target = CGPoint(x: min(max(location.x, 20), size.width - 20),
                                 y: min(max(location.y, 30), waterTop - 15))
            state = .casting(target: target)
        case .casting, .waiting:
            state = .reeling
        case .reeling:
            break // already coming up
        }
    }
}

private extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat {
        ((x - other.x) * (x - other.x) + (y - other.y) * (y - other.y)).squareRoot()
    }
}
