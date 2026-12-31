import SpriteKit

/// "Fruit Fusion" — Suika Game at a Taiwanese fruit stall. Hold anywhere and
/// the fruit at the top follows your finger across; let go to drop it into
/// the box. Two of a kind that touch fuse into the next fruit up, longan to
/// watermelon, and two watermelons vanish. The fusions are the score; the
/// run ends when the pile stays over the line at the top for two seconds.
final class FruitScene: MiniGameScene {
    private enum T {
        /// The box is the screen less this on each side.
        static let sideMargin: CGFloat = 16
        /// The box floor, clear of the home indicator.
        static let floorY: CGFloat = 40
        /// The HUD's top edge, down from the top of the screen: under the
        /// Dynamic Island, level with the pause button.
        static let hudTop: CGFloat = 66
        static let hudHeight: CGFloat = 56
        /// Air under the HUD, above the biggest fruit that can hang there.
        static let hangGap: CGFloat = 10
        /// Air between that fruit and the line.
        static let lineGap: CGFloat = 14
        /// Physics walls run this far past the drawn box: thick enough that a
        /// fast fruit can't tunnel through, tall enough that none leaves the box.
        static let wallThickness: CGFloat = 60
        static let cooldown: TimeInterval = 0.4
        // Physics starting values: the stacking feel needs a device to tune.
        static let gravity = CGVector(dx: 0, dy: -9.8)
        static let friction: CGFloat = 0.4
        static let linearDamping: CGFloat = 0.1
        static let angularDamping: CGFloat = 0.3
        /// A pair from the contact sweep must really touch: centers no further
        /// apart than their radii plus this.
        static let touchSlop: CGFloat = 1.5
        static let demoInterval: TimeInterval = 0.8
    }

    private enum Category {
        static let fruit: UInt32 = 1
        static let wall: UInt32 = 2
    }

    private lazy var box: CGRect = {
        let width = size.width - 2 * T.sideMargin
        let biggest = FruitRules.radius(tier: FruitRules.dealtTiers.upperBound, boxWidth: width)
        let line = hangY - biggest - T.lineGap
        return CGRect(x: T.sideMargin, y: T.floorY, width: width, height: line - T.floorY)
    }()
    /// Where a fruit waits to drop: centered under the HUD, room for the biggest dealt.
    private lazy var hangY: CGFloat = {
        let width = size.width - 2 * T.sideMargin
        let biggest = FruitRules.radius(tier: FruitRules.dealtTiers.upperBound, boxWidth: width)
        return size.height - T.hudTop - T.hudHeight - T.hangGap - biggest
    }()
    private var across: ClosedRange<CGFloat> { box.minX...box.maxX }

    private lazy var crate = FruitBox(box: box)
    private lazy var hud = FruitHUD(top: size.height - T.hudTop)
    /// The drop line straight down from the held fruit, while a finger aims.
    private let guide = SKSpriteNode(color: Chrome.ink.withAlphaComponent(0.3), size: CGSize(width: 3, height: 0))

    private var fruits: [FruitNode] = []
    private var held: FruitNode?
    private var dealer = FruitScene.newDealer()
    private var watch = FruitRules.LineWatch()
    private var score = 0
    private var elapsed: TimeInterval = 0
    private var lastUpdate: TimeInterval = 0
    /// The next fruit hangs once the drop cooldown is over.
    private var readyAt: TimeInterval = 0
    /// The finger's last x: the next fruit hangs there too.
    private var aimX: CGFloat = 0
    private var aimTouch: UITouch?
    /// Same-tier pairs reported by didBegin since the last simulation step.
    private var touching: [(FruitNode, FruitNode)] = []
    private var gameEnded = false
    override var isSecretOn: Bool { didSet { fruits.forEach { $0.physicsBody?.restitution = bounce } } }
    private var bounce: CGFloat { FruitRules.bounce(jelly: isSecretOn) }

    // Debug/automation hook: `simctl launch ... -fruit.demo YES` drops a fruit
    // at a random spot every 0.8 s — the simulator has no finger, and an
    // empty box makes a poor screenshot.
    private let isDemo = UserDefaults.standard.bool(forKey: "fruit.demo")
    private var nextDemoDrop: TimeInterval = 0

