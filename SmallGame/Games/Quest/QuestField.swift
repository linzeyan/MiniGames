import SpriteKit

/// The fight drawn across the corridor: a sprite per unit, eased between the
/// 10 Hz ticks, plus the chalk, blows, heals and coins the tick's events
/// call for. Never decides anything; it only mirrors `QuestRules.Game`.
final class QuestFieldNode: SKNode {
    private enum T {
        static let hero: CGFloat = 84
        static let foe: CGFloat = 60
        static let boss: CGFloat = 150
        /// How far a lane reaches up or down from the corridor's middle.
        static let laneSpread: CGFloat = 66
        static let shot: TimeInterval = 0.18
        static let fadeBand: CGFloat = 30
        static let foeGait = Gait.Style.walk(step: 14, bounce: 4)
        static let bossGait = Gait.Style.walk(step: 30, bounce: 5)
        /// The class leaders run in one stride drawing, bounced a step at a
        /// time; no sway, the drawing leans already.
        static let heroGait = Gait.Style(step: 22, sway: 0, bounce: 4, squash: 0.03)
        /// The rules never move a class leader, so each wave they run in
        /// from off the left edge: drawn only, the fight has already begun.
        static let runIn: TimeInterval = 0.6
        static let act: TimeInterval = 0.3
    }

    private let rect: CGRect
    private var sprites: [Int: SKSpriteNode] = [:]
    /// Where each unit was before the last tick, to ease from.
    private var from: [Int: CGFloat] = [:]
    private var to: [Int: CGFloat] = [:]
    /// The floor each spirit walks on; its gait lifts it off between steps.
    private var floors: [Int: CGFloat] = [:]
    private var gaits: [Int: Gait] = [:]
    private var heroes: [Int: QuestRules.Hero] = [:]
    /// Heroes still running in: how far behind their spot they are drawn
    /// and the seconds left to close it.
    private var entering: [Int: (lag: CGFloat, left: TimeInterval)] = [:]
    private var acting: [Int: TimeInterval] = [:]
    private var lastBlow: TimeInterval = 0
    private var bossID: Int?

