import SpriteKit
import UIKit

final class RooftopScene: MiniGameScene {
    private enum T {
        static let swipeThreshold: CGFloat = 18
        static let roofLine: CGFloat = 0.52
        static let endDelay = 1.5
        static let followRate = 4.0
        static let zoomRate = 1.5
        static let zoomOutRate = 6.0
        static let markFrom = 20
    }

    private var best: Int
    private let isDemo = UserDefaults.standard.bool(forKey: "rooftop.demo")
    private static var startLevel: Int { max(1, UserDefaults.standard.integer(forKey: "rooftop.level")) }
    private let calm = UIAccessibility.isReduceMotionEnabled

    private var session = RooftopRules.Session(seed: UInt64.random(in: 1...UInt64.max), level: RooftopScene.startLevel)
    private var bot = RooftopBot()
    private let world = SKNode()
    private let runnerNode = RooftopRunnerNode()
    private lazy var hud = RooftopHUD(size: size)
    private lazy var kite = RooftopKite(calm: calm)
    private lazy var far = RooftopSkyline(width: size.width, depth: 0.12,
                                          color: UIColor(red: 0.62, green: 0.71, blue: 0.8, alpha: 1), seed: 11)
    private lazy var near = RooftopSkyline(width: size.width, depth: 0.3,
                                           color: UIColor(red: 0.48, green: 0.57, blue: 0.68, alpha: 1), seed: 29)
    private var buildingNodes: [Double: RooftopBuildingNode] = [:]
    private var marker: SKSpriteNode?
    private var passedBest = false
    private weak var banner: SKNode?
    private var flushedCoops: Set<Double> = []

    private var cameraY = 0.0
    private var zoom = 1.0
    private var lastUpdate: TimeInterval = 0
    private var clock = 0.0
    private var endedAt: Double?
    private var gameEnded = false
    private var hintShown = false
    private var swipe: (touch: UITouch, reader: SwipeReader)?

