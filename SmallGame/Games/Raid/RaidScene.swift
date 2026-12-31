import SpriteKit

/// "Toy Dogfight" — a tin toy plane takes on an air force of toys over the
/// rice paddies, after Raiden III. Drag anywhere to fly: the plane copies the
/// finger's movement and never jumps under it, and its gun fires on its own.
/// Power-ups cycle red / blue / green — catch your gun's color to power up,
/// another to switch guns. Every minute ends with a blimp boss, and the loop
/// after it comes harder. Score is points, up to double for quick kills.
final class RaidScene: MiniGameScene {
    private enum T {
        static let planeSize = CGSize(width: 64, height: 64)
        /// Where shots leave the plane, above its center. Fixed rather than
        /// half the sprite, so drawing the plane bigger fires no sooner.
        static let noseOffset: CGFloat = 24
        /// The plane's real hitbox, drawn as the dot at its center. Dodging
        /// on glass needs a target far smaller than the sprite.
        static let hitbox: CGFloat = 4
        static let bulletHit: CGFloat = 4
        /// Ramming counts only this deep into a toy's body, not at its outline.
        static let ramDepth: CGFloat = 0.6
        static let pickUp: CGFloat = 30
        /// Keeps the plane under the HUD and above the home indicator.
        static let topMargin: CGFloat = 130
        static let bottomMargin: CGFloat = 50
        static let sideMargin: CGFloat = 20
        static let spawnY: CGFloat = 140
        static let scrollSpeed: CGFloat = 40
        static let bombButton = CGPoint(x: 54, y: 80)
        /// Past the drawn ring, so a thumb that lands on its edge still bombs.
        static let bombReach: CGFloat = 42
        /// Power-ups and bombs drift down slowly, bouncing off the sides —
        /// time to wait for the color you want. Coins just fall.
        static let itemDrift = CGVector(dx: 40, dy: -45)
        static let coinFall: CGFloat = 120
    }

    /// Everything that shakes; the HUD and bomb button stay put.
    private let world = SKNode()
    private let plane = SKSpriteNode(texture: RaidStyle.plane, size: T.planeSize)
    private let bombButton = RaidBombButton()
    private lazy var backdrop = RaidBackdrop(size: size)
    private lazy var hud = RaidHUD(size: size)
    private lazy var army = makeArmy()
    private lazy var guns = makeGuns()

    private var loadout = RaidRules.Loadout()
    private var items: [RaidItemNode] = []
    private var lives = RaidRules.lives
    private var bombs = RaidRules.startBombs
    private var score = 0
    private var kitesDowned = 0

    private var elapsed: TimeInterval = 0
    private var lastUpdate: TimeInterval = 0
    private var immuneUntil: TimeInterval = 0
    private var bombUntil: TimeInterval = 0
    /// Set while the wreck is on screen: when the next plane flies in.
    private var respawnAt: TimeInterval?
    private var gameEnded = false
    // Deferred to the first live frame so it doesn't fade away while the
    // instructions overlay is holding the scene.
    private var hintShown = false
    private var dragTouch: UITouch?

    override func didMove(to view: SKView) {
        // A second finger can bomb while the first one flies.
        view.isMultipleTouchEnabled = true
        backgroundColor = UIColor(red: 0.55, green: 0.7, blue: 0.4, alpha: 1)
        setUp()
    }

    override func restart() {
        world.removeAllChildren()
        removeAllChildren()
        army = makeArmy()
        guns = makeGuns()
        loadout = RaidRules.Loadout()
        items = []
        lives = RaidRules.lives
        bombs = RaidRules.startBombs
        score = 0
        kitesDowned = 0
        elapsed = 0
        lastUpdate = 0
        immuneUntil = 0
        bombUntil = 0
        respawnAt = nil
        gameEnded = false
        hintShown = true // returning player, no need to re-show
        dragTouch = nil
        isPaused = false
        setUp()
    }

    private func makeArmy() -> RaidArmy {
        let army = RaidArmy(size: size, seed: UInt64.random(in: 1...UInt64.max))
        army.onBossWarning = { [weak self] in self?.warnOfBoss() }
        return army
    }

    private func makeGuns() -> RaidGuns {
        let guns = RaidGuns(size: size)
        guns.onHit = { [weak self] toy, damage in self?.hurt(toy, by: damage) }
        return guns
    }

    private func setUp() {
        world.removeAllActions() // a shake left over from the last run
        world.position = .zero
        addChild(world)
        world.addChild(backdrop)
        world.addChild(army)
        world.addChild(guns)
        plane.position = CGPoint(x: size.width / 2, y: T.spawnY)
        plane.removeAllActions()
        plane.alpha = 1
        plane.isHidden = false
        plane.zPosition = 5
        if plane.children.isEmpty {
            plane.addChild(RaidStyle.hitboxDot())
            plane.addChild(RaidStyle.groundShadow(RaidStyle.plane, side: T.planeSize.width, height: 1.2))
        }
        world.addChild(plane)
        bombButton.position = T.bombButton
        addChild(bombButton)
        addChild(hud)
        updateHUD()
    }

