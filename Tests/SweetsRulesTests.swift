import Testing
@testable import SmallGame

/// Which special each match earns and where it lands, what each special
/// and combo clears, and the chain reaction. Board notation: SweetsFixtures.
struct SweetsRulesTests {
    private typealias Rules = SweetsRules
    private typealias Cell = SweetsRules.Cell
    private typealias Swap = SweetsRules.Swap
    private typealias Placement = SweetsRules.Placement
    private typealias Fixture = SweetsFixtures

    // MARK: - Specials earned

    /// Four in a row makes a stripe that clears its row, on the cell the
    /// player moved a sweet into — whichever of the pair they dragged.
    @Test func fourInARowMakesARowStripeWhereTheMoveLanded() throws {
        for swap in [Swap(from: Cell(2, 1), to: Cell(2, 2)), Swap(from: Cell(2, 2), to: Cell(2, 1))] {
            var board = Fixture.fourInARow
            let result = board.resolve(swap)
            let steps = try #require(result)
            #expect(Fixture.waves(steps).first?.cleared == [Cell(0, 2), Cell(1, 2), Cell(2, 2), Cell(3, 2)])
            #expect(Fixture.created(steps).first == Placement(cell: Cell(2, 2), sweet: .striped(0, .row)))
        }
    }

    /// A stripe runs the way its line did: a column of four clears a column.
    @Test func fourInAColumnMakesAColumnStripe() throws {
        var board = Fixture.layout(
            "o y b p k r",
            "b r o y p k",
            "r y p b o y",
            "p r k o y b",
            "y r b k o p")
        let result = board.resolve(Swap(from: Cell(0, 2), to: Cell(1, 2)))
        let steps = try #require(result)
        #expect(Fixture.waves(steps).first?.cleared == [Cell(1, 0), Cell(1, 1), Cell(1, 2), Cell(1, 3)])
        #expect(Fixture.created(steps).first == Placement(cell: Cell(1, 2), sweet: .striped(0, .column)))
    }

    /// Five in a line is one color bomb — never a stripe plus a leftover.
    @Test func fiveInARowMakesOneBombNotAStripe() throws {
        var board = Fixture.layout(
            "o k p b o y",
            "k b r o y k",
            "r r y r r b",
            "y o b k p o")
        let result = board.resolve(Swap(from: Cell(2, 2), to: Cell(2, 1)))
        let steps = try #require(result)
        #expect(Fixture.waves(steps).first?.cleared.count == 5)
        #expect(Fixture.created(steps, cascade: 1) == [Placement(cell: Cell(2, 1), sweet: .bomb)])
    }

    /// Lines of one kind crossing at a corner are one match: a wrapped sweet
    /// at the corner the player filled.
    @Test func anLMakesAWrappedSweet() throws {
        var board = Fixture.corner
        let result = board.resolve(Fixture.cornerSwap)
        let steps = try #require(result)
        #expect(Fixture.waves(steps).first?.cleared == [Cell(1, 1), Cell(2, 1), Cell(3, 1), Cell(1, 2), Cell(1, 3)])
        #expect(Fixture.created(steps).first == Placement(cell: Cell(1, 1), sweet: .wrapped(0)))
    }

    /// A T beats the four in its crossbar: one wrapped sweet, no stripe —
    /// the shared sweet counts toward one match only.
    @Test func aTWithAFourInItMakesAWrappedSweetNotAStripe() throws {
        var board = Fixture.layout(
            "p o r y p b",
            "b y r k o y",
            "k r b r r o",
            "y k r o b y",
            "o b y p k o")
        let swap = Swap(from: Cell(2, 1), to: Cell(2, 2))
        var swapped = board
        swapped.exchange(swap)
        #expect(swapped.findMatches().count == 1)
        let result = board.resolve(swap)
        let steps = try #require(result)
        #expect(Fixture.waves(steps).first?.cleared.count == 6)
        #expect(Fixture.created(steps, cascade: 1) == [Placement(cell: Cell(2, 2), sweet: .wrapped(0))])
    }

    /// A special earned in a cascade has no moved sweet to sit on: it lands
    /// on the match's lowest, then leftmost cell — not where the red that
    /// completed the four fell in.
    @Test func aCascadeSpecialLandsLowestThenLeftmost() throws {
        var board = Fixture.cascade
        let result = board.resolve(Fixture.cascadeSwap)
        let steps = try #require(result)
        let reds: Set<Cell> = [Cell(0, 0), Cell(1, 0), Cell(2, 0), Cell(3, 0)]
        #expect(Fixture.waves(steps).contains { $0.cascade == 2 && $0.cleared.isSuperset(of: reds) })
        let earned = Fixture.created(steps, cascade: 2)
        #expect(earned.contains(Placement(cell: Cell(0, 0), sweet: .striped(0, .row))))
    }

    // MARK: - Specials going off

    /// A special caught in a match goes off: a column stripe takes the rest
    /// of its column, a row stripe its row, a wrapped sweet the 3×3 around it.
    @Test func specialsClearTheirLineOrSquare() throws {
        let cases: [(String, Rules.Effect, Set<Cell>)] = [
            ("r|", .line(.column), [Cell(0, 0), Cell(0, 1), Cell(0, 3), Cell(0, 4)]),
            ("r-", .line(.row), [Cell(3, 2), Cell(4, 2)]),
            ("r*", .square(radius: 1), [Cell(0, 1), Cell(1, 1), Cell(0, 3), Cell(1, 3)])
        ]
        for (special, effect, hit) in cases {
            var board = Fixture.layout(
                "b o k p k",
                "k p r y o",
                "\(special) r o b y",
                "y k o b y",
                "o b y k p")
            let result = board.resolve(Swap(from: Cell(2, 3), to: Cell(2, 2)))
            let steps = try #require(result)
            let waves = Fixture.waves(steps)
            #expect(waves[0].cleared == [Cell(0, 2), Cell(1, 2), Cell(2, 2)])
            #expect(waves[1].blasts == [Rules.Blast(origin: Cell(0, 2), effect: effect)], "\(special)")
            #expect(waves[1].cleared == hit, "\(special)")
        }
    }

