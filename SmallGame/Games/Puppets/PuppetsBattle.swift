import Foundation

/// One card of a battle's deck (場面牌): a monster to fight, a weapon to take
/// up, a potion or some silver.
nonisolated struct FieldCard: Codable, Equatable, Hashable {
    enum Kind: String, Codable {
        case monster, weapon, potion, silver
    }

    let kind: Kind
    let id: String
    let value: Int

    var isBoss: Bool { id.hasPrefix("boss.") }

    var isKnown: Bool {
        switch kind {
        case .monster: PuppetsContent.monsters.contains(id) || PuppetsContent.bosses.contains(id)
        case .weapon, .potion, .silver: PuppetsContent.props.contains(id)
        }
    }
}

/// The hero's side of a fight, everything one card can change: blood, the
/// weapon and how blunt it's got, the turn's potion and the skills still in
/// effect. Small and array-free, so the demo bot can try every order of a
/// turn's cards on a copy.
nonisolated struct Fighter: Equatable {
    /// What taking one card did, for the scene to show.
    enum Taken: Equatable {
        /// Damage after weapon and shield; `blocked` is what the shield took.
        case fought(damage: Int, withWeapon: Bool, blocked: Int)
        case armed
        /// 0 when it was a second potion this turn, poured away.
        case healed(Int)
        case looted(Int)
    }

    var hp: Int
    var maxHp: Int
    var silver: Int
    /// The weapon's own value plus any honing; nil bare-handed.
    var weapon: Int?
    /// The last monster the weapon felled: from then on it only bites
    /// weaker ones (兵器越打越鈍). nil while it's fresh.
    var limit: Int?
    var shield = 0
    var nextWeaken = 0
    var turnWeaken = 0
    var potionUsed = false
    var everyPotion = false
    var silverBonus = 0

    init(hp: Int, maxHp: Int, silver: Int) {
        self.hp = hp
        self.maxHp = maxHp
        self.silver = silver
    }

    /// A monster as strong as it is after this turn's weakening.
    func strength(of card: FieldCard) -> Int { max(0, card.value - turnWeaken - nextWeaken) }

    /// Whether the weapon in hand still bites a monster this strong.
    func weaponBites(_ strength: Int) -> Bool {
        guard weapon != nil, strength > 0 else { return false }
        return limit.map { strength < $0 } ?? true
    }

    /// The damage a card would do now, before the shield.
    func damage(from card: FieldCard) -> Int {
        guard card.kind == .monster else { return 0 }
        let strength = strength(of: card)
        return weaponBites(strength) ? max(0, strength - (weapon ?? 0)) : strength
    }

    /// The hp a potion would give now: only the turn's first one counts.
    func healing(from card: FieldCard) -> Int {
        guard card.kind == .potion, !potionUsed || everyPotion else { return 0 }
        return min(card.value, maxHp - hp)
    }

    mutating func take(_ card: FieldCard) -> Taken {
        switch card.kind {
        case .monster:
            let strength = strength(of: card)
            let bites = weaponBites(strength)
            var damage = bites ? max(0, strength - (weapon ?? 0)) : strength
            if bites { limit = strength }
            nextWeaken = 0
            let blocked = min(shield, damage)
            shield -= blocked
            damage -= blocked
            hp -= damage
            return .fought(damage: damage, withWeapon: bites, blocked: blocked)
        case .weapon:
            weapon = card.value
            limit = nil
            return .armed
        case .potion:
            let healed = healing(from: card)
            potionUsed = true
            hp += healed
            return .healed(healed)
        case .silver:
            let loot = card.value + silverBonus
            silver += loot
            return .looted(loot)
        }
    }

    mutating func heal(_ amount: Int) { hp = min(maxHp, hp + amount) }

    mutating func newTurn() {
        turnWeaken = 0
        potionUsed = false
        everyPotion = false
    }
}

