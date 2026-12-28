import SpriteKit

/// "Capsule Pals" — a corner-shop capsule machine drops a mystery egg, and
/// what hatches grows into one of Taiwan's mountain spirits depending on how
/// it's looked after. Time runs while the app is closed (gently: an absence
/// adds at most two care mistakes, and nothing can end the pet). Feed it,
/// cheer it up, train it, keep it clean and well, put the lamp out at
/// night, and send it up the temple-square arena. No game over: the record
/// is the number of forms in the book.
final class PetScene: MiniGameScene {
    enum T {
        static let margin: CGFloat = 14
        static let saveEvery: TimeInterval = 5
        static let petHeight: CGFloat = 150
        /// One step per old hop's length, and the old hop's height.
        static let petGait = Gait.Style.walk(step: 30, bounce: 8)
        static let buttonHeight: CGFloat = 62
        static let statusHeight: CGFloat = 104
        static let demoStep: TimeInterval = 0.7
        /// A visit of the demo owner, in game time.
        static let demoVisit: TimeInterval = 2 * 3600
    }

    enum Screen: Equatable {
        case room, feed, trainPick, training, playing, arena, dex, release
    }

    enum Tap: Equatable {
        case spin
        case care(PetRules.Action)
        case meal, snack
        case stat(PetContent.Stat)
        case stopNeedle
        case guess(left: Bool)
        case startBout
        case move(PetArena.Move)
        case leaveArena
        case dex
        case dexForm(String)
        case release, confirmRelease
        case close
        /// A card's body: swallows the tap so it doesn't fall to the scrim.
        case nothing
    }

    var save: PetSave
    let saves = SaveStore()
    let calendar = Calendar.current
    private let baseClock: () -> Date
    /// Game time the demo skipped ahead (the nights it sleeps through).
    var skipped: TimeInterval = 0
    func clock() -> Date { baseClock().addingTimeInterval(skipped) }
    var screen: Screen = .room
    var targets: [(frame: CGRect, tap: Tap)] = []
    let room = SKNode()
    let ui = SKNode()
    let effects = SKNode()
    var petNode = SKSpriteNode()
    var petGait = Gait(T.petGait, calm: UIAccessibility.isReduceMotionEnabled)
    var arenaBackdrop: SKSpriteNode?
    var darkness = SKShapeNode()
    /// Input waits while an animation plays out (a turn, a guess).
    var isBusy = false
    /// The room's last drawn state; a tick redraws only when it changes.
    var shownSignature = ""
    var lastTick: TimeInterval = 0
    private var nextSave: TimeInterval = 0
    private var didSettle = false

    /// The latest frame's time, for things started by a tap.
    var frameTime: TimeInterval = 0

    // Mini-games and the arena in progress.
    var trainingStat: PetContent.Stat = .power
    var trainingResult: Int?
    var needleStart: TimeInterval = 0
    var needleOffset = 0.0
    var needle: SKNode?
    var guesses: [Bool] = []
    /// The way the pet just looked (true: left), while a guess is shown.
    var lastLook: Bool?
    var battle: PetArena.Battle?
    var boutStarted = false
    var rng = SeededRandom(seed: UInt64.random(in: 1...UInt64.max))

    // Debug/automation hooks: `simctl launch ... -pet.demo YES` plays by
    // itself (PetBot) — the only way to watch a pet grow on a simulator;
    // `-pet.clock 600` runs game time 600× (a second is ten minutes);
    // `-pet.form pet.owl_legend` shows that form without touching the save;
    // `-pet.arena YES` opens a bout at once; `-pet.away SECONDS` pretends the
    // app was closed that long, for the welcome-back card; `-pet.open
    // dex|feed|train|release` (DEBUG) opens that card.
    let isDemo = UserDefaults.standard.bool(forKey: "pet.demo")
    /// Showing a pinned form or a stand-in arena pet: nothing is saved.
    let isPreview: Bool
    var demoVisit = PetBot.Visit()
    var demoVisitStart: Date = .distantPast
    var nextDemoStep: TimeInterval = 0

