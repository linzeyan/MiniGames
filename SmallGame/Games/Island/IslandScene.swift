import SpriteKit

/// "Island Tycoon" — a round-the-island property game on one phone. Set the
/// table (one or two people, one to seven computers, characters, a map),
/// then roll, walk, buy and collect rent. Computers play at double speed,
/// with buttons to go faster or skip ahead to the next person; two people
/// pass the phone between them on a full-screen card. The record is cycles
/// cleared — a person coming first — and it sets how sharp the computers
/// are, how lean you start and what's unlocked. A game in progress is
/// saved whole, so leaving never loses it.
final class IslandScene: MiniGameScene {
    private typealias Rules = IslandRules
    private typealias Game = IslandRules.Game
    private typealias Event = IslandRules.Event

    private enum T {
        /// Computers play this many times a person's pace, or
        /// `fastPace` fast-forwarded.
        static let computerPace = 2.0
        static let fastPace = 4.0
        static let promptHeight: CGFloat = 124
        /// Debug stand-ins: how long a prompt shows before the computer
        /// answers it for the person, and the pause before the next demo.
        static let watchPause: TimeInterval = 1.1
        static let demoPick: TimeInterval = 1.5
        static let demoReplay: TimeInterval = 6
    }

    private enum Phase {
        case setup
        case playing
        case over
    }

    private var cycle: Int
    private let saves = SaveStore()
    private var save: IslandSave
    private var game: Game?
    private var phase = Phase.setup
    private var isFast = false
    /// The pace the running animation was built at; fast-forward pressed
    /// mid-turn speeds the table up by the difference, at once.
    private var pace = 1.0
    /// The person (round, seat) who has taken the phone this turn.
    private var handedOver: (round: Int, seat: Int)?
    private var rng: SeededRandom = {
        // Debug/automation hook: `simctl launch ... -island.seed 1` replays
        // the same dice every launch.
        let pinned = UserDefaults.standard.integer(forKey: "island.seed")
        return SeededRandom(seed: pinned > 0 ? UInt64(pinned) : UInt64.random(in: 1...UInt64.max))
    }()

    private var table: IslandTable?
    private var prompt: IslandPrompt?
    private var speedBar: IslandSpeedBar?
    private var sheet: IslandSetupSheet?
    private var handover: IslandHandover?
    private var result: ResultBar?

    // Debug/automation hooks: `-island.demo YES` seats eight computers and
    // plays the whole game at once to its results, then deals another;
    // `-island.watch YES` keeps the table as set up but lets the computer
    // play the people's turns at a person's pace, prompts and all — without
    // touch input, the only ways to watch a game on a simulator.
    // `-island.fresh YES` ignores a saved game; `-island.humans N`,
    // `-island.computers N` and `-island.map N` preset the table.
    private let isDemo = UserDefaults.standard.bool(forKey: "island.demo")
    private let isWatch = UserDefaults.standard.bool(forKey: "island.watch")

