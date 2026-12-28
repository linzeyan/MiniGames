import SpriteKit

/// "Puppet Stage" — a glove-puppet show on the temple square. Pick a play
/// (its hero comes with it), pick four starting moves, then walk a branching
/// route of battles, events, temples and shops up to three bosses. Battles
/// are a light card game: take three of the four cards on the table, in the
/// order you choose, and keep the fourth for next turn. Clearing a play opens
/// the next one and the hero's next move; all three open the endless play.
/// No game over: a run that ends goes back to the playbill, and a run left
/// halfway is saved after every stop.
final class PuppetsScene: MiniGameScene {
    enum T {
        static let margin: CGFloat = 20
        static let pillHeight: CGFloat = 32
        static let cardSize = CGSize(width: 82, height: 118)
        static let handSize = CGSize(width: 66, height: 92)
        static let nodeRadius: CGFloat = 25
        static let bossRadius: CGFloat = 34
        /// After the last card of a battle, before the map comes back.
        static let battleEnd: TimeInterval = 0.9
        static let demoStep: TimeInterval = 0.55
        /// The demo lingers on screens worth reading.
        static let demoRead: TimeInterval = 1.6
    }

    enum Phase {
        case plays
        case heroes
        case cards(hero: String)
        case map
        case battle(PuppetsBattle, node: Int)
        case event(node: Int)
        case temple(node: Int, removing: Bool)
        case shop(node: Int)
        case result(RunEnd)
    }

    struct RunEnd {
        let won: Bool
        let play: String
        let hero: String
        let fame: Int
        let round: Int
        let unlocked: String?
    }

    enum Tap: Equatable {
        case play(String)
        case startPlay
        case continueRun
        case hero(String)
        case card(String)
        case startRun
        case back
        case node(Int)
        case deck
        case take(Int)
        case skill(Int)
        case useSkill
        case retreat
        case option(Int)
        case pray
        case removing
        case remove(Int)
        case buy(Int)
        case potion
        case leave
        case toPlaybill
    }

    let saves = SaveStore()
    var progress: PuppetsSave
    var phase: Phase = .plays
    var selectedPlay: String?
    var chosenHero: String?
    var chosenCards: [String] = []
    var selectedSkill: Int?
    var targets: [(frame: CGRect, tap: Tap)] = []
    let stage = SKNode()
    let effects = SKNode()
    let cast = SKNode()
    let heroActor = SKSpriteNode()
    let foeActor = SKSpriteNode()
    /// Battle turn last drawn, so a fresh deal pops in once.
    var shownTurn = 0
    /// A finished battle's last moment on screen; input waits.
    var isBusy = false

    // Debug/automation hook: `simctl launch ... -puppets.demo YES` plays by
    // itself (PuppetsBot) — without touch input, the only way to watch a run
    // on a simulator. `-puppets.unlockall YES` opens every play and card
    // without touching the save. `-puppets.round N` drops the run in
    // progress and starts the endless play at round N (the demo picks it),
    // to see the late difficulty curve.
    let isDemo = UserDefaults.standard.bool(forKey: "puppets.demo")
    let unlocksAll = UserDefaults.standard.bool(forKey: "puppets.unlockall")
    let pinnedRound = UserDefaults.standard.integer(forKey: "puppets.round")
    var nextDemoStep: TimeInterval = 0

