import SpriteKit

extension PuppetsScene {
    // MARK: - Demo

    /// One move of the bot; returns how long to wait before the next.
    func demoStep() -> TimeInterval {
        switch phase {
        case .plays:
            if ongoing != nil {
                handle(.continueRun)
            } else if selectedPlay == nil {
                let open = (PuppetsContent.plays.map(\.id) + [PuppetsContent.endless]).filter(isOpen)
                let next = open.first { !progress.cleared.contains($0) } ?? PuppetsContent.tiger
                handle(.play(pinnedRound > 0 && isOpen(PuppetsContent.endless) ? PuppetsContent.endless : next))
            } else {
                handle(.startPlay)
            }
            return T.demoRead
        case .heroes:
            handle(.hero(PuppetsContent.heroes[0].id))
        case .cards(let hero):
            let open = (PuppetsContent.hero(hero)?.starters ?? []).filter(isUnlocked)
            if chosenCards.count < PuppetsRules.Tuning.startingCards,
               let next = open.first(where: { !chosenCards.contains($0) }) {
                handle(.card(next))
            } else {
                handle(.startRun)
                return T.demoRead
            }
        case .map:
            guard let run = ongoing, let index = PuppetsBot.choice(in: run) else { return T.demoStep }
            handle(.node(index))
            return T.demoRead
        case .battle(let battle, _):
            return demoMove(in: battle)
        case .event(let node):
            guard let run = ongoing, let event = run.node(node).event.flatMap(PuppetsContent.event) else {
                return T.demoStep
            }
            handle(.option(PuppetsBot.option(for: event, in: run)))
            return T.demoRead
        case .temple:
            handle(.pray)
        case .shop(let node):
            guard var run = ongoing else { return T.demoStep }
            PuppetsBot.shopping(in: &run, at: node)
            self.ongoing = run
            persist()
            handle(.leave)
        case .result:
            handle(.toPlaybill)
            return T.demoRead * 2
        }
        return T.demoStep
    }

    private func demoMove(in battle: PuppetsBattle) -> TimeInterval {
        switch PuppetsBot.move(in: battle) {
        case .retreat?: handle(.retreat)
        case .play(let index)?:
            // Shown first, then used: the card's text stays up a beat.
            if selectedSkill == index { handle(.useSkill) } else { handle(.skill(index)); return T.demoRead }
        case .take(let index)?: handle(.take(index))
        case nil: break
        }
        return T.demoStep
    }
}
