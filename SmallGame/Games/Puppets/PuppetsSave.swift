import Foundation

/// Puppet Stage's save: the plays cleared, the starting cards opened, the
/// endless play's best round, and the run in progress. The record in
/// `ScoreStore` is `cleared + endlessBest`, so the menu keeps it even if
/// this save were lost.
nonisolated struct PuppetsSave: GameSave, Equatable {
    static let schema = 1
    static var initial: PuppetsSave { PuppetsSave(cleared: [], unlockedCards: [], endlessBest: 0, run: nil) }

    /// Play ids, in the order they were first cleared.
    var cleared: [String]
    /// Starting cards opened by clears, beyond each hero's first few.
    var unlockedCards: [String]
    /// The furthest endless round reached; 0 before the endless play.
    var endlessBest: Int
    var run: PuppetsRun?

    /// Plays cleared plus the endless best: only ever grows, and reads as
    /// "N plays cleared" up to 3, then as the endless round.
    var record: Int { cleared.count + endlessBest }

    /// Unlocks are a union and the endless best a maximum, so neither
    /// device's offline progress is lost; the run in progress is the newer
    /// device's, even when that one has none.
    static func merge(newer: PuppetsSave, older: PuppetsSave) -> PuppetsSave {
        var merged = newer
        merged.cleared = newer.cleared + older.cleared.filter { !newer.cleared.contains($0) }
        merged.unlockedCards = newer.unlockedCards + older.unlockedCards.filter { !newer.unlockedCards.contains($0) }
        merged.endlessBest = max(newer.endlessBest, older.endlessBest)
        return merged
    }

    /// Content this version no longer has drops out on its own: an unknown
    /// card leaves the deck, an unknown monster leaves its battle, an unknown
    /// event's stop becomes a temple. A run whose play or hero is gone can't
    /// go on and ends.
    mutating func dropUnknownContent() {
        cleared = cleared.filter { PuppetsContent.play($0) != nil }
        unlockedCards = unlockedCards.filter { PuppetsContent.skill($0) != nil }
        guard var run else { return }
        guard PuppetsContent.hero(run.hero) != nil,
              run.play == PuppetsContent.endless || PuppetsContent.play(run.play) != nil else {
            self.run = nil
            return
        }
        run.deck = run.deck.filter { PuppetsContent.skill($0) != nil }
        for act in run.acts.indices {
            for layer in run.acts[act].layers.indices {
                for index in run.acts[act].layers[layer].indices {
                    var node = run.acts[act].layers[layer][index]
                    node.cards = node.cards?.filter(\.isKnown)
                    node.offers = node.offers?.filter { PuppetsContent.skill($0) != nil }
                    if node.kind == .event, node.event.flatMap(PuppetsContent.event) == nil {
                        node.kind = .temple
                        node.event = nil
                    }
                    run.acts[act].layers[layer][index] = node
                }
            }
        }
        self.run = run
    }
}
