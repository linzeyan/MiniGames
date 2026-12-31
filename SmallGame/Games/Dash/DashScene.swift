import SpriteKit

/// "Trash Truck Dash" — Für Elise drifts down the alley at dusk and the
/// garbage truck is pulling away: run it down with the trash bag. Seen from
/// behind in three lanes; swipe anywhere to switch lanes, jump or slide.
/// There are no lives: every stumble lets the truck pull away, clean running
/// closes in, and catching it is worth 500. Let it get away and the run ends.
/// Score is meters run, recyclables picked up, and catches.
final class DashScene: MiniGameScene {
    private enum T {
        static let swipeThreshold: CGFloat = 24
        /// Meters of world the runner's sprite canvas covers, feet to the
        /// top of a jump pose; a running frame fills 85% of it.
        static let runnerMeters: CGFloat = 1.5
        /// Meters per step: sets how fast the two running frames swap.
        static let strideLength = 2.2
        /// After the truck gets away: the runner slows to a stop, then the results.
        static let endDelay = 1.6
        static let endBraking = 12.0
        /// Demo bot: seconds before a cone or laundry pole it jumps or slides.
        static let demoLead = 0.22
    }

    private lazy var track = DashTrack(size: size, seed: UInt64.random(in: 1...UInt64.max), start: distance)
    private lazy var hud = DashHUD(size: size)
    private lazy var runnerNode = DashRunnerNode(height: T.runnerMeters * track.projection.pointsPerMeter)

    private var runner = DashRules.Runner()
    private var gap = DashRules.Gap()
    private lazy var elapsed = DashScene.startTime
    private lazy var distance = DashRules.distance(at: elapsed)
    private lazy var runSpeed = DashRules.speed(at: elapsed)
    private var stride = 0.0
    private var itemsTaken = 0
    private var catches = 0
    private var lastUpdate: TimeInterval = 0
    /// Set when the truck got away: seconds of the slow-down shown since,
    /// and the score as it stood — meters coasted after don't count.
    private var ending: (seconds: Double, score: Int)?
    private var gameEnded = false
    // Deferred to the first live frame so it doesn't fade away while the
    // instructions overlay is holding the scene.
    private var hintShown = false
    private var swipe: (touch: UITouch, reader: SwipeReader)?

    // Debug/automation hook: `simctl launch ... -dash.demo YES` lets a bot
    // run — without touch input, the only way to watch a run on a simulator.
    private let isDemo = UserDefaults.standard.bool(forKey: "dash.demo")
    // Debug/automation hook: `-dash.level 300` starts the run 300 levels in,
    // to see the late game.
    private static var startTime: Double {
        Double(max(1, UserDefaults.standard.integer(forKey: "dash.level")) - 1) * DashRules.secondsPerLevel
    }

