import SpriteKit

/// The fight drawn on the trunk: a sprite per unit, eased between the 10 Hz
/// ticks, plus the bites, acid, heals and honey the tick's events call for.
/// Never decides anything; it only mirrors `BeetlesRules.Game`.
final class BeetlesFieldNode: SKNode {
    enum T {
        static let beetleBase: CGFloat = 48
        static let beetleGrowth: CGFloat = 8
        static let foe: CGFloat = 64
        static let ant: CGFloat = 44
        static let boss: CGFloat = 200
        /// How far a lane reaches either side of the trunk's middle.
        static let laneSpread: CGFloat = 0.36
        /// Sprites fade in over this much of the field's top edge.
        static let fadeBand: CGFloat = 36
        static let shot: TimeInterval = 0.16
        static let crawl = Gait.Style.crawl(step: 6)
        static let bossCrawl = Gait.Style.crawl(step: 16)
    }

    private let rect: CGRect
    private var sprites: [Int: SKSpriteNode] = [:]
    /// Where each unit was before the last tick, to ease from.
    private var from: [Int: CGFloat] = [:]
    private var to: [Int: CGFloat] = [:]
    private var gaits: [Int: Gait] = [:]
    /// The turn each sprite rests at.
    private var angles: [Int: CGFloat] = [:]
    private var lastBite: TimeInterval = 0
    private var bossID: Int?

