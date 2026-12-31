import SpriteKit

/// "Beetle Brigade" — a summer up the mountain: tap the nest at the roots to
/// hatch beetles, which climb the trunk and fight what comes down it on
/// their own. Honeydew from every kill buys levels and evolutions; every
/// tenth stage a boss has 30 seconds to be beaten. From stage 40 the brigade
/// can emerge — start over for sap that makes every later run stronger.
/// No game over: the best stage is the record, and the run is saved as it
/// goes, earning a share while the app is closed.
final class BeetlesScene: MiniGameScene {
    enum T {
        static let saveEvery: TimeInterval = 5
        /// Ticks a frame may catch up on after a hitch.
        static let catchUp = 3
        static let minOffline: TimeInterval = 60
        static let scroll: CGFloat = 90
        static let hudHeight: CGFloat = 112
        static let challenge = CGSize(width: 150, height: 40)
    }

    var game: BeetlesRules.Game
    let saves = SaveStore()
    private let clock: () -> Date
    private var field: BeetlesFieldNode?
    private var hud: BeetlesHUD?
    var panel: BeetlesPanel?
    private var nest: BeetlesNestNode?
    private let trunk = SKNode()
    private var trunkHeight: CGFloat = 0
    private let challenge = SKShapeNode(rectOf: T.challenge, cornerRadius: T.challenge.height / 2)
    /// The beetle book or the emerge question, holding the fight while up.
    var overlay: SKNode?
    private var lastUpdate: TimeInterval = 0
    private var carry: TimeInterval = 0
    private var nextSave: TimeInterval = 0
    private var lastHatchSound: TimeInterval = 0
    private var didSettle = false

    // Debug/automation hook: `simctl launch ... -beetles.demo YES` taps every
    // tick, buys the cheapest upgrade it can and emerges when it may — the
    // balance tests' bot, played on screen.
    private let isDemo = UserDefaults.standard.bool(forKey: "beetles.demo")
    private let bot = BeetlesRules.Bot()