    override init(size: CGSize) {
        var progress = SaveStore().load(PuppetsSave.self, for: .puppets)
        if let run = progress.run, !run.isWellFormed || UserDefaults.standard.integer(forKey: "puppets.round") > 0 {
            progress.run = nil
        }
        #if DEBUG
        // `-puppets.boss YES` walks the run in progress up to its act's boss,
        // so the boss battle can be shot without playing the act through.
        if UserDefaults.standard.bool(forKey: "puppets.boss"), var run = progress.run, run.layers.count > 1 {
            run.layer = run.layers.count - 2
            run.node = 0
            progress.run = run
        }
        #endif
        self.progress = progress
        super.init(size: size)
        phase = progress.run == nil ? .plays : .map
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var insets: UIEdgeInsets {
        view?.window?.safeAreaInsets
            ?? (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow?.safeAreaInsets ?? .zero
    }

    /// The top of the room left under the Dynamic Island.
    var top: CGFloat { size.height - max(insets.top, 12) }
    var bottom: CGFloat { max(insets.bottom, 12) }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.16, green: 0.06, blue: 0.05, alpha: 1)
        addBackdrop("bg_puppets.jpg")
        // Dims the painted stage so cards and paper read over it.
        let veil = SKShapeNode(rect: CGRect(origin: .zero, size: size))
        veil.fillColor = UIColor(white: 0, alpha: 0.28)
        veil.strokeColor = .clear
        veil.zPosition = -5
        addChild(veil)
        addChild(stage)
        setUpCast()
        effects.zPosition = 50
        addChild(effects)
        render()
    }

    /// GameHostView's restart (never reached: there's no game over) goes
    /// back to the playbill, the run in progress kept.
    override func restart() {
        phase = .plays
        render()
    }

    var ongoing: PuppetsRun? {
        get { progress.run }
        set { progress.run = newValue }
    }

    func persist() {
        saves.save(progress, for: .puppets)
    }

    func isOpen(_ play: String) -> Bool { unlocksAll || PuppetsRules.isOpen(play, progress: progress) }