    init(size: CGSize, clock: (() -> Date)? = nil) {
        let defaults = UserDefaults.standard
        var save = SaveStore().load(PetSave.self, for: .pet)
        let clock = clock ?? Self.clock(speed: defaults.double(forKey: "pet.clock"), from: save.settledAt)
        let away = defaults.double(forKey: "pet.away")
        if away > 0, save.pet.exists {
            save.settledAt = clock().timeIntervalSince1970 - away
        }
        var preview = false
        if let form = defaults.string(forKey: "pet.form"), PetContent.form(form) != nil {
            save.pet = Self.standIn(form, now: clock())
            save.pet.sick = defaults.bool(forKey: "pet.sick")
            save.settledAt = clock().timeIntervalSince1970
            preview = true
        } else if defaults.bool(forKey: "pet.arena"), PetRules.refusal(.fight, save.pet, daytime: .day) != nil {
            save.pet = Self.standIn(PetContent.teen(.bear), now: clock())
            save.settledAt = clock().timeIntervalSince1970
            preview = true
        }
        self.save = save
        baseClock = clock
        isPreview = preview
        super.init(size: size)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Game time: the real clock, or a sped-up one for the demo that picks
    /// up from the save's last moment, so a relaunch carries on.
    private static func clock(speed: Double, from saved: Double) -> () -> Date {
        guard speed > 1 else { return Date.init }
        let start = Date()
        let anchor = max(start, Date(timeIntervalSince1970: saved))
        return { anchor.addingTimeInterval(Date().timeIntervalSince(start) * speed) }
    }

    /// A healthy, trained pet of `form`, for the debug views.
    private static func standIn(_ form: String, now: Date) -> PetState {
        var pet = PetState.egg(born: now.addingTimeInterval(-3 * 86_400))
        pet.form = form
        pet.hunger = PetGauge(level: 4, clock: 0, empty: 0)
        pet.mood = PetGauge(level: 3, clock: 0, empty: 0)
        pet.weight = PetTuning.baseWeight(pet.stage) + 2
        pet.stats = ["power": 14, "speed": 9, "stamina": 8, "wit": 6]
        pet.wins = 12
        return pet
    }

    var insets: UIEdgeInsets {
        view?.window?.safeAreaInsets
            ?? (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow?.safeAreaInsets ?? .zero
    }

    var top: CGFloat { size.height - max(insets.top, 12) }
    var bottom: CGFloat { max(insets.bottom, 12) }
    var daytime: PetRules.Daytime { PetRules.daytime(at: clock(), calendar: calendar) }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.85, green: 0.8, blue: 0.7, alpha: 1)
        guard !didSettle else { return }
        didSettle = true
        addBackdrop("bg_pet.jpg")
        let arena = addBackdrop("bg_pet_arena.jpg")
        arena.zPosition = -9
        arena.isHidden = true
        arenaBackdrop = arena
        for (layer, depth) in [(room, 0), (ui, 20), (effects, 60)] as [(SKNode, CGFloat)] {
            layer.zPosition = depth
            addChild(layer)
        }
        layOutRoom()
        onRecord?(save.record)
        settleNow(welcome: true)
        // The hook's bout ignores the hour, so the arena can be shot at night.
        if UserDefaults.standard.bool(forKey: "pet.arena") { openArena(anyTime: true) }
        #if DEBUG
        // simctl can't tap, so the cards are opened for screenshots.
        switch UserDefaults.standard.string(forKey: "pet.open") {
        case "dex": screen = .dex
        case "feed": screen = .feed
        case "train": screen = .trainPick
        case "release": screen = .release
        case "cheer": run(.repeatForever(.sequence([.wait(forDuration: 2), .run { [weak self] in self?.cheer() }])))
        default: break
        }
        #endif
        render()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(appWillLeave),
                           name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(appDidReturn),
                           name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    override func willMove(from view: SKView) {
        persist()
    }

    // MARK: - Time

    /// Brings the pet up to now. After an absence the player gets a card of
    /// what happened instead of a burst of sounds.
    func settleNow(welcome: Bool) {
        let settled = PetRules.settle(&save, now: clock(), calendar: calendar)
        if !settled.discovered.isEmpty { onRecord?(save.record) }
        let wasAway = settled.away > PetTuning.away
        if welcome, wasAway, save.pet.exists, !isDemo, !isPreview {
            showWelcome(settled)
        } else if !settled.events.isEmpty {
            react(to: settled.events, quietly: wasAway)
        }
        if !settled.events.isEmpty { persist() }
    }

    private func showWelcome(_ settled: PetRules.Settled) {
        var lines: [String] = []
        for event in settled.events {
            switch event {
            case .hatched: lines.append(String(localized: "pet.welcome.hatched"))
            case .evolved(_, let form): lines.append(String(localized: "pet.welcome.grew \(PetText.name(form))"))
            case .fellSick: lines.append(String(localized: "pet.welcome.sick"))
            default: break
            }
        }
        let poops = settled.events.filter { $0 == .pooped }.count
        if poops > 0 { lines.append(String(localized: "pet.welcome.poops \(poops)")) }
        let mistakes = settled.events.filter { if case .mistake = $0 { true } else { false } }.count
        if mistakes > 0 { lines.append(String(localized: "pet.welcome.mistakes \(mistakes)")) }
        if lines.isEmpty { lines.append(String(localized: "pet.welcome.fine")) }
        onShowText?(TextCard(title: String(localized: "pet.welcome.title \(PetText.name(save.pet.form))"),
                             body: lines.joined(separator: "\n"),
                             source: String(localized: "pet.welcome.source \(PetText.span(settled.away))")))
    }

    @objc private func appWillLeave() {
        persist()
    }

    @objc private func appDidReturn() {
        settleNow(welcome: true)
        render()
    }

    func persist() {
        guard !isPreview else { return }
        saves.save(save, for: .pet)
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "pet.dumpSave"),
           let raw = UserDefaults.standard.data(forKey: SaveStore.key(for: .pet)) {
            NSLog("PET_SAVE %@", String(data: raw, encoding: .utf8) ?? "")
        }
        #endif
    }

