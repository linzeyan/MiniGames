import Testing
@testable import SmallGame

struct WordsRulesTests {
    private typealias Tuning = WordsRules.Tuning

    /// The shipped list as tools/make_wordlists.py wrote it: single lowercase
    /// a–z words, each once, in tiers 1–3 of the sizes the sources give. A
    /// change in the sources or the filters shows up here first.
    @Test func wordListIsCleanAndTiered() throws {
        let lines = WordsRules.bundledList.split(separator: "\n")
        var tiers: [Int: [String]] = [:]
        for line in lines {
            let fields = line.split(separator: "\t").map(String.init)
            try #require(fields.count == 2, "bad line: \(line)")
            #expect(fields[0].allSatisfy { ("a"..."z").contains($0) } && fields[0].count >= 2, "\(fields[0])")
            tiers[Int(fields[1]) ?? 0, default: []].append(fields[0])
        }
        let words = tiers.values.flatMap { $0 }
        #expect(Set(words).count == words.count)
        #expect(Set(tiers.keys) == [1, 2, 3])
        #expect((1900...2000).contains(tiers[1]?.count ?? 0)) // the curriculum's 2,000, less phrases and names
        #expect((1100...1400).contains(tiers[2]?.count ?? 0))
        #expect((3000...3400).contains(tiers[3]?.count ?? 0))
        #expect(WordsRules.lexicon.entries.count > 3500)
    }

    /// Not for a classroom game: a sample of SCOWL's taboo lists and our own
    /// additions. US spellings only, and inflections whose base is listed
    /// are gone — but a word that merely ends like one stays.
    @Test func wordListLeavesOutTabooBritishAndInflectedWords() {
        let words = Set(WordsRules.bundledList.split(separator: "\n").map { String($0.split(separator: "\t")[0]) })
        for taboo in ["fuck", "shit", "crap", "piss", "ass", "damn", "hell", "sex", "sexy", "rape", "bastard"] {
            #expect(!words.contains(taboo), "\(taboo)")
        }
        for british in ["colour", "favourite", "centre", "theatre"] {
            #expect(!words.contains(british), "\(british)")
        }
        for american in ["color", "favorite", "center", "theater"] {
            #expect(words.contains(american), "\(american)")
        }
        for inflected in ["walked", "walking", "boxes", "cities", "bigger", "happiest", "stopped"] {
            #expect(!words.contains(inflected), "\(inflected)")
        }
        for base in ["news", "glasses", "teacher", "better", "banner", "liver", "shed"] {
            #expect(words.contains(base), "\(base)")
        }
    }

    /// Levels 1–114 use the curriculum's words only, the next stretch adds
    /// SCOWL's most common; from level 250 the whole list is open.
    @Test func earlyLevelsStayWithinTheirTiers() {
        var later: Set<Int> = []
        for (level, puzzle, _) in CrossFillFixture.words.generated {
            for slot in puzzle.slots {
                let tier = WordsRules.lexicon.entry(slot.answer)?.tier ?? .max
                #expect(tier <= Tuning.maxTier(level: level), "level \(level): \(String(slot.answer))")
                if level >= 250 { later.insert(tier) }
            }
        }
        #expect(Tuning.maxTier(level: 114) == 1 && Tuning.maxTier(level: 115) == 2)
        #expect(Tuning.maxTier(level: 249) == 2 && Tuning.maxTier(level: 250) == 3)
        #expect(later.contains(3))
    }

    /// Levels 1–3 pinned: a change to the generator, the RNG or the word list
    /// changes every level for every player. If this fails on purpose, update
    /// the pins — and expect saved progress to land on different boards.
    @Test func firstLevelsArePinned() {
        let pins = [
            "SPOT|0,0 FEEL|3,0 PAGE-0,1 / 0,1 1,1 3,1 0,2 3,2 0,3 / GFSL",
            "ALSO|2,0 THAT|0,1 HIS-0,2 / 2,0 0,2 2,2 2,3 0,4 / IATL",
            "DESK|3,0 TYPE-0,1 BACK-0,3 / 0,1 2,1 3,1 3,2 1,3 3,3 / CBDY"
        ]
        for (index, pin) in pins.enumerated() {
            #expect(fingerprint(WordsRules.puzzle(level: index + 1)) == pin, "level \(index + 1)")
        }
    }

    /// Levels 1–40 are for anyone: three short curriculum words, most of
    /// their letters printed, crossings given first, no decoys in the bank —
    /// every knob easier than the old first levels'. The full board of eight
    /// seven-letter words, three decoys and a quarter given waits for 325.
    @Test func firstFortyLevelsAreThreeShortWordsMostlyGiven() {
        for level in 1...DifficultyCurve.easyUntil {
            let spec = Tuning.spec(level: level)
            #expect(spec.entries == 3 && spec.lengths == 3...4 && spec.maxTier == 1, "level \(level)")
            #expect(spec.decoys == 0 && spec.givenFraction > 0.55 && spec.givesCrossingsFirst, "level \(level)")
        }
        for (level, puzzle, _) in CrossFillFixture.words.generated where level <= DifficultyCurve.easyUntil {
            #expect(puzzle.bank.count <= 6, "level \(level): \(String(puzzle.bank))")
        }
        let top = Tuning.spec(level: 325)
        #expect(top.entries == 8 && top.lengths == WordsRules.lengths && top.maxTier == 3 && top.decoys == 3)
        #expect(abs(Tuning.givenFraction(level: 400) - 0.25) < 1e-9)
    }

    /// Every knob only ever gets harder, and past 200 only on the curve's
    /// 25-level steps: a level inside a step deals like the one before it.
    @Test func difficultyRisesThenClimbsInSteps() {
        for level in 2...600 {
            let spec = Tuning.spec(level: level)
            let before = Tuning.spec(level: level - 1)
            #expect(spec.entries >= before.entries && spec.lengths.upperBound >= before.lengths.upperBound
                && spec.maxTier >= before.maxTier && spec.decoys >= before.decoys
                && spec.givenFraction <= before.givenFraction, "level \(level)")
            if level > DifficultyCurve.rampUntil, (level - DifficultyCurve.rampUntil) % 25 != 0 {
                #expect(spec.entries == before.entries && spec.lengths == before.lengths
                    && spec.maxTier == before.maxTier && spec.decoys == before.decoys
                    && spec.givenFraction == before.givenFraction, "level \(level)")
            }
        }
    }

    private func fingerprint(_ puzzle: CrossFillRules.Puzzle) -> String {
        let slots = puzzle.slots.map { slot in
            "\(String(slot.answer))\(slot.axis == .across ? "-" : "|")\(slot.start.column),\(slot.start.row)"
        }
        let given = puzzle.given.sorted().map { "\($0.column),\($0.row)" }
        return slots.joined(separator: " ") + " / " + given.joined(separator: " ") + " / " + String(puzzle.bank)
    }
}