/// A battle: Scoundrel-style turns over a deck of field cards. Each turn
/// deals the table up to four; the hero takes any three, one by one, in the
/// order they choose, and the fourth waits for the next turn. Skills cost
/// inner strength and can be played at any time. Once a battle the hero can
/// retreat (避戰), sliding all four under the deck — but never two turns
/// running. The battle is won when the deck and table are empty, lost when
/// blood runs out.
nonisolated struct PuppetsBattle {
    enum Outcome: Equatable {
        case ongoing, won, lost
    }

    private(set) var pile: [FieldCard]
    private(set) var table: [FieldCard] = []
    private(set) var fighter: Fighter
    private(set) var qi: Int
    private(set) var fameGained = 0
    /// Cards the turn takes: three while the deck lasts, then all that's left.
    private(set) var quota = 0
    private(set) var taken = 0
    private(set) var turn = 0
    private(set) var retreatsLeft: Int
    /// This turn was dealt by a retreat, so the next can't be.
    private(set) var retreatedIntoTurn = false
    private(set) var skippedThisTurn = false
    private(set) var skillsThisTurn = 0
    private(set) var hand: [String] = []
    private(set) var drawPile: [String]
    private(set) var discard: [String] = []
    private(set) var outcome: Outcome = .ongoing
    private var rng: SeededRandom

    init(cards: [FieldCard], hp: Int, maxHp: Int, silver: Int, deck: [String], seed: Int) {
        pile = cards
        fighter = Fighter(hp: hp, maxHp: maxHp, silver: silver)
        qi = PuppetsRules.Tuning.qi
        retreatsLeft = PuppetsRules.Tuning.retreats
        rng = SeededRandom(seed: UInt64(seed) &* 0x9E37_79B9 &+ 1)
        drawPile = deck.shuffled(using: &rng)
        draw(PuppetsRules.Tuning.openingHand)
        beginTurn()
    }

    var hp: Int { fighter.hp }
    var silver: Int { fighter.silver }

    /// Cards still to take this turn.
    var remaining: Int { max(0, quota - taken) }

    var canRetreat: Bool {
        outcome == .ongoing && taken == 0 && retreatsLeft > 0 && !retreatedIntoTurn && !pile.isEmpty
    }

    // MARK: - Turns

    private mutating func beginTurn() {
        turn += 1
        if turn > 1 { draw(1) }
        while table.count < PuppetsRules.Tuning.tableSize, !pile.isEmpty {
            table.append(pile.removeFirst())
        }
        quota = pile.isEmpty ? table.count : PuppetsRules.Tuning.tableSize - 1
        taken = 0
        skippedThisTurn = false
        skillsThisTurn = 0
        fighter.newTurn()
        if table.isEmpty { outcome = .won }
    }

    private mutating func endTurnIfDone() {
        guard outcome == .ongoing, taken >= quota else { return }
        retreatedIntoTurn = false
        beginTurn()
    }

    /// Takes the table's card at `index`; nil when that isn't allowed.
    @discardableResult
    mutating func take(_ index: Int) -> Fighter.Taken? {
        guard outcome == .ongoing, table.indices.contains(index), taken < quota else { return nil }
        let card = table.remove(at: index)
        let result = fighter.take(card)
        taken += 1
        if fighter.hp <= 0 {
            outcome = .lost
        } else {
            endTurnIfDone()
        }
        return result
    }

    /// Slides the table under the deck and deals a fresh one.
    @discardableResult
    mutating func retreat() -> Bool {
        guard canRetreat else { return false }
        pile += table
        table = []
        retreatsLeft -= 1
        beginTurn()
        retreatedIntoTurn = true
        return true
    }

    // MARK: - Skills

    /// Only the turn's own draw shuffles the used cards back in: a free
    /// card that draws could otherwise draw itself again, forever.
    private mutating func draw(_ count: Int, reshuffle: Bool = true) {
        for _ in 0..<count where hand.count < PuppetsRules.Tuning.handLimit {
            if drawPile.isEmpty, reshuffle {
                drawPile = discard.shuffled(using: &rng)
                discard = []
            }
            guard !drawPile.isEmpty else { return }
            hand.append(drawPile.removeFirst())
        }
    }

    /// The monster a `slay(n)` would fell: the weakest on the table, if it's
    /// n or weaker.
    func slayTarget(_ limit: Int) -> Int? {
        let monsters = table.indices.filter { table[$0].kind == .monster }
        guard let weakest = monsters.min(by: { table[$0].value < table[$1].value }),
              fighter.strength(of: table[weakest]) <= limit else { return nil }
        return weakest
    }

    /// Affordable, and every effect has something to work on: a weapon to
    /// hone, a monster to fell, a card left to skip.
    func canPlay(_ handIndex: Int) -> Bool {
        guard outcome == .ongoing, hand.indices.contains(handIndex),
              let skill = PuppetsContent.skill(hand[handIndex]),
              qi >= skill.cost, fighter.silver >= skill.silverCost else { return false }
        return skill.effects.allSatisfy { effect in
            switch effect {
            case .hone, .sharpen: fighter.weapon != nil
            case .slay(let limit): slayTarget(limit) != nil && taken < quota
            case .skip: !skippedThisTurn && taken < quota
            default: true
            }
        }
    }

    @discardableResult
    mutating func play(_ handIndex: Int) -> Bool {
        guard canPlay(handIndex), let skill = PuppetsContent.skill(hand[handIndex]) else { return false }
        qi -= skill.cost
        fighter.silver -= skill.silverCost
        discard.append(hand.remove(at: handIndex))
        for effect in skill.effects {
            apply(effect)
        }
        skillsThisTurn += 1
        endTurnIfDone()
        return true
    }

    private mutating func apply(_ effect: PuppetsContent.Effect) {
        switch effect {
        case .weaken(let amount): fighter.nextWeaken += amount
        case .weakenTurn(let amount): fighter.turnWeaken += amount
        case .combo(let amount): fighter.nextWeaken += amount + skillsThisTurn
        case .skip:
            skippedThisTurn = true
            quota -= 1
        case .heal(let amount): fighter.heal(amount)
        case .shield(let amount): fighter.shield += amount
        case .silver(let amount): fighter.silver += amount
        case .silverBonus(let amount): fighter.silverBonus += amount
        case .sharpen: fighter.limit = nil
        case .hone(let amount): fighter.weapon = fighter.weapon.map { $0 + amount }
        case .avoid: retreatsLeft += 1
        case .qi(let amount): qi += amount
        case .draw(let count): draw(count, reshuffle: false)
        case .everyPotion: fighter.everyPotion = true
        case .slay(let limit):
            if let target = slayTarget(limit) {
                table.remove(at: target)
                taken += 1
            }
        case .fame(let amount): fameGained += amount
        }
    }
}