    /// Opens the saved run. Debug/automation hooks: `-beetles.stage N` starts
    /// a fresh run the bot has played up to stage N; `-beetles.offline S`
    /// pretends the app was closed S seconds ago.
    init(size: CGSize, clock: @escaping () -> Date = Date.init) {
        self.clock = clock
        let defaults = UserDefaults.standard
        var save = SaveStore().load(BeetlesSave.self, for: .beetles)
        let pinned = defaults.integer(forKey: "beetles.stage")
        if pinned > 0 {
            save = BeetlesRules.played(upTo: pinned, keeping: save)
        }
        let away = defaults.double(forKey: "beetles.offline")
        if away > 0 {
            save.savedAt = clock().timeIntervalSince1970 - away
        }
        game = BeetlesRules.Game(save: save, seed: UInt64.random(in: 1...UInt64.max))
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var insets: UIEdgeInsets {
        view?.window?.safeAreaInsets
            ?? (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow?.safeAreaInsets ?? .zero
    }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.3, green: 0.22, blue: 0.14, alpha: 1)
        layOut()
        guard !didSettle else { return }
        didSettle = true
        collectOffline()
        // Debug/automation hook: `-beetles.open panel|dex|emerge` opens that
        // view on launch, for screenshots.
        switch UserDefaults.standard.string(forKey: "beetles.open") {
        case "panel": perform(.fold)
        case "dex": perform(.dex)
        case "emerge": perform(.emerge)
        default: break
        }
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(appWillLeave),
                           name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(appDidReturn),
                           name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    override func willMove(from view: SKView) {
        persist()
    }

    private func layOut() {
        removeAllChildren()
        addChild(trunk)
        layTrunk()
        let top = size.height - max(insets.top, 12)
        let panel = BeetlesPanel(width: size.width, bottom: max(insets.bottom, 8))
        let nest = BeetlesNestNode(width: size.width)
        nest.position.y = panel.top
        nest.zPosition = 20
        let fieldRect = CGRect(x: 0, y: panel.top + BeetlesNestNode.height * 0.6, width: size.width,
                               height: top - T.hudHeight - panel.top - BeetlesNestNode.height * 0.6)
        let field = BeetlesFieldNode(rect: fieldRect)
        let hud = BeetlesHUD(top: top, width: size.width)
        for node in [field, nest, panel, hud] as [SKNode] {
            addChild(node)
        }
        challenge.fillColor = UIColor(red: 0.82, green: 0.24, blue: 0.2, alpha: 1)
        challenge.strokeColor = Chrome.ink
        challenge.lineWidth = Chrome.outline
        challenge.position = CGPoint(x: size.width / 2, y: top - T.hudHeight - 6)
        challenge.zPosition = 31
        challenge.removeAllChildren()
        challenge.addChild(Chrome.label(String(localized: "beetles.challenge"), font: Chrome.textFont(size: 17)))
        addChild(challenge)
        self.panel = panel
        self.nest = nest
        self.field = field
        self.hud = hud
        field.sync(game)
        refresh()
    }

    /// Two copies of the bark stacked, so the climb can scroll forever.
    private func layTrunk() {
        let texture = SKTexture(imageNamed: "bg_beetles.jpg")
        let aspect = texture.size().height / max(1, texture.size().width)
        trunkHeight = size.width * aspect
        for index in 0..<3 {
            let tile = SKSpriteNode(texture: texture, size: CGSize(width: size.width, height: trunkHeight))
            tile.anchorPoint = .zero
            tile.position = CGPoint(x: 0, y: CGFloat(index) * trunkHeight)
            tile.zPosition = -10
            if let arrows = SecretClue.arrows(on: "bg_beetles.jpg", in: CGRect(origin: .zero, size: tile.size)) {
                arrows.zPosition = 0.5
                tile.addChild(arrows)
            }
            trunk.addChild(tile)
        }
    }

    /// A stage up: the bark slides down, as if the brigade climbed.
    private func climb() {
        trunk.removeAction(forKey: "climb")
        trunk.run(.sequence([.moveBy(x: 0, y: -T.scroll, duration: 0.5), .run { [weak self] in
            guard let self, trunkHeight > 0 else { return }
            while trunk.position.y <= -trunkHeight {
                trunk.position.y += trunkHeight
            }
        }]), withKey: "climb")
    }

    /// The nest rides on the panel's top edge as it folds and unfolds.
    func panelResized() {
        guard let nest, let panel else { return }
        nest.run(.moveTo(y: panel.top, duration: 0.15))
    }

    func refresh() {
        hud?.show(game)
        nest?.show(game)
        panel?.show(game)
        challenge.isHidden = !game.canChallengeBoss
    }

    // MARK: - Saving and offline

    func persist() {
        game.stamp(clock())
        saves.save(game.save, for: .beetles)
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "beetles.dumpSave"),
           let raw = UserDefaults.standard.data(forKey: SaveStore.key(for: .beetles)) {
            NSLog("BEETLES_SAVE %@", String(data: raw, encoding: .utf8) ?? "")
        }
        #endif
    }

    /// The honey gathered since the last save, shown on a card.
    private func collectOffline() {
        let earned = BeetlesRules.offline(game.save, now: clock())
        if earned.seconds >= T.minOffline, earned.honey > 0 {
            game.receive(earned.honey)
            let away = Duration.seconds(earned.seconds)
                .formatted(.units(allowed: [.hours, .minutes], width: .wide))
            onShowText?(TextCard(title: String(localized: "beetles.offline.title"),
                                 body: String(localized: "beetles.offline.body \(IdleNumber.format(earned.honey))"),
                                 source: String(localized: "beetles.offline.source \(away)")))
        }
        persist()
        refresh()
    }

    @objc private func appWillLeave() {
        persist()
    }

    @objc private func appDidReturn() {
        collectOffline()
    }

    // MARK: - The loop

