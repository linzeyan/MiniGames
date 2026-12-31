import SpriteKit

/// "Down We Go" — descend as far as possible. Platforms scroll upward;
/// ceiling spikes hurt, falling off the bottom ends the run.
final class ShaftScene: MiniGameScene {
    private enum T {
        static let gravity: CGFloat = -1400
        static let maxFallSpeed: CGFloat = -900
        static let moveSpeed: CGFloat = 240
        static let baseScrollSpeed: CGFloat = 85
        static let platformSize = ShaftRules.platformSize
        static let playerSize = ShaftRules.playerSize
        static let verticalGap: CGFloat = 95
        static let springVelocity: CGFloat = 780
        static let beltSpeed: CGFloat = 95
        static let ceilingLine = CGFloat(ShaftRules.ceilingLine)
        static let platformCeiling = CGFloat(ShaftRules.platformCeiling)
        static let hurtCooldown: TimeInterval = 0.8
        static let fragileLifetime: TimeInterval = 0.35
        /// The rock walls rise past at this fraction of the platforms' speed.
        static let parallax: CGFloat = 0.35
        static let backdropDim: CGFloat = 0.4
        static let wallStagger: CGFloat = 0.23
        static let hurtPose: TimeInterval = 0.5
    }

    private enum Tex {
        static let stand = SKTexture(imageNamed: "player_stand")
        static let jump = SKTexture(imageNamed: "player_jump")
        static let hurt = SKTexture(imageNamed: "player_hurt")
        static let ceiling = SKTexture(imageNamed: "shaft_ceiling")
    }

    private let player = SKSpriteNode(texture: Tex.stand, size: T.playerSize)
    private let world = SKNode()
    private var backdrop: ClimbArt.Backdrop?
    private var backdropOffset: CGFloat = 0
    private var lastRise: CGFloat = 0
    private let depthPlate = ChromePlate(icon: .layers, fill: GameID.shaft.plateColor, height: 40, minWidth: 96)
    private let hpPlate = ChromePlate(icon: .heart, fill: GameID.shaft.plateColor, height: 40, minWidth: 76)
    private var shownHP = -1
    private var hurtUntil: TimeInterval = 0

    private var platforms: [PlatformNode] = []
    private var currentPlatform: PlatformNode?
    private var velocityY: CGFloat = 0
    private var moveDirection: CGFloat = 0
    private var steering: RelativeSteering?
    private var hp = ShaftRules.maxHP
    private var depth = 0
    private var spawnedCount = 0
    private var generator = ShaftRules.PlatformGenerator(seed: UInt64.random(in: 1...UInt64.max))
    private var lastUpdate: TimeInterval = 0
    private var lastHurt: TimeInterval = -1
    private var gameEnded = false

