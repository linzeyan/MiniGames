import SpriteKit

extension SwarmScene {
    /// Full Schoolbag: every weapon at once, none below its level in the bag.
    /// What is in the bag stays there when the secret goes off again.
    func fillBag() {
        guard isSecretOn else { return }
        levels.merge(SwarmRules.fullBag, uniquingKeysWith: max)
        hangTops()
    }

    func hangTops() {
        while tops.count < levels[.tops, default: 0] {
            let top = SwarmStyle.makeTop(side: field.topSide)
            addChild(top)
            tops.append(top)
        }
    }

    func fireMarbles() {
        guard let marbleLevel = levels[.marbles], elapsed >= nextVolley else { return }
        let screen = CGRect(origin: .zero, size: size)
        let targets = bugs.filter { $0.hp > 0 && screen.contains($0.position) }
            .sorted { away($0, from: player.position) < away($1, from: player.position) }
            .prefix(SwarmRules.marbleCount(level: marbleLevel))
        guard !targets.isEmpty else { return }
        nextVolley = elapsed + SwarmRules.marbleInterval(level: marbleLevel)
        AudioManager.shared.play("sfx_throw")
        for target in targets {
            let dx = target.position.x - player.position.x
            let dy = target.position.y - player.position.y
            let distance = max(1, hypot(dx, dy))
            let marble = SwarmStyle.makeMarble(at: player.position, side: field.marbleSide,
                                               velocity: CGVector(dx: dx / distance * SwarmRules.marbleSpeed,
                                                                  dy: dy / distance * SwarmRules.marbleSpeed))
            addChild(marble)
            marbles.append(marble)
        }
    }

    func moveMarbles(dt: TimeInterval) {
        let screen = CGRect(origin: .zero, size: size).insetBy(dx: -20, dy: -20)
        for marble in marbles {
            marble.position.x += marble.velocity.dx * dt
            marble.position.y += marble.velocity.dy * dt
            let reach = field.marbleHit
            if let bug = bugs.first(where: { $0.hp > 0 && away($0, from: marble.position) < reach }) {
                marble.removeFromParent()
                hurt(bug, by: SwarmRules.marbleDamage)
            } else if !screen.contains(marble.position) {
                marble.removeFromParent()
            }
        }
        marbles.removeAll { $0.parent == nil }
    }

    func spinTops(dt: TimeInterval) {
        guard !tops.isEmpty else { return }
        topAngle += SwarmRules.topSpin * dt
        for (index, top) in tops.enumerated() {
            let angle = topAngle + CGFloat(index) * 2 * .pi / CGFloat(tops.count)
            top.position = CGPoint(x: player.position.x + cos(angle) * field.topOrbit,
                                   y: player.position.y + sin(angle) * field.topOrbit)
            top.zRotation -= 12 * dt
            for bug in bugs where bug.hp > 0 && elapsed >= bug.topImmuneUntil
                && away(bug, from: top.position) < field.topHit {
                bug.topImmuneUntil = elapsed + SwarmRules.topHitGap
                hurt(bug, by: SwarmRules.topDamage)
            }
        }
    }

    func zap() {
        guard let swatter = levels[.swatter], elapsed >= nextZap else { return }
        nextZap = elapsed + SwarmRules.swatterInterval(level: swatter)
        let reach = field.swatterReach(level: swatter)
        let victims = bugs.filter { $0.hp > 0 && away($0, from: player.position) < reach }
        addChild(SwarmStyle.zap(at: player.position, radius: reach, to: victims.prefix(8).map(\.position)))
        AudioManager.shared.play("sfx_spring")
        for bug in victims {
            hurt(bug, by: SwarmRules.swatterDamage)
        }
    }

    private func away(_ bug: SwarmBugNode, from point: CGPoint) -> CGFloat {
        hypot(bug.position.x - point.x, bug.position.y - point.y)
    }
}
