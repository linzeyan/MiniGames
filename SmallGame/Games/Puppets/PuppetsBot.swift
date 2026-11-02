import Foundation

/// The demo player (`-puppets.demo YES`) and the simulation tests' player.
/// In a battle it takes, each turn, the cards that cost the least blood —
/// every order of them tried on a copy of the hero — and plays a skill when
/// that saves more than the inner strength is worth. On the map it heads for
/// a temple when hurt and a shop when it has silver, and in a shop it buys
/// potions first.
nonisolated enum PuppetsBot {
    enum Move: Equatable {
        case retreat
        case play(Int)
        case take(Int)
    }

    /// One plan for the rest of a turn: the table cards to take, in order.
    private struct Plan {
        let order: [Int]
        let score: Double
        let hpAfter: Int
    }

    /// A turn costing this much blood is worth a retreat, when one is left.
    private static let retreatLoss = 6
    /// What one point of inner strength is worth in blood: kept for later turns.
    private static let qiWorth = 0.8

    // MARK: - Battle

    static func move(in battle: PuppetsBattle) -> Move? {
        guard battle.outcome == .ongoing, battle.remaining > 0 else { return nil }
        let base = plan(battle)
        let loss = battle.hp - base.hpAfter
        let wantsRetreat = battle.taken == 0 && (base.hpAfter <= 0 || loss >= retreatLoss)
        if wantsRetreat, battle.canRetreat { return .retreat }
        var best: (index: Int, gain: Double)?
        for index in battle.hand.indices where battle.canPlay(index) {
            guard let skill = PuppetsContent.skill(battle.hand[index]) else { continue }
            let gain: Double
            if skill.effects.allSatisfy(isUpkeep) {
                // Free draws and inner strength only ever help.
                gain = skill.cost == 0 ? 10 : 0
            } else if skill.effects == [.avoid] {
                let couldRetreat = battle.taken == 0 && !battle.retreatedIntoTurn && battle.retreatsLeft == 0
                gain = wantsRetreat && couldRetreat ? 10 : 0
            } else {
                var trial = battle
                trial.play(index)
                let after = trial.remaining > 0 && trial.turn == battle.turn ? plan(trial).score : score(trial.fighter)
                gain = after - base.score - Double(skill.cost) * qiWorth - Double(skill.silverCost) * 0.2
            }
            if gain >= 1, gain > (best?.gain ?? 0) { best = (index, gain) }
        }
        if let best { return .play(best.index) }
        return base.order.first.map(Move.take)
    }

    private static func isUpkeep(_ effect: PuppetsContent.Effect) -> Bool {
        switch effect {
        case .qi, .draw: true
        default: false
        }
    }

    /// The best order to take the turn's remaining cards in.
    private static func plan(_ battle: PuppetsBattle) -> Plan {
        var best: Plan?
        for order in orders(of: battle.table.count, taking: min(battle.remaining, battle.table.count)) {
            var fighter = battle.fighter
            for index in order {
                _ = fighter.take(battle.table[index])
                if fighter.hp <= 0 { break }
            }
            let score = score(fighter)
            if score > best?.score ?? -.infinity {
                best = Plan(order: order, score: score, hpAfter: fighter.hp)
            }
        }
        // Table indices shift as cards leave; the first move is all that's used.
        return best ?? Plan(order: [], score: score(battle.fighter), hpAfter: battle.hp)
    }

    /// Blood above all; then silver, and a sharp weapon kept for later.
    private static func score(_ fighter: Fighter) -> Double {
        guard fighter.hp > 0 else { return -1000 }
        let edge = fighter.weapon.map { weapon in Double(min(weapon, (fighter.limit ?? 99) - 1)) } ?? 0
        return Double(fighter.hp) + 0.2 * Double(fighter.silver) + 0.3 * edge + 0.5 * Double(fighter.shield)
    }

    private static func orders(of count: Int, taking length: Int) -> [[Int]] {
        guard length > 0 else { return [[]] }
        var result: [[Int]] = []
        func extend(_ prefix: [Int]) {
            if prefix.count == length {
                result.append(prefix)
                return
            }
            for index in 0..<count where !prefix.contains(index) {
                extend(prefix + [index])
            }
        }
        extend([])
        return result
    }

    // MARK: - Map, events, temples, shops

    /// The next node to walk to: a temple when hurt, a shop with silver to
    /// spend, an event over a fight.
    static func choice(in run: PuppetsRun) -> Int? {
        run.choices.max { worth(run.node($0), run) < worth(run.node($1), run) }
    }

    private static func worth(_ node: PuppetsNode, _ run: PuppetsRun) -> Double {
        let hurt = Double(run.maxHp - run.hp) / Double(run.maxHp)
        switch node.kind {
        case .temple: return hurt >= 0.4 ? 4 : 0.5
        case .shop: return run.silver >= PuppetsRules.Tuning.potionPrice + 2 ? 2 + 4 * hurt : 0.2
        case .event: return 1.5
        case .battle, .boss: return 1
        }
    }

    /// The event option worth most, counting blood the hero can actually hold.
    static func option(for event: PuppetsContent.Event, in run: PuppetsRun) -> Int {
        let open = event.options.indices.filter { run.canChoose(event.options[$0]) }
        return open.max { value(event.options[$0], run) < value(event.options[$1], run) } ?? 0
    }

    private static func value(_ option: PuppetsContent.Option, _ run: PuppetsRun) -> Double {
        option.outcomes.reduce(0) { total, outcome in
            switch outcome {
            case .hp(let amount): total + Double(amount > 0 ? min(amount, run.maxHp - run.hp) : amount)
            case .maxHp(let amount): total + 1.5 * Double(amount)
            case .silver(let amount): total + 0.3 * Double(amount)
            case .fame(let amount): total + 0.3 * Double(amount)
            case .card: total + 3
            }
        }
    }

    private static func price(_ card: String) -> Int {
        PuppetsContent.skill(card)?.price ?? .max
    }

    /// Potions first while hurt, then the dearest card still affordable.
    static func shopping(in run: inout PuppetsRun, at index: Int) {
        while run.hp <= run.maxHp - 3, run.buyPotion(at: index) {}
        while let offers = run.node(index).offers,
              let pick = offers.indices.filter({ run.silver >= price(offers[$0]) })
                  .max(by: { price(offers[$0]) < price(offers[$1]) }),
              run.buy(pick, at: index) {}
    }

    // MARK: - Whole runs

    struct RunResult {
        /// Acts won, all rounds counted: 3 is a cleared play.
        let actsCleared: Int
        let roundsCleared: Int
        let hpLeft: Int
    }

    /// A first-time player: takes whichever single card looks best right now
    /// (no planning ahead), never plays a skill or retreats, walks the first
    /// path on offer, picks the first option and buys nothing. The easy
    /// levels are tuned so that even this player gets through them.
    private static func naiveMove(in battle: PuppetsBattle) -> Move? {
        guard battle.outcome == .ongoing, battle.remaining > 0 else { return nil }
        return battle.table.indices.max { first, second in
            var one = battle.fighter, other = battle.fighter
            _ = one.take(battle.table[first])
            _ = other.take(battle.table[second])
            return score(one) < score(other)
        }.map(Move.take)
    }

    /// Plays a run to its end, a cleared play, or `maxRounds` endless rounds;
    /// `naive` plays it as `naiveMove` describes.
    static func playOut(_ start: PuppetsRun, maxRounds: Int = 1, naive: Bool = false) -> RunResult {
        var run = start
        var acts = 0
        var rounds = 0
        while let index = naive ? run.choices.first : choice(in: run) {
            let node = run.node(index)
            var step: PuppetsRun.Step?
            switch node.kind {
            case .battle, .boss:
                guard var battle = run.battle(at: index) else {
                    return RunResult(actsCleared: acts, roundsCleared: rounds, hpLeft: 0)
                }
                while let move = naive ? naiveMove(in: battle) : move(in: battle) {
                    switch move {
                    case .retreat: battle.retreat()
                    case .play(let card): battle.play(card)
                    case .take(let card): battle.take(card)
                    }
                }
                step = run.finish(battle, at: index)
            case .event:
                let event = node.event.flatMap(PuppetsContent.event)
                step = event.flatMap { event in
                    let open = event.options.indices.first { run.canChoose(event.options[$0]) } ?? 0
                    return run.choose(naive ? open : option(for: event, in: run), at: index)
                }
            case .temple:
                step = run.pray(at: index)
            case .shop:
                if !naive { shopping(in: &run, at: index) }
                step = run.leaveShop(at: index)
            }
            switch step {
            case nil: return RunResult(actsCleared: acts, roundsCleared: rounds, hpLeft: 0)
            case .onward?: continue
            case .actCleared?: acts += 1
            case .playCleared?:
                acts += 1
                rounds += 1
                guard rounds < maxRounds, run.isEndless else {
                    return RunResult(actsCleared: acts, roundsCleared: rounds, hpLeft: run.hp)
                }
                run.nextRound()
            }
        }
        return RunResult(actsCleared: acts, roundsCleared: rounds, hpLeft: run.hp)
    }
}
