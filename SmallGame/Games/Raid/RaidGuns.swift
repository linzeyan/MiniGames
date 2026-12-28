import SpriteKit

/// The plane's side of the shooting: fires the gun on its beat, sprays the
/// jet, steers the darts and lands every shot. Kills, score and loot stay
/// with the scene, which hears about each hit through `onHit`.
final class RaidGuns: SKNode {
    /// A toy took `damage`.
    var onHit: ((RaidToyNode, Double) -> Void)?

    private let size: CGSize
    private let jet = RaidStyle.makeJet()
    private var shots: [RaidShotNode] = []
    private var nextShot: Double = 0

    init(size: CGSize) {
        self.size = size
        super.init()
        addChild(jet)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// `nose` is where shots leave the plane, nil while it's down: shots in
    /// flight carry on, but nothing new fires.
    func update(dt: Double, now: Double, nose: CGPoint?, loadout: RaidRules.Loadout, targets: [RaidToyNode]) {
        if let nose, now >= nextShot {
            fire(from: nose, loadout: loadout, now: now)
        }
        spray(from: loadout.gun == .jet ? nose : nil, power: loadout.power, dt: dt, at: targets)
        moveShots(dt: dt, at: targets)
    }

    /// The plane is down: the jet stops at once instead of hanging in the air.
    func ceaseFire() {
        jet.isHidden = true
    }

    /// Pellets and darts on the gun's beat; the jet sprays every frame instead.
    private func fire(from nose: CGPoint, loadout: RaidRules.Loadout, now: Double) {
        let power = loadout.power
        switch loadout.gun {
        case .spread:
            nextShot = now + RaidRules.spreadInterval(power: power)
            for angle in RaidRules.spreadAngles(power: power) {
                add(RaidStyle.makePellet(at: nose, angle: angle))
            }
        case .jet:
            break
        case .homing:
            nextShot = now + RaidRules.dartInterval(power: power)
            // Launched in a fan, so the darts visibly peel off toward their marks.
            for heading in RaidRules.fan(toward: .pi / 2, count: RaidRules.dartCount(power: power), step: 0.5) {
                add(RaidStyle.makeDart(at: nose, heading: heading))
            }
        }
    }

    private func add(_ shot: RaidShotNode) {
        addChild(shot)
        shots.append(shot)
    }

    /// The water jet hits everything in its column above the plane at once.
    private func spray(from nose: CGPoint?, power: Int, dt: Double, at targets: [RaidToyNode]) {
        jet.isHidden = nose == nil
        guard let nose else { return }
        let width = RaidRules.jetWidth(power: power)
        jet.position = CGPoint(x: nose.x, y: nose.y - 6)
        // A flicker in width reads as rushing water rather than a solid bar.
        jet.size = CGSize(width: width * CGFloat.random(in: 0.88...1.12), height: size.height - jet.position.y)
        for toy in targets where toy.position.y > nose.y
            && abs(toy.position.x - nose.x) < width / 2 + toy.body.width * 0.7 {
            onHit?(toy, RaidRules.jetDPS(power: power) * dt)
        }
    }

    private func moveShots(dt: Double, at targets: [RaidToyNode]) {
        let screen = CGRect(origin: .zero, size: size).insetBy(dx: -20, dy: -20)
        for shot in shots {
            shot.age += dt
            if shot.isHoming, let mark = nearest(to: shot.position, in: targets) {
                let heading = RaidRules.steer(atan2(shot.velocity.dy, shot.velocity.dx),
                                             toward: atan2(mark.position.y - shot.position.y,
                                                           mark.position.x - shot.position.x),
                                             limit: RaidRules.dartTurn * dt)
                shot.velocity = CGVector(dx: cos(heading) * RaidRules.dartSpeed, dy: sin(heading) * RaidRules.dartSpeed)
                shot.zRotation = heading - .pi / 2
            }
            shot.position.x += shot.velocity.dx * dt
            shot.position.y += shot.velocity.dy * dt
            if let toy = targets.first(where: { $0.hp > 0 && $0.touches(shot.position, pad: 4) }) {
                shot.removeFromParent()
                onHit?(toy, shot.damage)
            } else if !screen.contains(shot.position) || shot.age > RaidRules.dartLife {
                shot.removeFromParent()
            }
        }
        shots.removeAll { $0.parent == nil }
    }

    private func nearest(to point: CGPoint, in targets: [RaidToyNode]) -> RaidToyNode? {
        let away = { (toy: RaidToyNode) in hypot(toy.position.x - point.x, toy.position.y - point.y) }
        return targets.filter { $0.hp > 0 }.min { away($0) < away($1) }
    }
}
