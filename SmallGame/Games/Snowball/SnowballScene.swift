import SpriteKit

/// "Snowball Fight" — drag to aim (slingshot), release to throw; tap the
/// ground to walk there. Clear every enemy to advance a level; score is
/// total enemies defeated.
final class SnowballScene: MiniGameScene {
    enum T {
        static let playerSize = CGSize(width: SnowballRules.Field.playerSize.width,
                                       height: SnowballRules.Field.playerSize.height)
        static let enemySize = CGSize(width: SnowballRules.Field.enemySize.width,
                                      height: SnowballRules.Field.enemySize.height)
        static let ballSide: CGFloat = 18
        static let playerHitRadius = CGFloat(SnowballRules.Field.playerHitRadius)
        static let enemyHitRadius = CGFloat(SnowballRules.Field.enemyHitRadius)
        static let throwLift = CGFloat(SnowballRules.Field.throwLift)
        static let throwCooldown: TimeInterval = 0.35
        static let enemyFlightTime = SnowballRules.Field.enemyFlightTime
        static let walkSpeed = CGFloat(SnowballRules.Field.walkSpeed)
        static let aimDotCount = 9
        static let levelBannerDuration: TimeInterval = 1.2
        static let poseTime: TimeInterval = 0.25
    }

    private final class Enemy: SKSpriteNode {
        var nextThrow: TimeInterval = 0
        /// 0 for the ones that hold their ground; patrollers bounce between
        /// the screen edges, so the player has to lead the shot.
        var velocityX: CGFloat = 0
        var look = SnowballStyle.looks[0]
    }

    /// A ball in the air, with the spot on the snow under it: it starts at
    /// the thrower's feet and slides to where the throw lands.
    private final class Ball: SKSpriteNode {
        var velocity = CGVector.zero
        var hostile = false
        var groundFrom = CGPoint.zero
        var groundTo = CGPoint.zero
        var flight: TimeInterval = 1
        var age: TimeInterval = 0
        let shadow = Chrome.shadow(width: 16, alpha: 0.28)
        /// How much further than a plain ball it hits; a wide one takes
        /// everyone it touches.
        var extraReach: CGFloat { (size.width - T.ballSide) / 2 }
    }

    let player = SKSpriteNode(texture: SnowballStyle.player, size: T.playerSize)
    lazy var hearts = SnowballStyle.hearts()
    let levelPlate = ChromePlate(icon: .flag, fill: SnowballStyle.plate, minWidth: 72)
    let scorePlate = ChromePlate(icon: .star, fill: SnowballStyle.plate, minWidth: 72)
    var aimDots: [SKSpriteNode] = []

    private var enemies: [Enemy] = []
    private var balls: [Ball] = []
    var hp = SnowballRules.playerMaxHP
    // Debug/automation hook: `simctl launch ... -snowball.level 300` starts
    // the fight at level 300, to see the late-game squad.
    private let startLevel = max(1, UserDefaults.standard.integer(forKey: "snowball.level"))
    lazy var level = startLevel
    var defeated = 0
    var lastThrow: TimeInterval = -1
    var lastUpdate: TimeInterval = 0
    var gameEnded = false
    private var rng = SeededRandom(seed: UInt64.random(in: 1...UInt64.max))

