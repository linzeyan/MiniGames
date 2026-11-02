import SpriteKit

/// "Scout Camp" — lost on a scouting trip, a scout makes camp in the hills.
/// By day: tap a tree, rock or fruit tree and he gathers until his backpack
/// is full, then carries it home; the store builds up the camp. By night the
/// forest spirits come out of the dark, and only firelight, lanterns and the
/// fence keep them off. No game over and no runs: the same camp every time,
/// saved as it stands; the camp level (all building levels added up) is the
/// record.
final class CampScene: MiniGameScene {
    private enum T {
        /// Share of the gap the camera closes each frame.
        static let follow: CGFloat = 0.15
        static let nightShade: CGFloat = 0.8
        /// Sub-step for the simulation, so a debug speed-up stays exact.
        static let maxStep: Double = 0.05
        /// Black-out after a spirit catches the scout.
        static let caughtFade: TimeInterval = 0.9
        static let scoutSide: CGFloat = 44
        static let spiritSide: CGFloat = 40
    }

    private(set) var game: CampGame
    private var bot: CampBot?
    private let saves = SaveStore()
    private let world = CampWorldNode()
    private let night = CampNightNode()
    private let cam = SKCameraNode()
    private lazy var hud = CampHUD(size: size, insets: insets)
    private var panel: CampBuildPanel?
    private let scout = SKSpriteNode(texture: CampStyle.scout, size: CGSize(width: T.scoutSide, height: T.scoutSide))
    private let fire = SKSpriteNode(texture: CampStyle.fire, size: CGSize(width: 46, height: 46))
    private let gatherBar = SKShapeNode(rect: CGRect(x: -16, y: 0, width: 32, height: 5), cornerRadius: 2.5)
    private let blackout = SKSpriteNode(color: .black, size: .zero)
    private var spirits: [SKNode] = []
    private var lanternMode = false
    private var lastUpdate: TimeInterval = 0
    private var frozen: Double = 0
    private var playingNight: Bool?
    private var sceneTime: Double = 0
    private var musicResynced = false
    private var walked: CGFloat = 0
    // Debug/automation hooks: `-camp.demo YES` plays itself (CampBot);
    // `-camp.speed 4` runs the clock four times as fast; `-camp.night YES`
    // starts at nightfall; `-camp.rich YES` fills the store with 9,999 of
    // everything; `-camp.fresh YES` starts a new camp instead of the save;
    // `-camp.out YES` puts the scout out in the woods south of camp;
    // `-camp.panel YES` opens the Build sheet; `-camp.day N` turns the
    // calendar to day N (with `-camp.night`, night N's spirits).
    private let clockRate = max(1, UserDefaults.standard.double(forKey: "camp.speed"))

    override init(size: CGSize) {
        let defaults = UserDefaults.standard
        var save = defaults.bool(forKey: "camp.fresh") ? CampSave.initial : SaveStore().load(CampSave.self, for: .camp)
        let pinnedDay = defaults.integer(forKey: "camp.day")
        if pinnedDay > 0 { save.day = pinnedDay }
        game = CampGame(save: save)
        if defaults.bool(forKey: "camp.rich") { game.fillStorage(9999) }
        if defaults.bool(forKey: "camp.night") { game.startNight() }
        if defaults.bool(forKey: "camp.out") {
            let woods = CampRules.Cell(x: 20, y: 9)
            let open = CampRules.reachable(from: game.cell, passable: game.isPassable)
            if let spot = open.min(by: { $0.distance(to: woods) < $1.distance(to: woods) }) {
                game.moveTo(spot)
            }
        }
        bot = defaults.bool(forKey: "camp.demo") ? CampBot() : nil
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The window's safe area, for the HUD.
    private var insets: UIEdgeInsets {
        view?.window?.safeAreaInsets
            ?? (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow?.safeAreaInsets ?? .zero
    }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.16, green: 0.3, blue: 0.16, alpha: 1)
        addChild(world)
        addChild(night)
        fire.anchorPoint = CGPoint(x: 0.5, y: 0.25)
        fire.position = CampWorldNode.point(CampRules.center)
        fire.zPosition = CampStyle.overNight + CampWorldNode.depth(Double(CampRules.center.y))
        fire.run(.repeatForever(.sequence([.scaleX(to: 1.05, y: 0.95, duration: 0.25),
                                           .scaleX(to: 0.97, y: 1.04, duration: 0.3)])))
        addChild(fire)
        scout.anchorPoint = CGPoint(x: 0.5, y: 0.18)
        addChild(scout)
        gatherBar.fillColor = CampStyle.glow
        gatherBar.strokeColor = .clear
        gatherBar.zPosition = CampStyle.overNight + 60
        addChild(gatherBar)
        camera = cam
        addChild(cam)
        cam.addChild(hud)
        blackout.size = size
        blackout.alpha = 0
        blackout.zPosition = 250
        cam.addChild(blackout)
        game.view = (width: Int(size.width / 2 / CampWorldNode.cell) + 1,
                     height: Int(size.height / 2 / CampWorldNode.cell) + 1)
        cam.position = cameraTarget
        // The record tracks the camp even if it grew on another device.
        onRecord?(game.campLevel)
        render()
        if UserDefaults.standard.bool(forKey: "camp.panel") { openPanel() }
    }