    // Debug/automation hook: `simctl launch ... -shaft.floor 300` starts the
    // descent at floor 300, to see the late-game scroll and platform mix.
    private let startFloor = max(0, UserDefaults.standard.integer(forKey: "shaft.floor"))

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(white: 0.09, alpha: 1)
        setUp()
    }

    override func restart() {
        removeAllChildren()
        world.removeAllChildren()
        world.removeAllActions()
        world.position = .zero
        backdropOffset = 0
        shownHP = -1
        hurtUntil = 0
        player.removeAllActions()
        player.zRotation = 0
        player.alpha = 1
        player.colorBlendFactor = 0
        platforms = []
        currentPlatform = nil
        velocityY = 0
        moveDirection = 0
        steering = nil
        hp = ShaftRules.maxHP
        depth = 0
        spawnedCount = 0
        generator = ShaftRules.PlatformGenerator(seed: UInt64.random(in: 1...UInt64.max))
        lastUpdate = 0
        lastHurt = -1
        gameEnded = false
        hintShown = true // returning player, no need to re-show
        isPaused = false
        setUp()
    }

    private func setUp() {
        addChild(world)
        let backdrop = ClimbArt.Backdrop(imageNamed: "bg_shaft.jpg", size: size, dim: T.backdropDim,
                                         stagger: T.wallStagger)
        world.addChild(backdrop)
        self.backdrop = backdrop
        addCeiling()

        depthPlate.position = CGPoint(x: 16, y: size.height - 90)
        depthPlate.zPosition = 50
        addChild(depthPlate)
        hpPlate.position = CGPoint(x: 120, y: size.height - 90)
        hpPlate.zPosition = 50
        addChild(hpPlate)

        // Opening layout: player standing on a safe platform, more below.
        depth = startFloor
        spawnedCount = startFloor
        let firstY = size.height * 0.62
        let first = makePlatform(kind: .normal, xRatio: 0.5, y: firstY)
        var y = firstY - T.verticalGap
        while y > -T.platformSize.height {
            let next = generator.next(depth: spawnedCount)
            _ = makePlatform(kind: next.kind, xRatio: next.xRatio, y: y)
            y -= T.verticalGap
        }
        player.position = CGPoint(x: first.position.x, y: first.position.y + platformTopOffset)
        player.zPosition = 5
        player.texture = Tex.stand
        player.addContactShadow(width: T.playerSize.width * 0.72, below: T.playerSize.height / 2 - 2, alpha: 0.4)
        world.addChild(player)
        currentPlatform = first
        updateHUD()
    }

    // Deferred to the first live frame so it doesn't fade away while the
    // instructions overlay is holding the scene.
    private var hintShown = false

    private var platformTopOffset: CGFloat {
        T.platformSize.height / 2 + T.playerSize.height / 2
    }

    private func showHint(_ text: String) {
        addChild(ClimbArt.hint(text, fill: GameID.shaft.plateColor,
                               at: CGPoint(x: size.width / 2, y: size.height * 0.74), duration: 2.5))
    }

    /// A row of hanging spikes across the top, tips on the line that hurts;
    /// every other copy mirrored so neighbours meet edge to edge.
    private func addCeiling() {
        let tile = SKSpriteNode(texture: Tex.ceiling)
        let width = size.width / 3
        let height = width * Tex.ceiling.size().height / Tex.ceiling.size().width
        let band = SKNode()
        band.zPosition = 30
        for index in 0..<3 {
            let copy = tile.copy() as? SKSpriteNode ?? tile
            copy.size = CGSize(width: width, height: height)
            copy.anchorPoint = CGPoint(x: 0.5, y: 0)
            copy.xScale = index == 1 ? -1 : 1
            copy.position = CGPoint(x: width * (CGFloat(index) + 0.5), y: size.height - T.ceilingLine - 4)
            band.addChild(copy)
        }
        // Rock above the art, should the strip be shorter than the band.
        let cap = SKSpriteNode(color: UIColor(red: 0.14, green: 0.15, blue: 0.18, alpha: 1),
                               size: CGSize(width: size.width, height: T.ceilingLine))
        cap.anchorPoint = CGPoint(x: 0.5, y: 0)
        cap.position = CGPoint(x: size.width / 2, y: size.height - T.ceilingLine + height - 8)
        cap.zPosition = -1
        band.addChild(cap)
        addChild(band)
    }

    @discardableResult
    private func makePlatform(kind: PlatformKind, xRatio: Double, y: CGFloat) -> PlatformNode {
        let belt: CGFloat = kind == .conveyor ? (Bool.random() ? 1 : -1) : 0
        let node = PlatformNode(kind: kind, index: spawnedCount, size: T.platformSize, beltDirection: belt)
        node.position = CGPoint(x: size.width * xRatio, y: y)
        world.addChild(node)
        platforms.append(node)
        spawnedCount += 1
        return node
    }

    override func update(_ currentTime: TimeInterval) {
        guard !gameEnded else { return }
        if isHeld {
            lastUpdate = currentTime
            return
        }
        if !hintShown {
            hintShown = true
            showHint(String(localized: "hint.shaft"))
        }
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 1.0 / 30.0)
        lastUpdate = currentTime
        guard dt > 0 else { return }

        scrollPlatforms(dt: dt, now: currentTime)
        movePlayer(dt: dt)
        resolveVertical(dt: dt, now: currentTime)
        checkBounds(now: currentTime)
        updateAppearance(now: currentTime)
        updateHUD()
    }

    private func updateAppearance(now: TimeInterval) {
        if now < hurtUntil {
            player.texture = Tex.hurt
        } else {
            player.texture = currentPlatform == nil ? Tex.jump : Tex.stand
        }
        if moveDirection != 0 {
            player.xScale = moveDirection < 0 ? -1 : 1
        }
        player.childNode(withName: "contactShadow")?.isHidden = currentPlatform == nil
    }

    /// Spikes or the ceiling: the hurt pose, three red flashes, a jolt.
    private func showHurt(now: TimeInterval) {
        hurtUntil = now + T.hurtPose
        player.removeAction(forKey: "flash")
        let flash = SKAction.sequence([
            .colorize(with: UIColor(red: 1, green: 0.2, blue: 0.2, alpha: 1), colorBlendFactor: 0.7, duration: 0.05),
            .colorize(withColorBlendFactor: 0, duration: 0.1)
        ])
        player.run(.repeat(flash, count: 3), withKey: "flash")
        ClimbArt.jolt(world, scene: self)
    }

    private func scrollPlatforms(dt: TimeInterval, now: TimeInterval) {
        let speed = T.baseScrollSpeed * ShaftRules.scrollMultiplier(depth: depth)
        lastRise = speed * dt
        for platform in platforms {
            platform.position.y += lastRise
        }
        backdropOffset += speed * dt * T.parallax
        backdrop?.scroll(to: backdropOffset)
        // Spawn below once the lowest platform has risen a full gap.
        if let lowest = platforms.map(\.position.y).min(), lowest > -T.platformSize.height + T.verticalGap {
            let next = generator.next(depth: spawnedCount)
            _ = makePlatform(kind: next.kind, xRatio: next.xRatio, y: lowest - T.verticalGap)
        }
        // Drop platforms that scrolled into the ceiling.
        for platform in platforms where platform.position.y > size.height - T.platformCeiling {
            if currentPlatform === platform { currentPlatform = nil }
            platform.removeFromParent()
        }
        platforms.removeAll { $0.parent == nil }
    }

    private func movePlayer(dt: TimeInterval) {
        var dx = moveDirection * T.moveSpeed * dt
        if let platform = currentPlatform, platform.kind == .conveyor {
            dx += platform.beltDirection * T.beltSpeed * dt
        }
        player.position.x = min(max(player.position.x + dx, T.playerSize.width / 2),
                                size.width - T.playerSize.width / 2)
    }

    private func resolveVertical(dt: TimeInterval, now: TimeInterval) {
        if let platform = currentPlatform {
            // Riding: follow the platform up; step off the edge and fall.
            // A crumbled platform removes itself, and riding a parentless node
            // pins the player to a stale position forever — gravity never runs
            // and the run soft-locks.
            let halfSpan = (T.platformSize.width + T.playerSize.width) / 2
            if platform.parent == nil || abs(player.position.x - platform.position.x) > halfSpan {
                currentPlatform = nil
                velocityY = 0
            } else {
                player.position.y = platform.position.y + platformTopOffset
                return
            }
        }
        let previousBottom = player.position.y - T.playerSize.height / 2
        velocityY = max(velocityY + T.gravity * dt, T.maxFallSpeed)
        player.position.y += velocityY * dt
        let newBottom = player.position.y - T.playerSize.height / 2

        guard velocityY < 0 else { return }
        for platform in platforms {
            let top = platform.position.y + T.platformSize.height / 2
            let halfSpan = (T.platformSize.width + T.playerSize.width) / 2
            guard previousBottom >= top - lastRise, newBottom <= top,
                  abs(player.position.x - platform.position.x) < halfSpan else { continue }
            land(on: platform, now: now)
            break
        }
    }

    private func land(on platform: PlatformNode, now: TimeInterval) {
        player.position.y = platform.position.y + platformTopOffset
        velocityY = 0
        hp = ShaftRules.hpAfterLanding(hp, on: platform.kind)

        if platform.index > depth {
            depth = platform.index
        }

        ClimbArt.dust(at: CGPoint(x: player.position.x, y: platform.position.y + T.platformSize.height / 2),
                      in: world)
        switch platform.kind {
        case .spring:
            platform.bounce()
            velocityY = T.springVelocity
            Haptics.impact(.light)
            AudioManager.shared.play("sfx_spring")
            return
        case .spike:
            Haptics.impact(.heavy)
            AudioManager.shared.play("sfx_hurt")
            showHurt(now: now)
            if hp <= 0 {
                endGame()
                return
            }
        case .fragile:
            ClimbArt.crumble(platform, art: platform.art, warning: T.fragileLifetime)
            Haptics.impact(.soft)
        case .normal, .conveyor:
            Haptics.impact(.soft)
        }
        currentPlatform = platform
    }

    private func checkBounds(now: TimeInterval) {
        // Ceiling spikes: damage with cooldown, then shove downward.
        let playerTop = player.position.y + T.playerSize.height / 2
        if playerTop >= size.height - T.ceilingLine, now - lastHurt > T.hurtCooldown {
            lastHurt = now
            hp = max(0, hp - ShaftRules.ceilingDamage)
            Haptics.impact(.heavy)
            AudioManager.shared.play("sfx_hurt")
            showHurt(now: now)
            currentPlatform = nil
            velocityY = -350
            if hp <= 0 {
                endGame()
                return
            }
        }
        if player.position.y - T.playerSize.height / 2 < -CGFloat(ShaftRules.fallMargin) {
            endGame()
        }
    }

    private func endGame() {
        guard !gameEnded else { return }
        gameEnded = true
        Haptics.notify(.error)
        AudioManager.shared.play("sfx_gameover")
        let score = depth
        ClimbArt.knockOut(player, hurt: Tex.hurt, world: world, scene: self) { [weak self] in
            self?.onGameOver?(score)
        }
    }

    private func updateHUD() {
        depthPlate.text = "\(depth) F"
        hpPlate.position.x = depthPlate.position.x + depthPlate.size.width + 12
        guard hp != shownHP else { return }
        let lost = shownHP >= 0 && hp < shownHP
        shownHP = hp
        hpPlate.text = "\(max(0, hp))"
        hpPlate.textColor = hp <= 3 ? UIColor(red: 1, green: 0.55, blue: 0.5, alpha: 1) : .white
        if lost, !ClimbArt.calm {
            hpPlate.removeAction(forKey: "pop")
            hpPlate.run(.sequence([.scale(to: 1.18, duration: 0.06), .scale(to: 1, duration: 0.14)]), withKey: "pop")
        }
    }
}

extension ShaftScene {
    // MARK: - Touch: where the finger lands is the origin; slide to steer.

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard steering == nil, let touch = touches.first else { return }
        steering = RelativeSteering(anchorX: touch.location(in: self).x,
                                    isDigital: SettingsStore().usesDigitalControl)
        moveDirection = 0
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard var current = steering, let touch = touches.first else { return }
        moveDirection = current.update(touchX: touch.location(in: self).x)
        steering = current
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        releaseTouch()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        releaseTouch()
    }

    private func releaseTouch() {
        steering = nil
        moveDirection = 0
    }
}
