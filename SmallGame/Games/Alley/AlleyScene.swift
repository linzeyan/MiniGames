import SpriteKit

final class AlleyScene: MiniGameScene {
    private enum T {
        static let sideMargin: CGFloat = 12
        static let hudHeight: CGFloat = 120
        static let bottomMargin: CGFloat = 96
        static let swipe: CGFloat = 18
        static let actorScale: CGFloat = 1.3
        static let blinkFrom = 2.0
        static let endDelay: TimeInterval = 1.2
        static let catGait = Gait.Style(step: 10, sway: 0, bounce: 2, squash: 0.04)
        static let dogGait = Gait.Style.walk(step: 12, bounce: 2)
    }

    private typealias Rules = AlleyRules
    private typealias Maze = AlleyRules.Maze

    private let startLevel: Int
    private lazy var game = Rules.Game(level: startLevel)
    private lazy var cell = floor(min((size.width - 2 * T.sideMargin) / CGFloat(Maze.width),
                                      (size.height - T.hudHeight - T.bottomMargin) / CGFloat(Maze.height)))
    private lazy var origin = CGPoint(
        x: (size.width - CGFloat(Maze.width) * cell) / 2,
        y: T.bottomMargin + (size.height - T.hudHeight - T.bottomMargin - CGFloat(Maze.height) * cell) / 2)

    private let calm = UIAccessibility.isReduceMotionEnabled
    private var mazeNode: SKSpriteNode?
    private var fishNodes: [Rules.Cell: SKSpriteNode] = [:]
    private var catNode = SKSpriteNode()
    private var dogNodes: [SKSpriteNode] = []
    private var snackNode: SKSpriteNode?
    private var lifeNodes: [SKSpriteNode] = []
    private var levelSnack = SKSpriteNode()
    private let scorePlate = ChromePlate(icon: .star, fill: AlleyStyle.ink, height: 40, minWidth: 112, fontSize: 20)
    private var lanterns: [SKSpriteNode] = []
    private var plateLabel = SKLabelNode()
    private var catGait = Gait(T.catGait, calm: UIAccessibility.isReduceMotionEnabled)
    private var dogGaits: [Gait] = []
    private var catFacing: CGFloat = -1
    private var dogFacings: [CGFloat] = []
    private var readyBanner: SKNode?

    private var carry: TimeInterval = 0
    private var lastUpdate: TimeInterval = 0
    private var ended = false
    private var hintShown = false
    private var swipeTouch: UITouch?
    private var reader: SwipeReader?

    private let isDemo = UserDefaults.standard.bool(forKey: "alley.demo")

    init(size: CGSize, level: Int) {
        startLevel = max(1, level)
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        backgroundColor = AlleyStyle.ink
        setUp()
    }

    override func restart() {
        removeAllActions()
        removeAllChildren()
        game = Rules.Game(level: startLevel)
        mazeNode = nil
        fishNodes = [:]
        snackNode = nil
        lifeNodes = []
        readyBanner = nil
        carry = 0
        lastUpdate = 0
        ended = false
        hintShown = true
        swipeTouch = nil
        reader = nil
        setUp()
    }