    /// Chain reaction: a special cleared by another's blast goes off too —
    /// the column stripe reaches the wrapped sweet at the top, which bursts.
    @Test func aSpecialHitByABlastGoesOff() throws {
        var board = Fixture.layout(
            "b* o k p k",
            "k p r y o",
            "r| r o b y",
            "y k o b y",
            "o b y k p")
        let result = board.resolve(Swap(from: Cell(2, 3), to: Cell(2, 2)))
        let steps = try #require(result)
        let waves = Fixture.waves(steps)
        #expect(waves[1].cleared.contains(Cell(0, 4)))
        #expect(waves[2].blasts == [Rules.Blast(origin: Cell(0, 4), effect: .square(radius: 1))])
        #expect(waves[2].cleared == [Cell(1, 3), Cell(1, 4)])
    }

    // MARK: - Combos

    /// Two specials swapped together go off as one bigger blast where the
    /// moved one landed, without lining anything up, and once only.
    @Test func swappedSpecialsCombo() throws {
        let cases: [(String, Rules.Effect, Int)] = [
            ("r- o|", .cross(width: 1), 7 + 7 - 1),
            ("r* o|", .cross(width: 3), 3 * 7 + 3 * 7 - 9),
            ("r* o*", .square(radius: 2), 25),
            ("@ @", .everything, 49)
        ]
        for (pair, effect, count) in cases {
            var board = Fixture.middleRow(pair)
            let result = board.resolve(Swap(from: Cell(4, 3), to: Cell(3, 3)))
            let steps = try #require(result)
            let cascadeOne = Fixture.waves(steps).filter { $0.cascade == 1 }
            #expect(cascadeOne.count == 1, "\(pair)")
            #expect(cascadeOne[0].blasts == [Rules.Blast(origin: Cell(3, 3), effect: effect)], "\(pair)")
            #expect(cascadeOne[0].cleared.count == count, "\(pair)")
            #expect(cascadeOne[0].points == count * Rules.pointsPerSweet)
        }
    }

    /// A color bomb swapped with a plain sweet clears every sweet of that
    /// kind, whichever of the two was dragged.
    @Test func aBombClearsItsPartnersKind() throws {
        let oranges: Set<Cell> = [Cell(1, 0), Cell(1, 2), Cell(1, 4), Cell(1, 6), Cell(4, 1), Cell(4, 5),
                                  Cell(3, 3), Cell(4, 3)]
        for swap in [Swap(from: Cell(3, 3), to: Cell(4, 3)), Swap(from: Cell(4, 3), to: Cell(3, 3))] {
            var board = Fixture.middleRow("@ o")
            let result = board.resolve(swap)
            let steps = try #require(result)
            let first = Fixture.waves(steps)[0]
            #expect(first.blasts == [Rules.Blast(origin: Cell(4, 3), effect: .color(1))])
            #expect(first.cleared == oranges)
        }
    }

    /// Bomb plus stripe: every sweet of the stripe's kind becomes a stripe,
    /// and the bomb's clear sets them all off. Bomb plus wrapped: the same
    /// with wrapped sweets.
    @Test func aBombTurnsItsPartnersKindIntoThatSpecial() throws {
        // The oranges here all sit on odd squares, so all six turn into
        // column stripes; the swapped one, fourth from the bottom, keeps its row.
        let column = Rules.Effect.line(.column)
        let cases: [(String, Rules.Sweet, [Rules.Effect])] = [
            ("@ o-", .striped(1, .column), [column, column, column, .line(.row), column, column, column]),
            ("@ o*", .wrapped(1), Array(repeating: .square(radius: 1), count: 7))
        ]
        for (pair, turnedInto, effects) in cases {
            var board = Fixture.middleRow(pair)
            let result = board.resolve(Swap(from: Cell(3, 3), to: Cell(4, 3)))
            let steps = try #require(result)
            let turned = steps.compactMap { step -> [Placement]? in
                if case .transform(let placements) = step { return placements }
                return nil
            }.first ?? []
            #expect(turned.count == 6, "\(pair)")
            #expect(turned.allSatisfy { $0.sweet == turnedInto }, "\(pair)")
            let waves = Fixture.waves(steps).filter { $0.cascade == 1 }
            #expect(waves[0].blasts == [Rules.Blast(origin: Cell(4, 3), effect: .color(1))])
            #expect(waves[1].blasts.map(\.effect) == effects, "\(pair)")
        }
        var board = Fixture.middleRow("@ o-")
        let result = board.resolve(Swap(from: Cell(3, 3), to: Cell(4, 3)))
        let steps = try #require(result)
        let cleared = Fixture.waves(steps).filter { $0.cascade == 1 }
            .reduce(into: Set<Cell>()) { $0.formUnion($1.cleared) }
        // The oranges sit in columns 1 and 4, and the swapped stripe clears row 3.
        #expect(cleared == Set((0..<7).flatMap { [Cell(1, $0), Cell(4, $0), Cell($0, 3)] }))
    }
}