    init(rect: CGRect) {
        self.rect = rect
        super.init()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func screenY(_ fieldY: Double) -> CGFloat {
        rect.minY + CGFloat(fieldY / BeetlesRules.fieldTop) * rect.height
    }

    private func screenX(_ unit: BeetlesRules.Unit) -> CGFloat {
        rect.midX + CGFloat(unit.lane) * (unit.isBoss ? 0 : rect.width * T.laneSpread)
    }

    /// After a tick: adds sprites for new units, drops the gone, and sets
    /// where each one eases toward.
    func sync(_ game: BeetlesRules.Game) {
        var alive = Set<Int>()
        for unit in game.beetles + game.foes {
            alive.insert(unit.id)
            let target = screenY(unit.y)
            if let sprite = sprites[unit.id] {
                from[unit.id] = sprite.position.y
            } else {
                let sprite = makeSprite(unit)
                sprite.position = CGPoint(x: screenX(unit), y: target)
                addChild(sprite)
                sprites[unit.id] = sprite
                from[unit.id] = target
                gaits[unit.id] = Gait(unit.isBoss ? T.bossCrawl : T.crawl, calm: UIAccessibility.isReduceMotionEnabled)
                angles[unit.id] = sprite.zRotation
            }
            to[unit.id] = target
        }
        for (id, sprite) in sprites where !alive.contains(id) {
            forget(id)
            sprite.removeAllActions()
            sprite.run(.sequence([.group([.fadeOut(withDuration: 0.2), .scale(by: 0.5, duration: 0.2)]),
                                  .removeFromParent()]))
        }
        let cheer = game.isCheering
        for unit in game.beetles {
            sprites[unit.id]?.colorBlendFactor = cheer ? 0.3 : 0
        }
    }

    private func forget(_ id: Int) {
        sprites[id] = nil
        from[id] = nil
        to[id] = nil
        gaits[id] = nil
        angles[id] = nil
    }

    /// Between ticks: `progress` 0...1 of the way to the next one, `dt`
    /// seconds after the last frame.
    func ease(_ progress: CGFloat, dt: TimeInterval) {
        for (id, sprite) in sprites {
            guard let start = from[id], let end = to[id] else { continue }
            sprite.position.y = start + (end - start) * min(1, progress)
            if var gait = gaits[id] {
                gait.move(to: sprite.position, dt: dt)
                gaits[id] = gait
                // Only the turn: a crawl doesn't squash, and leaving the scale
                // alone keeps a hatchling's grow-in and a bite's swell.
                sprite.zRotation = (angles[id] ?? 0) + gait.pose.rotation
            }
            sprite.alpha = max(0, min(1, (rect.maxY + T.fadeBand - sprite.position.y) / T.fadeBand))
        }
    }

    private func makeSprite(_ unit: BeetlesRules.Unit) -> SKSpriteNode {
        let sprite: SKSpriteNode
        switch unit.kind {
        case let .beetle(line, tier):
            let side = Self.side(tier: tier)
            sprite = SKSpriteNode(texture: BeetlesStyle.climber(species: BeetlesRules.species(line, tier: tier)),
                                  size: CGSize(width: side, height: side))
            sprite.zPosition = 5 + CGFloat(tier) * 0.1
            sprite.color = BeetlesStyle.gold
            BeetlesStyle.addDropShadow(to: sprite)
            sprite.setScale(0.2)
            sprite.run(.scale(to: 1, duration: 0.15))
        case let .foe(foe):
            let side = Self.side(foe)
            sprite = SKSpriteNode(texture: BeetlesStyle.texture(foe), size: CGSize(width: side, height: side))
            sprite.zPosition = foe.isBoss ? 7 : 6
            BeetlesStyle.addDropShadow(to: sprite)
            if foe.isBoss {
                bossID = unit.id
                sprite.run(.repeatForever(.sequence([.scaleX(to: 1.04, y: 0.97, duration: 0.5),
                                                     .scaleX(to: 1, y: 1, duration: 0.5)])))
            }
        }
        return sprite
    }

    static func side(tier: Int) -> CGFloat { T.beetleBase + T.beetleGrowth * CGFloat(tier) }

    static func side(_ foe: BeetlesRules.Foe) -> CGFloat { foe.isBoss ? T.boss : foe == .ant ? T.ant : T.foe }

    // MARK: - Events

    /// Before `sync`, while the sprites of the units that died are still here.
    func play(_ events: [BeetlesRules.Event], now: TimeInterval) {
        for event in events {
            switch event {
            case let .hit(attacker, target, ranged):
                hit(attacker: attacker, target: target, ranged: ranged, now: now)
            case let .healed(id):
                if let sprite = sprites[id] { sparkle(at: sprite.position, color: BeetlesStyle.leaf) }
            case let .died(id, honey) where honey > 0:
                if let sprite = sprites[id] { payout(honey, at: sprite.position) }
            case .bossEscaped:
                if let bossID { bossLeaves(bossID) }
            default:
                break
            }
        }
    }

    private func hit(attacker: Int, target: Int, ranged: Bool, now: TimeInterval) {
        guard let source = sprites[attacker], let victim = sprites[target] else { return }
        let isBeetle = source.zPosition < 6
        if ranged {
            let shot = SKSpriteNode(texture: BeetlesStyle.dot, size: CGSize(width: 10, height: 10))
            shot.color = isBeetle ? UIColor(red: 0.75, green: 1, blue: 0.3, alpha: 1) : BeetlesStyle.danger
            shot.colorBlendFactor = 1
            shot.position = source.position
            shot.zPosition = 8
            addChild(shot)
            shot.run(.sequence([.move(to: victim.position, duration: T.shot), .removeFromParent()]))
        } else {
            // A bite swells the biter; `ease` owns the position, so it can't lunge.
            if source.zPosition < 7 {
                source.run(.sequence([.scale(to: 1.15, duration: 0.05), .scale(to: 1, duration: 0.08)]),
                           withKey: "bite")
            }
            if now - lastBite > 0.18 {
                lastBite = now
                AudioManager.shared.play("sfx_bite", volume: 0.35)
            }
        }
        victim.run(.sequence([.colorize(with: isBeetle ? .white : BeetlesStyle.danger, colorBlendFactor: 0.7,
                                        duration: 0.04),
                              .colorize(withColorBlendFactor: 0, duration: 0.12)]), withKey: "flash")
    }

    private func sparkle(at point: CGPoint, color: UIColor) {
        for index in 0..<3 {
            let star = Chrome.iconNode(.star, size: 14)
            star.color = color
            star.colorBlendFactor = 0.5
            star.position = CGPoint(x: point.x + CGFloat(index - 1) * 14, y: point.y + CGFloat(index % 2) * 10)
            star.zPosition = 9
            addChild(star)
            star.run(.sequence([.group([.moveBy(x: 0, y: 18, duration: 0.45), .fadeOut(withDuration: 0.45)]),
                                .removeFromParent()]))
        }
    }

    private func payout(_ honey: Double, at point: CGPoint) {
        let label = Chrome.label("+" + IdleNumber.format(honey), font: Chrome.numberFont(size: 17),
                                 color: BeetlesStyle.gold)
        label.position = point
        label.zPosition = 9
        addChild(label)
        label.run(.sequence([.group([.moveBy(x: 0, y: 28, duration: 0.6), .fadeOut(withDuration: 0.6)]),
                             .removeFromParent()]))
    }

    /// A boss that got away flies off the top instead of vanishing.
    private func bossLeaves(_ id: Int) {
        guard let sprite = sprites[id] else { return }
        forget(id)
        sprite.removeAllActions()
        sprite.run(.sequence([.group([.moveBy(x: 0, y: rect.height * 0.6, duration: 0.6), .fadeOut(withDuration: 0.6)]),
                              .removeFromParent()]))
    }
}