    private func setUp() {
        addBackdrop("bg_alley.jpg")
        let (plate, label) = AlleyStyle.plate(width: 112)
        plate.position = CGPoint(x: size.width / 2, y: size.height - 80)
        addChild(plate)
        plateLabel = label
        scorePlate.position = CGPoint(x: 16, y: size.height - 80)
        scorePlate.zPosition = 10
        scorePlate.textColor = AlleyStyle.paper
        addChild(scorePlate)
        catNode = AlleyStyle.walker(AlleyStyle.catFrames[0], side: cell * T.actorScale, layer: 6)
        addChild(catNode)
        dogNodes = Rules.Kind.allCases.map {
            AlleyStyle.walker(AlleyStyle.dogs[$0.rawValue][0], side: cell * T.actorScale, layer: 5)
        }
        dogNodes.forEach(addChild)
        let kennel = AlleyStyle.walker(AlleyStyle.kennel, side: cell * 1.3, layer: 4)
        kennel.position = point(Maze.den)
        addChild(kennel)
        let sign = Chrome.plateNode(size: CGSize(width: CGFloat(Maze.width) * cell, height: cell * 1.6),
                                    fill: AlleyStyle.wood, radius: 10)
        sign.position = CGPoint(x: size.width / 2, y: origin.y - cell * 1.1)
        sign.zPosition = 9
        addChild(sign)
        levelSnack = AlleyStyle.sprite(AlleyStyle.snacks[0], side: cell * 1.2, layer: 10)
        levelSnack.position = CGPoint(x: origin.x + CGFloat(Maze.width) * cell - cell * 0.6, y: origin.y - cell * 1.1)
        addChild(levelSnack)
        buildLevel()
    }

    private func buildLevel() {
        mazeNode?.removeFromParent()
        let node = AlleyStyle.maze(game.maze, cell: cell)
        node.position = origin
        addChild(node)
        mazeNode = node
        lanterns = AlleyStyle.lanterns(game.maze, cell: cell)
        lanterns.forEach(node.addChild)
        fishNodes.values.forEach { $0.removeFromParent() }
        fishNodes = [:]
        for fish in game.fish {
            let node = AlleyStyle.sprite(AlleyStyle.fish, side: cell * 0.62, layer: 1)
            node.position = point(fish)
            addChild(node)
            fishNodes[fish] = node
        }
        for flakes in game.flakes {
            let node = AlleyStyle.sprite(AlleyStyle.flakes, side: cell * 1.05, layer: 2)
            node.position = point(flakes)
            if !calm {
                node.run(.repeatForever(.sequence([.scale(to: 1.12, duration: 0.5), .scale(to: 1, duration: 0.5)])))
            }
            addChild(node)
            fishNodes[flakes] = node
        }
        snackNode?.removeFromParent()
        snackNode = nil
        levelSnack.texture = AlleyStyle.snacks[game.snackKind]
        plateLabel.attributedText = Chrome.text(String(localized: "alley.level \(game.level)"),
                                                font: Chrome.numberFont(size: 17))
        resetActors()
        refreshHUD()
    }

    private func resetActors() {
        catGait = Gait(T.catGait, calm: calm)
        dogGaits = dogNodes.map { _ in Gait(T.dogGait, calm: calm) }
        dogFacings = dogNodes.map { _ in 1 }
        catFacing = -1
        catNode.texture = AlleyStyle.catFrames[0]
        catNode.removeAllActions()
        catNode.alpha = 1
        draw(dt: 0)
        readyBanner?.removeFromParent()
        let banner = AlleyStyle.banner(String(localized: "alley.ready"), at: bannerPoint, duration: nil)
        addChild(banner)
        readyBanner = banner
    }

    private var bannerPoint: CGPoint {
        CGPoint(x: size.width / 2, y: origin.y + CGFloat(Maze.height) * cell * 0.32)
    }

    private func refreshHUD() {
        scorePlate.text = "\(game.score)"
        while lifeNodes.count < game.lives {
            let node = AlleyStyle.sprite(AlleyStyle.catLife, side: cell * 1.0, layer: 10)
            node.position = CGPoint(x: origin.x + cell * (0.6 + 1.05 * CGFloat(lifeNodes.count)),
                                    y: origin.y - cell * 1.1)
            node.xScale = -1
            addChild(node)
            lifeNodes.append(node)
        }
        while lifeNodes.count > game.lives {
            lifeNodes.removeLast().removeFromParent()
        }
    }

    // MARK: - Frame

