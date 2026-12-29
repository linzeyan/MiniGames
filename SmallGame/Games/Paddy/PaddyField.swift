import SpriteKit

/// The map drawn over its backdrop: the paths laid as dirt, the plots, the
/// barn, and a sprite per tower, goose and critter, eased between the 10 Hz
/// ticks. Never decides anything; it only mirrors `PaddyRules.Game`.
final class PaddyFieldNode: SKNode {
    private enum T {
        static let tower: CGFloat = 1.05
        static let critter: CGFloat = 0.62
        static let boar: CGFloat = 1.0
        static let goose: CGFloat = 0.6
        static let pebble: TimeInterval = 0.12
        static let gait = Gait.Style.walk(step: 12, bounce: 3)
    }

    let map: PaddyRules.Map
    let origin: CGPoint
    let cell: CGFloat
    private var towerSprites: [Int: SKSpriteNode] = [:]
    private var towerKeys: [Int: String] = [:]
    private var geese: [String: SKSpriteNode] = [:]
    private var critters: [Int: SKSpriteNode] = [:]
    private var bars: [Int: SKSpriteNode] = [:]
    private var shadows: [Int: SKSpriteNode] = [:]
    private var from: [Int: CGPoint] = [:]
    private var to: [Int: CGPoint] = [:]
    private var gaits: [Int: Gait] = [:]
    private let sparkLayer = SKNode()
    private let calm = UIAccessibility.isReduceMotionEnabled

