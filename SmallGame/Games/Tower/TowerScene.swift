import SpriteKit

/// "Up We Go" — charge jumps to climb an endless tower. Hold to charge and
/// steer toward your finger; release to jump. Falling off the bottom ends
/// the run.
final class TowerScene: MiniGameScene {
    private enum T {
        static let platformSize = TowerRules.platformSize
        static let playerSize = TowerRules.playerSize
        static let maxFallSpeed: CGFloat = -1000
        static let cameraLine: CGFloat = 0.62
        static let fragileLifetime: TimeInterval = 0.4
        static let graceBeforeScroll: TimeInterval = 3.0
        /// The backdrop climbs past at this fraction of the platforms' speed.
        static let parallax: CGFloat = 0.35
    }

    private enum Tex {
        static let stand = SKTexture(imageNamed: "player_stand")
        static let jump = SKTexture(imageNamed: "player_jump")
        static let duck = SKTexture(imageNamed: "player_duck")
        static let hurt = SKTexture(imageNamed: "player_hurt")
    }

    private let player = SKSpriteNode(texture: Tex.stand, size: T.playerSize)
    private let world = SKNode()
    private var backdrop: ClimbArt.Backdrop?
    private var backdropOffset: CGFloat = 0
    private let chargeTrack = Chrome.plateNode(size: CGSize(width: 46, height: 8), fill: Chrome.ink, radius: 4)
    private let chargeBar = SKSpriteNode(color: UIColor(red: 1, green: 0.74, blue: 0.22, alpha: 1),
                                         size: CGSize(width: 0, height: 6))
    private let floorPlate = ChromePlate(icon: .layers, fill: GameID.tower.plateColor, height: 40, minWidth: 96)
    private var shownFloor = -1

    private var platforms: [TowerPlatformNode] = []
    private var currentPlatform: TowerPlatformNode?
    private var velocityY: CGFloat = 0
    private var floor = 0
    private var spawnedCount = 0
    private var highestY: CGFloat = 0
    private var lastX: CGFloat = 0
    private var generator = TowerRules.PlatformGenerator(seed: UInt64.random(in: 1...UInt64.max))
    private var lastUpdate: TimeInterval = 0
    private var startTime: TimeInterval = 0
    private var gameEnded = false

    private var touchActive = false
    private var chargeStart: TimeInterval = 0
    private var moveDirection: CGFloat = 0
    private var steering: RelativeSteering?

