import SpriteKit

/// The puppets on the stage floor during a battle: the hero on the left and,
/// on the right, the boss or whatever monster the hero just took on. They
/// live outside `stage`, so a redraw never cuts their moves short.
extension PuppetsScene {
    enum Cast {
        static let heroHeight: CGFloat = 150
        static let foeHeight: CGFloat = 150
        static let bossHeight: CGFloat = 170
        static let lunge: CGFloat = 70
        static let pose: TimeInterval = 0.5
    }

    var stripTop: CGFloat { handY + T.handSize.height / 2 + 22 + 70 }
    var castFloor: CGFloat { stripTop + 16 }
    /// Where the puppets' hems meet the stage floor.
    var heroHome: CGPoint { CGPoint(x: T.margin + 70, y: castFloor) }
    var foeHome: CGPoint { CGPoint(x: width - T.margin - 80, y: castFloor) }

    var calm: Bool { UIAccessibility.isReduceMotionEnabled }

    func setUpCast() {
        cast.zPosition = 20
        addChild(cast)
        for actor in [heroActor, foeActor] {
            actor.isHidden = true
            cast.addChild(actor)
        }
    }

    /// After every redraw: who stands on the stage for this screen.
    func syncCast() {
        guard case .battle(let battle, let node) = phase, let run = ongoing else {
            heroActor.removeAllActions()
            foeActor.removeAllActions()
            heroActor.isHidden = true
            foeActor.isHidden = true
            return
        }
        if heroActor.isHidden || heroActor.userData?["hero"] as? String != run.hero {
            heroActor.isHidden = false
            heroActor.userData = ["hero": run.hero]
            dress(heroActor, PuppetsStyle.puppet(run.hero), height: Cast.heroHeight)
            heroActor.position = heroHome
            heroActor.alpha = 1
            idle(heroActor)
        }
        let boss = run.node(node).kind == .boss ? battle.table.first(where: \.isBoss) : nil
        if let boss, foeActor.action(forKey: "fight") == nil {
            let picture = PuppetsStyle.puppet(boss.id)
            if foeActor.isHidden || foeActor.userData?["foe"] as? String != picture {
                enter(foeActor, picture, height: Cast.bossHeight)
                foeActor.userData?["boss"] = true
            }
        } else if boss == nil, foeActor.action(forKey: "fight") == nil, !foeActor.isHidden {
            foeActor.isHidden = true
        }
    }

    /// Wears a picture with its painted hem on the node's origin, the
    /// visible puppet `height` tall whatever its canvas.
    private func dress(_ actor: SKSpriteNode, _ picture: String, height: CGFloat) {
        let texture = SKTexture(imageNamed: picture)
        let rows = PuppetsStyle.rows(of: picture)
        let tall = height / max(0.2, rows.upper - rows.lower)
        let size = texture.size()
        actor.texture = texture
        actor.size = CGSize(width: size.width * tall / max(1, size.height), height: tall)
        actor.anchorPoint = CGPoint(x: 0.5, y: rows.lower)
        actor.addContactShadow(width: height * 0.6, below: 2, alpha: 0.4)
    }

    /// A puppet bobs on its puppeteer's hand while it waits.
    private func idle(_ actor: SKSpriteNode) {
        actor.removeAction(forKey: "idle")
        guard !calm else { return }
        let bob = SKAction.moveBy(x: 0, y: 6, duration: 0.6)
        bob.timingMode = .easeInEaseOut
        actor.run(.repeatForever(.sequence([bob, bob.reversed()])), withKey: "idle")
    }

    /// A puppet springs up onto the stage: a spin for a boss, a hop otherwise.
    private func enter(_ actor: SKSpriteNode, _ picture: String, height: CGFloat) {
        actor.removeAllActions()
        actor.isHidden = false
        actor.alpha = 1
        actor.userData = ["foe": picture]
        dress(actor, picture, height: height)
        actor.xScale = -1
        let home = foeHome
        guard !calm else {
            actor.position = home
            return
        }
        actor.position = CGPoint(x: home.x, y: home.y - 24)
        actor.setScale(0.6)
        actor.xScale = -0.6
        let rise = SKAction.group([.move(to: home, duration: 0.22), .scaleY(to: 1, duration: 0.22),
                                   .scaleX(to: -1, duration: 0.22)])
        rise.timingMode = .easeOut
        actor.run(.sequence([rise, .run { [weak self] in self?.idle(actor) }]))
    }

    /// The hero swaps into a pose for a moment, then back to the stand.
    func pose(_ name: String, hold: TimeInterval = Cast.pose) {
        guard let hero = heroActor.userData?["hero"] as? String, !heroActor.isHidden else { return }
        let stand = PuppetsStyle.puppet(hero)
        dress(heroActor, stand + "_" + name, height: Cast.heroHeight)
        heroActor.removeAction(forKey: "pose")
        guard hold > 0 else { return }
        heroActor.run(.sequence([.wait(forDuration: hold), .run { [weak self] in
            guard let self else { return }
            dress(heroActor, stand, height: Cast.heroHeight)
        }]), withKey: "pose")
    }