    func isUnlocked(_ card: String) -> Bool { unlocksAll || PuppetsRules.isUnlocked(card, progress: progress) }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, !isBusy, let point = touches.first?.location(in: self), !isUnderPauseButton(point),
              let target = targets.last(where: { $0.frame.contains(point) }) else { return }
        handle(target.tap)
    }

    func handle(_ tap: Tap) {
        switch tap {
        case .play(let play):
            selectedPlay = play
            AudioManager.shared.play("sfx_card", volume: 0.6)
        case .startPlay: startPlay()
        case .continueRun: phase = .map
        case .hero(let hero):
            chosenHero = hero
            chosenCards = []
            phase = .cards(hero: hero)
        case .card(let card): toggle(card)
        case .startRun: startRun()
        case .back: phase = selectedPlay == PuppetsContent.endless ? .heroes : .plays
        case .node(let index): enter(index)
        case .deck: showDeck()
        case .take(let index): take(index)
        case .skill(let index):
            if selectedSkill == index { useSkill() } else { selectedSkill = index }
        case .useSkill: useSkill()
        case .retreat: retreat()
        case .option(let option): choose(option)
        case .pray: pray()
        case .removing:
            if case .temple(let node, _) = phase { phase = .temple(node: node, removing: true) }
        case .remove(let card): removeCard(card)
        case .buy(let offer): buy(offer)
        case .potion: buyPotion()
        case .leave: leaveShop()
        case .toPlaybill:
            selectedPlay = nil
            phase = .plays
        }
        render()
    }

    // MARK: - Starting a run

    private func startPlay() {
        guard let play = selectedPlay, isOpen(play) else { return }
        AudioManager.shared.play("sfx_card")
        if play == PuppetsContent.endless {
            phase = .heroes
        } else if let hero = PuppetsContent.play(play)?.hero {
            chosenHero = hero
            chosenCards = []
            phase = .cards(hero: hero)
        }
    }

    private func toggle(_ card: String) {
        guard isUnlocked(card) else { return }
        if let index = chosenCards.firstIndex(of: card) {
            chosenCards.remove(at: index)
        } else if chosenCards.count < PuppetsRules.Tuning.startingCards {
            chosenCards.append(card)
        }
        AudioManager.shared.play("sfx_card", volume: 0.5)
        Haptics.impact(.light)
    }

    private func startRun() {
        guard let play = selectedPlay, let hero = chosenHero,
              chosenCards.count == PuppetsRules.Tuning.startingCards else { return }
        // Seed 6: the demo bot clears all three plays with it, so a demo run
        // shows wins, unlocks and every play in turn.
        let seed = isDemo ? 6 : Int(Date().timeIntervalSince1970) % 1_000_000
        ongoing = PuppetsRules.newRun(play: play, hero: hero, cards: chosenCards, seed: seed,
                                      round: play == PuppetsContent.endless ? max(1, pinnedRound) : 1)
        if play == PuppetsContent.endless {
            progress.endlessBest = max(progress.endlessBest, 1)
            onRecord?(progress.record)
        }
        persist()
        phase = .map
        AudioManager.shared.play("sfx_gong")
        Haptics.impact(.medium)
        showBanner(String(localized: "puppets.curtain_up"))
    }

    // MARK: - The map

    private func enter(_ index: Int) {
        guard let run = ongoing, run.choices.contains(index) else { return }
        AudioManager.shared.play("sfx_card")
        switch run.node(index).kind {
        case .battle, .boss:
            guard let battle = run.battle(at: index) else { return }
            selectedSkill = nil
            shownTurn = 0
            phase = .battle(battle, node: index)
            if run.node(index).kind == .boss { AudioManager.shared.play("sfx_gong") }
        case .event: phase = .event(node: index)
        case .temple: phase = .temple(node: index, removing: false)
        case .shop: phase = .shop(node: index)
        }
    }

    /// The deck on GameHostView's text card: every move and what it does.
    private func showDeck() {
        guard let run = ongoing else { return }
        let lines = run.deck.compactMap(PuppetsContent.skill).map { skill in
            let cost = skill.cost == 0 ? String(localized: "puppets.free") : PuppetsStyle.pips(skill.cost)
            return "\(PuppetsText.name(skill.id))（\(cost)）\n" + PuppetsText.describe(skill)
        }
        onShowText?(TextCard(title: String(localized: "puppets.deck.title \(run.deck.count)"),
                             body: lines.joined(separator: "\n\n"),
                             source: PuppetsText.name(run.hero)))
    }

    /// After a stop: on along the map, into the next act, or the curtain.
    func arrive(_ step: PuppetsRun.Step?) {
        guard let step, var run = ongoing else {
            endRun(won: false)
            return
        }
        switch step {
        case .onward:
            persist()
            phase = .map
        case .actCleared:
            persist()
            phase = .map
            AudioManager.shared.play("sfx_gong")
            showBanner(String(localized: "puppets.act_title \(run.act + 1)"))
        case .playCleared:
            if run.isEndless {
                run.nextRound()
                PuppetsRules.unlockNext(for: run.hero, in: &progress)
                progress.endlessBest = max(progress.endlessBest, run.round)
                self.ongoing = run
                onRecord?(progress.record)
                persist()
                phase = .map
                AudioManager.shared.play("sfx_frenzy")
                Haptics.notify(.success)
                showBanner(String(localized: "puppets.round \(run.round)"))
            } else {
                endRun(won: true)
            }
        }
    }

    /// The run is over: a clear opens the next play and the hero's next
    /// move; either way the playbill comes back after the bows.
    private func endRun(won: Bool) {
        guard let run = ongoing else { return }
        var unlocked: String?
        if won {
            if !progress.cleared.contains(run.play) { progress.cleared.append(run.play) }
            unlocked = PuppetsRules.unlockNext(for: run.hero, in: &progress)
            onRecord?(progress.record)
            AudioManager.shared.play("sfx_frenzy")
            Haptics.notify(.success)
        } else {
            AudioManager.shared.play("sfx_gameover")
            Haptics.notify(.warning)
        }
        phase = .result(RunEnd(won: won, play: run.play, hero: run.hero, fame: run.fame, round: run.round,
                               unlocked: unlocked))
        ongoing = nil
        persist()
    }

    // MARK: - Demo

    override func update(_ currentTime: TimeInterval) {
        guard isDemo, !isHeld, !isBusy, currentTime >= nextDemoStep else { return }
        nextDemoStep = currentTime + demoStep()
    }
}