    init(size: CGSize, best: Int) {
        self.best = best
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var pointsPerMeter: Double {
        RooftopRules.pointsPerMeter(screenWidth: Double(size.width), zoom: zoom)
    }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.55, green: 0.72, blue: 0.9, alpha: 1)
        setUp()
    }

    override func restart() {
        removeAllChildren()
        removeAllActions()
        world.removeAllChildren()
        buildingNodes.removeAll()
        session = RooftopRules.Session(seed: UInt64.random(in: 1...UInt64.max), level: Self.startLevel)
        bot = RooftopBot()
        best = ScoreStore().highScore(for: .rooftop)
        far = RooftopSkyline(width: size.width, depth: 0.12, color: far.color, seed: 11)
        near = RooftopSkyline(width: size.width, depth: 0.3, color: near.color, seed: 29)
        kite = RooftopKite(calm: calm)
        marker = nil
        flushedCoops = []
        lastUpdate = 0
        endedAt = nil
        gameEnded = false
        hintShown = true
        swipe = nil
        setUp()
    }

    private func setUp() {
        addBackdrop("bg_rooftop.jpg")
        far.zPosition = -8
        near.zPosition = -6
        addChild(far)
        addChild(near)
        kite.position = CGPoint(x: size.width * 0.8, y: size.height * 0.79)
        addChild(kite)
        world.zPosition = 0
        addChild(world)
        runnerNode.removeFromParent()
        world.addChild(runnerNode)
        addChild(hud)
        passedBest = best <= T.markFrom || session.meters > best
        cameraY = session.runner.y
        zoom = RooftopRules.zoom(speed: session.runner.vx)
        render()
    }

    override func update(_ currentTime: TimeInterval) {
        guard !gameEnded else { return }
        if isHeld {
            lastUpdate = currentTime
            return
        }
        if !hintShown {
            hintShown = true
            show(String(localized: "hint.rooftop"), duration: 3)
        }
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 1.0 / 30.0)
        lastUpdate = currentTime
        guard dt > 0 else { return }
        clock += dt
        if let endedAt {
            session.advanceFall(by: dt)
            render(dt: dt)
            if clock - endedAt >= T.endDelay {
                gameEnded = true
                onGameOver?(session.meters)
            }
            return
        }
        if isDemo {
            bot.drive(&session, dt: dt)
        }
        session.hasSpringLegs = isSecretOn
        let events = session.advance(by: dt)
        react(to: events)
        render(dt: dt)
    }

    // MARK: - Events

    private func react(to events: [RooftopRules.Event]) {
        for event in events {
            switch event {
            case .jumped:
                AudioManager.shared.play("sfx_jump", volume: 0.7)
            case .kicked:
                AudioManager.shared.play("sfx_kick")
                Haptics.impact(.light)
            case .bounced:
                AudioManager.shared.play("sfx_spring")
                Haptics.impact(.medium)
            case .slid:
                AudioManager.shared.play("sfx_slide", volume: 0.8)
            case .landed:
                landed()
            case let .stumbled(id):
                stumbled(id)
            case .bumped:
                AudioManager.shared.play("sfx_hurt")
                Haptics.impact(.heavy)
                shake()
            case .clung:
                AudioManager.shared.play("sfx_land", volume: 0.6)
            case .fell:
                fell()
            }
        }
        checkBest()
        flushPigeons()
    }

    private func landed() {
        AudioManager.shared.play("sfx_land", volume: 0.5)
        let runner = session.runner
        for side in [-1.0, 1.0] {
            let puff = SKSpriteNode(texture: RooftopStyle.puff, size: CGSize(width: 0.4, height: 0.3))
            puff.position = CGPoint(x: runner.x + side * 0.3, y: runner.y + 0.1)
            puff.zPosition = 11
            world.addChild(puff)
            puff.run(.sequence([.group([.moveBy(x: side * 0.5, y: 0.15, duration: 0.3),
                                        .scale(to: 1.8, duration: 0.3), .fadeOut(withDuration: 0.3)]),
                                .removeFromParent()]))
        }
    }

    private func stumbled(_ id: Int) {
        AudioManager.shared.play("sfx_clang")
        Haptics.impact(.heavy)
        shake()
        for node in buildingNodes.values {
            node.knock(id, forward: session.runner.vx)
        }
    }

    private func fell() {
        endedAt = clock
        swipe = nil
        AudioManager.shared.play("sfx_fall")
        Haptics.notify(.error)
        kite.flyAway()
        show(String(localized: "rooftop.fell"), duration: T.endDelay)
    }

    private func checkBest() {
        guard !passedBest, !hasBentRules, session.meters > best else { return }
        passedBest = true
        AudioManager.shared.play("sfx_right")
        Haptics.notify(.success)
        marker?.run(.sequence([.scale(to: 1.25, duration: 0.12), .scale(to: 1, duration: 0.2)]))
        show(String(localized: "rooftop.record"), duration: 1.4, accent: true)
    }

    private func show(_ text: String, duration: TimeInterval, accent: Bool = false) {
        banner?.removeFromParent()
        let next = RooftopStyle.banner(text, at: CGPoint(x: size.width / 2, y: size.height * 0.7),
                                       duration: duration, accent: accent)
        addChild(next)
        banner = next
    }

    private func flushPigeons() {
        let runner = session.runner
        for node in buildingNodes.values {
            for coop in node.building.coops where !flushedCoops.contains(coop) && abs(coop - runner.x) < 3 {
                flushedCoops.insert(coop)
                AudioManager.shared.play("sfx_flutter", volume: 0.7)
                for index in 0..<4 {
                    let bird = SKSpriteNode(texture: RooftopStyle.pigeon, size: CGSize(width: 0.6, height: 0.6))
                    bird.position = CGPoint(x: coop + Double(index) * 0.3 - 0.4, y: node.building.startHeight + 1.6)
                    bird.zPosition = 12
                    world.addChild(bird)
                    let flap = SKAction.repeat(.sequence([.scaleY(to: 0.6, duration: 0.08),
                                                          .scaleY(to: 1, duration: 0.08)]), count: 8)
                    let flight = SKAction.moveBy(x: 4 + Double(index), y: 4 + Double(index) * 0.8, duration: 1.3)
                    bird.run(.sequence([.group([flap, flight, .sequence([.wait(forDuration: 0.8),
                                                                         .fadeOut(withDuration: 0.5)])]),
                                        .removeFromParent()]))
                }
            }
        }
    }

    private func shake() {
        guard !calm else { return }
        let jolts = (0..<5).map { index in
            SKAction.moveBy(x: 0, y: index % 2 == 0 ? 4 : -4, duration: 0.03)
        }
        hud.run(.sequence(jolts + [.move(to: .zero, duration: 0.03)]), withKey: "shake")
    }

    // MARK: - Drawing

    private func render(dt: Double = 0) {
        let runner = session.runner
        if runner.isGrounded || runner.y > cameraY + 4 {
            let target = runner.y
            cameraY += (target - cameraY) * (dt == 0 ? 1 : min(1, dt * T.followRate))
        }
        let wanted = RooftopRules.zoom(speed: runner.vx)
        let rate = wanted < zoom ? T.zoomOutRate : T.zoomRate
        zoom += (wanted - zoom) * (dt == 0 ? 1 : min(1, dt * rate))
        let scale = pointsPerMeter
        world.setScale(CGFloat(scale))
        world.position = CGPoint(x: Double(size.width) * RooftopRules.runnerAt - runner.x * scale,
                                 y: Double(size.height * T.roofLine) - cameraY * scale)
        syncBuildings(scale: scale)
        runnerNode.show(runner, clock: clock)
        hud.show(meters: session.meters)
        let cameraX = calm ? 0 : CGFloat(runner.x * 32)
        far.scroll(to: cameraX)
        near.scroll(to: cameraX)
        far.position.y = size.height * T.roofLine - 20 - CGFloat(cameraY * 1.5)
        near.position.y = size.height * T.roofLine - 70 - CGFloat(cameraY * 4)
        kite.sway(clock: clock)
        speedLines(speed: runner.vx, dt: dt)
    }

    /// Past 9 m/s, white streaks whip past from the right edge, more the
    /// faster she runs, standing in for the speed the zoomed-out camera hides.
    private func speedLines(speed: Double, dt: Double) {
        guard !calm, endedAt == nil, speed > 9, dt > 0 else { return }
        let perSecond = (speed - 9) * 9
        guard Double.random(in: 0..<1) < perSecond * dt else { return }
        let length = CGFloat.random(in: 50...110)
        let streak = SKSpriteNode(color: UIColor(white: 1, alpha: 0.55), size: CGSize(width: length, height: 2.5))
        streak.anchorPoint = CGPoint(x: 0, y: 0.5)
        streak.position = CGPoint(x: size.width + 10, y: size.height * CGFloat.random(in: 0.3...0.72))
        streak.zPosition = 40
        addChild(streak)
        streak.run(.sequence([.moveBy(x: -(size.width + length + 30), y: 0, duration: 0.22), .removeFromParent()]))
    }

    private func syncBuildings(scale: Double) {
        let runner = session.runner
        let left = runner.x - Double(size.width) * RooftopRules.runnerAt / scale - 4
        let right = runner.x + Double(size.width) / scale + 6
        let visible = session.course.buildings(from: left, to: right)
        let keep = Set(visible.map(\.x0))
        for (key, node) in buildingNodes where !keep.contains(key) {
            node.removeFromParent()
            buildingNodes[key] = nil
        }
        for building in visible where buildingNodes[building.x0] == nil {
            let node = RooftopBuildingNode(building)
            world.addChild(node)
            buildingNodes[building.x0] = node
        }
        placeMarker(in: visible)
    }

    private func placeMarker(in visible: [RooftopRules.Building]) {
        guard marker == nil, best > T.markFrom else { return }
        let spot = Double(best)
        guard let building = visible.first(where: { $0.x0 <= spot && $0.x1 >= spot }),
              let block = building.blocks.first(where: { $0.x0 <= spot && $0.x1 >= spot }) else { return }
        let flag = SKSpriteNode(texture: RooftopStyle.ribbon, size: CGSize(width: 1.0, height: 1.5))
        flag.anchorPoint = CGPoint(x: 0.06, y: 0)
        flag.position = CGPoint(x: spot, y: block.height(at: spot))
        flag.zPosition = 2
        world.addChild(flag)
        marker = flag
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, !gameEnded, endedAt == nil, swipe == nil, let touch = touches.first else { return }
        let point = touch.location(in: self)
        guard !isUnderPauseButton(point) else { return }
        swipe = (touch, SwipeReader(anchor: point, threshold: T.swipeThreshold))
        session.press()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, endedAt == nil, let touch = swipe?.touch, touches.contains(touch),
              let direction = swipe?.reader.update(to: touch.location(in: self)), direction == .down else { return }
        session.swipeDown()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = swipe?.touch, touches.contains(touch) else { return }
        swipe = nil
        session.release()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }
}
