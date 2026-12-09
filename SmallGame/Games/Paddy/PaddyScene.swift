import SpriteKit

/// "Paddy Patrol" — critters file down the field paths toward the barn. Tap a
/// plot to build a tower from the ring; tap a tower to upgrade or sell it.
/// Waves never end: call the next one early for coins, or let the clock run.
/// The barn holds 20; when it falls the run is over, and the best wave on
/// any map is the record. The run is saved as each wave begins.
final class PaddyScene: MiniGameScene {
    enum T {
        /// Ticks a frame may catch up on after a hitch (twice at ×2).
        static let catchUp = 3
        static let boardRows: CGFloat = 11.6
        static let gap: CGFloat = 8
        static let sideMargin: CGFloat = 8
    }

    var save: PaddySave
    var game: PaddyRules.Game?
    let saves = SaveStore()
    var field: PaddyFieldNode?
    var hud: PaddyHUD?
    var controls: PaddyControls?
    var ring: PaddyRingNode?
    var picker: PaddyMapPicker?
    private var lastUpdate: TimeInterval = 0
    private var carry: TimeInterval = 0
    private var lastShotSound: TimeInterval = 0
    private var didSettle = false

    // Debug/automation hook: `simctl launch ... -paddy.demo YES` lets the
    // demo bot build, upgrade and call waves on screen.
    let isDemo = UserDefaults.standard.bool(forKey: "paddy.demo")

    /// Opens the saved run, or the map picker when there is none. Debug/
    /// automation hooks: `-paddy.map <id>` starts a fresh run there;
    /// `-paddy.wave N` starts it at wave N as the demo bot would have it;
    /// `-paddy.rich YES` adds coins.
    override init(size: CGSize) {
        let defaults = UserDefaults.standard
        save = SaveStore().load(PaddySave.self, for: .paddy)
        let pinnedMap = defaults.string(forKey: "paddy.map").flatMap(PaddyRules.map(id:))
        let pinnedWave = defaults.integer(forKey: "paddy.wave")
        if pinnedMap != nil || pinnedWave > 0 || (defaults.bool(forKey: "paddy.demo") && save.run == nil) {
            let map = pinnedMap ?? PaddyRules.maps[0]
            save.run = pinnedWave > 1 ? PaddyRules.played(map, upTo: pinnedWave)
                : PaddyRules.Game(map: map).checkpoint
        }
        if var run = save.run, defaults.bool(forKey: "paddy.rich") {
            run.coins += 100_000
            save.run = run
        }
        if let run = save.run, let map = PaddyRules.map(id: run.map) {
            game = PaddyRules.Game(run: run, map: map)
        }
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var insets: UIEdgeInsets {
        view?.window?.safeAreaInsets
            ?? (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow?.safeAreaInsets ?? .zero
    }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.27, green: 0.42, blue: 0.2, alpha: 1)
        layOut()
        guard !didSettle else { return }
        didSettle = true
        if game == nil {
            showPicker()
        } else {
            persist()
        }
        // Debug/automation hook: `-paddy.open build|upgrade|maps` opens that
        // menu on launch, for screenshots (simctl can't tap).
        switch UserDefaults.standard.string(forKey: "paddy.open") {
        case "build": openRing(on: game?.map.slots.indices.first { game?.towers[$0] == nil })
        case "upgrade": openRing(on: game?.towers.keys.min())
        case "maps": showPicker()
        default: break
        }
    }

    override func willMove(from view: SKView) {
        persist()
    }

    override func restart() {
        game = nil
        save.run = nil
        persist()
        isPaused = false
        layOut()
        showPicker()
    }

    func layOut() {
        removeAllChildren()
        ring = nil
        picker = nil
        let top = size.height - max(insets.top, 12)
        let bottom = max(insets.bottom, 10) + 4
        let hud = PaddyHUD(top: top, width: size.width)
        let controls = PaddyControls(bottom: bottom, width: size.width)
        addChild(hud)
        addChild(controls)
        self.hud = hud
        self.controls = controls
        guard let game else {
            addBackdrop(PaddyStyle.backdrop(save.run?.map ?? PaddyRules.maps[0].id))
            hud.isHidden = true
            controls.isHidden = true
            return
        }
        addBackdrop(PaddyStyle.backdrop(game.map.id))
        let floor = controls.top + T.gap
        let room = top - PaddyHUD.height - T.gap - floor
        let cell = min((size.width - T.sideMargin * 2) / CGFloat(PaddyRules.columns), room / T.boardRows)
        let origin = CGPoint(x: (size.width - cell * CGFloat(PaddyRules.columns)) / 2,
                             y: floor + (room - cell * T.boardRows) / 2)
        let field = PaddyFieldNode(map: game.map, origin: origin, cell: cell)
        addChild(field)
        self.field = field
        field.sync(game)
        field.ease(1, dt: 0)
        refresh()
    }

