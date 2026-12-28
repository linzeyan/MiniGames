import SpriteKit

/// Everything drawn for a game in play: the board with its tiles and
/// tokens, the dice, the standings in the middle, the round and turn pills
/// up top and the notes floating over it all. It draws `shown`, which trails
/// the real game while a turn's events play: each event updates it as its
/// animation lands, so cash never changes before the token gets there.
final class IslandTable: SKNode {
    typealias Game = IslandRules.Game
    typealias Event = IslandRules.Event

    private enum T {
        /// Seconds per tile and per beat at a person's pace.
        static let hop: TimeInterval = 0.17
        static let dice: TimeInterval = 0.5
        static let beat: TimeInterval = 0.45
        static let card: TimeInterval = 1.7
    }

    let board: IslandBoard
    let names: [String]
    private let dice: IslandDice
    private let standings: IslandStandings
    private let notes = SKNode()
    private let roundPill = SKNode()
    private let turnPill = SKNode()
    private let width: CGFloat
    private let topY: CGFloat
    private(set) var shown: Game
    private(set) var isAnimating = false

    /// The board centered between the pills under `topY` and `floor`.
    init(game: Game, width: CGFloat, topY: CGFloat, floor: CGFloat) {
        self.width = width
        self.topY = topY
        shown = game
        names = IslandStyle.names(for: game)
        let tile = Foundation.floor((width - 16) / 8)
        let tall = Foundation.floor(min(tile * 1.5, max(tile, (topY - 96 - floor) / 8)))
        let middle = (topY - 96 + floor) / 2
        board = IslandBoard(origin: CGPoint(x: (width - tile * 8) / 2, y: middle - tall * 4), tileSize: tile,
                            tileHeight: tall, map: game.map)
        dice = IslandDice(side: min(34, tile * 0.72))
        let rowHeight = min(24, (board.middle.height - 64) / CGFloat(game.players.count + 1))
        standings = IslandStandings(width: board.middle.width - 16, rowHeight: rowHeight)
        super.init()
        addChild(board)
        board.placeTokens(game)
        let top = board.middle.maxY
            - max(0, (board.middle.height - 64 - rowHeight * CGFloat(game.players.count + 1)) / 2)
        dice.position = CGPoint(x: board.middle.midX, y: top - 28)
        dice.zPosition = 5
        dice.show(game.dice.count == IslandRules.diceCount ? game.dice : [1, 1, 1])
        addChild(dice)
        standings.position = CGPoint(x: board.middle.midX, y: top - 54)
        standings.zPosition = 5
        addChild(standings)
        notes.zPosition = 45
        for node in [notes, roundPill, turnPill] {
            node.zPosition = max(node.zPosition, 25)
            addChild(node)
        }
        redraw()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Catches the screen up with the real game, mid-animation or not.
    func sync(_ game: Game) {
        removeAction(forKey: "events")
        notes.removeAllChildren()
        isAnimating = false
        shown = game
        dice.show(game.dice.count == IslandRules.diceCount ? game.dice : [1, 1, 1])
        redraw()
    }

    /// Tiles, tokens, standings and pills from `shown`; `lit` overrides
    /// the row lit (the winner), and a finished game shows no turn.
    func redraw(lit: Int? = nil, line: String? = nil) {
        board.showTiles(shown)
        if !isAnimating { board.arrange(shown) }
        let isOver = lit != nil
        standings.show(shown, names: names, lit: lit ?? shown.turn)
        showRound(line)
        showTurn(isOver ? nil : shown.turn)
    }

    func pulse(_ seat: Int) {
        board.token(seat)?.run(.sequence([.scale(to: 1.3, duration: 0.12), .scale(to: 1, duration: 0.12)]))
    }

    // MARK: - Pills

    /// Top left: the round and the map, or `text` after a game.
    private func showRound(_ text: String?) {
        roundPill.removeAllChildren()
        let line = text ?? String(localized: "island.round \(shown.round) \(IslandRules.maxRounds)")
            + " · " + IslandStyle.name(ofMap: shown.map)
        let label = Chrome.label(line, font: Chrome.numberFont(size: 16))
        let pillWidth = min(label.frame.width + 32, width - 112)
        IslandStyle.fit(label, width: pillWidth - 24)
        let y = topY - 26
        let pill = Chrome.plateNode(size: CGSize(width: pillWidth, height: 38), fill: IslandStyle.plate)
        pill.position = CGPoint(x: 16 + pillWidth / 2, y: y)
        label.zPosition = 1
        pill.addChild(label)
        roundPill.addChild(pill)
    }

    /// Under it, whose turn it is, on a plate in their seat color.
    private func showTurn(_ seat: Int?) {
        turnPill.removeAllChildren()
        guard let seat else { return }
        let player = shown.players[seat]
        let text = player.isHuman && shown.players.filter(\.isHuman).count == 1
            ? String(localized: "island.your_turn") : String(localized: "island.turn_of \(names[seat])")
        let label = Chrome.label(text, font: Chrome.numberFont(size: 18))
        let pillWidth = min(label.frame.width + 72, width - 32)
        IslandStyle.fit(label, width: pillWidth - 64)
        let y = topY - 74
        let pill = Chrome.plateNode(size: CGSize(width: pillWidth, height: 44), fill: IslandStyle.seatColors[seat])
        pill.position = CGPoint(x: width / 2, y: y)
        let token = IslandToken(seat: seat, character: player.character, radius: 14)
        token.position = CGPoint(x: -pillWidth / 2 + 24, y: -10)
        label.position = CGPoint(x: 16, y: 0)
        for node in [token, label] as [SKNode] {
            node.zPosition = 1
            pill.addChild(node)
        }
        turnPill.addChild(pill)
    }

    // MARK: - Events

    /// Plays `events` one after another at `pace` (1 = a person's), then
    /// `done`.
    func animate(_ events: [Event], pace: Double, done: @escaping () -> Void) {
        isAnimating = true
        let steps = events.map { action(for: $0, pace: pace) }
        run(.sequence(steps + [.run { [weak self] in
            self?.isAnimating = false
            done()
        }]), withKey: "events")
    }

    private func action(for event: Event, pace: Double) -> SKAction {
        let beat = T.beat / pace
        switch event {
        case .rolled(_, let faces), .rerolled(_, let faces):
            return .sequence([.run { AudioManager.shared.play("sfx_dice") },
                              dice.roll(to: faces, duration: T.dice / pace), .wait(forDuration: beat * 0.4)])
        case let .walked(player, from, steps):
            let tiles = IslandRules.tileCount
            return .sequence([board.walk(seat: player, from: from, steps: steps, hop: T.hop / pace),
                              update { $0.players[player].position = ((from + steps) % tiles + tiles) % tiles }])
        case let .jumped(player, tile):
            return .sequence([note(String(localized: "island.note.ride"), over: player, pace: pace),
                              board.slide(seat: player, to: tile, duration: beat),
                              update { $0.players[player].position = tile }])
        case let .card(_, card):
            return showCard(card, pace: pace)
        case let .waits(player):
            return note(String(localized: "island.note.wait"), over: player, pace: pace)
        case let .blessed(player):
            return note(String(localized: "island.note.blessed"), over: player, pace: pace)
        case let .sat(player):
            return note(String(localized: "island.note.sit"), over: player, pace: pace)
        case let .bankrupt(player):
            return .sequence([note(String(localized: "island.bankrupt"), over: player, pace: pace), update { game in
                game.players[player].isOut = true
                for land in game.holdings.indices where game.holdings[land]?.owner == player {
                    game.holdings[land] = nil
                }
            }])
        case let .round(round):
            return update { $0.round = round }
        case .over:
            return .wait(forDuration: 0)
        default:
            return money(for: event, pace: pace)
        }
    }

    /// The events that move cash, each floating its sum over the token.
    private func money(for event: Event, pace: Double) -> SKAction {
        switch event {
        case let .salary(player, amount):
            return change(player, amount, pace: pace, sound: "sfx_cash") { game in
                game.players[player].cash += amount
                game.players[player].laps += 1
            }
        case let .bought(player, land, price):
            return change(player, -price, pace: pace, sound: "sfx_buy", at: land) { game in
                game.players[player].cash -= price
                game.holdings[land] = IslandRules.Holding(owner: player, level: 1, spent: 0)
            }
        case let .upgraded(player, land, level, cost):
            return change(player, -cost, pace: pace, sound: "sfx_buy", at: land) { game in
                game.players[player].cash -= cost
                game.holdings[land]?.level = level
                game.holdings[land]?.spent += cost
            }
        case let .rent(payer, owner, _, amount), let .paid(payer, owner, amount):
            return transfer(from: payer, to: owner, amount, pace: pace)
        case let .cash(player, amount):
            return change(player, amount, pace: pace, sound: "sfx_cash") { $0.players[player].cash += amount }
        case let .sold(player, land, amount):
            return change(player, amount, pace: pace, sound: "sfx_cash") { game in
                game.players[player].cash += amount
                game.holdings[land] = nil
            }
        default:
            return .wait(forDuration: 0)
        }
    }

    /// Applies a change to the shown game and redraws.
    private func update(_ change: @escaping (inout Game) -> Void) -> SKAction {
        .run { [weak self] in
            guard let self else { return }
            change(&shown)
            redraw()
        }
    }

    private func change(_ player: Int, _ amount: Int, pace: Double, sound: String, at land: Int? = nil,
                        _ apply: @escaping (inout Game) -> Void) -> SKAction {
        .sequence([update(apply), .run { [weak self] in
            AudioManager.shared.play(sound)
            self?.float(amount, over: player, pace: pace)
            if let land { self?.stamp(land, pace: pace) }
        }, .wait(forDuration: T.beat / pace)])
    }

    private func transfer(from payer: Int, to payee: Int, _ amount: Int, pace: Double) -> SKAction {
        .sequence([update { game in
            game.players[payer].cash -= amount
            game.players[payee].cash += amount
        }, .run { [weak self] in
            AudioManager.shared.play("sfx_cash")
            self?.float(-amount, over: payer, pace: pace)
            self?.float(amount, over: payee, pace: pace)
            self?.coins(from: payer, to: payee, pace: pace)
        }, .wait(forDuration: T.beat * 1.2 / pace)])
    }

    /// Rent changing hands: a stream of coins hopping from payer to owner.
    private func coins(from payer: Int, to payee: Int, pace: Double) {
        guard let start = board.token(payer)?.position, let end = board.token(payee)?.position,
              !UIAccessibility.isReduceMotionEnabled else { return }
        let flight = T.beat * 1.1 / pace
        for index in 0..<5 {
            let coin = Chrome.iconNode(.coin, size: 16)
            coin.position = start
            coin.alpha = 0
            notes.addChild(coin)
            let path = CGMutablePath()
            path.move(to: start)
            path.addQuadCurve(to: end, control: CGPoint(x: (start.x + end.x) / 2, y: max(start.y, end.y) + 60))
            let fly = SKAction.follow(path, asOffset: false, orientToPath: false, duration: flight * 0.6)
            fly.timingMode = .easeInEaseOut
            coin.run(.sequence([.wait(forDuration: flight * 0.08 * Double(index)), .fadeIn(withDuration: 0.04), fly,
                                .group([.scale(to: 0.4, duration: 0.08), .fadeOut(withDuration: 0.08)]),
                                .removeFromParent()]))
        }
    }

    /// A lot bought or built on: a dust ring and a bounce at the tile.
    private func stamp(_ land: Int, pace: Double) {
        guard let tile = IslandRules.tiles.firstIndex(of: .land(land)) else { return }
        let frame = board.frame(of: tile)
        let ring = SKShapeNode(circleOfRadius: frame.width * 0.45)
        ring.strokeColor = .white
        ring.lineWidth = 4
        ring.position = CGPoint(x: frame.midX, y: frame.midY)
        ring.setScale(0.4)
        notes.addChild(ring)
        ring.run(.sequence([.group([.scale(to: 1.3, duration: 0.3 / pace), .fadeOut(withDuration: 0.3 / pace)]),
                            .removeFromParent()]))
        let star = Chrome.iconNode(.star, size: 22)
        star.position = CGPoint(x: frame.midX, y: frame.midY)
        star.setScale(0.2)
        notes.addChild(star)
        star.run(.sequence([.scale(to: 1.3, duration: 0.12 / pace), .scale(to: 1, duration: 0.08 / pace),
                            .wait(forDuration: 0.2 / pace), .fadeOut(withDuration: 0.15 / pace), .removeFromParent()]))
    }

    private func float(_ amount: Int, over seat: Int, pace: Double) {
        guard let position = board.token(seat)?.position else { return }
        notes.addChild(IslandNotes.cash(amount, at: CGPoint(x: position.x, y: position.y + 16),
                                        duration: T.beat * 2 / pace))
    }

    private func note(_ text: String, over seat: Int, pace: Double) -> SKAction {
        .sequence([.run { [weak self] in
            guard let self, let position = board.token(seat)?.position else { return }
            notes.addChild(IslandNotes.word(text, color: IslandStyle.sea,
                                            at: CGPoint(x: position.x, y: position.y + 16),
                                            duration: T.beat * 2 / pace))
        }, .wait(forDuration: T.beat / pace)])
    }

    private func showCard(_ card: IslandContent.Card, pace: Double) -> SKAction {
        let node = IslandNotes.card(card, in: board.middle)
        return .sequence([.run { [weak self] in
            node.setScale(0.6)
            node.alpha = 0
            self?.notes.addChild(node)
            node.run(.group([.scale(to: 1, duration: 0.12), .fadeIn(withDuration: 0.12)]))
        }, .wait(forDuration: T.card / pace), .run {
            node.run(.sequence([.fadeOut(withDuration: 0.12), .removeFromParent()]))
        }])
    }
}
