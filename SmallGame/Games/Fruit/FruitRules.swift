import CoreGraphics

/// Pure rules for "Fruit Fusion", after Suika Game: fruit dropped into a box
/// tumble under physics, and two of a kind that touch fuse into the next one
/// up the ladder, longan to watermelon; two watermelons vanish. Only the
/// smallest are dealt, three kinds at first and five later on. The run ends
/// when the pile stays over the line across the top of the box. Physics, and
/// when two fruit touch, belong to the scene.
enum FruitRules {
    /// Longan is 1, watermelon 11.
    static let topTier = 11
    /// Only the small fruit are dealt: big ones have to be built, and none of
    /// these five covers a third of the box.
    static let dealtTiers = 1...5

    /// Tiers dealt for drop `level` (drops are this game's levels on the
    /// shared curve): longan to lychee through drop 114, wax apple from 115,
    /// passion fruit — the old game's full five — from 250. Three kinds
    /// pair up far more often than five, so an early box rarely fills.
    static func dealtTiers(level: Int) -> ClosedRange<Int> {
        1...min(dealtTiers.upperBound, Int(DifficultyCurve.value(at: level, from: 3, to: 6)))
    }
    /// Radii drawn up for a 393 pt screen, whose box is 361 pt wide. Kept as
    /// a fraction of the box, so the pile plays the same on every phone.
    private static let radii: [CGFloat] = [13, 17, 22, 27, 33, 40, 47, 55, 63, 72, 82]
    private static let referenceBoxWidth: CGFloat = 361
    /// A dropped fruit falls in through the line; it doesn't count against
    /// the line until this long after the drop.
    static let dropGrace: Double = 1

    /// How much of a knock a fruit bounces back; Jelly Fruit nearly all.
    static func bounce(jelly: Bool) -> CGFloat {
        jelly ? 0.8 : 0.15
    }

    static func radius(tier: Int, boxWidth: CGFloat) -> CGFloat {
        radii[tier - 1] * boxWidth / referenceBoxWidth
    }

    /// Two of `tier` fused: the next fruit up, or nil — two watermelons vanish.
    static func fused(_ tier: Int) -> Int? {
        tier < topTier ? tier + 1 : nil
    }

    /// Points for fusing two of `tier`: k(k+1)/2, so building big pays more
    /// than the small fusions it took.
    static func score(fusing tier: Int) -> Int {
        tier * (tier + 1) / 2
    }

    /// Where a fruit of `radius` hangs and drops for a finger at `x`: right
    /// above the finger, but never through a wall of the box `box` spans.
    static func dropX(_ x: CGFloat, radius: CGFloat, box: ClosedRange<CGFloat>) -> CGFloat {
        min(max(x, box.lowerBound + radius), box.upperBound - radius)
    }

    /// The touching pairs that fuse this frame: two of the same tier, and no
    /// fruit in more than one — three lychees in a row make one fusion, not
    /// two out of the middle one. Earlier pairs win.
    static func fusions<Fruit: Hashable>(_ touching: [(Fruit, Fruit)],
                                         tier: (Fruit) -> Int) -> [(Fruit, Fruit)] {
        var taken = Set<Fruit>()
        var pairs: [(Fruit, Fruit)] = []
        for (first, second) in touching where first != second && tier(first) == tier(second)
            && !taken.contains(first) && !taken.contains(second) {
            taken.insert(first)
            taken.insert(second)
            pairs.append((first, second))
        }
        return pairs
    }

    /// Whether a fruit counts as over the line: its top is above it, and it
    /// isn't one still falling in from a drop. `sinceDrop` is nil for a fruit
    /// that came out of a fusion — it was never dropped.
    static func isOverLine(top: CGFloat, line: CGFloat, sinceDrop: Double?) -> Bool {
        top > line && (sinceDrop ?? .infinity) >= dropGrace
    }

    /// Deals the fruit to drop, seeded, with the one after it on show.
    struct Dealer {
        private var rng: SeededRandom
        private(set) var next: Int
        /// Fruit dealt so far; `next` is drop `dealt + 1`.
        private(set) var dealt: Int

        /// `level` above 1 opens as if that many drops in (the
        /// `-fruit.level` debug hook).
        init(seed: UInt64, level: Int = 1) {
            rng = SeededRandom(seed: seed)
            dealt = max(0, level - 1)
            next = Self.draw(&rng, level: dealt + 1)
        }

        mutating func deal() -> Int {
            let fruit = next
            dealt += 1
            next = Self.draw(&rng, level: dealt + 1)
            return fruit
        }

        private static func draw(_ rng: inout SeededRandom, level: Int) -> Int {
            let tiers = dealtTiers(level: level)
            return tiers.lowerBound + Int(rng.next() % UInt64(tiers.count))
        }
    }

    /// The overflow line. The run ends once some fruit has stayed over it
    /// for `limit` seconds without a break; dipping back under for even a
    /// frame starts the count over, so a pile that settles in time is safe.
    struct LineWatch {
        static let limit: Double = 2
        /// The line flashes red from here: time to fuse something away.
        static let warning: Double = 0.5
        private(set) var overFor: Double = 0

        var isWarning: Bool { overFor >= Self.warning }
        var hasOverflowed: Bool { overFor >= Self.limit }

        mutating func update(dt: Double, isOver: Bool) {
            overFor = isOver ? overFor + dt : 0
        }
    }
}