    /// `cycle` is the record, cycles cleared. Debug/automation hook:
    /// `simctl launch ... -island.cycle 3` plays as if three were cleared.
    init(size: CGSize, cycle: Int) {
        // Launch arguments arrive as strings: `integer(forKey:)` parses them,
        // `object(forKey:) as? Int` wouldn't.
        let defaults = UserDefaults.standard
        func pinned(_ key: String) -> Int? { defaults.object(forKey: key) == nil ? nil : defaults.integer(forKey: key) }
        self.cycle = pinned("island.cycle") ?? cycle
        save = SaveStore().load(IslandSave.self, for: .island)
        if let humans = pinned("island.humans") { save.setup.humans = humans }
        if let computers = pinned("island.computers") { save.setup.computers = computers }
        if let map = pinned("island.map"), IslandContent.maps.indices.contains(map) {
            save.setup.map = IslandContent.maps[map].id
        }
        save.setup = save.setup.clamped
        if defaults.bool(forKey: "island.fresh") { save.game = nil }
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

    private var topY: CGFloat { size.height - max(insets.top, 20) }

    private var promptRect: CGRect {
        CGRect(x: 14, y: max(insets.bottom, 12) + 10, width: size.width - 28, height: T.promptHeight)
    }

    private var people: Int { game?.players.filter(\.isHuman).count ?? 0 }

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.62, green: 0.84, blue: 0.86, alpha: 1)
        addBackdrop("bg_island.jpg")
        if isDemo {
            startDemo()
        } else if let saved = save.game?.restored() {
            play(saved)
        } else {
            showSetup()
        }
    }

    override func willMove(from view: SKView) {
        persist()
    }

    /// GameHostView's restart (never reached: there's no game-over card)
    /// deals a new game at the same table.
    override func restart() {
        startGame()
    }

    // MARK: - Before and after a game

    private func showSetup() {
        clearTable()
        phase = .setup
        let height = IslandSetupSheet.height(humans: 2)
        let middle = (topY + max(insets.bottom, 12)) / 2
        let sheet = IslandSetupSheet(sheet: CGRect(x: 12, y: middle - height / 2, width: size.width - 24,
                                                   height: height), setup: save.setup, cycle: cycle)
        addChild(sheet)
        self.sheet = sheet
        if isWatch {
            run(.sequence([.wait(forDuration: T.demoPick), .run { [weak self] in self?.startGame() }]),
                withKey: "watch")
        }
    }

    private func startGame() {
        if let sheet { save.setup = sheet.setup }
        play(Rules.newGame(save.setup, cycle: cycle, using: &rng))
        persist()
    }

    /// Eight computers, the whole game at once: straight to the results.
    private func startDemo() {
        var setup = save.setup
        setup.humans = 1
        setup.computers = Rules.maxPlayers - 1
        var game = Rules.newGame(setup, cycle: cycle, using: &rng)
        game.players[0].isHuman = false
        game.players[0].level = IslandAI.level(forCycle: cycle)
        game.players[0].cash = Rules.computerCash
        IslandAI.playComputers(&game, using: &rng)
        play(game)
    }

    private func clearTable() {
        removeAction(forKey: "watch")
        for node in [table, prompt, speedBar, sheet, handover, result] as [SKNode?] {
            node?.removeFromParent()
        }
        table = nil
        prompt = nil
        speedBar = nil
        sheet = nil
        handover = nil
        result = nil
    }

    /// Lays out the table for `game` and carries on from wherever it is.
    private func play(_ game: Game) {
        clearTable()
        phase = .playing
        self.game = game
        handedOver = nil
        let table = IslandTable(game: game, width: size.width, topY: topY, floor: promptRect.maxY)
        addChild(table)
        self.table = table
        next()
    }

    private func finish() {
        guard let game, let winner = game.winner, let table else { return }
        phase = .over
        prompt?.removeFromParent()
        prompt = nil
        speedBar?.removeFromParent()
        speedBar = nil
        table.sync(game)
        save.game = nil
        var line = String(localized: "island.cycles \(cycle)")
        if let record = Rules.record(after: game, cycle: cycle) {
            onRecord?(record)
            cycle = record
            line = unlockNote(cycle: record)
        }
        table.redraw(lit: winner, line: line)
        persist()
        let isCheer = game.players[winner].isHuman || people == 0
        let text = people == 0 || (people == 2 && isCheer) ? String(localized: "island.winner \(table.names[winner])")
            : String(localized: isCheer ? "island.won" : "island.lost")
        if people > 0 {
            AudioManager.shared.play(isCheer ? "sfx_frenzy" : "sfx_gameover")
            Haptics.notify(isCheer ? .success : .warning)
        }
        let result = ResultBar(text, color: isCheer ? IslandStyle.accent : IslandStyle.ink,
                               at: CGPoint(x: size.width / 2, y: promptRect.maxY - 30),
                               buttonY: promptRect.minY + 34, style: IslandStyle.versus,
                               changeTitle: String(localized: "island.change_setup"))
        addChild(result)
        self.result = result
        if isDemo {
            run(.sequence([.wait(forDuration: T.demoReplay), .run { [weak self] in self?.startDemo() }]),
                withKey: "watch")
        }
    }

    /// Cycles cleared, and what this one opens: a character, a map.
    private func unlockNote(cycle: Int) -> String {
        var opened = IslandContent.Character.allCases.filter { $0.unlockCycle == cycle }.map(IslandStyle.name(of:))
        opened += IslandContent.maps.indices.filter { IslandContent.maps[$0].unlockCycle == cycle }
            .map(IslandStyle.name(ofMap:))
        let cleared = String(localized: "island.cycles \(cycle)")
        guard !opened.isEmpty else { return cleared }
        return cleared + "　" + String(localized: "island.unlocked \(opened.joined(separator: "、"))")
    }

    /// The demo's games are thrown away; a real one is saved as it stands.
    private func persist() {
        guard !isDemo else { return }
        if phase == .playing, let game { save.game = IslandSave.SavedGame(game) }
        saves.save(save, for: .island)
    }

    // MARK: - Turns

    /// The next thing to happen: a person's question, or the computer's move.
    private func next() {
        guard phase == .playing, var game, let table else { return }
        if game.isOver {
            finish()
            return
        }
        table.sync(game)
        if game.current.isHuman {
            speedBar?.removeFromParent()
            speedBar = nil
            persist()
            if people == 2, game.phase == .roll, handedOver.map({ $0 != (game.round, game.turn) }) ?? true {
                showHandover()
            } else {
                ask()
            }
            return
        }
        if speedBar == nil, people > 0 {
            let bar = IslandSpeedBar(centerX: size.width / 2, y: promptRect.midY, isFast: isFast)
            bar.zPosition = 20
            addChild(bar)
            speedBar = bar
        }
        let events = IslandAI.step(&game, using: &rng)
        self.game = game
        animate(events, pace: isFast ? T.fastPace : T.computerPace)
    }

    private func animate(_ events: [Event], pace: Double) {
        self.pace = pace
        table?.speed = 1
        table?.animate(events, pace: pace) { [weak self] in self?.next() }
    }

    private func showHandover() {
        guard let game, let table else { return }
        let card = IslandHandover(size: size, name: table.names[game.turn], color: IslandStyle.seatColors[game.turn])
        addChild(card)
        handover = card
        if isWatch {
            run(.sequence([.wait(forDuration: T.watchPause), .run { [weak self] in self?.takePhone() }]),
                withKey: "watch")
        }
    }

    private func takePhone() {
        guard let game else { return }
        removeAction(forKey: "watch")
        handover?.removeFromParent()
        handover = nil
        handedOver = (game.round, game.turn)
        ask()
    }

    /// The question the person whose turn it is answers at the bottom.
    private func ask() {
        guard let game, let table else { return }
        prompt?.removeFromParent()
        prompt = nil
        guard let prompt = IslandPrompt.question(for: game, names: table.names, in: promptRect) else { return }
        prompt.zPosition = 20
        addChild(prompt)
        self.prompt = prompt
        table.pulse(game.turn)
        if isWatch {
            run(.sequence([.wait(forDuration: T.watchPause), .run { [weak self] in self?.answerForPerson() }]),
                withKey: "watch")
        }
    }

    /// `-island.watch`: the sharpest computer answers in the person's place.
    private func answerForPerson() {
        guard var game else { return }
        game.players[game.turn].level = IslandAI.levels.upperBound
        let yes = game.phase == .roll || IslandAI.decide(game, using: &rng)
        // The reroll prompt's main button is "go", the reroll the other one.
        answer(game.phase == .reroll ? !yes : yes)
    }

    /// The person's answer: the main button (roll, go, buy, upgrade) or the
    /// other one.
    private func answer(_ isMain: Bool) {
        guard var game, game.current.isHuman else { return }
        removeAction(forKey: "watch")
        prompt?.removeFromParent()
        prompt = nil
        let events: [Event]
        switch game.phase {
        case .roll: events = game.roll(using: &rng)
        case .reroll: events = game.decide(!isMain, using: &rng)
        case .buy, .upgrade: events = game.decide(isMain, using: &rng)
        case .over: return
        }
        Haptics.impact(.light)
        self.game = game
        persist()
        animate(events, pace: 1)
    }

    /// Straight on to the next person's turn, no animation.
    private func skipAhead() {
        guard var game, !game.current.isHuman else { return }
        IslandAI.playComputers(&game, using: &rng)
        self.game = game
        next()
    }

    // MARK: - Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !isHeld, let point = touches.first?.location(in: self), !isUnderPauseButton(point) else { return }
        switch phase {
        case .setup:
            if sheet?.action(at: point) == .start { startGame() }
        case .over:
            switch result?.choice(at: point) {
            case .again: startGame()
            case .change: showSetup()
            case nil: break
            }
        case .playing:
            if let handover {
                if handover.isReady(point) { takePhone() }
            } else if let choice = prompt?.choice(at: point) {
                answer(choice == .yes)
            } else if let choice = speedBar?.choice(at: point) {
                switch choice {
                case .fast:
                    isFast.toggle()
                    speedBar?.setFast(isFast)
                    table?.speed = CGFloat((isFast ? T.fastPace : T.computerPace) / pace)
                case .skip:
                    skipAhead()
                }
            }
        }
    }

    override func update(_ currentTime: TimeInterval) {
        // Freezes the computers' turns and every animation under the pause
        // and instructions overlays.
        speed = isHeld ? 0 : 1
    }
}