    override func update(_ currentTime: TimeInterval) {
        let dt = frameTime > 0 ? min(currentTime - frameTime, 0.25) : 0
        frameTime = currentTime
        if screen == .training { moveNeedle(currentTime) }
        guard !isHeld else { return }
        stepPet(dt: dt)
        if currentTime - lastTick >= 1 {
            lastTick = currentTime
            settleNow(welcome: false)
            if roomSignature != shownSignature { render() }
        }
        if currentTime >= nextSave {
            nextSave = currentTime + T.saveEvery
            persist()
        }
        if isDemo, !isBusy, currentTime >= nextDemoStep {
            nextDemoStep = currentTime + demoStep(now: currentTime)
        }
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, !isBusy, let point = touches.first?.location(in: self),
              !isUnderPauseButton(point) else { return }
        if screen == .training {
            handle(.stopNeedle)
            return
        }
        guard let target = targets.last(where: { $0.frame.contains(point) }) else { return }
        handle(target.tap)
    }

    func handle(_ tap: Tap) {
        switch tap {
        case .spin: spin()
        case .care(let action): care(action)
        case .meal: feed(snack: false)
        case .snack: feed(snack: true)
        case .stat(let stat): startTraining(stat)
        case .stopNeedle: stopNeedle()
        case .guess(let left): guess(left: left)
        case .startBout: startBout()
        case .move(let move): playTurn(move)
        case .leaveArena: leaveArena()
        case .dex: screen = .dex
        case .dexForm(let form): showForm(form)
        case .release: screen = .release
        case .confirmRelease: release()
        case .close: screen = .room
        case .nothing: break
        }
        render()
    }

    func announce(_ text: String, color: UIColor = .white, high: Bool = false) {
        effects.childNode(withName: "banner")?.removeFromParent()
        // Over an open card the banner sits on the dimmed status card, where
        // no card reaches; in the room and the arena it keeps its usual spot.
        let overCard = screen != .room && screen != .arena
        let y = overCard ? top - 100 : high ? size.height * 0.64 : bottom + 2 * T.buttonHeight + 60
        let banner = PetStyle.banner(text, at: CGPoint(x: size.width / 2, y: y), color: color)
        banner.name = "banner"
        effects.addChild(banner)
    }
}