    // Two-handed control: one finger steers, the other aims. Sharing a single
    // finger between both meant guessing intent from drag distance, which ate
    // taps meant as "walk" and turned throws into a screen-long drag.
    var moveTouch: UITouch?
    var steering: RelativeSteering?
    var moveDirection: CGFloat = 0
    var aimTouch: UITouch?
    var aimPoint: CGPoint?

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.85, green: 0.9, blue: 0.96, alpha: 1)
        // UIView defaults to single touch; without this the second hand is
        // never delivered and two-handed control silently does nothing.
        view.isMultipleTouchEnabled = true
        setUp()
    }

    override func restart() {
        removeAllChildren()
        enemies = []
        balls = []
        aimDots = []
        hp = SnowballRules.playerMaxHP
        level = startLevel
        defeated = 0
        lastThrow = -1
        lastUpdate = 0
        gameEnded = false
        hintShown = true // returning player, no need to re-show
        moveTouch = nil
        steering = nil
        moveDirection = 0
        aimTouch = nil
        aimPoint = nil
        isPaused = false
        setUp()
    }

    private func setUp() {
        addBackdrop("bg_snowball.jpg")
        let (heartPlate, _) = hearts
        heartPlate.position = CGPoint(x: 14 + heartPlate.size.width / 2, y: pauseRowY)
        heartPlate.zPosition = 100
        addChild(heartPlate)
        levelPlate.position = CGPoint(x: 14, y: pauseRowY - 50)
        scorePlate.position = CGPoint(x: 14 + 86, y: pauseRowY - 50)
        for plate in [levelPlate, scorePlate] {
            plate.zPosition = 100
            addChild(plate)
        }

        for piece in SnowballStyle.scenery(size: size) {
            addChild(piece)
        }

        player.texture = SnowballStyle.player
        player.removeAllActions()
        player.alpha = 1
        player.position = CGPoint(x: size.width / 2, y: CGFloat(SnowballRules.Field.playerY))
        player.zPosition = 4
        player.addContactShadow(width: T.playerSize.width * 0.8, below: T.playerSize.height * 0.47)
        addChild(player)

        aimDots = SnowballStyle.aimDots(count: T.aimDotCount)
        for dot in aimDots {
            addChild(dot)
        }

        spawnLevel()
        updateHUD()
    }

    // Deferred to the first live frame so it doesn't fade away while the
    // instructions overlay is holding the scene.
    private var hintShown = false

    private func spawnLevel() {
        let config = SnowballRules.LevelConfig(level: level)
        let rows = SnowballRules.Field.enemyRows.map { CGFloat($0) }
        for index in 0..<config.enemyCount {
            let look = SnowballStyle.looks[(index + level) % SnowballStyle.looks.count]
            let enemy = Enemy(texture: look.stand, color: .white, size: T.enemySize)
            enemy.look = look
            enemy.addContactShadow(width: T.enemySize.width * 0.8, below: T.enemySize.height * 0.47)
            // Alternate facing so the squad doesn't look copy-pasted.
            enemy.xScale = index % 2 == 0 ? 1 : -1
            // Fill a row before starting the next one: deriving columns from
            // half the squad stacked the level-1 pair in a single center column.
            let columns = min(config.enemyCount, 3)
            let column = index % columns
            let row = index / columns
            let spacing = size.width / CGFloat(columns + 1)
            enemy.position = CGPoint(x: spacing * CGFloat(column + 1),
                                     y: size.height * rows[min(row, rows.count - 1)])
            enemy.nextThrow = lastUpdate + Double(index) * 0.6 + config.throwInterval
            if index < config.movingCount {
                // Alternate headings so a patrolling squad spreads out
                // instead of marching in formation.
                enemy.velocityX = CGFloat(config.moveSpeed) * (index % 2 == 0 ? 1 : -1)
                enemy.xScale = enemy.velocityX < 0 ? -1 : 1
            }
            enemy.zPosition = 3 + CGFloat(row) * 0.1
            enemy.alpha = 0
            enemy.run(.fadeIn(withDuration: 0.25))
            addChild(enemy)
            enemies.append(enemy)
        }
    }

    private func showBanner(_ text: String, duration: TimeInterval = T.levelBannerDuration) {
        addChild(Chrome.banner(text, fill: SnowballStyle.plate,
                               at: CGPoint(x: size.width / 2, y: size.height * 0.45), duration: duration))
    }

    override func update(_ currentTime: TimeInterval) {
        guard !gameEnded else { return }
        if isHeld {
            lastUpdate = currentTime
            return
        }
        if !hintShown {
            hintShown = true
            addChild(PlateHint.make(String(localized: "hint.snowball"), fill: SnowballStyle.plate,
                                    width: size.width - 40, at: CGPoint(x: size.width / 2, y: size.height * 0.4),
                                    duration: 3.0))
        }
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 1.0 / 30.0)
        lastUpdate = currentTime
        guard dt > 0 else { return }

        movePlayer(dt: dt)
        moveEnemies(dt: dt)
        updateBalls(dt: dt)
        updateEnemies(now: currentTime)
        updateAimGuide()
        updateHUD()
    }

    private func movePlayer(dt: TimeInterval) {
        guard moveDirection != 0 else { return }
        let half = T.playerSize.width / 2
        player.xScale = moveDirection < 0 ? -1 : 1
        player.position.x = min(max(player.position.x + moveDirection * T.walkSpeed * dt, half),
                                size.width - half)
    }

    private func updateBalls(dt: TimeInterval) {
        for ball in balls {
            ball.velocity.dy -= CGFloat(SnowballRules.gravity) * dt
            ball.position.x += ball.velocity.dx * dt
            ball.position.y += ball.velocity.dy * dt
            ball.age += dt
            let along = CGFloat(min(1, ball.age / ball.flight))
            ball.shadow.position = CGPoint(x: ball.position.x,
                                           y: ball.groundFrom.y + (ball.groundTo.y - ball.groundFrom.y) * along)
            let height = max(0, ball.position.y - ball.shadow.position.y)
            ball.shadow.setScale(max(0.45, 1 - height / 400))

            if ball.hostile {
                if ball.position.distance(to: player.position) < T.playerHitRadius {
                    drop(ball, splash: true)
                    playerHit()
                    continue
                }
            } else {
                let reach = T.enemyHitRadius + ball.extraReach
                let struck = enemies.filter { $0.position.distance(to: ball.position) < reach }
                if !struck.isEmpty {
                    drop(ball, splash: true)
                    struck.prefix(ball.extraReach > 0 ? struck.count : 1).forEach(defeat)
                    continue
                }
            }
            if ball.age >= ball.flight, ball.position.y <= ball.shadow.position.y + 4 {
                drop(ball, splash: true)
            } else if ball.position.y < -20 || ball.position.x < -30 || ball.position.x > size.width + 30 {
                drop(ball, splash: false)
            }
        }
        balls.removeAll { $0.parent == nil }
    }

    private func moveEnemies(dt: TimeInterval) {
        let margin = T.enemySize.width / 2 + 8
        for enemy in enemies where enemy.velocityX != 0 {
            enemy.position.x += enemy.velocityX * dt
            if enemy.position.x < margin || enemy.position.x > size.width - margin {
                enemy.position.x = min(max(enemy.position.x, margin), size.width - margin)
                enemy.velocityX *= -1
                enemy.xScale = enemy.velocityX < 0 ? -1 : 1
            }
        }
    }

    private func updateEnemies(now: TimeInterval) {
        let config = SnowballRules.LevelConfig(level: level)
        for enemy in enemies where now >= enemy.nextThrow {
            enemy.nextThrow = now + config.throwInterval * (0.7 + rng.unit() * 0.6)
            let errorX = (rng.unit() * 2 - 1) * config.errorRadius
            let errorY = (rng.unit() * 2 - 1) * config.errorRadius * 0.5
            let from = CGPoint(x: enemy.position.x, y: enemy.position.y + T.throwLift)
            let landing = CGPoint(x: player.position.x + errorX, y: player.position.y + errorY)
            let aim = SnowballRules.aimVelocity(fromX: from.x, fromY: from.y, toX: landing.x, toY: landing.y,
                                                flightTime: T.enemyFlightTime)
            pose(enemy, enemy.look.toss, back: enemy.look.stand)
            spawnBall(at: from, velocity: CGVector(dx: aim.dx, dy: aim.dy), hostile: true,
                      ground: (enemy.position.y - T.enemySize.height * 0.47, landing.y - T.playerSize.height * 0.47),
                      flight: T.enemyFlightTime)
        }
    }

    func spawnBall(at position: CGPoint, velocity: CGVector, hostile: Bool,
                   ground: (feet: CGFloat, landing: CGFloat), flight: TimeInterval) {
        let scale = CGFloat(SnowballRules.ballScale(snowmanHeads: isSecretOn && !hostile))
        let side = T.ballSide * scale
        let ball = Ball(texture: SnowballStyle.ball, size: CGSize(width: side, height: side))
        ball.shadow.size = CGSize(width: ball.shadow.size.width * scale, height: ball.shadow.size.height * scale)
        ball.position = position
        ball.velocity = velocity
        ball.hostile = hostile
        ball.zPosition = 6
        ball.groundFrom = CGPoint(x: position.x, y: ground.feet)
        ball.groundTo = CGPoint(x: position.x, y: ground.landing)
        ball.flight = flight
        ball.shadow.position = ball.groundFrom
        ball.shadow.zPosition = 2
        addChild(ball.shadow)
        addChild(ball)
        balls.append(ball)
    }

    private func drop(_ ball: Ball, splash: Bool) {
        if splash, ball.position.y > view?.safeAreaInsets.bottom ?? 34 {
            let snow = UIColor(red: 0.82, green: 0.9, blue: 1, alpha: 1)
            addChild(BitBurst.make(at: ball.position, colors: [.white, snow], count: 8, size: 7, reach: 26))
        }
        ball.shadow.removeFromParent()
        ball.removeFromParent()
    }

    /// Shows a pose for a moment, then the stand again.
    func pose(_ node: SKSpriteNode, _ texture: SKTexture, back: SKTexture) {
        node.removeAction(forKey: "pose")
        node.texture = texture
        node.run(.sequence([.wait(forDuration: T.poseTime), .setTexture(back)]), withKey: "pose")
    }

    private func playerHit() {
        hp -= 1
        Haptics.impact(.heavy)
        AudioManager.shared.play("sfx_hurt")
        pose(player, SnowballStyle.playerHit, back: SnowballStyle.player)
        if !UIAccessibility.isReduceMotionEnabled {
            player.run(.sequence([.moveBy(x: 0, y: -6, duration: 0.06), .moveBy(x: 0, y: 6, duration: 0.12)]))
        }
        if hp <= 0 {
            endGame()
        }
    }

    private func defeat(_ enemy: Enemy) {
        defeated += 1
        Haptics.impact(.medium)
        AudioManager.shared.play("sfx_catch")
        enemies.removeAll { $0 === enemy }
        enemy.removeAction(forKey: "pose")
        enemy.texture = enemy.look.hit
        let fall = UIAccessibility.isReduceMotionEnabled
            ? SKAction.wait(forDuration: 0.3)
            : SKAction.group([.rotate(byAngle: enemy.xScale > 0 ? 0.35 : -0.35, duration: 0.3),
                              .moveBy(x: 0, y: 10, duration: 0.3)])
        enemy.run(.sequence([fall, .fadeOut(withDuration: 0.25), .removeFromParent()]))
        if enemies.isEmpty {
            level += 1
            hp = SnowballRules.hpAfterClearing(hp)
            showBanner(String(localized: "snowball.level \(level)"))
            spawnLevel()
        }
    }

    private func endGame() {
        guard !gameEnded else { return }
        gameEnded = true
        Haptics.notify(.error)
        AudioManager.shared.play("sfx_gameover")
        onGameOver?(defeated)
    }

    // MARK: - Touch: left half steers from where it lands, right half aims,
    // and a tap that never steers throws — so one hand can still shoot.

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            claim(touch, at: touch.location(in: self))
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let location = touch.location(in: self)
            if touch === moveTouch, var current = steering {
                moveDirection = current.update(touchX: location.x)
                steering = current
            } else if touch === aimTouch {
                aimPoint = location
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { release(touch, throwing: true) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { release(touch, throwing: false) }
    }

}

private extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat {
        ((x - other.x) * (x - other.x) + (y - other.y) * (y - other.y)).squareRoot()
    }
}
