import CoreGraphics
import Testing
@testable import SmallGame

struct FruitRulesTests {
    private typealias Rules = FruitRules
    /// Box widths of a 375, 393 and 440 pt wide phone.
    private let boxWidths: [CGFloat] = [343, 361, 408]

    /// Two of a kind always climb exactly one rung, so every fruit up to the
    /// watermelon can be built; two watermelons leave nothing behind.
    @Test func sameTierFusesIntoTheNextAndWatermelonsVanish() {
        for tier in 1..<Rules.topTier {
            #expect(Rules.fused(tier) == tier + 1)
        }
        #expect(Rules.fused(Rules.topTier) == nil)
    }

    /// k(k+1)/2 for two of tier k: the table players learn, and building a
    /// big fruit pays more than the small fusions it took.
    @Test func scoreTableMatchesTheLadder() {
        let table = (1...Rules.topTier).map { Rules.score(fusing: $0) }
        #expect(table == [1, 3, 6, 10, 15, 21, 28, 36, 45, 55, 66])
    }

    /// Each rung is bigger than the last, or a fusion would shrink, and the
    /// watermelon still fits across the box with room to spare.
    @Test func fruitGrowsUpTheLadderAndFitsTheBox() {
        for width in boxWidths {
            for tier in 2...Rules.topTier {
                #expect(Rules.radius(tier: tier, boxWidth: width) > Rules.radius(tier: tier - 1, boxWidth: width))
            }
            #expect(Rules.radius(tier: Rules.topTier, boxWidth: width) * 2 < width / 2)
        }
        // A fraction of the box: the pile plays the same on every phone.
        let small = Rules.radius(tier: 6, boxWidth: 343) / 343
        let large = Rules.radius(tier: 6, boxWidth: 408) / 408
        #expect(abs(small - large) < 0.0001)
    }

    /// Only the five small fruit are ever dealt — the big ones are earned —
    /// and all five do turn up in a long run.
    @Test func dealerOnlyDealsTheFirstFive() {
        var dealer = Rules.Dealer(seed: 42)
        var seen = Set<Int>()
        for _ in 0..<2000 {
            let shown = dealer.next
            let fruit = dealer.deal()
            #expect(fruit == shown)
            #expect(Rules.dealtTiers.contains(fruit))
            seen.insert(fruit)
        }
        #expect(seen == Set(Rules.dealtTiers))
    }

    /// Drops are levels on the shared curve. The first forty — and well
    /// past — deal only longan, kumquat and lychee, so a beginner's box is
    /// full of pairs; the fifth kind, the old game's every drop, waits for a
    /// step past drop 200.
    @Test func dealtKindsFollowTheSharedCurve() {
        #expect((1...114).allSatisfy { Rules.dealtTiers(level: $0) == 1...3 })
        #expect((115...249).allSatisfy { Rules.dealtTiers(level: $0) == 1...4 })
        #expect([250, 400, 10_000].allSatisfy { Rules.dealtTiers(level: $0) == Rules.dealtTiers })
        for seed in UInt64(1)...20 {
            var dealer = Rules.Dealer(seed: seed)
            let opening = (0..<40).map { _ in dealer.deal() }
            #expect(opening.allSatisfy { (1...3).contains($0) }, "seed \(seed)")
        }
        // Opening later on (the debug hook) deals that far along the curve.
        var dealer = Rules.Dealer(seed: 9, level: 249)
        var later: Set<Int> = []
        for _ in 0..<200 {
            later.insert(dealer.deal())
        }
        #expect(later.contains(5))
        #expect(dealer.dealt == 248 + 200)
    }

    /// Same seed, same fruit in the same order: runs can be replayed.
    @Test func sameSeedDealsTheSameSequence() {
        var first = Rules.Dealer(seed: 7)
        var second = Rules.Dealer(seed: 7)
        var other = Rules.Dealer(seed: 8)
        let dealt = (0..<50).map { _ in first.deal() }
        #expect(dealt == (0..<50).map { _ in second.deal() })
        #expect(dealt != (0..<50).map { _ in other.deal() })
    }

    /// Wherever the finger is — inside the box, past a wall, off the screen
    /// — no fruit of any size is placed through a wall; inside, it hangs
    /// right over the finger.
    @Test func dropNeverPokesThroughAWall() {
        // Rounding noise far under a pixel isn't poking through.
        let slack: CGFloat = 0.000_1
        for width in boxWidths {
            let box = 16...(16 + width)
            for tier in 1...Rules.topTier {
                let radius = Rules.radius(tier: tier, boxWidth: width)
                for finger in stride(from: CGFloat(-200), through: 700, by: 7) {
                    let x = Rules.dropX(finger, radius: radius, box: box)
                    #expect(x - radius >= box.lowerBound - slack)
                    #expect(x + radius <= box.upperBound + slack)
                }
                let middle = (box.lowerBound + box.upperBound) / 2
                #expect(Rules.dropX(middle, radius: radius, box: box) == middle)
            }
        }
    }

    /// Two of a kind fuse; a fruit joins at most one fusion a frame, so a
    /// cluster of three makes one fruit, not two out of thin air.
    @Test func eachFruitFusesAtMostOncePerFrame() {
        let tiers = [1: 2, 2: 2, 3: 2, 4: 5, 5: 2]
        let tier = { (fruit: Int) in tiers[fruit] ?? 0 }
        // Contacts come in twice: once from didBegin, once from the sweep.
        let touching = [(1, 2), (2, 3), (2, 1), (3, 4), (3, 5), (1, 1)]
        let pairs = Rules.fusions(touching, tier: tier)
        #expect(pairs.map { [$0.0, $0.1] } == [[1, 2], [3, 5]])
        #expect(Rules.fusions([(1, 4)], tier: tier).isEmpty)
    }

    /// The run ends only after the pile stays over the line two seconds
    /// straight, warning from half a second; settling back under even once
    /// starts the count over.
    @Test func overflowNeedsTwoUnbrokenSeconds() {
        var watch = Rules.LineWatch()
        for _ in 0..<3 {
            watch.update(dt: 0.5, isOver: true)
        }
        #expect(watch.isWarning)
        #expect(!watch.hasOverflowed)
        watch.update(dt: 0.25, isOver: false)
        #expect(!watch.isWarning)
        for _ in 0..<3 {
            watch.update(dt: 0.5, isOver: true)
        }
        #expect(!watch.hasOverflowed)
        watch.update(dt: 0.5, isOver: true)
        #expect(watch.hasOverflowed)
    }

    /// A dropped fruit falls in through the line, so it doesn't count for
    /// its first second; one born of a fusion was never dropped and counts
    /// at once. Below the line nothing counts.
    @Test func justDroppedFruitHasGrace() {
        #expect(!Rules.isOverLine(top: 510, line: 500, sinceDrop: 0.5))
        #expect(Rules.isOverLine(top: 510, line: 500, sinceDrop: Rules.dropGrace))
        #expect(Rules.isOverLine(top: 510, line: 500, sinceDrop: nil))
        #expect(!Rules.isOverLine(top: 490, line: 500, sinceDrop: nil))
    }
}
