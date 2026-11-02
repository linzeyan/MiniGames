import Foundation
import SwiftUI
import Testing
@testable import SmallGame

/// The route map, a run through it, the progress kept between runs, and
/// the save that carries both.
struct PuppetsRunTests {
    private typealias Rules = PuppetsRules

    // MARK: - The map

    private static let maps: [PuppetsRun] = (1...40).flatMap { seed in
        [PuppetsContent.tiger, PuppetsContent.liao, PuppetsContent.wulin, PuppetsContent.endless].map { play in
            Rules.newRun(play: play, hero: "hero.sister", cards: ["card.stove_ash"], seed: seed)
        }
    }

    /// Three acts of six layers; two or three stops a layer and the boss
    /// alone at the top; every act has a temple and a shop.
    @Test func mapsHaveTheirShape() {
        for run in Self.maps {
            #expect(run.acts.count == 3)
            #expect(run.isWellFormed)
            for act in run.acts {
                #expect(act.layers.count == 6)
                #expect(act.layers.dropLast().allSatisfy { (2...3).contains($0.count) })
                #expect(act.layers.last?.map(\.kind) == [.boss])
                let kinds = act.layers.joined().map(\.kind)
                #expect(kinds.contains(.temple) && kinds.contains(.shop))
                #expect(act.layers[0].allSatisfy { $0.kind == .battle })
            }
        }
    }

    /// Every stop is reachable and leads on, and no two paths cross.
    @Test func pathsReachEveryStopWithoutCrossing() {
        for run in Self.maps {
            for act in run.acts {
                for layer in 0..<act.layers.count - 1 {
                    let edges = act.layers[layer].enumerated().flatMap { index, node in node.links.map { (index, $0) } }
                    #expect(act.layers[layer].allSatisfy { !$0.links.isEmpty })
                    #expect(Set(edges.map(\.1)) == Set(act.layers[layer + 1].indices))
                    for first in edges {
                        for second in edges {
                            #expect(!(first.0 < second.0 && first.1 > second.1), "crossing in layer \(layer)")
                        }
                    }
                }
            }
        }
    }

    /// Battles grow 12, 14, 16 cards; a boss deck holds its boss among the
    /// last four, so the fight builds up to it.
    @Test func battleDecksGrowAndBossesComeLast() {
        for run in Self.maps {
            for (act, entry) in run.acts.enumerated() {
                for node in entry.layers.joined() where node.kind == .battle || node.kind == .boss {
                    let cards = node.cards ?? []
                    #expect(cards.count == Rules.Tuning.deckSize[act])
                    let bosses = cards.indices.filter { cards[$0].isBoss }
                    if node.kind == .boss {
                        #expect(bosses.count == 1)
                        #expect(bosses.first.map { $0 >= cards.count - 4 } ?? false)
                    } else {
                        #expect(bosses.isEmpty)
                    }
                    #expect(cards.allSatisfy { $0.isKnown })
                }
            }
        }
    }

    /// Endless round 5 (levels 127–144) sits further along the curve than
    /// round 1 (55–72): its monsters are about 1.4 times stronger.
    @Test func endlessRoundsGrowStronger() {
        let first = Rules.newRun(play: PuppetsContent.endless, hero: "hero.liao", cards: [], seed: 3)
        let fifth = Rules.newRun(play: PuppetsContent.endless, hero: "hero.liao", cards: [], seed: 3, round: 5)
        func monsterTotal(_ run: PuppetsRun) -> Int {
            run.acts.flatMap(\.layers).joined().compactMap(\.cards).joined()
                .filter { $0.kind == .monster }.reduce(0) { $0 + $1.value }
        }
        let ratio = Double(monsterTotal(fifth)) / Double(monsterTotal(first))
        #expect(ratio > 1.2 && ratio < 1.6, "ratio \(ratio)")
    }

    // MARK: - A run

    private func freshRun(seed: Int = 5) -> PuppetsRun {
        Rules.newRun(play: PuppetsContent.tiger, hero: "hero.sister",
                     cards: ["card.stove_ash", "card.herb_pouch", "card.hide_quilt", "card.climb_tree"], seed: seed)
    }

    /// Walking the map: onward through the layers, the boss opens the next
    /// act, and the third boss clears the play.
    @Test func bossesOpenTheNextActAndTheLastClearsThePlay() {
        var run = freshRun()
        var steps: [PuppetsRun.Step] = []
        while let next = run.choices.first {
            steps.append(run.advance(to: next))
            if steps.last == .playCleared { break }
        }
        #expect(steps.filter { $0 == .actCleared }.count == 2)
        #expect(steps.last == .playCleared)
        #expect(steps.count == 18)
    }