    override func update(_ currentTime: TimeInterval) {
        guard !ended else { return }
        if isHeld {
            lastUpdate = currentTime
            return
        }
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 0.25)
        lastUpdate = currentTime
        if !hintShown {
            hintShown = true
            addChild(AlleyStyle.banner(String(localized: "hint.alley"),
                                       at: CGPoint(x: size.width / 2, y: origin.y + CGFloat(Maze.height) * cell + 40),
                                       duration: 3))
        }
        carry += dt
        var ticks = 0
        while carry >= Rules.tick, ticks < 12, !ended {
            carry -= Rules.tick
            ticks += 1
            if isDemo, ticks % 2 == 1, let direction = AlleyBot.direction(for: game) {
                game.turn(direction)
            }
            game.isCatUnseen = isSecretOn
            for event in game.step() {
                show(event)
            }
        }
        if carry >= Rules.tick { carry = 0 }
        guard !ended else { return }
        draw(dt: dt)
    }

    private func show(_ event: Rules.Event) {
        switch event {
        case .go:
            readyBanner?.run(.sequence([AlleyStyle.dismiss(), .removeFromParent()]))
            readyBanner = nil
        case .ate(let spot):
            AudioManager.shared.play("sfx_nibble", volume: 0.35)
            eatAway(spot)
            refreshHUD()
        case .flakes(let spot):
            Haptics.impact(.medium)
            AudioManager.shared.play("sfx_flakes")
            eatAway(spot)
            refreshHUD()
        case .snackAppeared:
            showSnack()
        case .snack(let points):
            Haptics.impact(.light)
            AudioManager.shared.play("sfx_coin")
            addChild(AlleyStyle.floatingText("+\(points)", at: point(Maze.catStart), calm: calm))
            snackNode?.removeFromParent()
            snackNode = nil
            refreshHUD()
        case .chasedOff(let dog, let points):
            Haptics.impact(.medium)
            AudioManager.shared.play("sfx_shoo")
            addChild(AlleyStyle.floatingText("+\(points)", at: dogNodes[dog].position, calm: calm))
            refreshHUD()
        case .caught:
            caught()
        case .extraLife:
            Haptics.notify(.success)
            AudioManager.shared.play("sfx_life")
            refreshHUD()
        case .cleared:
            Haptics.notify(.success)
            AudioManager.shared.play("sfx_alley_clear")
            addChild(AlleyStyle.banner(String(localized: "alley.cleared"), at: bannerPoint, duration: 1.6))
            AlleyStyle.celebrate(lanterns: lanterns, cat: catNode, cell: cell, calm: calm)
        case .reset:
            resetActors()
        case .nextLevel:
            buildLevel()
        case .calmed, .gameOver:
            break
        }
    }

    private func showSnack() {
        let node = AlleyStyle.sprite(AlleyStyle.snacks[game.snackKind], side: cell * 1.25, layer: 3)
        node.position = point(Maze.catStart)
        node.setScale(0.25)
        node.alpha = 0
        let enter = SKAction.group([.scale(to: 1, duration: 0.22), .fadeIn(withDuration: 0.22)])
        enter.timingMode = .easeOut
        node.run(enter)
        addChild(node)
        snackNode = node
    }

    private func caught() {
        Haptics.notify(.error)
        AudioManager.shared.play("sfx_hurt")
        catNode.texture = AlleyStyle.catCaught
        catNode.run(.sequence([.wait(forDuration: 0.5), .fadeAlpha(to: 0.35, duration: 0.6)]))
        AlleyStyle.dizzy(at: catNode.position, cell: cell, screen: size, calm: calm).forEach(addChild)
        refreshHUD()
        if game.lives > 0 {
            addChild(AlleyStyle.banner(String(localized: "alley.caught"), at: bannerPoint, duration: 1))
        } else {
            finish()
        }
    }

    private func eatAway(_ spot: Rules.Cell) {
        guard let node = fishNodes.removeValue(forKey: spot) else { return }
        node.removeAllActions()
        node.run(.sequence([.group([.scale(to: 0.3, duration: 0.12), .fadeOut(withDuration: 0.12)]),
                            .removeFromParent()]))
    }

    // MARK: - The end

    private func finish() {
        ended = true
        swipeTouch = nil
        addChild(AlleyStyle.banner(String(localized: "alley.over"), at: bannerPoint, duration: T.endDelay))
        run(.sequence([.wait(forDuration: T.endDelay), .run { [weak self] in
            guard let self else { return }
            AudioManager.shared.play("sfx_gameover")
            onGameOver?(game.score)
        }]))
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard swipeTouch == nil, !ended, let touch = touches.first else { return }
        let start = touch.location(in: self)
        guard !isUnderPauseButton(start) else { return }
        swipeTouch = touch
        reader = SwipeReader(anchor: start, threshold: T.swipe)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let swipeTouch, touches.contains(swipeTouch), !ended,
              let direction = reader?.update(to: swipeTouch.location(in: self)) else { return }
        game.turn(direction)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let swipeTouch, touches.contains(swipeTouch) else { return }
        self.swipeTouch = nil
        reader = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }
}