    init(rect: CGRect) {
        self.rect = rect
        super.init()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func screenX(_ fieldX: Double) -> CGFloat {
        rect.minX + CGFloat(fieldX / QuestRules.fieldEnd) * rect.width
    }

    /// Feet on the corridor floor: lanes further up are further back.
    private func screenY(_ unit: QuestRules.Unit) -> CGFloat {
        rect.midY + CGFloat(unit.lane) * T.laneSpread
    }

    /// After a tick: adds sprites for new units, drops the gone, and sets
    /// where each one eases toward.
    func sync(_ game: QuestRules.Game) {
        var present = Set<Int>()
        for unit in game.heroes + game.foes {
            present.insert(unit.id)
            let target = screenX(unit.x)
            if let sprite = sprites[unit.id] {
                from[unit.id] = sprite.position.x
            } else {
                let sprite = makeSprite(unit)
                sprite.position = CGPoint(x: target, y: screenY(unit))
                addChild(sprite)
                sprites[unit.id] = sprite
                from[unit.id] = target
                switch unit.kind {
                case let .hero(hero):
                    heroes[unit.id] = hero
                    floors[unit.id] = sprite.position.y
                    gaits[unit.id] = Gait(T.heroGait, calm: UIAccessibility.isReduceMotionEnabled)
                    runIn(unit.id)
                case let .foe(foe):
                    floors[unit.id] = sprite.position.y
                    gaits[unit.id] = Gait(foe.isBoss ? T.bossGait : T.foeGait,
                                          calm: UIAccessibility.isReduceMotionEnabled)
                }
            }
            to[unit.id] = target
            if unit.hero != nil, let sprite = sprites[unit.id] {
                lie(sprite, down: !unit.isAlive)
            }
        }
        for (id, sprite) in sprites where !present.contains(id) {
            forget(id)
            sprite.removeAllActions()
            sprite.run(.sequence([.group([.fadeOut(withDuration: 0.25), .scale(by: 0.4, duration: 0.25)]),
                                  .removeFromParent()]))
        }
    }

    private func isDown(_ sprite: SKSpriteNode) -> Bool { sprite.zRotation == .pi / 2 }

    /// A fallen hero lies on the floor, faded, until the next wave.
    private func lie(_ sprite: SKSpriteNode, down: Bool) {
        let angle: CGFloat = down ? .pi / 2 : 0
        guard sprite.zRotation != angle else { return }
        sprite.zRotation = angle
        sprite.alpha = down ? 0.45 : 1
    }

    private func forget(_ id: Int) {
        sprites[id] = nil
        from[id] = nil
        to[id] = nil
        floors[id] = nil
        gaits[id] = nil
        heroes[id] = nil
        entering[id] = nil
        acting[id] = nil
    }

    private func runIn(_ id: Int) {
        guard !UIAccessibility.isReduceMotionEnabled, let end = to[id] ?? sprites[id]?.position.x else { return }
        entering[id] = (lag: end - (rect.minX - T.hero), left: T.runIn)
    }

    /// Between ticks: `progress` 0...1 of the way to the next one, `dt`
    /// seconds after the last frame.
    func ease(_ progress: CGFloat, dt: TimeInterval) {
        for (id, sprite) in sprites {
            guard let start = from[id], let end = to[id] else { continue }
            sprite.position.x = start + (end - start) * min(1, progress)
            if let run = entering[id] {
                let left = max(0, run.left - dt)
                sprite.position.x -= run.lag * CGFloat(pow(left / T.runIn, 2))
                entering[id] = left > 0 ? (lag: run.lag, left: left) : nil
            }
            if var gait = gaits[id] {
                gait.move(to: CGPoint(x: sprite.position.x, y: 0), dt: dt)
                gaits[id] = gait
                if let hero = heroes[id], !isDown(sprite) {
                    let act = max(0, (acting[id] ?? 0) - dt)
                    acting[id] = act > 0 ? act : nil
                    sprite.texture = act > 0 ? QuestStyle.acting(hero)
                        : gait.isWalking ? QuestStyle.running(hero) : QuestStyle.texture(hero)
                }
                // Settled, the pose is left alone so a blow's swell, a hop and
                // a fallen hero's tilt play out.
                if let floor = floors[id], !gait.isSettled, !isDown(sprite) {
                    sprite.wear(gait.pose, at: CGPoint(x: sprite.position.x, y: floor))
                }
            }
            if id >= 100 {
                // Spirits still out of sight on the right fade in as they come.
                sprite.alpha = max(0, min(1, (rect.maxX + T.fadeBand - sprite.position.x) / T.fadeBand))
            }
        }
    }

    private func makeSprite(_ unit: QuestRules.Unit) -> SKSpriteNode {
        let sprite: SKSpriteNode
        switch unit.kind {
        case let .hero(hero):
            sprite = SKSpriteNode(texture: QuestStyle.texture(hero), size: CGSize(width: T.hero, height: T.hero))
            sprite.anchorPoint = CGPoint(x: 0.5, y: 0.1)
            sprite.zPosition = 10 - CGFloat(unit.lane)
            sprite.color = .white
            sprite.addContactShadow(width: T.hero * 0.55, below: 2, alpha: 0.35)
        case let .foe(foe):
            let side = foe.isBoss ? T.boss : T.foe
            sprite = SKSpriteNode(texture: QuestStyle.texture(foe), size: CGSize(width: side, height: side))
            sprite.anchorPoint = CGPoint(x: 0.5, y: 0.1)
            sprite.zPosition = 10 - CGFloat(unit.lane) + (foe.isBoss ? 0.5 : 0)
            sprite.addContactShadow(width: side * 0.6, below: 2, alpha: 0.35)
            if foe.isBoss {
                bossID = unit.id
                sprite.run(.repeatForever(.sequence([.scaleX(to: 1.04, y: 0.97, duration: 0.5),
                                                     .scaleX(to: 1, y: 1, duration: 0.5)])))
            }
        }
        return sprite
    }

    // MARK: - Events

    /// Before `sync`, while the sprites of the units that fell are still here.
    func play(_ events: [QuestRules.Event], now: TimeInterval) {
        for event in events {
            switch event {
            case let .hit(attacker, target, ranged):
                hit(attacker: attacker, target: target, ranged: ranged, now: now)
            case let .healed(id):
                if let sprite = sprites[id] { sparkle(at: sprite.position, color: QuestStyle.mint) }
            case let .stunned(id):
                if let sprite = sprites[id] { sparkle(at: sprite.position, color: QuestStyle.gold) }
            case let .defeated(id, coins):
                if let sprite = sprites[id] { payout(coins, at: sprite.position) }
            case let .ultimate(hero):
                ultimate(hero)
            case .waveStarted:
                for id in heroes.keys { runIn(id) }
            case .pushedBack(boss: true):
                if let bossID { bossLeaves(bossID) }
            default:
                break
            }
        }
    }

    private func hit(attacker: Int, target: Int, ranged: Bool, now: TimeInterval) {
        guard let source = sprites[attacker], let victim = sprites[target] else { return }
        let isHero = attacker < 100
        if isHero { acting[attacker] = T.act }
        if ranged {
            let shot: SKSpriteNode
            if isHero {
                shot = SKSpriteNode(texture: QuestStyle.chalkShot, size: CGSize(width: 26, height: 26))
            } else {
                shot = SKSpriteNode(texture: QuestStyle.dot, size: CGSize(width: 10, height: 10))
                shot.color = QuestStyle.danger
                shot.colorBlendFactor = 1
            }
            shot.position = CGPoint(x: source.position.x, y: source.position.y + 40)
            shot.zPosition = 20
            addChild(shot)
            shot.run(.sequence([.move(to: CGPoint(x: victim.position.x, y: victim.position.y + 30), duration: T.shot),
                                .removeFromParent()]))
        } else {
            source.run(.sequence([.scale(to: 1.12, duration: 0.05), .scale(to: 1, duration: 0.08)]), withKey: "blow")
        }
        if isHero { impact(at: CGPoint(x: victim.position.x, y: victim.position.y + 30), delay: ranged ? T.shot : 0) }
        if isHero, now - lastBlow > 0.2 {
            lastBlow = now
            AudioManager.shared.play("sfx_chalk", volume: 0.3)
        }
        victim.run(.sequence([.colorize(with: isHero ? QuestStyle.danger : .white, colorBlendFactor: 0.7,
                                        duration: 0.04),
                              .colorize(withColorBlendFactor: 0, duration: 0.12)]), withKey: "flash")
    }

    private func impact(at point: CGPoint, delay: TimeInterval) {
        let spark = SKSpriteNode(texture: QuestStyle.spark, size: CGSize(width: 30, height: 30))
        spark.position = point
        spark.zPosition = 21
        spark.alpha = 0
        spark.setScale(0.5)
        addChild(spark)
        let pop = SKAction.group([.fadeIn(withDuration: 0.03), .scale(to: 1, duration: 0.08)])
        spark.run(.sequence([.wait(forDuration: delay), pop, .fadeOut(withDuration: 0.14), .removeFromParent()]))
    }

    private func sparkle(at point: CGPoint, color: UIColor) {
        for index in 0..<3 {
            let star = Chrome.iconNode(.star, size: 14)
            star.color = color
            star.colorBlendFactor = 0.5
            star.position = CGPoint(x: point.x + CGFloat(index - 1) * 16, y: point.y + 50 + CGFloat(index % 2) * 10)
            star.zPosition = 21
            addChild(star)
            star.run(.sequence([.group([.moveBy(x: 0, y: 20, duration: 0.45), .fadeOut(withDuration: 0.45)]),
                                .removeFromParent()]))
        }
    }

    private func payout(_ coins: Double, at point: CGPoint) {
        let label = Chrome.label("+" + IdleNumber.format(coins), font: Chrome.numberFont(size: 17),
                                 color: QuestStyle.gold)
        label.position = CGPoint(x: point.x, y: point.y + 40)
        label.zPosition = 21
        addChild(label)
        label.run(.sequence([.group([.moveBy(x: 0, y: 28, duration: 0.6), .fadeOut(withDuration: 0.6)]),
                             .removeFromParent()]))
    }

    /// The hero hops; the blackboard and the whistle flash across the whole corridor.
    private func ultimate(_ hero: QuestRules.Hero) {
        if let sprite = sprites[(QuestRules.Hero.allCases.firstIndex(of: hero) ?? 0) + 1] {
            sprite.run(.sequence([.moveBy(x: 0, y: 24, duration: 0.12), .moveBy(x: 0, y: -24, duration: 0.18)]))
        }
        cutIn(hero)
        let colors: [QuestRules.Hero: UIColor] = [.arts: QuestStyle.chalk, .discipline: QuestStyle.gold,
                                                  .hygiene: QuestStyle.mint]
        guard let color = colors[hero] else { return }
        // Wider than the screen, so the flash reads as the whole room lighting
        // up rather than a box laid over the fight.
        let flash = SKSpriteNode(color: color, size: CGSize(width: rect.width + 200, height: rect.height + 80))
        flash.position = CGPoint(x: rect.midX, y: rect.midY + 20)
        flash.alpha = 0.35
        flash.zPosition = 19
        addChild(flash)
        flash.run(.sequence([.fadeOut(withDuration: 0.35), .removeFromParent()]))
    }

    private func cutIn(_ hero: QuestRules.Hero) {
        childNode(withName: "cutIn")?.removeFromParent()
        let strip = SKNode()
        strip.name = "cutIn"
        strip.zPosition = 40
        let plate = ChromePlate(icon: nil, fill: QuestStyle.board, height: 44, minWidth: 150, fontSize: 18)
        plate.text = QuestStyle.ultimate(hero)
        plate.position = CGPoint(x: 40, y: -22)
        strip.addChild(plate)
        let disc = Chrome.plateNode(size: CGSize(width: 64, height: 64), fill: QuestStyle.lit, radius: 32)
        disc.position = CGPoint(x: 34, y: 0)
        strip.addChild(disc)
        let face = SKSpriteNode(texture: QuestStyle.face(hero), size: CGSize(width: 58, height: 58))
        face.position = disc.position
        face.zPosition = 1
        strip.addChild(face)
        let home = CGPoint(x: rect.minX, y: rect.maxY + 40)
        addChild(strip)
        if UIAccessibility.isReduceMotionEnabled {
            strip.position = home
            strip.run(.sequence([.wait(forDuration: 0.9), .fadeOut(withDuration: 0.2), .removeFromParent()]))
        } else {
            strip.position = CGPoint(x: home.x - 260, y: home.y)
            let slide = SKAction.move(to: home, duration: 0.18)
            slide.timingMode = .easeOut
            strip.run(.sequence([slide, .wait(forDuration: 0.75),
                                 .group([.moveBy(x: -16, y: 0, duration: 0.2), .fadeOut(withDuration: 0.2)]),
                                 .removeFromParent()]))
        }
    }

    /// A boss that got away runs off to the right instead of vanishing.
    private func bossLeaves(_ id: Int) {
        guard let sprite = sprites[id] else { return }
        forget(id)
        sprite.removeAllActions()
        sprite.run(.sequence([.group([.moveBy(x: rect.width * 0.7, y: 0, duration: 0.6), .fadeOut(withDuration: 0.6)]),
                              .removeFromParent()]))
    }
}