    /// Only the stops the current one leads to can be entered.
    @Test func onlyLinkedStopsCanBeEntered() {
        var run = freshRun()
        _ = run.advance(to: 0)
        let unlinked = run.layers[1].indices.filter { !run.choices.contains($0) }
        for index in unlinked + [99] {
            #expect(run.battle(at: index) == nil)
            #expect(run.advance(to: index) == .onward)
            #expect(run.layer == 0)
        }
    }

    /// A fame threshold or a price the hero can't pay closes an option; an
    /// event never kills.
    @Test func eventOptionsHaveTheirPrice() {
        var run = freshRun()
        let teacher = PuppetsContent.event("event.old_master")!
        #expect(!run.canChoose(teacher.options[0]))
        run.fame = 3
        #expect(run.canChoose(teacher.options[0]))
        let bridge = PuppetsContent.event("event.broken_bridge")!
        #expect(!run.canChoose(bridge.options[1]))
        run.silver = 3
        #expect(run.canChoose(bridge.options[1]))
    }

    @Test func eventsNeverKill() throws {
        var run = freshRun()
        run.hp = 1
        let at = try #require(stop(.event, in: &run))
        let event = try #require(run.node(at).event.flatMap(PuppetsContent.event))
        for option in event.options.indices where run.canChoose(event.options[option]) {
            var chosen = run
            _ = chosen.choose(option, at: at)
            #expect(chosen.hp >= 1)
        }
    }

    /// Every event has an option open to a hero with no fame and no silver,
    /// so no event can leave the hero stuck.
    @Test func everyEventHasAnOptionForEveryone() {
        var broke = freshRun()
        broke.silver = 0
        broke.fame = 0
        for event in PuppetsContent.sharedEvents + PuppetsContent.playEvents {
            #expect(event.options.contains { broke.canChoose($0) }, "\(event.id)")
        }
    }

    /// Walks the map until a stop of `kind` is one of the choices; its index.
    private func stop(_ kind: PuppetsNode.Kind, in run: inout PuppetsRun) -> Int? {
        for _ in 0..<5 {
            if let found = run.choices.first(where: { run.node($0).kind == kind }) { return found }
            guard let next = run.choices.first else { return nil }
            _ = run.advance(to: next)
        }
        return nil
    }

    @Test func templeHealsHalfOrTakesACard() throws {
        for seed in 1...20 {
            var run = freshRun(seed: seed)
            guard let at = stop(.temple, in: &run) else { continue }
            run.hp = 4
            var praying = run
            _ = praying.pray(at: at)
            #expect(praying.hp == 14)
            var vowing = run
            _ = vowing.removeCard(0, at: at)
            #expect(vowing.deck == ["card.herb_pouch", "card.hide_quilt", "card.climb_tree"])
            vowing.deck = ["card.herb_pouch", "card.hide_quilt"]
            #expect(!vowing.canRemoveCard)
            return
        }
        Issue.record("no temple within reach in 20 seeds")
    }

    /// A bought card leaves the shelf for good, so a reloaded shop can't
    /// sell it twice.
    @Test func shopSellsEachCardOnce() throws {
        for seed in 1...20 {
            var run = freshRun(seed: seed)
            guard let at = stop(.shop, in: &run) else { continue }
            run.silver = 30
            let offers = try #require(run.node(at).offers)
            let price = try #require(PuppetsContent.skill(offers[0])?.price)
            let bought = run.buy(0, at: at)
            #expect(bought)
            #expect(run.silver == 30 - price)
            #expect(run.deck.last == offers[0])
            #expect(run.node(at).offers == Array(offers.dropFirst()))
            run.hp = 10
            let drank = run.buyPotion(at: at)
            #expect(drank)
            #expect(run.hp == 10 + Rules.Tuning.potionHeal)
            #expect(run.node(at).potions == Rules.Tuning.shopPotions - 1)
            return
        }
        Issue.record("no shop within reach in 20 seeds")
    }

    @Test func runSurvivesSavingWhole() throws {
        let run = freshRun()
        let data = try JSONEncoder().encode(PuppetsSave(cleared: [], unlockedCards: [], endlessBest: 0, run: run))
        #expect(data.count < 64 * 1024, "\(data.count) bytes")
        let back = try JSONDecoder().decode(PuppetsSave.self, from: data)
        #expect(back.run == run)
    }

    // MARK: - Progress