    /// Leaving mid-walk keeps everything: the time of day stops with the game.
    override func willMove(from view: SKView) {
        save()
    }

    private func save() {
        saves.save(game.save, for: .camp)
    }

    // MARK: - Frame

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 1.0 / 20)
        lastUpdate = currentTime
        sceneTime += dt
        syncMusic()
        drainEvents()
        guard !isHeld, panel == nil else { return }
        if frozen > 0 {
            frozen -= dt
        } else {
            var remaining = dt * clockRate
            while remaining > 0 {
                let step = min(T.maxStep, remaining)
                bot?.act(on: &game, dt: step)
                game.step(step)
                remaining -= step
            }
        }
        drainEvents()
        render()
    }

    private var cameraTarget: CGPoint {
        let point = CampWorldNode.point(x: game.x, y: game.y)
        let side = CampWorldNode.side
        return CGPoint(x: min(max(point.x, size.width / 2), side - size.width / 2),
                       y: min(max(point.y, size.height / 2), side - size.height / 2))
    }

    private func render() {
        let point = CampWorldNode.point(x: game.x, y: game.y)
        let moved = hypot(point.x - scout.position.x, point.y - scout.position.y)
        if moved > 0.01 {
            walked += moved
            if abs(point.x - scout.position.x) > 0.3 {
                scout.xScale = point.x < scout.position.x ? -1 : 1
            }
        }
        scout.position = CGPoint(x: point.x, y: point.y + (moved > 0.01 ? abs(sin(walked / 7)) * 3 : 0))
        scout.zPosition = CampStyle.overNight + CampWorldNode.depth(game.y) + 0.5
        // Out in the dark the scout is seen, but dimmed.
        scout.colorBlendFactor = shade > 0 && !game.lit.contains(game.cell) ? 0.45 * shade / T.nightShade : 0
        scout.color = UIColor(red: 0.1, green: 0.12, blue: 0.35, alpha: 1)

        let target = cameraTarget
        cam.position = CGPoint(x: cam.position.x + (target.x - cam.position.x) * T.follow,
                               y: cam.position.y + (target.y - cam.position.y) * T.follow)
        world.update(game, view: CGRect(x: cam.position.x - size.width / 2, y: cam.position.y - size.height / 2,
                                        width: size.width, height: size.height))
        night.update(game)
        night.alpha = shade
        renderSpirits()
        renderGathering(at: point)
        hud.show(game, lanternMode: lanternMode)
    }

    /// Clear by day; darkening through dusk; dark all night; lifting over
    /// the first two seconds of morning.
    private var shade: CGFloat {
        let duskAt = CampRules.dayLength - CampRules.duskWarning
        if game.isNight { return T.nightShade }
        if game.clock >= duskAt { return T.nightShade * CGFloat((game.clock - duskAt) / CampRules.duskWarning) }
        if game.day > 1, game.clock < 2 { return T.nightShade * CGFloat(1 - game.clock / 2) }
        return 0
    }

    private func renderSpirits() {
        while spirits.count < game.spirits.count {
            let holder = SKNode()
            let body = SKSpriteNode(texture: CampStyle.spirit, size: CGSize(width: T.spiritSide, height: T.spiritSide))
            body.alpha = 0.88
            body.anchorPoint = CGPoint(x: 0.5, y: 0.2)
            body.run(.repeatForever(.sequence([.moveBy(x: 0, y: 5, duration: 0.6),
                                               .moveBy(x: 0, y: -5, duration: 0.6)])))
            holder.addChild(body)
            holder.alpha = 0
            holder.run(.fadeIn(withDuration: 0.8))
            addChild(holder)
            spirits.append(holder)
        }
        while spirits.count > game.spirits.count {
            let gone = spirits.removeLast()
            gone.run(.sequence([.fadeOut(withDuration: 0.6), .removeFromParent()]))
        }
        for (holder, spirit) in zip(spirits, game.spirits) {
            holder.position = CampWorldNode.point(x: spirit.x, y: spirit.y)
            holder.zPosition = CampStyle.overNight + 40 + CampWorldNode.depth(spirit.y)
            holder.setScale(spirit.isChasing ? 1.12 : 1)
        }
    }

    private func renderGathering(at point: CGPoint) {
        let working = game.target != nil && game.path.isEmpty && game.progress > 0
        gatherBar.isHidden = !working
        gatherBar.position = CGPoint(x: point.x, y: point.y + T.scoutSide * 0.9)
        gatherBar.xScale = max(0.05, CGFloat(min(1, game.progress)))
        if working, let target = game.target, let sprite = world.sprite(at: game.nodes[target].cell) {
            sprite.zRotation = sin(CGFloat(game.progress) * .pi * 6) * 0.06
        }
    }

    private func syncMusic() {
        let wantNight = game.isNight
        // Once more a second in: GameHostView starts the day track on appear,
        // which can land after a scene that opened at night picked its track.
        guard playingNight != wantNight || (!musicResynced && sceneTime > 1) else { return }
        musicResynced = musicResynced || sceneTime > 1
        playingNight = wantNight
        AudioManager.shared.playMusic(wantNight ? "bgm_camp_night" : "bgm_camp")
    }
}