    init(map: PaddyRules.Map, origin: CGPoint, cell: CGFloat) {
        self.map = map
        self.origin = origin
        self.cell = cell
        super.init()
        layPaths()
        for (index, plot) in map.slots.enumerated() {
            let base = SKSpriteNode(texture: PaddyStyle.plot, size: CGSize(width: cell * 0.86, height: cell * 0.86))
            base.position = point(plot.center)
            base.zPosition = 2
            base.name = "plot\(index)"
            base.addContactShadow(width: cell * 0.95, below: cell * 0.3, alpha: 0.3)
            addChild(base)
        }
        let barn = SKSpriteNode(texture: PaddyStyle.barn, size: CGSize(width: cell * 1.5, height: cell * 1.5))
        barn.position = CGPoint(x: point(map.barn.center).x, y: point(map.barn.center).y + cell * 0.2)
        barn.zPosition = 4
        barn.name = "barn"
        barn.addContactShadow(width: cell * 1.4, below: cell * 0.6, alpha: 0.3)
        addChild(barn)
        sparkLayer.zPosition = 9
        addChild(sparkLayer)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func point(_ point: PaddyRules.Point) -> CGPoint {
        CGPoint(x: origin.x + CGFloat(point.x) * cell, y: origin.y + CGFloat(point.y) * cell)
    }

    /// The plot under a touch, within a generous circle around its center.
    func slot(at location: CGPoint) -> Int? {
        let hits = map.slots.indices.map { ($0, hypot(point(map.slots[$0].center).x - location.x,
                                                      point(map.slots[$0].center).y - location.y)) }
        guard let best = hits.min(by: { $0.1 < $1.1 }), best.1 <= cell * 0.62 else { return nil }
        return best.0
    }

    /// The roads drawn once into one image (`PaddyRoad`), off the main
    /// thread: drawing them takes three frames.
    private func layPaths() {
        let lines = map.paths.map { $0.map { point($0.center) } }
        let all = lines.flatMap { $0 }
        guard let minX = all.map(\.x).min(), let maxX = all.map(\.x).max(),
              let minY = all.map(\.y).min(), let maxY = all.map(\.y).max() else { return }
        let box = CGRect(x: minX - cell, y: minY - cell, width: maxX - minX + cell * 2, height: maxY - minY + cell * 2)
        let local = lines.map { $0.map { CGPoint(x: $0.x - box.minX, y: box.maxY - $0.y) } }
        let sprite = SKSpriteNode(color: .clear, size: box.size)
        let (size, cell, seed) = (box.size, cell, map.id)
        Task { [weak sprite] in
            let image = await Task.detached(priority: .userInitiated) {
                PaddyRoad.image(lines: local, size: size, cell: cell, seed: seed)
            }.value
            sprite?.texture = SKTexture(image: image)
        }
        sprite.position = CGPoint(x: box.midX, y: box.midY)
        sprite.zPosition = 0
        addChild(sprite)
    }

    // MARK: - Mirroring the rules

    func sync(_ game: PaddyRules.Game) {
        syncTowers(game)
        var present = Set<Int>()
        for foe in game.foes {
            present.insert(foe.id)
            let target = point(map.point(foe.spot))
            if let sprite = critters[foe.id] {
                from[foe.id] = sprite.position
            } else {
                let sprite = makeCritter(foe.critter)
                sprite.position = target
                addChild(sprite)
                critters[foe.id] = sprite
                let shadow = Chrome.shadow(width: sprite.size.width * (foe.critter.flies ? 0.5 : 0.8),
                                           alpha: foe.critter.flies ? 0.18 : 0.3)
                shadow.zPosition = 4.5
                addChild(shadow)
                shadows[foe.id] = shadow
                from[foe.id] = target
                gaits[foe.id] = Gait(T.gait, calm: calm)
            }
            to[foe.id] = target
            showHealth(foe)
        }
        for id in critters.keys where !present.contains(id) {
            critters.removeValue(forKey: id)?.removeFromParent()
            shadows.removeValue(forKey: id)?.removeFromParent()
            bars.removeValue(forKey: id)
            from[id] = nil
            to[id] = nil
            gaits[id] = nil
        }
        sparkLayer.removeAllChildren()
        for spark in game.sparks {
            let glow = SKShapeNode(circleOfRadius: cell * CGFloat(PaddyRules.sparkRadius) * 0.8)
            glow.fillColor = UIColor(red: 1, green: 0.55, blue: 0.15, alpha: 0.22 + 0.1 * CGFloat(spark.left % 3))
            glow.strokeColor = .clear
            glow.position = point(spark.at)
            sparkLayer.addChild(glow)
        }
    }

    private func syncTowers(_ game: PaddyRules.Game) {
        for slot in map.slots.indices {
            let tower = game.towers[slot]
            let key = tower.map { $0.kind.rawValue + String($0.level) }
            guard key != towerKeys[slot] else { continue }
            towerKeys[slot] = key
            towerSprites.removeValue(forKey: slot)?.removeFromParent()
            guard let tower else { continue }
            let sprite = SKSpriteNode(texture: PaddyStyle.texture(tower.kind, level: tower.level),
                                      size: CGSize(width: cell * T.tower, height: cell * T.tower))
            let center = point(map.slots[slot].center)
            sprite.position = CGPoint(x: center.x, y: center.y + cell * 0.12)
            sprite.zPosition = 5 + CGFloat(PaddyRules.rows - map.slots[slot].row) * 0.01
            addChild(sprite)
            sprite.setScale(0.6)
            sprite.run(.scale(to: 1, duration: 0.18))
            towerSprites[slot] = sprite
        }
        var present = Set<String>()
        for (slot, tower) in game.towers {
            guard let rally = tower.rally.first else { continue }
            let spot = point(map.point(rally))
            for (index, goose) in tower.geese.enumerated() {
                let key = "\(slot)-\(index)"
                present.insert(key)
                let sprite = geese[key] ?? makeGoose(key)
                let side: CGFloat = tower.geese.count > 1 ? (index == 0 ? -0.22 : 0.22) : 0
                sprite.position = CGPoint(x: spot.x + side * cell, y: spot.y + abs(side) * cell * 0.3)
                let alpha: CGFloat = goose.isUp ? 1 : 0
                if sprite.alpha != alpha, sprite.action(forKey: "fade") == nil {
                    sprite.run(.fadeAlpha(to: alpha, duration: 0.2), withKey: "fade")
                }
            }
        }
        for key in geese.keys where !present.contains(key) {
            geese.removeValue(forKey: key)?.removeFromParent()
        }
    }

    private func makeGoose(_ key: String) -> SKSpriteNode {
        let side = cell * T.goose
        let sprite = SKSpriteNode(texture: PaddyStyle.goose, size: CGSize(width: side, height: side))
        sprite.zPosition = 7
        sprite.addContactShadow(width: side * 0.7, below: side * 0.4, alpha: 0.3)
        addChild(sprite)
        geese[key] = sprite
        return sprite
    }

    private func makeCritter(_ critter: PaddyRules.Critter) -> SKSpriteNode {
        let side = cell * (critter.isBoss ? T.boar : T.critter)
        let sprite = SKSpriteNode(texture: PaddyStyle.texture(critter), size: CGSize(width: side, height: side))
        sprite.zPosition = critter.flies ? 8 : 6
        return sprite
    }

    private func showHealth(_ foe: PaddyRules.Foe) {
        guard foe.hp < foe.maxHP, let sprite = critters[foe.id] else { return }
        let bar = bars[foe.id] ?? {
            let back = SKSpriteNode(color: Chrome.ink, size: CGSize(width: cell * 0.5 + 4, height: 8))
            back.position = CGPoint(x: 0, y: sprite.size.height * 0.58)
            let fill = SKSpriteNode(color: PaddyStyle.alarm, size: CGSize(width: cell * 0.5, height: 4))
            fill.anchorPoint = CGPoint(x: 0, y: 0.5)
            fill.position = CGPoint(x: -cell * 0.25, y: 0)
            fill.name = "fill"
            back.addChild(fill)
            sprite.addChild(back)
            bars[foe.id] = back
            return back
        }()
        bar.childNode(withName: "fill")?.xScale = CGFloat(max(0, foe.hp / foe.maxHP))
    }

    /// Between ticks: `fraction` of the way from where each critter was to
    /// where the rules put it.
    func ease(_ fraction: CGFloat, dt: TimeInterval) {
        let top = origin.y + CGFloat(PaddyRules.rows) * cell
        for (id, sprite) in critters {
            guard let start = from[id], let end = to[id] else { continue }
            let base = CGPoint(x: start.x + (end.x - start.x) * fraction, y: start.y + (end.y - start.y) * fraction)
            var gait = gaits[id] ?? Gait(T.gait, calm: calm)
            gait.move(to: base, dt: dt)
            gaits[id] = gait
            let resting: CGFloat = sprite.xScale < 0 ? -1 : 1
            let facing: CGFloat = end.x < start.x - 0.01 ? -1 : (end.x > start.x + 0.01 ? 1 : resting)
            sprite.wear(gait.pose, at: base, facing: facing)
            sprite.alpha = min(1, max(0, (top + cell * 0.5 - base.y) / (cell * 0.5)))
            if let shadow = shadows[id] {
                let drop = sprite.size.height * (sprite.zPosition > 7 ? 0.75 : 0.4)
                shadow.position = CGPoint(x: base.x, y: base.y - drop)
                shadow.isHidden = sprite.alpha < 0.5
            }
        }
    }

    // MARK: - Effects

    func play(_ events: [PaddyRules.Event], game: PaddyRules.Game) {
        for event in events {
            switch event {
            case let .shot(slot, target):
                guard let tower = game.towers[slot], let end = to[target] else { continue }
                if tower.kind == .goose {
                    peck(slot: slot)
                } else {
                    pebble(from: point(map.slots[slot].center), to: end)
                }
                towerSprites[slot]?.run(.sequence([.scaleY(to: 0.9, duration: 0.05), .scaleY(to: 1, duration: 0.1)]))
            case let .blast(_, at):
                blast(at: point(at))
            case let .killed(id, reward):
                guard let sprite = critters[id] else { continue }
                addChild(PaddyStyle.floating("+\(reward)", at: sprite.position))
                let ghost = sprite.copy() as? SKSpriteNode
                ghost.map { node in
                    addChild(node)
                    node.run(.sequence([.group([.scaleY(to: 0.2, duration: 0.15), .fadeOut(withDuration: 0.25)]),
                                        .removeFromParent()]))
                }
            case let .leaked(id, stolen) where stolen > 0:
                guard let sprite = critters[id] else { continue }
                addChild(PaddyStyle.floating("−\(stolen)", at: sprite.position, color: PaddyStyle.barnRed))
            default:
                break
            }
        }
    }

    private func pebble(from start: CGPoint, to end: CGPoint) {
        let dot = SKShapeNode(circleOfRadius: 4.5)
        dot.fillColor = UIColor(red: 0.66, green: 0.62, blue: 0.56, alpha: 1)
        dot.strokeColor = Chrome.ink
        dot.lineWidth = 1.5
        dot.position = CGPoint(x: start.x, y: start.y + cell * 0.3)
        dot.zPosition = 20
        addChild(dot)
        dot.run(.sequence([.move(to: end, duration: T.pebble), .removeFromParent()]))
    }

    private func peck(slot: Int) {
        for (key, sprite) in geese where key.hasPrefix("\(slot)-") {
            sprite.run(.sequence([.rotate(toAngle: -0.25, duration: 0.06), .rotate(toAngle: 0, duration: 0.1)]))
        }
    }

    private func blast(at position: CGPoint) {
        let ring = SKShapeNode(circleOfRadius: cell * CGFloat(PaddyRules.stats(.firecracker, level: 1).splash))
        ring.fillColor = UIColor(red: 1, green: 0.55, blue: 0.2, alpha: 0.4)
        ring.strokeColor = PaddyStyle.straw
        ring.lineWidth = 3
        ring.position = position
        ring.zPosition = 21
        ring.setScale(0.2)
        addChild(ring)
        ring.run(.sequence([.group([.scale(to: 1, duration: 0.16), .fadeOut(withDuration: 0.32)]),
                            .removeFromParent()]))
        guard !calm else { return }
        for index in 0..<8 {
            let scrap = SKSpriteNode(color: index.isMultiple(of: 3) ? PaddyStyle.straw : PaddyStyle.barnRed,
                                     size: CGSize(width: 7, height: 4))
            scrap.position = position
            scrap.zPosition = 22
            scrap.zRotation = .random(in: 0...(.pi))
            addChild(scrap)
            let angle = CGFloat(index) * .pi / 4 + .random(in: -0.3...0.3)
            let reach = cell * .random(in: 0.5...0.9)
            let fly = SKAction.move(by: CGVector(dx: cos(angle) * reach, dy: sin(angle) * reach), duration: 0.35)
            fly.timingMode = .easeOut
            scrap.run(.sequence([.group([fly, .rotate(byAngle: .random(in: -4...4), duration: 0.45),
                                         .sequence([.wait(forDuration: 0.2), .fadeOut(withDuration: 0.25)])]),
                                 .removeFromParent()]))
        }
    }

    func shakeBarn() {
        guard let barn = childNode(withName: "barn") else { return }
        barn.removeAction(forKey: "shake")
        barn.run(.sequence([.moveBy(x: 5, y: 0, duration: 0.04), .moveBy(x: -10, y: 0, duration: 0.08),
                            .moveBy(x: 5, y: 0, duration: 0.04)]), withKey: "shake")
        barn.run(.sequence([.colorize(with: PaddyStyle.barnRed, colorBlendFactor: 0.5, duration: 0.05),
                            .colorize(withColorBlendFactor: 0, duration: 0.25)]))
    }

    func plotCenter(_ slot: Int) -> CGPoint {
        point(map.slots[slot].center)
    }
}