    /// Five starting cards are open from the start; each clear opens the
    /// next, in order, until all eight are.
    @Test func clearsUnlockStartingCardsInOrder() {
        var progress = PuppetsSave.initial
        let hero = PuppetsContent.hero("hero.liao")!
        #expect(hero.starters.filter { Rules.isUnlocked($0, progress: progress) }.count == 5)
        #expect(!Rules.isUnlocked(hero.starters[5], progress: progress))
        #expect(Rules.unlockNext(for: hero.id, in: &progress) == hero.starters[5])
        #expect(Rules.unlockNext(for: hero.id, in: &progress) == hero.starters[6])
        #expect(Rules.unlockNext(for: hero.id, in: &progress) == hero.starters[7])
        #expect(Rules.unlockNext(for: hero.id, in: &progress) == nil)
        #expect(hero.starters.allSatisfy { Rules.isUnlocked($0, progress: progress) })
    }

    /// Each play opens once the one before is cleared; the endless play
    /// once all three are.
    @Test func playsOpenOneAfterAnother() {
        var progress = PuppetsSave.initial
        #expect(Rules.isOpen(PuppetsContent.tiger, progress: progress))
        #expect(!Rules.isOpen(PuppetsContent.liao, progress: progress))
        progress.cleared = [PuppetsContent.tiger]
        #expect(Rules.isOpen(PuppetsContent.liao, progress: progress))
        #expect(!Rules.isOpen(PuppetsContent.wulin, progress: progress))
        progress.cleared += [PuppetsContent.liao]
        #expect(!Rules.isOpen(PuppetsContent.endless, progress: progress))
        progress.cleared += [PuppetsContent.wulin]
        #expect(Rules.isOpen(PuppetsContent.endless, progress: progress))
    }

    /// The menu reads "N plays cleared" up to three, then the endless round:
    /// a record of 5 is round 2.
    @Test func recordReadsAsPlaysThenEndlessRound() {
        let save = PuppetsSave(cleared: [PuppetsContent.tiger, PuppetsContent.liao, PuppetsContent.wulin],
                               unlockedCards: [], endlessBest: 2, run: nil)
        #expect(save.record == 5)
        // LocalizedStringKey's == compares its arguments as Any and misses
        // equal ones now and then; the description spells out key and values.
        func line(_ best: Int) -> String { String(describing: GameID.puppets.recordLine(best)) }
        #expect(line(2) == String(describing: LocalizedStringKey("menu.plays \(2)")))
        #expect(line(3) == String(describing: LocalizedStringKey("menu.plays \(3)")))
        #expect(line(5) == String(describing: LocalizedStringKey("menu.endless \(2)")))
        #expect(line(5) != String(describing: LocalizedStringKey("menu.endless \(5)")))
    }

    // MARK: - Save

    /// Two devices played offline: clears and unlocks are a union, the
    /// endless best the higher, and the run the newer device's — even none.
    @Test func mergeKeepsBothDevicesProgress() {
        let newer = PuppetsSave(cleared: [PuppetsContent.liao], unlockedCards: ["card.hot_oil"], endlessBest: 1,
                                run: nil)
        let older = PuppetsSave(cleared: [PuppetsContent.tiger, PuppetsContent.liao], unlockedCards: ["card.vanish"],
                                endlessBest: 3, run: freshRun())
        let merged = PuppetsSave.merge(newer: newer, older: older)
        #expect(Set(merged.cleared) == [PuppetsContent.tiger, PuppetsContent.liao])
        #expect(merged.cleared.count == 2)
        #expect(Set(merged.unlockedCards) == ["card.hot_oil", "card.vanish"])
        #expect(merged.endlessBest == 3)
        #expect(merged.run == nil)
        #expect(PuppetsSave.merge(newer: older, older: newer).run == older.run)
    }

    /// Content a later version removed drops out of the save item by item;
    /// the rest of the run plays on.
    @Test func unknownContentDropsOut() {
        var run = freshRun()
        run.deck.append("card.gone")
        run.acts[0].layers[0][0].cards?.append(FieldCard(kind: .monster, id: "monster.gone", value: 3))
        let cards = run.acts[0].layers[0][0].cards?.count ?? 0
        run.acts[0].layers[1][0] = PuppetsNode(kind: .event, event: "event.gone", links: run.acts[0].layers[1][0].links)
        var save = PuppetsSave(cleared: [PuppetsContent.tiger, "play.gone"],
                               unlockedCards: ["card.hot_oil", "card.gone"], endlessBest: 0, run: run)
        save.dropUnknownContent()
        #expect(save.cleared == [PuppetsContent.tiger])
        #expect(save.unlockedCards == ["card.hot_oil"])
        #expect(save.run?.deck == run.deck.dropLast())
        #expect(save.run?.acts[0].layers[0][0].cards?.count == cards - 1)
        #expect(save.run?.acts[0].layers[1][0].kind == .temple)
        #expect(save.run?.isWellFormed == true)
    }