    private var score: Int {
        DashRules.score(meters: distance, items: itemsTaken, catches: catches)
    }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.24, green: 0.2, blue: 0.27, alpha: 1)
        setUp()
    }

    override func restart() {
        removeAllChildren()
        removeAllActions()
        runner = DashRules.Runner()
        gap = DashRules.Gap()
        elapsed = Self.startTime
        distance = DashRules.distance(at: elapsed)
        runSpeed = DashRules.speed(at: elapsed)
        track = DashTrack(size: size, seed: UInt64.random(in: 1...UInt64.max), start: distance)
        stride = 0
        itemsTaken = 0
        catches = 0
        lastUpdate = 0
        ending = nil
        gameEnded = false
        hintShown = true // returning player, no need to re-show
        swipe = nil
        setUp()
    }

    private func setUp() {
        let horizon = track.projection.vanishingPoint.y
        addBackdrop("bg_dash.jpg", in: CGRect(x: 0, y: horizon, width: size.width, height: size.height - horizon))
        track.position = .zero
        addChild(track)
        runnerNode.removeFromParent()
        runnerNode.zPosition = 100 // the runner's own depth among the track's things
        track.addChild(runnerNode)
        addChild(hud)
        track.update(distance: distance, dt: 0, gap: gap.value)
        showRunner()
        hud.show(score: 0, gap: gap.value)
    }

    override func update(_ currentTime: TimeInterval) {
        guard !gameEnded else { return }
        if isHeld {
            lastUpdate = currentTime
            return
        }
        if !hintShown {
            hintShown = true
            addChild(DashStyle.banner(String(localized: "hint.dash"),
                                      at: CGPoint(x: size.width / 2, y: size.height * 0.42), duration: 3))
        }
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 1.0 / 30.0)
        lastUpdate = currentTime
        guard dt > 0 else { return }
        if let ending {
            coastToAStop(dt: dt, ending: ending)
            return
        }
        elapsed += dt
        runSpeed = DashRules.speed(at: elapsed)
        distance += runSpeed * dt
        stride += runSpeed * dt / T.strideLength
        if isDemo {
            drive()
        }
        let before = runner
        runner.advance(by: dt)
        cue(after: before)
        gap.truckWaits = isSecretOn
        track.update(distance: distance, dt: dt, gap: gap.value)
        checkTrips()
        pickUp()
        if gap.advance(by: dt) {
            caughtTheTruck()
        }
        showRunner()
        hud.show(score: score, gap: gap.value)
    }

    // MARK: - Trips, pickups, the truck

    private func checkTrips() {
        for node in track.obstacles where !node.isKnocked {
            guard DashRules.trips(node.kind, lane: node.lane, ahead: node.mark - distance, runner: runner),
                  gap.trip(at: DashRules.level(at: elapsed)) else { continue }
            track.knock(node)
            shake()
            Haptics.impact(.heavy)
            AudioManager.shared.play("sfx_hurt")
            if gap.isLost {
                truckGotAway()
            }
            return
        }
    }

    private func pickUp() {
        for node in track.items where !node.isTaken {
            guard DashRules.picksUp(node.item, ahead: node.mark - distance, runner: runner) else { continue }
            itemsTaken += 1
            gap.pickUp()
            // No haptic: pickups come five at a time, too often to buzz for.
            AudioManager.shared.play("sfx_clink")
            track.take(node, to: hud.scorePoint)
        }
    }

    /// The bag goes in: it flies from the runner's hand into the truck,
    /// which then drives on to its next stop.
    private func caughtTheTruck() {
        catches += 1
        Haptics.notify(.success)
        AudioManager.shared.play("sfx_frenzy")
        let hopper = track.truckHopper
        let bag = SKSpriteNode(texture: DashStyle.bag, size: CGSize(width: 30, height: 34))
        bag.position = runnerNode.hand
        bag.zPosition = 160
        let flight = SKAction.customAction(withDuration: 0.55) { [start = bag.position] node, elapsed in
            let along = elapsed / 0.55
            node.position = CGPoint(x: start.x + (hopper.x - start.x) * along,
                                    y: start.y + (hopper.y - start.y) * along + 120 * along * (1 - along))
            node.setScale(1 - 0.6 * along)
            node.zRotation = 4 * along
        }
        bag.run(.sequence([flight, .removeFromParent()]))
        track.addChild(bag)
        addChild(DashStyle.floatingText("+\(DashRules.catchPoints)", at: hopper))
        addChild(DashStyle.banner(String(localized: "dash.caught"),
                                  at: CGPoint(x: size.width / 2, y: size.height * 0.74), duration: 1.4))
    }

    private func truckGotAway() {
        ending = (0, score)
        swipe = nil
        Haptics.notify(.error)
        AudioManager.shared.play("sfx_gameover")
        addChild(DashStyle.banner(String(localized: "dash.lost"),
                                  at: CGPoint(x: size.width / 2, y: size.height * 0.74), duration: T.endDelay + 1))
    }

    /// The truck drives off over the horizon while the runner slows to a
    /// stop; then the results. Timed on the scene clock, so a pause holds it.
    private func coastToAStop(dt: Double, ending: (seconds: Double, score: Int)) {
        let seconds = ending.seconds + dt
        self.ending = (seconds, ending.score)
        elapsed += dt
        runSpeed = max(0, runSpeed - T.endBraking * dt)
        distance += runSpeed * dt
        stride += runSpeed * dt / T.strideLength
        runner.advance(by: dt)
        track.update(distance: distance, dt: dt, gap: 2)
        showRunner()
        hud.show(score: ending.score, gap: 1)
        guard seconds >= T.endDelay else { return }
        gameEnded = true
        onGameOver?(ending.score)
    }

    private func showRunner() {
        let projection = track.projection
        runnerNode.position = CGPoint(x: projection.point(lane: runner.lanePosition, ahead: 0).x,
                                      y: projection.groundY)
        runnerNode.show(runner, stride: stride,
                        lift: CGFloat(runner.height) * projection.pointsPerMeter,
                        stumbling: gap.isStumbling, clock: elapsed)
    }

    private func shake() {
        let jolts = (0..<6).map { index in
            SKAction.move(to: CGPoint(x: index % 2 == 0 ? 5 : -5, y: CGFloat.random(in: -3...3)), duration: 0.03)
        }
        track.run(.sequence(jolts + [.move(to: .zero, duration: 0.03)]), withKey: "shake")
    }

    // MARK: - Input

    private func perform(_ move: DashRules.Runner.Move) {
        let before = runner
        runner.perform(move)
        cue(after: before)
    }

    /// Sounds a jump or slide the moment it starts, swiped or let out of the buffer.
    private func cue(after before: DashRules.Runner) {
        switch (before.pose, runner.pose) {
        case let (.jumping(old), .jumping(new)) where new < old:
            AudioManager.shared.play("sfx_jump")
        case let (.sliding(old), .sliding(new)) where new < old:
            AudioManager.shared.play("sfx_slide")
        case (.running, .jumping), (.sliding, .jumping):
            AudioManager.shared.play("sfx_jump")
        case (.running, .sliding), (.jumping, .sliding):
            AudioManager.shared.play("sfx_slide")
        default:
            break
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, !gameEnded, ending == nil, swipe == nil, let touch = touches.first else { return }
        let point = touch.location(in: self)
        guard !isUnderPauseButton(point) else { return }
        swipe = (touch, SwipeReader(anchor: point, threshold: T.swipeThreshold))
    }

    /// A swipe fires mid-stroke, and one stroke can carry several: right
    /// then up switches lanes and jumps without lifting the thumb.
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, ending == nil, let touch = swipe?.touch, touches.contains(touch),
              let direction = swipe?.reader.update(to: touch.location(in: self)) else { return }
        switch direction {
        case .left: perform(.left)
        case .right: perform(.right)
        case .up: perform(.jump)
        case .down: perform(.slide)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = swipe?.touch, touches.contains(touch) else { return }
        swipe = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }

    // MARK: - Demo

    /// Looks two rows ahead: heads for the nearest lane with a way through
    /// the next row, preferring one the row after doesn't wall off, and
    /// jumps a cone or slides a laundry pole just before reaching it.
    private func drive() {
        let upcoming = track.rows.filter { $0.mark > distance - 0.5 }
        guard let next = upcoming.first else { return }
        let after = upcoming.dropFirst().first
        let target = next.openLanes.min { cost($0, next: next, after: after) < cost($1, next: next, after: after) }
        if let target, target != runner.lane, !runner.isChangingLanes, runner.buffered == nil {
            perform(target < runner.lane ? .left : .right)
        }
        guard (next.mark - distance) / runSpeed < T.demoLead,
              let obstacle = next.obstacle(in: runner.currentLane) else { return }
        if obstacle == .cone, !runner.isAirborne {
            perform(.jump)
        } else if obstacle == .laundry, !runner.isSliding {
            perform(.slide)
        }
    }

    private func cost(_ lane: Int, next: DashRules.Row, after: DashRules.Row?) -> Int {
        10 * abs(lane - runner.lane) + (after?.obstacle(in: lane) == .scooter ? 3 : 0)
    }
}