    override func update(_ currentTime: TimeInterval) {
        guard !gameEnded else { return }
        if isHeld {
            lastUpdate = currentTime
            return
        }
        if !hintShown {
            hintShown = true
            addChild(RaidStyle.banner(String(localized: "hint.raid"),
                                      at: CGPoint(x: size.width / 2, y: size.height * 0.42), duration: 3))
        }
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 1.0 / 30.0)
        lastUpdate = currentTime
        guard dt > 0 else { return }
        elapsed += dt

        backdrop.scroll(by: T.scrollSpeed * dt)
        army.update(dt: dt, now: elapsed, aim: plane.position)
        if elapsed < bombUntil {
            army.clearBullets()
        }
        respawnIfDue()
        let targets = army.targets
        let nose = CGPoint(x: plane.position.x, y: plane.position.y + T.noseOffset)
        guns.update(dt: dt, now: elapsed, nose: respawnAt == nil ? nose : nil, loadout: loadout, targets: targets)
        moveItems(dt: dt)
        checkHits(by: targets)
        plane.alpha = elapsed < immuneUntil && Int(elapsed * 12) % 2 == 0 ? 0.35 : 1
        updateHUD()
    }

    // MARK: - Kills and loot

    private func hurt(_ toy: RaidToyNode, by damage: Double) {
        guard toy.hp > 0 else { return }
        toy.hp -= damage
        guard toy.hp <= 0 else {
            if toy.action(forKey: "hit") == nil {
                toy.run(.sequence([.colorize(with: .white, colorBlendFactor: 0.7, duration: 0.03),
                                   .colorize(withColorBlendFactor: 0, duration: 0.1)]), withKey: "hit")
            }
            return
        }
        let isBoss = toy.kind == .blimp
        let multiplier = isBoss ? 1 : RaidRules.flashMultiplier(onScreenFor: elapsed - (toy.seenAt ?? elapsed))
        score += RaidRules.points(toy.kind.score, multiplier: multiplier)
        if multiplier >= 1.5 {
            world.addChild(RaidStyle.floatingText(String(format: "×%.1f", multiplier), at: toy.position))
        }
        RaidStyle.wreck(of: toy.kind, at: toy.position, scale: isBoss ? 4 : toy.size.width / 50).forEach(world.addChild)
        AudioManager.shared.play(toy.kind == .kite || isBoss ? "sfx_boom" : "sfx_land")
        toy.removeAction(forKey: "hit")
        toy.run(.sequence([.group([.scale(by: 1.3, duration: 0.2), .fadeOut(withDuration: 0.2)]), .removeFromParent()]))
        if let squad = toy.squad {
            squad.remaining -= 1
            if squad.isWiped {
                drop(.coin, at: toy.position)
            }
        }
        switch toy.kind {
        case .kite:
            kitesDowned += 1
            drop(RaidRules.kiteDrop(kitesDowned: kitesDowned), at: toy.position)
        case .balloon:
            drop(.power, at: toy.position)
        case .blimp:
            bossDown(at: toy.position)
        case .copter, .crane:
            break
        }
    }

    private func bossDown(at position: CGPoint) {
        drop(.power, at: CGPoint(x: position.x - 30, y: position.y))
        drop(.bomb, at: CGPoint(x: position.x + 30, y: position.y))
        army.bossDefeated()
        for boom in RaidStyle.booms(in: CGRect(x: position.x - 90, y: position.y - 40, width: 180, height: 80),
                                    count: 6, gap: 0.12) {
            world.addChild(boom)
        }
        shake()
        Haptics.notify(.success)
        addChild(RaidStyle.banner(String(localized: "raid.round \(army.loop)"),
                                  at: CGPoint(x: size.width / 2, y: size.height * 0.55), duration: 2))
    }

    private func drop(_ item: RaidRules.Item, at position: CGPoint) {
        let node = RaidStyle.makeItem(item, at: position)
        node.velocity = item == .coin
            ? CGVector(dx: 0, dy: -T.coinFall)
            : CGVector(dx: Bool.random() ? T.itemDrift.dx : -T.itemDrift.dx, dy: T.itemDrift.dy)
        world.addChild(node)
        items.append(node)
    }

    private func moveItems(dt: TimeInterval) {
        for item in items {
            item.drift(dt: dt, width: size.width, margin: T.sideMargin)
            if respawnAt == nil, item.position.distance(to: plane.position) < T.pickUp {
                item.removeFromParent()
                collect(item)
            } else if item.position.y < -30 {
                item.removeFromParent()
            }
        }
        items.removeAll { $0.parent == nil }
    }

    private func collect(_ item: RaidItemNode) {
        Haptics.impact(.light)
        switch item.item {
        case .power:
            AudioManager.shared.play("sfx_spring")
            if loadout.collect(item.gun) == .fullPower {
                score += RaidRules.fullPowerScore
                world.addChild(RaidStyle.floatingText("+\(RaidRules.fullPowerScore)", at: item.position))
            } else {
                world.addChild(RaidStyle.gunText(loadout, above: plane.position))
            }
        case .bomb:
            AudioManager.shared.play("sfx_spring")
            bombs = min(RaidRules.maxBombs, bombs + 1)
        case .coin:
            AudioManager.shared.play("sfx_catch")
            score += RaidRules.coinScore
            world.addChild(RaidStyle.floatingText("+\(RaidRules.coinScore)", at: item.position))
        }
    }

    // MARK: - Bombs, hits, lives

    private func dropBomb() {
        guard bombs > 0, respawnAt == nil, elapsed >= bombUntil else {
            Haptics.notify(.warning)
            return
        }
        bombs -= 1
        bombUntil = elapsed + RaidRules.bombDuration
        immuneUntil = max(immuneUntil, bombUntil)
        army.clearBullets()
        for toy in army.targets {
            hurt(toy, by: RaidRules.bombDamage)
        }
        addChild(RaidStyle.flash(size: size))
        let field = CGRect(x: size.width * 0.15, y: size.height * 0.3,
                           width: size.width * 0.7, height: size.height * 0.55)
        for boom in RaidStyle.booms(in: field, count: 8, gap: 0.07) {
            world.addChild(boom)
        }
        shake()
        Haptics.impact(.heavy)
        AudioManager.shared.play("sfx_boom")
        updateHUD()
    }

    private func checkHits(by targets: [RaidToyNode]) {
        guard respawnAt == nil, elapsed >= immuneUntil else { return }
        let shot = army.bullets.contains { $0.position.distance(to: plane.position) < T.hitbox + T.bulletHit }
        let rammed = targets.contains { $0.hp > 0 && $0.touches(plane.position, pad: T.hitbox, depth: T.ramDepth) }
        guard shot || rammed else { return }
        if isSecretOn {
            shrugOff()
        } else {
            shotDown()
        }
    }

    private func shotDown() {
        lives -= 1
        loadout.loseLevel()
        RaidStyle.wreck(of: .blimp, at: plane.position, scale: 2.5).forEach(world.addChild)
        plane.isHidden = true
        guns.ceaseFire()
        army.clearBullets()
        shake()
        Haptics.impact(.heavy)
        AudioManager.shared.play("sfx_hurt")
        AudioManager.shared.play("sfx_boom")
        if lives <= 0 {
            endGame()
        } else {
            respawnAt = elapsed + RaidRules.respawnDelay
        }
    }

    private func respawnIfDue() {
        guard let respawnAt, elapsed >= respawnAt else { return }
        self.respawnAt = nil
        plane.position = CGPoint(x: size.width / 2, y: T.spawnY)
        plane.isHidden = false
        immuneUntil = elapsed + RaidRules.respawnGrace
    }

    private func warnOfBoss() {
        Haptics.notify(.warning)
        addChild(RaidStyle.banner(String(localized: "raid.warning"),
                                  at: CGPoint(x: size.width / 2, y: size.height * 0.55),
                                  duration: RaidRules.bossWarning - 0.5,
                                  fill: UIColor(red: 0.8, green: 0.2, blue: 0.24, alpha: 1)))
    }

    private func updateHUD() {
        hud.show(score: score, lives: lives, gun: loadout.gun, power: loadout.power,
                 boss: army.boss.map { $0.hp / $0.maxHP })
        bombButton.show(bombs: bombs)
    }

    private func endGame() {
        guard !gameEnded else { return }
        gameEnded = true
        dragTouch = nil
        Haptics.notify(.error)
        AudioManager.shared.play("sfx_gameover")
        onGameOver?(score)
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !gameEnded else { return }
        for touch in touches {
            let point = touch.location(in: self)
            if point.distance(to: T.bombButton) < T.bombReach {
                dropBomb()
            } else if dragTouch == nil, !isUnderPauseButton(point) {
                dragTouch = touch
            }
        }
    }

    /// Relative drag: the plane moves by however far the finger moved, so the
    /// finger can sit anywhere — usually below the plane, out of its way.
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let dragTouch, touches.contains(dragTouch), respawnAt == nil, !gameEnded else { return }
        let now = dragTouch.location(in: self)
        let before = dragTouch.previousLocation(in: self)
        plane.position.x = min(max(plane.position.x + now.x - before.x, T.sideMargin), size.width - T.sideMargin)
        plane.position.y = min(max(plane.position.y + now.y - before.y, T.bottomMargin), size.height - T.topMargin)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let dragTouch, touches.contains(dragTouch) else { return }
        self.dragTouch = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }
}

private extension RaidScene {
    func shrugOff() {
        immuneUntil = elapsed + RaidRules.shrugGrace
        world.addChild(BitBurst.make(at: plane.position, colors: [.white, .yellow], count: 8, size: 7, reach: 40))
        Haptics.impact(.rigid)
        AudioManager.shared.play("sfx_clang")
    }

    func shake() {
        let jolts = (0..<6).map { index in
            SKAction.move(to: CGPoint(x: index % 2 == 0 ? 6 : -6, y: CGFloat.random(in: -4...4)), duration: 0.03)
        }
        world.run(.sequence(jolts + [.move(to: .zero, duration: 0.03)]), withKey: "shake")
    }
}

private extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat {
        ((x - other.x) * (x - other.x) + (y - other.y) * (y - other.y)).squareRoot()
    }
}