    // Debug/automation hook: `simctl launch ... -tower.floor 300` starts the
    // climb on floor 300, to see the late-game gaps and scroll.
    private let startFloor = max(0, UserDefaults.standard.integer(forKey: "tower.floor"))

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.07, green: 0.1, blue: 0.18, alpha: 1)
        setUp()
    }

    override func restart() {
        removeAllChildren()
        world.removeAllChildren()
        chargeTrack.removeAllChildren()
        world.removeAllActions()
        world.position = .zero
        backdropOffset = 0
        shownFloor = -1
        player.removeAllActions()
        player.zRotation = 0
        player.yScale = 1
        player.alpha = 1
        platforms = []
        currentPlatform = nil
        velocityY = 0
        floor = 0
        spawnedCount = 0
        highestY = 0
        generator = TowerRules.PlatformGenerator(seed: UInt64.random(in: 1...UInt64.max))
        lastUpdate = 0
        startTime = 0
        gameEnded = false
        hintShown = true // returning player, no need to re-show
        touchActive = false
        moveDirection = 0
        steering = nil
        isPaused = false
        setUp()
    }

    private func setUp() {
        addChild(world)
        let backdrop = ClimbArt.Backdrop(imageNamed: "bg_tower.jpg", size: size)
        world.addChild(backdrop)
        self.backdrop = backdrop
        floorPlate.position = CGPoint(x: 16, y: size.height - 90)
        floorPlate.zPosition = 50
        addChild(floorPlate)

        // Wide safe ground, then generated floors upward.
        let ground = TowerPlatformNode(kind: .normal, index: startFloor,
                                   size: CGSize(width: size.width * 0.9, height: T.platformSize.height), ground: true)
        ground.position = CGPoint(x: size.width / 2, y: 60)
        world.addChild(ground)
        platforms.append(ground)
        floor = startFloor
        spawnedCount = startFloor + 1
        highestY = ground.position.y
        lastX = ground.position.x
        fillPlatforms()

        player.position = CGPoint(x: ground.position.x, y: ground.position.y + standOffset)
        player.zPosition = 5
        player.texture = Tex.stand
        player.addContactShadow(width: T.playerSize.width * 0.72, below: T.playerSize.height / 2 - 2, alpha: 0.32)
        world.addChild(player)
        currentPlatform = ground

        chargeTrack.isHidden = true
        chargeTrack.zPosition = 7
        world.addChild(chargeTrack)
        chargeBar.anchorPoint = CGPoint(x: 0, y: 0.5)
        chargeBar.position = CGPoint(x: -21, y: 0)
        chargeBar.zPosition = 1
        chargeTrack.addChild(chargeBar)
        updateHUD()
    }

    // Deferred to the first live frame so it doesn't fade away while the
    // instructions overlay is holding the scene.
    private var hintShown = false

    private var standOffset: CGFloat {
        T.platformSize.height / 2 + T.playerSize.height / 2
    }

    private func showHint(_ text: String) {
        addChild(ClimbArt.hint(text, fill: GameID.tower.plateColor,
                               at: CGPoint(x: size.width / 2, y: size.height * 0.75), duration: 3.0))
    }

    private func fillPlatforms() {
        while highestY < size.height + 60 {
            let next = generator.next(floor: spawnedCount, previousX: lastX,
                                      width: size.width, platformWidth: T.platformSize.width)
            let node = TowerPlatformNode(kind: next.kind, index: spawnedCount, size: T.platformSize)
            node.position = CGPoint(x: next.x, y: highestY + next.dy)
            world.addChild(node)
            platforms.append(node)
            spawnedCount += 1
            highestY = node.position.y
            lastX = node.position.x
        }
    }

    override func update(_ currentTime: TimeInterval) {
        guard !gameEnded else { return }
        if isHeld {
            lastUpdate = currentTime
            startTime = 0 // grace period restarts once the overlay closes
            return
        }
        if !hintShown {
            hintShown = true
            showHint(String(localized: "hint.tower"))
        }
        if startTime == 0 { startTime = currentTime }
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 1.0 / 30.0)
        lastUpdate = currentTime
        guard dt > 0 else { return }

        movePlatforms(dt: dt)
        autoScroll(dt: dt, now: currentTime)
        steerPlayer(dt: dt)
        resolveVertical(dt: dt)
        followCamera()
        fillPlatforms()
        pruneBelowScreen()
        updateChargeBar(now: currentTime)
        updateAppearance()
        updateHUD()

        if player.position.y - T.playerSize.height / 2 < -CGFloat(TowerRules.fallMargin) {
            endGame()
        }
    }

    private func movePlatforms(dt: TimeInterval) {
        let margin = T.platformSize.width / 2 + 4
        for platform in platforms where platform.vx != 0 {
            platform.position.x += platform.vx * dt
            if platform.position.x < margin || platform.position.x > size.width - margin {
                platform.vx = -platform.vx
                platform.position.x = min(max(platform.position.x, margin), size.width - margin)
            }
            if currentPlatform === platform {
                player.position.x += platform.vx * dt
            }
        }
    }

    private func autoScroll(dt: TimeInterval, now: TimeInterval) {
        guard now - startTime > T.graceBeforeScroll else { return }
        let drop = CGFloat(TowerRules.autoScrollSpeed(floor: floor)) * dt
        shiftWorld(by: -drop, movePlayer: currentPlatform != nil)
    }

    private func shiftWorld(by dy: CGFloat, movePlayer: Bool) {
        for platform in platforms {
            platform.position.y += dy
        }
        highestY += dy
        if movePlayer {
            player.position.y += dy
        }
        backdropOffset += dy * T.parallax
        backdrop?.scroll(to: backdropOffset)
    }

    private func steerPlayer(dt: TimeInterval) {
        guard moveDirection != 0 else { return }
        player.position.x += moveDirection * CGFloat(TowerRules.moveSpeed) * dt
        player.position.x = min(max(player.position.x, T.playerSize.width / 2),
                                size.width - T.playerSize.width / 2)
    }

    private func resolveVertical(dt: TimeInterval) {
        if let platform = currentPlatform {
            let halfSpan = (platform.size.width + T.playerSize.width) / 2
            if platform.parent == nil || abs(player.position.x - platform.position.x) > halfSpan {
                currentPlatform = nil
                velocityY = 0
            } else {
                player.position.y = platform.position.y + standOffset
                return
            }
        }
        let previousBottom = player.position.y - T.playerSize.height / 2
        let pull = CGFloat(TowerRules.gravity(moonShoes: isSecretOn))
        velocityY = max(velocityY - pull * dt, T.maxFallSpeed * pull / CGFloat(TowerRules.gravity))
        player.position.y += velocityY * dt
        let newBottom = player.position.y - T.playerSize.height / 2

        guard velocityY < 0 else { return }
        for platform in platforms {
            let top = platform.position.y + platform.size.height / 2
            let halfSpan = (platform.size.width + T.playerSize.width) / 2
            guard previousBottom >= top, newBottom <= top,
                  abs(player.position.x - platform.position.x) < halfSpan else { continue }
            land(on: platform)
            break
        }
    }

    private func land(on platform: TowerPlatformNode) {
        player.position.y = platform.position.y + standOffset
        velocityY = 0
        currentPlatform = platform
        Haptics.impact(.soft)
        AudioManager.shared.play("sfx_land")
        if platform.index > floor {
            floor = platform.index
        }
        if platform.kind == .fragile {
            ClimbArt.crumble(platform, art: platform.art, warning: T.fragileLifetime)
        }
        ClimbArt.dust(at: CGPoint(x: player.position.x, y: platform.position.y + platform.size.height / 2),
                      in: world)
        if !ClimbArt.calm {
            player.removeAction(forKey: "squash")
            let squash = SKAction.sequence([.scaleY(to: 0.86, duration: 0.05), .scaleY(to: 1, duration: 0.1)])
            player.run(squash, withKey: "squash")
        }
    }

    private func followCamera() {
        let line = size.height * T.cameraLine - CGFloat(TowerRules.cameraFeetDrop)
        let feet = player.position.y - T.playerSize.height / 2
        if feet > line {
            shiftWorld(by: line - feet, movePlayer: false)
            player.position.y = line + T.playerSize.height / 2
        }
    }

    private func pruneBelowScreen() {
        for platform in platforms where platform.position.y < -30 {
            if currentPlatform === platform { currentPlatform = nil }
            platform.removeFromParent()
        }
        platforms.removeAll { $0.parent == nil }
    }

    private func updateAppearance() {
        if currentPlatform == nil {
            player.texture = Tex.jump
        } else {
            player.texture = touchActive ? Tex.duck : Tex.stand
        }
        if moveDirection != 0 {
            player.xScale = moveDirection < 0 ? -1 : 1
        }
        player.childNode(withName: "contactShadow")?.isHidden = currentPlatform == nil
    }

    private func updateChargeBar(now: TimeInterval) {
        guard touchActive, currentPlatform != nil else {
            chargeTrack.isHidden = true
            return
        }
        let charge = min(1, (now - chargeStart) / TowerRules.fullChargeDuration)
        chargeTrack.isHidden = false
        chargeBar.size.width = 42 * CGFloat(charge)
        chargeBar.color = charge >= 1 ? UIColor(red: 1, green: 0.42, blue: 0.3, alpha: 1)
                                      : UIColor(red: 1, green: 0.74, blue: 0.22, alpha: 1)
        chargeTrack.position = CGPoint(x: player.position.x, y: player.position.y + T.playerSize.height / 2 + 12)
    }

    private func endGame() {
        guard !gameEnded else { return }
        gameEnded = true
        Haptics.notify(.error)
        AudioManager.shared.play("sfx_gameover")
        chargeTrack.isHidden = true
        let score = floor
        ClimbArt.knockOut(player, hurt: Tex.hurt, world: world, scene: self) { [weak self] in
            self?.onGameOver?(score)
        }
    }

    private func updateHUD() {
        guard floor != shownFloor else { return }
        let climbed = shownFloor >= 0 && floor / 10 > shownFloor / 10
        shownFloor = floor
        floorPlate.text = "\(floor) F"
        if climbed, !ClimbArt.calm {
            floorPlate.removeAction(forKey: "pop")
            floorPlate.run(.sequence([.scale(to: 1.12, duration: 0.07), .scale(to: 1, duration: 0.12)]),
                           withKey: "pop")
        }
    }
}

extension TowerScene {
    // MARK: - Touch: hold to charge, slide from the touch-down point to
    // steer, release to jump.

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !touchActive, let touch = touches.first else { return }
        touchActive = true
        chargeStart = lastUpdate
        steering = RelativeSteering(anchorX: touch.location(in: self).x,
                                    isDigital: SettingsStore().usesDigitalControl)
        moveDirection = 0
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard touchActive, var current = steering, let touch = touches.first else { return }
        moveDirection = current.update(touchX: touch.location(in: self).x)
        steering = current
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishTouch()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishTouch()
    }

    private func finishTouch() {
        defer {
            touchActive = false
            moveDirection = 0
            steering = nil
            chargeTrack.isHidden = true
        }
        guard touchActive, currentPlatform != nil, !gameEnded else { return }
        let hold = lastUpdate - chargeStart
        velocityY = CGFloat(TowerRules.jumpVelocity(holdDuration: hold))
        currentPlatform = nil
        Haptics.impact(.light)
        AudioManager.shared.play("sfx_jump")
    }
}