    func refresh() {
        guard let game else { return }
        hud?.show(game)
        controls?.show(game)
    }

    // MARK: - Saving

    func persist() {
        if let game, !game.isOver {
            save.run = game.checkpoint
        }
        saves.save(save, for: .paddy)
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "paddy.dumpSave"),
           let raw = UserDefaults.standard.data(forKey: SaveStore.key(for: .paddy)) {
            NSLog("PADDY_SAVE %@", String(data: raw, encoding: .utf8) ?? "")
        }
        #endif
    }

    // MARK: - The loop

    override func update(_ currentTime: TimeInterval) {
        defer { lastUpdate = currentTime }
        guard lastUpdate > 0, !isHeld, game != nil, game?.isOver == false, picker == nil else { return }
        let dt = min(currentTime - lastUpdate, 0.25)
        let speed: Double = controls?.isFast == true ? 2 : 1
        carry += dt * speed
        var stepped = 0
        while carry >= PaddyRules.tick, stepped < T.catchUp * Int(speed) {
            carry -= PaddyRules.tick
            stepped += 1
            tick(now: currentTime)
            if game?.isOver != false { break }
        }
        if carry >= PaddyRules.tick { carry = 0 }
        if stepped > 0 { refresh() }
        field?.ease(CGFloat(carry / PaddyRules.tick), dt: dt)
    }

    private func tick(now: TimeInterval) {
        guard var game else { return }
        if isDemo {
            let before = game.events.count
            PaddyRules.Bot.demo.act(on: &game)
            let called = Array(game.events[before...])
            self.game = game
            handle(called, now: now)
        }
        game.step()
        self.game = game
        field?.play(game.events, game: game)
        field?.sync(game)
        handle(game.events, now: now)
    }

    func handle(_ events: [PaddyRules.Event], now: TimeInterval) {
        guard let game else { return }
        for event in events {
            switch event {
            case let .waveStarted(wave):
                waveStarted(wave)
            case let .shot(slot, _) where now - lastShotSound > 0.12:
                lastShotSound = now
                let kind = game.towers[slot]?.kind
                AudioManager.shared.play(kind == .goose ? "sfx_honk" : "sfx_throw", volume: 0.35)
            case .blast:
                AudioManager.shared.play("sfx_firecracker", volume: 0.5)
            case .spawned(let id) where game.foes.first(where: { $0.id == id })?.critter.isBoss == true:
                AudioManager.shared.play("sfx_snort")
                Haptics.notify(.warning)
                announce(PaddyStyle.localized("paddy.boss"), color: PaddyStyle.barnRed)
            case .leaked:
                AudioManager.shared.play("sfx_hurt", volume: 0.6)
                Haptics.impact(.heavy)
                field?.shakeBarn()
                hud?.bumpBarn()
            case .knocked:
                AudioManager.shared.play("sfx_honk", volume: 0.6)
            case .barnFell:
                fell()
            default:
                break
            }
        }
    }

    private func waveStarted(_ wave: Int) {
        guard let game else { return }
        let before = save.unlocked
        save.reached(wave: wave, on: game.map.id)
        persist()
        onRecord?(save.record)
        AudioManager.shared.play("sfx_frenzy", volume: 0.5)
        let opened = save.unlocked.subtracting(before)
        if let map = opened.first {
            Haptics.notify(.success)
            announce(String(localized: "paddy.unlocked \(PaddyStyle.name(map: map))"), color: PaddyStyle.straw)
        } else if PaddyRules.isBossWave(wave) {
            announce(String(localized: "paddy.boss_wave \(wave)"), color: PaddyStyle.barnRed)
        } else {
            announce(String(localized: "paddy.wave \(wave)"))
        }
    }

    private func fell() {
        guard let game else { return }
        save.run = nil
        persist()
        closeRing()
        Haptics.notify(.error)
        AudioManager.shared.play("sfx_gameover")
        onGameOver?(game.wave)
    }

    func announce(_ text: String, color: UIColor = PaddyStyle.cream) {
        children.filter { $0.name == "banner" }.forEach { $0.removeFromParent() }
        let banner = PaddyStyle.banner(text, at: CGPoint(x: size.width / 2, y: size.height * 0.64), color: color)
        banner.name = "banner"
        addChild(banner)
    }
}