// MARK: - Drawing

extension AlleyScene {
    private func draw(dt: TimeInterval) {
        let catPoint = point(game.cat.position)
        catGait.move(to: catPoint, dt: dt)
        if game.cat.heading == .left { catFacing = -1 }
        if game.cat.heading == .right { catFacing = 1 }
        if game.stage != .caught && game.stage != .over {
            catNode.texture = AlleyStyle.catFrames[catGait.isWalking ? catGait.stepIndex % 4 : 0]
        }
        catNode.wear(catGait.pose, at: catPoint, facing: catFacing)
        catNode.alpha = game.stage == .caught ? catNode.alpha : tunnelAlpha(game.cat.position.x)

        for (index, dog) in game.dogs.enumerated() {
            let node = dogNodes[index]
            let spot = dog.state == .penned ? penPoint(index) : point(dog.mover.position)
            dogGaits[index].move(to: spot, dt: dt)
            if dog.mover.heading == .left { dogFacings[index] = -1 }
            if dog.mover.heading == .right { dogFacings[index] = 1 }
            let scared = dog.state == .scared && !(game.fright < T.blinkFrom && Int(game.fright * 4) % 2 == 0)
            let cowering = scared || dog.state == .returning
            node.texture = cowering ? AlleyStyle.scaredDogs[index]
                : AlleyStyle.dogs[index][dogGaits[index].isWalking ? dogGaits[index].stepIndex % 4 : 0]
            node.wear(dogGaits[index].pose, at: spot, facing: dogFacings[index])
            if dog.state == .returning || dog.state == .penned {
                node.xScale *= 0.7
                node.yScale *= 0.7
            }
            node.alpha = (dog.state == .returning ? 0.5 : 1) * tunnelAlpha(dog.mover.position.x)
        }
        if let snack = game.snack, let node = snackNode {
            node.alpha = snack.timeLeft < T.blinkFrom && Int(snack.timeLeft * 8) % 2 == 0 ? 0.3 : 1
        } else if let node = snackNode {
            snackNode = nil
            node.run(.sequence([.fadeOut(withDuration: 0.2), .removeFromParent()]))
        }
    }

    private func tunnelAlpha(_ x: Double) -> CGFloat {
        let outside = max(0, -x, x - Double(Maze.width - 1))
        return CGFloat(max(0, 1 - outside * 1.6))
    }

    private func penPoint(_ index: Int) -> CGPoint {
        let center = point(Maze.den)
        return CGPoint(x: center.x + cell * (CGFloat(index) - 1.5) * 1.0, y: center.y)
    }

    private func point(_ spot: Rules.Cell) -> CGPoint {
        point((Double(spot.x), Double(spot.y)))
    }

    private func point(_ position: (x: Double, y: Double)) -> CGPoint {
        CGPoint(x: origin.x + (CGFloat(position.x) + 0.5) * cell, y: origin.y + (CGFloat(position.y) + 0.5) * cell)
    }
}
