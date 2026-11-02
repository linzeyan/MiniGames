import SpriteKit

/// The enemy side of the dogfight: sends the waves, flies every toy along
/// its path, fires the toys' bullets, and brings on the blimp when a loop's
/// minute is up. The scene owns the plane's guns and decides kills — it reads
/// `targets` and `bullets`, and reports a downed blimp with `bossDefeated()`.
final class RaidArmy: SKNode {
    private(set) var toys: [RaidToyNode] = []
    private(set) var bullets: [RaidBulletNode] = []
    private(set) var boss: RaidToyNode?
    private(set) var loop = 1
    /// Fires once the minute is up, `RaidRules.bossWarning` before the blimp.
    var onBossWarning: (() -> Void)?

    private let size: CGSize
    private var rng: SeededRandom
    private var now: Double = 0
    private var loopTime: Double = 0
    /// Seconds into the run, which set how hard it is.
    private var runTime: Double
    private var nextWave: Double = 1.5
    private var nextCarrier = RaidRules.carrierFirst
    private var pending: [(launch: RaidRules.Launch, squad: RaidSquad?, at: Double)] = []
    private var bossArrives: Double?
    private var spiral: CGFloat = 0

    init(size: CGSize, seed: UInt64) {
        self.size = size
        rng = SeededRandom(seed: seed)
        // Debug/automation hook: `simctl launch ... -raid.level 300` starts
        // the run 300 levels in, to see the late-game fire.
        let startLevel = max(1, UserDefaults.standard.integer(forKey: "raid.level"))
        runTime = Double(startLevel - 1) * RaidRules.secondsPerLevel
        super.init()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var level: Int {
        RaidRules.level(at: runTime)
    }

    /// Toys in view and still flying: what the guns can hit.
    var targets: [RaidToyNode] {
        toys.filter { $0.hp > 0 && $0.seenAt != nil }
    }

    /// `now` is the scene's game clock, which the flash bonus is timed on;
    /// `aim` is where the plane is.
    func update(dt: Double, now: Double, aim: CGPoint) {
        self.now = now
        loopTime += dt
        runTime += dt
        sendWaves()
        launchPending()
        fly(dt: dt, aim: aim)
        moveBullets(dt: dt)
    }

    /// Erases every enemy bullet (a bomb, a lost plane, a downed blimp).
    func clearBullets() {
        for bullet in bullets {
            bullet.run(.sequence([.group([.scale(to: 0.2, duration: 0.15), .fadeOut(withDuration: 0.15)]),
                                  .removeFromParent()]))
        }
        bullets = []
    }

    /// The scene downed the blimp: a short breather, then the next loop.
    func bossDefeated() {
        boss = nil
        loop += 1
        loopTime = 0
        nextWave = 3
        nextCarrier = RaidRules.carrierFirst
        clearBullets()
    }

    // MARK: - Waves

    private func sendWaves() {
        if let arrival = bossArrives {
            if loopTime >= arrival {
                bossArrives = nil
                summonBoss()
            }
            return
        }
        guard boss == nil else { return }
        if loopTime >= nextCarrier, loopTime < RaidRules.loopLength {
            nextCarrier += RaidRules.carrierGap
            pending.append((RaidRules.carrier(roll: rng.unit(), width: size.width), nil, loopTime))
        }
        if loopTime >= RaidRules.loopLength {
            // The warning waits for the last wave to finish setting off.
            guard pending.isEmpty else { return }
            bossArrives = loopTime + RaidRules.bossWarning
            onBossWarning?()
            return
        }
        guard loopTime >= nextWave else { return }
        nextWave = loopTime + RaidRules.waveInterval(level: level)
        let wave = RaidRules.wave(roll: rng.unit(), level: level)
        let launches = RaidRules.formation(wave, roll: rng.unit(), width: size.width)
        let squad = launches.count > 1 ? RaidSquad(size: launches.count) : nil
        pending += launches.map { ($0, squad, loopTime + $0.delay) }
    }

    private func launchPending() {
        for entry in pending where loopTime >= entry.at {
            let kind = entry.launch.toy
            let toy = RaidStyle.makeToy(kind)
            toy.hp = kind.hp * RaidRules.hpScale(level: level)
            toy.maxHP = toy.hp
            toy.path = entry.launch.path
            toy.squad = entry.squad
            toy.position = RaidRules.position(on: toy.path, at: 0, in: size)
            toy.nextShot = firstShot(for: kind)
            addChild(toy)
            toys.append(toy)
        }
        pending.removeAll { loopTime >= $0.at }
    }

    /// Path time of a toy's first shot.
    private func firstShot(for kind: RaidRules.Toy) -> Double {
        switch kind {
        case .copter: rng.unit() < RaidRules.copterFireChance(level: level) ? 0.8 + rng.unit() : .infinity
        case .crane: RaidRules.swoopTime / 2
        case .kite: RaidRules.perchArrival(in: size)
        case .balloon: .infinity
        case .blimp: RaidRules.bossEntry
        }
    }

    private func summonBoss() {
        let blimp = RaidStyle.makeToy(.blimp)
        blimp.hp = RaidRules.Toy.blimp.hp * RaidRules.hpScale(level: level)
        blimp.maxHP = blimp.hp
        blimp.position = CGPoint(x: size.width / 2, y: size.height + 120)
        blimp.nextShot = firstShot(for: .blimp)
        addChild(blimp)
        toys.append(blimp)
        boss = blimp
    }

    // MARK: - Flying and firing

    private func fly(dt: Double, aim: CGPoint) {
        let screen = CGRect(origin: .zero, size: size)
        for toy in toys where toy.hp > 0 {
            toy.age += dt
            if toy.kind == .blimp {
                hover(toy, aim: aim)
            } else if toy.age > RaidRules.flightTime(toy.path, in: size) {
                toy.squad?.escaped = true
                toy.removeFromParent()
                continue
            } else {
                let next = RaidRules.position(on: toy.path, at: toy.age, in: size)
                pose(toy, heading: CGVector(dx: next.x - toy.position.x, dy: next.y - toy.position.y))
                toy.position = next
                shoot(from: toy, aim: aim)
            }
            if toy.seenAt == nil, screen.contains(toy.position) {
                toy.seenAt = now
            }
        }
        toys.removeAll { $0.hp <= 0 || $0.parent == nil }
    }

    /// Copters spin on their stick, cranes face the way they fly (the art
    /// faces left), kites and balloons rock in the wind.
    private func pose(_ toy: RaidToyNode, heading: CGVector) {
        switch toy.kind {
        case .copter:
            toy.xScale = cos(16 * toy.age)
        case .crane:
            guard heading.dx != 0 else { return }
            toy.xScale = heading.dx > 0 ? -1 : 1
            toy.zRotation = atan2(heading.dy, abs(heading.dx)) * 0.5 * (heading.dx > 0 ? 1 : -1)
        case .kite:
            toy.zRotation = 0.15 * sin(3 * toy.age)
        case .balloon:
            toy.zRotation = 0.08 * sin(2 * toy.age)
        case .blimp:
            break
        }
    }

    private func shoot(from toy: RaidToyNode, aim: CGPoint) {
        guard toy.age >= toy.nextShot, RaidRules.mayFire(from: toy.position, at: aim) else { return }
        let toward = atan2(aim.y - toy.position.y, aim.x - toy.position.x)
        switch toy.kind {
        case .copter:
            toy.nextShot = .infinity
            fire(from: toy.position, angles: [toward])
        case .balloon, .blimp:
            // Balloons never shoot; the blimp fires from `hover`.
            return
        case .crane:
            toy.nextShot = .infinity
            fire(from: toy.position, angles: RaidRules.fan(toward: toward, count: RaidRules.craneShots(level: level)))
        case .kite:
            guard RaidRules.isPerched(toy.path, at: toy.age, in: size) else { return }
            toy.nextShot = toy.age + RaidRules.kiteInterval(level: level)
            fire(from: toy.position, angles: RaidRules.fan(toward: toward, count: RaidRules.kiteShots(level: level)))
        }
    }

    /// The blimp eases down to its station and sways across the top. Rings
    /// and aimed fans by turns; at half health, a turning spiral.
    private func hover(_ blimp: RaidToyNode, aim: CGPoint) {
        let station = size.height * 0.74
        let start = size.height + 120
        guard blimp.age >= RaidRules.bossEntry else {
            // Eases out, slowing as it settles.
            let rest = 1 - CGFloat(blimp.age / RaidRules.bossEntry)
            blimp.position = CGPoint(x: size.width / 2, y: start + (station - start) * (1 - rest * rest))
            return
        }
        let t = CGFloat(blimp.age - RaidRules.bossEntry)
        blimp.position = CGPoint(x: size.width / 2 + size.width * 0.25 * sin(0.5 * t), y: station + 12 * sin(1.3 * t))
        guard blimp.age >= blimp.nextShot else { return }
        let muzzle = CGPoint(x: blimp.position.x, y: blimp.position.y - blimp.body.height)
        let toward = atan2(aim.y - muzzle.y, aim.x - muzzle.x)
        blimp.volleys += 1
        if RaidRules.bossEnraged(hpFraction: blimp.hp / blimp.maxHP) {
            spiral += RaidRules.spiralTurn
            fire(from: muzzle, angles: [spiral, spiral + .pi])
            if blimp.volleys % 15 == 0 {
                fire(from: muzzle, angles: RaidRules.fan(toward: toward, count: 5))
            }
            blimp.nextShot = blimp.age + RaidRules.spiralGap
        } else {
            let angles = blimp.volleys % 2 == 0
                ? RaidRules.ring(count: RaidRules.ringCount(level: level), offset: CGFloat(rng.unit()) * .pi)
                : RaidRules.fan(toward: toward, count: 5)
            fire(from: muzzle, angles: angles)
            blimp.nextShot = blimp.age + RaidRules.bossVolleyGap
        }
    }

    private func fire(from origin: CGPoint, angles: [CGFloat]) {
        let speed = RaidRules.bulletSpeed(level: level)
        for angle in angles {
            let bullet = RaidStyle.makeBullet(at: origin,
                                              velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed))
            addChild(bullet)
            bullets.append(bullet)
        }
    }

    private func moveBullets(dt: Double) {
        let bounds = CGRect(origin: .zero, size: size).insetBy(dx: -16, dy: -16)
        for bullet in bullets {
            bullet.position.x += bullet.velocity.dx * dt
            bullet.position.y += bullet.velocity.dy * dt
            if !bounds.contains(bullet.position) {
                bullet.removeFromParent()
            }
        }
        bullets.removeAll { $0.parent == nil }
    }
}