    @Test func runOfAnUnknownHeroEnds() {
        var run = freshRun()
        run.hero = "hero.gone"
        var save = PuppetsSave(cleared: [], unlockedCards: [], endlessBest: 0, run: run)
        save.dropUnknownContent()
        #expect(save.run == nil)
    }

    @Test func savedLoadsBackThroughTheStore() {
        let suite = "PuppetsRulesTests.save"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let store = SaveStore(defaults: defaults, cloud: nil)
        let save = PuppetsSave(cleared: [PuppetsContent.tiger], unlockedCards: ["card.hot_oil"], endlessBest: 0,
                               run: freshRun())
        store.save(save, for: .puppets)
        #expect(store.load(PuppetsSave.self, for: .puppets) == save)
        #expect((defaults.data(forKey: SaveStore.key(for: .puppets))?.count ?? .max) < 64 * 1024)
    }

    // MARK: - Content

    /// Every id the game can show has its words in both languages; a
    /// missing one would show its raw key on stage.
    @Test func everyContentIdHasAName() {
        var ids = PuppetsContent.plays.map(\.id) + [PuppetsContent.endless] + PuppetsContent.heroes.map(\.id)
        ids += Array(PuppetsContent.skills.keys) + Array(PuppetsContent.monsters) + Array(PuppetsContent.bosses)
        ids += Array(PuppetsContent.props)
        for id in ids {
            #expect(PuppetsText.name(id) != "puppets." + id, "\(id)")
        }
        for id in PuppetsContent.events.keys {
            for part in ["title", "body", "a", "b"] {
                #expect(PuppetsText.part(id, part) != "puppets.\(id).\(part)", "\(id).\(part)")
            }
        }
        for id in PuppetsContent.plays.map(\.id) + [PuppetsContent.endless] + PuppetsContent.heroes.map(\.id) {
            #expect(PuppetsText.part(id, "blurb") != "puppets.\(id).blurb", "\(id).blurb")
        }
    }

    /// 3 heroes × 8 starting cards, 12 shared, 9 bosses, 8 monsters, 12
    /// shared events and 4 per play — the plan's content list.
    @Test func contentIsComplete() {
        #expect(PuppetsContent.heroes.allSatisfy { $0.starters.count == 8 })
        #expect(Set(PuppetsContent.heroes.flatMap(\.starters)).count == 24)
        #expect(PuppetsContent.sharedSkills.count == 12)
        #expect(PuppetsContent.bosses.count == 9)
        #expect(PuppetsContent.monsters.count == 8)
        #expect(PuppetsContent.sharedEvents.count == 12)
        #expect(PuppetsContent.plays.allSatisfy { $0.events.count == 4 })
        #expect(PuppetsContent.sharedSkills.allSatisfy { (4...12).contains($0.price) })
        for event in PuppetsContent.sharedEvents + PuppetsContent.playEvents {
            for case .card(let card) in event.options.flatMap(\.outcomes) {
                #expect(PuppetsContent.skill(card) != nil, "\(event.id) gives \(card)")
            }
        }
    }
}

/// The shipped schema-1 save, written by the app's demo on the simulator:
/// Grandaunt Tiger cleared, one card unlocked for it, and Liao Tianding's run
/// halfway, at the start of its third act. Never edited.
struct PuppetsSaveFixtureTests {
    private static let fixture = URL(filePath: #filePath).deletingLastPathComponent()
        .appending(path: "SaveFixtures/puppets/schema-1.json")

    @Test func schema1FixtureKeepsProgressAndRun() throws {
        let save = try SaveStore.read(Data(contentsOf: Self.fixture), as: PuppetsSave.self).save
        #expect(save.cleared == [PuppetsContent.tiger])
        #expect(save.unlockedCards == ["card.hot_oil"])
        #expect(save.endlessBest == 0)
        #expect(save.record == 1)
        let run = try #require(save.run)
        #expect(run.isWellFormed)
        #expect(run.play == PuppetsContent.liao)
        #expect(run.hero == "hero.liao")
        #expect(run.act == 2)
        #expect(run.layer == -1)
        #expect(run.hp == 13)
        #expect(run.maxHp == 20)
        #expect(run.silver == 12)
        #expect(run.fame == 11)
        #expect(run.deck == ["card.light_fingers", "card.carry_pole", "card.give_poor", "card.rooftop",
                             "card.calm_spirit", "card.help_yourself"])
        // The third act's map came back node for node: its boss and its
        // first battle, ready to deal.
        #expect(run.layers.last?.first?.cards?.contains { $0.id == "boss.official" } == true)
        #expect(run.layers.map(\.count) == [2, 3, 2, 2, 3, 1])
        #expect(run.battle(at: 0) != nil)
    }
}
