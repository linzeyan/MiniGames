import SpriteKit

/// "After-School Quest" — after evening study the class leaders stay behind
/// to settle the school's seven wonders, cute rather than scary. The party
/// fights on its own, one wave a stage; pocket money buys levels, the
/// spirits drop stationery to wear and merge, and every tenth stage a school
/// legend has 30 seconds to be beaten. Ultimates fill up and are tapped (or
/// left on auto). No game over: the best stage is the record, and the party
/// keeps fighting, at half pace, while the app is closed.
final class QuestScene: MiniGameScene {
    enum T {
        static let saveEvery: TimeInterval = 5
        /// Ticks a frame may catch up on after a hitch.
        static let catchUp = 3
        static let minOffline: TimeInterval = 60
        static let hudHeight: CGFloat = 116
        static let challenge = CGSize(width: 150, height: 40)
    }

    var game: QuestRules.Game
    let saves = SaveStore()
    private let clock: () -> Date
    private var field: QuestFieldNode?
    private var hud: QuestHUD?
    var panel: QuestPanel?
    private var bar: QuestHeroBar?
    private var backdrop: SKSpriteNode?
    private var shownBackdrop = ""
    private let challenge = SKShapeNode(rectOf: T.challenge, cornerRadius: T.challenge.height / 2)
    /// The class or the bag, holding the fight while up.
    var overlay: SKNode?
    private var lastUpdate: TimeInterval = 0
    private var carry: TimeInterval = 0
    private var nextSave: TimeInterval = 0
    private var didSettle = false

    // Debug/automation hook: `simctl launch ... -quest.demo YES` levels the
    // cheapest hero, wears the best gear, adds stars and leaves the
    // ultimates on auto — the balance tests' bot, played on screen.
    private let isDemo = UserDefaults.standard.bool(forKey: "quest.demo")
    private let bot = QuestRules.Bot()

    /// Opens the saved party. Debug/automation hooks: `-quest.stage N`
    /// starts a fresh save the demo bot has played up to stage N; `-quest.rich
    /// YES` adds a pile of coins and gear; `-quest.boss YES` sends the next
    /// wave as the area's boss; `-quest.offline S` pretends the app was
    /// closed S seconds ago.
    init(size: CGSize, clock: @escaping () -> Date = Date.init) {
        self.clock = clock
        let defaults = UserDefaults.standard
        var save = SaveStore().load(QuestSave.self, for: .quest)
        let pinned = defaults.integer(forKey: "quest.stage")
        if pinned > 0 {
            save = QuestRules.played(upTo: pinned, keeping: save)
        }
        if defaults.bool(forKey: "quest.boss") {
            save.stage = (save.stage + QuestRules.bossEvery - 1) / QuestRules.bossEvery * QuestRules.bossEvery
            save.bestStage = max(save.bestStage, save.stage)
            save.farming = false
        }
        let away = defaults.double(forKey: "quest.offline")
        if away > 0 {
            save.savedAt = clock().timeIntervalSince1970 - away
        }
        game = QuestRules.Game(save: save, seed: UInt64.random(in: 1...UInt64.max))
        if defaults.bool(forKey: "quest.rich") {
            game.receive(coins: 1e6 * QuestRules.drop(stage: save.stage),
                         gear: QuestRules.Gear.allCases.flatMap { gear in
                             (1...3).map { QuestRules.gearID(gear, rarity: $0) }
                         })
        }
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
        backgroundColor = UIColor(red: 0.1, green: 0.09, blue: 0.2, alpha: 1)
        layOut()
        guard !didSettle else { return }
        didSettle = true
        collectOffline()
        // Debug/automation hook: `-quest.open team|bag` opens that card on
        // launch, for screenshots.
        switch UserDefaults.standard.string(forKey: "quest.open") {
        case "team": perform(.team)
        case "bag": perform(.bag)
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
        shownBackdrop = ""
        showBackdrop()
        let top = size.height - max(insets.top, 12)
        let panel = QuestPanel(width: size.width, bottom: max(insets.bottom, 8))
        let bar = QuestHeroBar(width: size.width)
        bar.position.y = panel.top + 4
        let floorTop = top - T.hudHeight - 40
        let floorBottom = bar.position.y + QuestHeroBar.height + 20
        // The corridor's middle sits a little low: the heroes stand on it
        // and grow upward from their feet.
        let fieldRect = CGRect(x: 18, y: floorBottom + (floorTop - floorBottom) * 0.2, width: size.width - 36,
                               height: (floorTop - floorBottom) * 0.45)
        let field = QuestFieldNode(rect: fieldRect)
        let hud = QuestHUD(top: top, width: size.width)
        for node in [field, bar, panel, hud] as [SKNode] {
            addChild(node)
        }
        challenge.fillColor = UIColor(red: 0.82, green: 0.24, blue: 0.2, alpha: 1)
        challenge.strokeColor = Chrome.ink
        challenge.lineWidth = Chrome.outline
        challenge.position = CGPoint(x: size.width / 2, y: top - T.hudHeight - 6)
        challenge.zPosition = 31
        challenge.removeAllChildren()
        challenge.addChild(Chrome.label(String(localized: "quest.challenge"), font: Chrome.textFont(size: 17)))
        addChild(challenge)
        self.panel = panel
        self.bar = bar
        self.field = field
        self.hud = hud
        field.sync(game)
        refresh()
    }

    /// Each area has its own room; a new area fades in over the old one.
    private func showBackdrop() {
        let name = QuestStyle.backdrop(stage: game.save.stage)
        guard name != shownBackdrop else { return }
        shownBackdrop = name
        let old = backdrop
        let node = addBackdrop(name)
        node.zPosition = -10
        backdrop = node
        if let old {
            node.alpha = 0
            node.run(.fadeIn(withDuration: 0.6))
            old.run(.sequence([.wait(forDuration: 0.6), .removeFromParent()]))
        }
    }

    func refresh() {
        hud?.show(game)
        bar?.show(game)
        panel?.show(game)
        challenge.isHidden = !game.canChallenge
    }

    // MARK: - Saving and offline

    func persist() {
        game.stamp(clock())
        saves.save(game.save, for: .quest)
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "quest.dumpSave"),
           let raw = UserDefaults.standard.data(forKey: SaveStore.key(for: .quest)) {
            NSLog("QUEST_SAVE %@", String(data: raw, encoding: .utf8) ?? "")
        }
        #endif
    }