extension CampScene {
    // MARK: - Events

    /// Also run straight after a build from the sheet, which holds the clock.
    private func drainEvents() {
        let events = game.events
        game.events.removeAll()
        events.forEach(handle)
    }

    private func handle(_ event: CampGame.Event) {
        let banner = CGPoint(x: 0, y: size.height * 0.18)
        switch event {
        case let .gathered(item, amount, cell):
            AudioManager.shared.play(item == .wood ? "sfx_chop" : item == .stone ? "sfx_rock" : "sfx_pick", volume: 0.7)
            Haptics.impact(.light)
            addChild(CampFloat.make(item: item, amount: amount, at: CampWorldNode.point(cell)))
        case .full:
            cam.addChild(CampStyle.banner(String(localized: "camp.full"), at: banner, duration: 1.4))
        case .deposited:
            AudioManager.shared.play("sfx_coin", volume: 0.6)
            Haptics.impact(.medium)
            save()
        case .dusk:
            cam.addChild(CampStyle.banner(String(localized: "camp.dusk"), at: banner))
        case .nightfall:
            cam.addChild(CampStyle.banner(String(localized: "camp.night"), at: banner))
            Haptics.impact(.medium)
            save()
        case .dawn:
            cam.addChild(CampStyle.banner(String(localized: "camp.dawn \(game.day)"), at: banner))
            save()
        case let .caught(lost):
            AudioManager.shared.play("sfx_spirit", volume: 0.6)
            Haptics.notify(.error)
            frozen = T.caughtFade
            blackout.removeAllActions()
            blackout.alpha = 1
            blackout.run(.sequence([.wait(forDuration: 0.3), .fadeOut(withDuration: 0.6)]))
            cam.position = cameraTarget
            cam.addChild(CampStyle.banner(String(localized: "camp.caught \(lost)"), at: banner, duration: 2.6))
            save()
        case let .upgraded(building):
            AudioManager.shared.play("sfx_build")
            Haptics.notify(.success)
            onRecord?(game.campLevel)
            panel?.show(game)
            let level = game.levels[building, default: 0]
            cam.addChild(CampStyle.banner("\(CampStyle.name(building))  Lv \(level)", at: banner, duration: 1.4))
            save()
        case .lanternsChanged:
            AudioManager.shared.play("sfx_pick", volume: 0.5)
            save()
        }
    }

    // MARK: - Input

    private func openPanel() {
        let sheet = CampBuildPanel(size: size)
        sheet.show(game)
        cam.addChild(sheet)
        panel = sheet
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, frozen <= 0, let touch = touches.first else { return }
        let onScreen = touch.location(in: cam)
        if let panel {
            switch panel.hit(onScreen) {
            case .close:
                panel.removeFromParent()
                self.panel = nil
            case let .building(building):
                if game.upgrade(building) {
                    drainEvents()
                } else {
                    panel.shake(building)
                    Haptics.impact(.light)
                }
            case .nothing:
                break
            }
            return
        }
        guard !isUnderPauseButton(CGPoint(x: onScreen.x + size.width / 2, y: onScreen.y + size.height / 2)) else {
            return
        }
        switch hud.control(at: onScreen) {
        case .build:
            openPanel()
            AudioManager.shared.play("sfx_tile", volume: 0.5)
            return
        case .lanterns:
            lanternMode.toggle()
            if lanternMode {
                cam.addChild(CampStyle.banner(String(localized: "camp.lantern_hint"),
                                              at: CGPoint(x: 0, y: size.height * 0.18)))
            }
            return
        case nil:
            break
        }
        let cell = CampWorldNode.cell(at: touch.location(in: self))
        if lanternMode {
            if !game.toggleLantern(at: cell) { Haptics.impact(.light) }
            return
        }
        game.tap(cell)
        if game.task != .idle {
            addChild(CampFloat.marker(at: CampWorldNode.point(cell)))
        }
    }
}