    /// Taking on a monster: it hops onto the stage, the hero lunges with a
    /// slash and sparks, the monster tumbles; if it hurt, the hero reels.
    /// While a boss holds the stage its minions are struck in the air in
    /// front of it, so the boss stays put.
    func stageFight(_ card: FieldCard, damage: Int) {
        guard !heroActor.isHidden else { return }
        let picture = PuppetsStyle.puppet(card.id)
        let height = card.isBoss ? Cast.bossHeight : Cast.foeHeight
        let bossHolds = !card.isBoss && !foeActor.isHidden && foeActor.userData?["boss"] as? Bool == true
        let entering = !bossHolds && (foeActor.isHidden || foeActor.userData?["foe"] as? String != picture)
        if entering { enter(foeActor, picture, height: height) }
        let lead: TimeInterval = entering && !calm ? 0.24 : 0
        let home = CGPoint(x: foeHome.x, y: foeHome.y + height * 0.55)
        let attack = SKAction.run { [weak self] in self?.pose("attack", hold: 0.32) }
        let strike = SKAction.run { [weak self] in
            guard let self else { return }
            let at = bossHolds ? CGPoint(x: heroHome.x + Cast.lunge + 70, y: home.y) : home
            slash(at: CGPoint(x: at.x - 10, y: at.y + 10))
            sparks(at: CGPoint(x: at.x - 20, y: at.y + 20), color: PuppetsStyle.gold, count: 8)
            if !bossHolds { flash(foeActor) }
        }
        if calm {
            heroActor.run(.sequence([attack, strike]), withKey: "lunge")
        } else {
            let out = SKAction.moveTo(x: heroHome.x + Cast.lunge, duration: 0.1)
            out.timingMode = .easeOut
            let back = SKAction.moveTo(x: heroHome.x, duration: 0.18)
            back.timingMode = .easeInEaseOut
            heroActor.run(.sequence([.wait(forDuration: lead), attack, out, strike, back]), withKey: "lunge")
        }
        guard !bossHolds else {
            if damage > 0 { run(.sequence([.wait(forDuration: 0.12), .run { [weak self] in self?.hurt(damage) }])) }
            return
        }
        let felled = SKAction.run { [weak self] in
            guard let self else { return }
            foeActor.removeAction(forKey: "idle")
            if damage > 0 { hurt(damage) }
        }
        let tumble: SKAction = calm
            ? .sequence([.wait(forDuration: 0.4), .fadeOut(withDuration: 0.2)])
            : .sequence([.wait(forDuration: 0.14),
                         .group([.rotate(byAngle: -0.5, duration: 0.3), .moveBy(x: 30, y: -10, duration: 0.3),
                                 .sequence([.wait(forDuration: 0.12), .fadeOut(withDuration: 0.2)])])])
        foeActor.run(.sequence([.wait(forDuration: lead + 0.12), felled, tumble, .run { [weak self] in
            guard let self else { return }
            foeActor.isHidden = true
            foeActor.zRotation = 0
            foeActor.alpha = 1
            foeActor.userData = [:]
            syncCast()
        }]), withKey: "fight")
    }

    private func hurt(_ damage: Int) {
        pose("hit", hold: 0.45)
        flash(heroActor, color: PuppetsStyle.blood)
        guard !calm else { return }
        heroActor.run(.sequence([.moveBy(x: -14, y: 0, duration: 0.06), .moveBy(x: 14, y: 0, duration: 0.14)]))
    }

    /// A white (or red) flash over a puppet's own shape.
    func flash(_ actor: SKSpriteNode, color: UIColor = .white) {
        actor.color = color
        actor.colorBlendFactor = 0.8
        actor.run(.colorize(withColorBlendFactor: 0, duration: 0.25))
    }

    func slash(at point: CGPoint) {
        let streak = PuppetsStyle.picture("puppets_slash", fitting: CGSize(width: 150, height: 150))
        streak.position = point
        streak.zPosition = 30
        streak.zRotation = 0.3
        cast.addChild(streak)
        streak.setScale(calm ? 1 : 0.6)
        streak.run(.sequence([.group([.scale(to: 1.05, duration: 0.1), .fadeIn(withDuration: 0.05)]),
                              .fadeOut(withDuration: 0.25), .removeFromParent()]))
    }

    /// Little outlined stars bursting out of a hit; still a flash under Reduce Motion.
    func sparks(at point: CGPoint, color: UIColor, count: Int) {
        let texture = Chrome.icon(.star, size: 14)
        for index in 0..<(calm ? 2 : count) {
            let spark = SKSpriteNode(texture: texture)
            spark.color = color
            spark.colorBlendFactor = 0.3
            spark.position = point
            spark.zPosition = 31
            cast.addChild(spark)
            let angle = CGFloat(index) / CGFloat(count) * .pi * 2 + 0.3
            let reach = CGFloat.random(in: 40...70)
            let fly = SKAction.moveBy(x: cos(angle) * reach, y: sin(angle) * reach, duration: 0.4)
            fly.timingMode = .easeOut
            spark.run(.sequence([.group([fly, .rotate(byAngle: 2, duration: 0.4),
                                         .sequence([.wait(forDuration: 0.2), .fadeOut(withDuration: 0.2)])]),
                                 .removeFromParent()]))
        }
    }

    /// Potions and silver rise off the hero as a few sparks.
    func glow(_ color: UIColor) {
        guard !heroActor.isHidden else { return }
        sparks(at: CGPoint(x: heroHome.x, y: heroHome.y + Cast.heroHeight * 0.6), color: color, count: 6)
    }
}