    /// The coins and gear gathered since the last save, shown on a card.
    private func collectOffline() {
        let earned = QuestRules.offline(game.save, now: clock())
        if earned.seconds >= T.minOffline, earned.coins > 0 {
            game.receive(coins: earned.coins, gear: earned.gear)
            let away = Duration.seconds(earned.seconds)
                .formatted(.units(allowed: [.hours, .minutes], width: .wide))
            let coins = IdleNumber.format(earned.coins)
            onShowText?(TextCard(title: String(localized: "quest.offline.title"),
                                 body: String(localized: "quest.offline.body \(coins) \(earned.gear.count)"),
                                 source: String(localized: "quest.offline.source \(away)")))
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
        while carry >= QuestRules.tick, stepped < T.catchUp {
            carry -= QuestRules.tick
            stepped += 1
            if isDemo { playDemo(now: currentTime) }
            game.step()
            handle(game.events, now: currentTime)
        }
        if carry >= QuestRules.tick { carry = 0 }
        if stepped > 0 { refresh() }
        field?.ease(CGFloat(carry / QuestRules.tick), dt: min(currentTime - lastUpdate, 0.25))
        if currentTime >= nextSave {
            nextSave = currentTime + T.saveEvery
            persist()
        }
    }

    private func playDemo(now: TimeInterval) {
        let levels = game.save.heroes.mapValues(\.level)
        bot.act(on: &game)
        if game.save.heroes.mapValues(\.level) != levels {
            AudioManager.shared.play("sfx_coin", volume: 0.25)
        }
    }

    func handle(_ events: [QuestRules.Event], now: TimeInterval) {
        field?.play(events, now: now)
        field?.sync(game)
        for event in events {
            switch event {
            case .waveStarted(boss: true):
                AudioManager.shared.play("sfx_whistle", volume: 0.6)
                Haptics.notify(.warning)
                if let boss = game.foes.first(where: \.isBoss)?.foe {
                    announce(String(localized: "quest.boss_coming \(QuestStyle.name(boss))"), color: QuestStyle.danger)
                }
            case let .stageReached(stage, _):
                reached(stage)
            case let .pushedBack(boss):
                Haptics.notify(.error)
                announce(String(localized: boss ? "quest.boss_escaped" : "quest.party_fell"), color: QuestStyle.danger)
                showBackdrop()
                persist()
            case let .ultimate(hero):
                AudioManager.shared.play("sfx_ult", volume: 0.7)
                Haptics.impact(.medium)
                announce(QuestStyle.ultimate(hero), color: QuestStyle.gold, low: true)
            case let .gear(id):
                AudioManager.shared.play("sfx_loot", volume: 0.6)
                announce(String(localized: "quest.loot \(QuestStyle.name(gear: id))"),
                         color: QuestStyle.rarityColor(QuestRules.parseGear(id)?.rarity ?? 1), low: true)
            case let .stars(hero, count):
                announce(String(localized: "quest.got_stars \(QuestStyle.name(hero)) \(count)"), color: QuestStyle.gold,
                         low: true)
            case let .joined(hero):
                Haptics.notify(.success)
                announce(String(localized: "quest.joined \(QuestStyle.role(hero)) \(QuestStyle.name(hero))"),
                         color: QuestStyle.mint)
            default:
                break
            }
        }
    }

    /// Every stage up is the record so far; a boss beaten gets the fanfare,
    /// a new area its name.
    private func reached(_ stage: Int) {
        onRecord?(game.save.bestStage)
        if QuestRules.isBossStage(stage - 1) {
            AudioManager.shared.play("sfx_frenzy")
            Haptics.notify(.success)
            announce(String(localized: "quest.boss_down"), color: QuestStyle.gold)
        } else if QuestRules.area(of: stage) != QuestRules.area(of: stage - 1) {
            announce(QuestStyle.area(stage: stage))
        } else {
            announce(String(localized: "quest.stage \(stage)"))
        }
        showBackdrop()
        persist()
    }

    func announce(_ text: String, color: UIColor = .white, low: Bool = false) {
        let y = low ? (bar?.position.y ?? 0) + QuestHeroBar.height + 24 : size.height * 0.68
        children.filter { $0.name == (low ? "lowBanner" : "banner") }.forEach { $0.removeFromParent() }
        let banner = QuestStyle.banner(text, at: CGPoint(x: size.width / 2, y: y), color: color)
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
        if let bar, bar.contains(point: point) {
            switch bar.tap(at: point) {
            case let .hero(hero):
                let before = game.events.count
                if game.unleash(hero) {
                    handle(Array(game.events[before...]), now: lastUpdate)
                } else {
                    Haptics.impact(.light)
                }
            case .auto:
                game.setAutoUltimate(!game.save.autoUltimate)
                Haptics.impact(.light)
                persist()
            case nil:
                break
            }
            refresh()
            return
        }
        if !challenge.isHidden, challenge.contains(point) {
            game.challenge()
            Haptics.impact(.medium)
            refresh()
        }
    }
}