    override func update(_ currentTime: TimeInterval) {
        defer { lastUpdate = currentTime }
        guard lastUpdate > 0, !isHeld, overlay == nil else { return }
        carry += min(currentTime - lastUpdate, 0.25)
        var stepped = 0
        while carry >= BeetlesRules.tick, stepped < T.catchUp {
            carry -= BeetlesRules.tick
            stepped += 1
            if isDemo { playDemo(now: currentTime) }
            game.step()
            handle(game.events, now: currentTime)
        }
        if carry >= BeetlesRules.tick { carry = 0 }
        if stepped > 0 { refresh() }
        field?.ease(CGFloat(carry / BeetlesRules.tick), dt: min(currentTime - lastUpdate, 0.25))
        if currentTime >= nextSave {
            nextSave = currentTime + T.saveEvery
            persist()
        }
    }

    private func playDemo(now: TimeInterval) {
        let before = game.events.count
        let tiers = BeetlesRules.Line.allCases.map { game.save.line($0).tier }
        let emergences = game.save.emergences
        bot.act(on: &game)
        handle(Array(game.events[before...]), now: now)
        for (line, tier) in zip(BeetlesRules.Line.allCases, tiers) where game.save.line(line).tier > tier {
            evolved(line)
        }
        if game.save.emergences > emergences { emerged() }
    }

    func handle(_ events: [BeetlesRules.Event], now: TimeInterval) {
        field?.play(events, now: now)
        field?.sync(game)
        for event in events {
            switch event {
            case let .hatched(id, firstOfKind):
                hatched(id, firstOfKind: firstOfKind, now: now)
            case let .waveStarted(boss) where boss:
                AudioManager.shared.play("sfx_whistle", volume: 0.6)
                Haptics.notify(.warning)
                announce(String(localized: "beetles.boss_coming"), color: BeetlesStyle.danger)
            case let .stageReached(stage, _):
                reached(stage)
            case .bossEscaped:
                Haptics.notify(.error)
                announce(String(localized: "beetles.boss_escaped"), color: BeetlesStyle.danger)
                persist()
            default:
                break
            }
        }
    }

    private func hatched(_ id: Int, firstOfKind: Bool, now: TimeInterval) {
        nest?.bump(hatched: true)
        if now - lastHatchSound > 0.15 {
            lastHatchSound = now
            AudioManager.shared.play("sfx_hatch", volume: 0.5)
        }
        guard firstOfKind, let unit = game.beetles.first(where: { $0.id == id }),
              case let .beetle(line, tier) = unit.kind else { return }
        Haptics.impact(.light)
        let name = BeetlesStyle.name(species: BeetlesRules.species(line, tier: tier))
        announce(String(localized: "beetles.new_species \(name)"), color: BeetlesStyle.gold, low: true)
    }

    /// Every stage up is the record so far; a boss stage passed gets the fanfare.
    private func reached(_ stage: Int) {
        onRecord?(game.save.bestStage)
        climb()
        if BeetlesRules.isBossStage(stage - 1) {
            AudioManager.shared.play("sfx_frenzy")
            Haptics.notify(.success)
            announce(String(localized: "beetles.boss_down"), color: BeetlesStyle.gold)
        } else {
            announce(String(localized: "beetles.stage \(stage)"))
        }
        persist()
    }

    func announce(_ text: String, color: UIColor = .white, low: Bool = false) {
        let y = low ? (panel?.top ?? 0) + BeetlesNestNode.height + 30 : size.height * 0.6
        children.filter { $0.name == (low ? "lowBanner" : "banner") }.forEach { $0.removeFromParent() }
        let banner = BeetlesStyle.banner(text, at: CGPoint(x: size.width / 2, y: y), color: color)
        banner.name = low ? "lowBanner" : "banner"
        addChild(banner)
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, let point = touches.first?.location(in: self), !isUnderPauseButton(point) else { return }
        if overlay != nil {
            overlayTapped(at: point)
            return
        }
        if let panel, panel.contains(point: point) {
            if let action = panel.action(at: point) { perform(action) }
            return
        }
        if !challenge.isHidden, challenge.contains(point) {
            game.challengeBoss()
            Haptics.impact(.medium)
            refresh()
            return
        }
        guard point.y < size.height / 2 else { return }
        let before = game.events.count
        game.tap()
        nest?.bump(hatched: false)
        handle(Array(game.events[before...]), now: lastUpdate)
        refresh()
    }
}