    // `-fruit.level 250` deals as if that many drops in: all five dealt
    // kinds, without dropping 250 fruit first.
    private static func newDealer() -> FruitRules.Dealer {
        FruitRules.Dealer(seed: UInt64.random(in: 1...UInt64.max),
                          level: max(1, UserDefaults.standard.integer(forKey: "fruit.level")))
    }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.42, green: 0.28, blue: 0.16, alpha: 1)
        physicsWorld.gravity = T.gravity
        physicsWorld.contactDelegate = self
        setUp()
    }

    override func restart() {
        removeAction(forKey: "end")
        removeAllChildren()
        fruits = []
        held = nil
        dealer = FruitScene.newDealer()
        watch = FruitRules.LineWatch()
        score = 0
        elapsed = 0
        lastUpdate = 0
        readyAt = 0
        aimTouch = nil
        touching = []
        gameEnded = false
        nextDemoDrop = 0
        isPaused = false
        setUp()
    }

    private func setUp() {
        addBackdrop("bg_fruit.jpg")
        crate.showWarning(false, lit: false)
        addChild(crate)
        addChild(makeWalls())
        guide.anchorPoint = CGPoint(x: 0.5, y: 0)
        guide.zPosition = 2
        guide.isHidden = true
        addChild(guide)
        addChild(hud)
        aimX = box.midX
        hud.show(score: score, next: dealer.next)
    }

    /// Floor and walls as one static body hugging the box from outside. The
    /// walls rise far above the screen, so a fruit flung up by a fusion
    /// still comes down inside.
    private func makeWalls() -> SKNode {
        let thick = T.wallThickness
        let tall = size.height * 2
        let bodies = [
            SKPhysicsBody(rectangleOf: CGSize(width: box.width + 2 * thick, height: thick),
                          center: CGPoint(x: box.midX, y: box.minY - thick / 2)),
            SKPhysicsBody(rectangleOf: CGSize(width: thick, height: tall),
                          center: CGPoint(x: box.minX - thick / 2, y: box.minY + tall / 2)),
            SKPhysicsBody(rectangleOf: CGSize(width: thick, height: tall),
                          center: CGPoint(x: box.maxX + thick / 2, y: box.minY + tall / 2))
        ]
        let walls = SKNode()
        let body = SKPhysicsBody(bodies: bodies)
        body.isDynamic = false
        body.friction = T.friction
        body.restitution = FruitRules.bounce(jelly: false)
        body.categoryBitMask = Category.wall
        walls.physicsBody = body
        return walls
    }

    override func update(_ currentTime: TimeInterval) {
        // Holding must freeze the pile too, not just the clock: the physics
        // world steps on its own.
        physicsWorld.speed = isHeld || gameEnded ? 0 : 1
        guard !gameEnded else { return }
        if isHeld {
            lastUpdate = currentTime
            return
        }
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 1.0 / 30.0)
        lastUpdate = currentTime
        guard dt > 0 else { return }
        elapsed += dt

        if held == nil, elapsed >= readyAt {
            hangNext()
        }
        if isDemo, held != nil, elapsed >= nextDemoDrop {
            nextDemoDrop = elapsed + T.demoInterval
            aim(at: CGFloat.random(in: across))
            drop()
        }
        watchLine(dt: dt)
    }

    // MARK: - Dropping

    private func hangNext() {
        let tier = dealer.deal()
        let fruit = FruitNode(tier: tier, radius: radius(tier))
        fruit.position = CGPoint(x: FruitRules.dropX(aimX, radius: fruit.radius, box: across), y: hangY)
        addChild(fruit)
        fruit.pop(from: 0.3)
        held = fruit
        hud.show(score: score, next: dealer.next)
        refreshGuide()
    }

    private func drop() {
        guard let fruit = held else { return }
        held = nil
        fruit.physicsBody = makeBody(radius: fruit.radius)
        fruit.droppedAt = elapsed
        fruit.isFalling = true
        fruits.append(fruit)
        readyAt = elapsed + T.cooldown
        refreshGuide()
    }

    private func aim(at x: CGFloat) {
        aimX = x
        if let held {
            held.position.x = FruitRules.dropX(x, radius: held.radius, box: across)
        }
        refreshGuide()
    }

    private func refreshGuide() {
        guide.isHidden = aimTouch == nil || held == nil
        guard let held else { return }
        guide.position = CGPoint(x: held.position.x, y: box.minY)
        guide.size.height = max(0, held.position.y - held.radius - box.minY)
    }

    private func radius(_ tier: Int) -> CGFloat {
        FruitRules.radius(tier: tier, boxWidth: box.width)
    }

    /// Same density for every fruit, so mass follows area: a watermelon
    /// shoulders small fruit aside, not the other way round.
    private func makeBody(radius: CGFloat) -> SKPhysicsBody {
        let body = SKPhysicsBody(circleOfRadius: radius)
        body.restitution = bounce
        body.friction = T.friction
        body.linearDamping = T.linearDamping
        body.angularDamping = T.angularDamping
        body.usesPreciseCollisionDetection = true
        body.categoryBitMask = Category.fruit
        body.collisionBitMask = Category.fruit | Category.wall
        body.contactTestBitMask = Category.fruit | Category.wall
        return body
    }

    // MARK: - Fusing

    /// Runs after every physics step: fuses what didBegin reported, then
    /// sweeps every fruit's current contacts as a safety net — a fruit that
    /// fuses right on top of its twin may never get a didBegin of its own,
    /// and a fruit passed over this frame is still touching the next.
    override func didSimulatePhysics() {
        guard !gameEnded, !isHeld else { return }
        var candidates = touching
        touching.removeAll()
        for fruit in fruits {
            for body in fruit.physicsBody?.allContactedBodies() ?? [] {
                if let other = body.node as? FruitNode, other.tier == fruit.tier, areTouching(fruit, other) {
                    candidates.append((fruit, other))
                }
            }
        }
        for (first, second) in FruitRules.fusions(candidates, tier: \.tier)
        where first.parent != nil && second.parent != nil {
            fuse(first, second)
        }
    }

    private func areTouching(_ first: FruitNode, _ second: FruitNode) -> Bool {
        hypot(first.position.x - second.position.x, first.position.y - second.position.y)
            <= first.radius + second.radius + T.touchSlop
    }

    private func fuse(_ first: FruitNode, _ second: FruitNode) {
        let tier = first.tier
        let middle = CGPoint(x: (first.position.x + second.position.x) / 2,
                             y: (first.position.y + second.position.y) / 2)
        let velocities = [first, second].map { $0.physicsBody?.velocity ?? .zero }
        first.removeFromParent()
        second.removeFromParent()
        fruits.removeAll { $0 === first || $0 === second }
        score += FruitRules.score(fusing: tier)
        hud.show(score: score, next: dealer.next)
        addChild(FruitStyle.splash(at: middle, tier: tier, radius: first.radius))

        guard let next = FruitRules.fused(tier) else {
            // Two watermelons: the rarest thing in the box gets the fanfare.
            Haptics.notify(.success)
            AudioManager.shared.play("sfx_frenzy")
            return
        }
        let fruit = FruitNode(tier: next, radius: radius(next))
        // Kept inside the walls and off the floor: a big fruit born half in
        // a wall gets shoved out hard enough to scatter the pile.
        fruit.position = CGPoint(x: FruitRules.dropX(middle.x, radius: fruit.radius, box: across),
                                 y: max(middle.y, box.minY + fruit.radius))
        fruit.physicsBody = makeBody(radius: fruit.radius)
        fruit.physicsBody?.velocity = CGVector(dx: (velocities[0].dx + velocities[1].dx) / 2,
                                               dy: (velocities[0].dy + velocities[1].dy) / 2)
        addChild(fruit)
        fruits.append(fruit)
        fruit.pop(from: first.radius / fruit.radius)
        if next >= 7 {
            addChild(FruitStyle.cheer(at: fruit.position, radius: fruit.radius, points: FruitRules.score(fusing: tier)))
        }
        Haptics.impact(next >= 7 ? .medium : .light)
        AudioManager.shared.play("sfx_merge")
    }

    // MARK: - The line

    private func watchLine(dt: TimeInterval) {
        let isOver = fruits.contains { fruit in
            FruitRules.isOverLine(top: fruit.position.y + fruit.radius, line: box.maxY,
                                  sinceDrop: fruit.droppedAt.map { elapsed - $0 })
        }
        watch.update(dt: dt, isOver: isOver)
        crate.showWarning(watch.isWarning, lit: Int(elapsed * 6) % 2 == 0)
        if watch.hasOverflowed {
            endGame()
        }
    }

    private func endGame() {
        guard !gameEnded else { return }
        gameEnded = true
        aimTouch = nil
        refreshGuide()
        crate.showWarning(true, lit: true)
        physicsWorld.speed = 0
        for fruit in fruits {
            fruit.showOverflow(FruitRules.isOverLine(top: fruit.position.y + fruit.radius, line: box.maxY,
                                                     sinceDrop: nil))
        }
        Haptics.notify(.error)
        AudioManager.shared.play("sfx_gameover")
        // A beat to see what spilled before the results card covers it.
        run(.sequence([.wait(forDuration: 0.7), .run { [weak self] in
            guard let self else { return }
            onGameOver?(score)
        }]), withKey: "end")
    }

    // MARK: - Input

    /// Absolute aim: the fruit hangs at the top and the finger works lower
    /// down, so it can sit right under the fruit without hiding it.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, !gameEnded, aimTouch == nil, let touch = touches.first else { return }
        let point = touch.location(in: self)
        guard !isUnderPauseButton(point) else { return }
        aimTouch = touch
        aim(at: point.x)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let aimTouch, touches.contains(aimTouch), !isHeld, !gameEnded else { return }
        aim(at: aimTouch.location(in: self).x)
    }

    /// Letting go drops the fruit; during the cooldown there is none to drop,
    /// and the next one hangs where the finger left off.
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let aimTouch, touches.contains(aimTouch) else { return }
        self.aimTouch = nil
        if !isHeld, !gameEnded {
            drop()
        }
        refreshGuide()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let aimTouch, touches.contains(aimTouch) else { return }
        self.aimTouch = nil
        refreshGuide()
    }
}

extension FruitScene: @preconcurrency SKPhysicsContactDelegate {
    /// A dropped fruit's first touch thuds; touching pairs wait for
    /// didSimulatePhysics, which decides what fuses.
    func didBegin(_ contact: SKPhysicsContact) {
        let first = contact.bodyA.node as? FruitNode
        let second = contact.bodyB.node as? FruitNode
        for fruit in [first, second] where fruit?.isFalling == true {
            fruit?.isFalling = false
            AudioManager.shared.play("sfx_land")
        }
        if let first, let second, first.tier == second.tier {
            touching.append((first, second))
        }
    }
}
