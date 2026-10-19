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

    /// The first twenty levels use the curriculum's words only, the next
    /// forty add SCOWL's most common; from level 61 the whole list is open.
    @Test func earlyLevelsStayWithinTheirTiers() {
        var later: Set<Int> = []
        for level in Array(1...80) + [100, 150, 200] {
            for slot in WordsRules.puzzle(level: level).slots {
                let tier = WordsRules.lexicon.entry(slot.answer)?.tier ?? .max
                #expect(tier <= Tuning.maxTier(level: level), "level \(level): \(String(slot.answer))")
                if level > 60 { later.insert(tier) }
            }
        }
        #expect(later.contains(3))
    }

    /// Levels 1–3 pinned: a change to the generator, the RNG or the word list
    /// changes every level for every player. If this fails on purpose, update
    /// the pins — and expect saved progress to land on different boards.
    @Test func firstLevelsArePinned() {
        let pins = [
            "BALL-0,0 AGE|1,0 HEAD-0,2 / 1,0 2,0 1,2 2,2 / BHLGD",
            "FINAL|1,0 WISH-0,1 CALM-0,3 / 0,1 1,1 2,1 1,3 2,3 / FLCMHN",
            "FISH|0,0 SEEM|2,0 IDEA-0,1 / 0,1 2,1 3,1 0,2 2,2 / DSFMH"
        ]
        for (index, pin) in pins.enumerated() {
            #expect(fingerprint(WordsRules.puzzle(level: index + 1)) == pin, "level \(index + 1)")
        }
    }

    /// Three short words to learn the taps; more and longer words, fewer
    /// givens and some decoys as the levels climb, each leveling off.
    @Test func difficultyRisesThenLevelsOff() {
        #expect(Tuning.entries(level: 1) == 3)
        #expect(Tuning.entries(level: 40) == 8 && Tuning.entries(level: 500) == 8)
        #expect(Tuning.lengths(level: 10) == 3...5 && Tuning.lengths(level: 11) == 3...7)
        #expect(Tuning.decoys(level: 19) == 0 && Tuning.decoys(level: 20) == 1)
        #expect(Tuning.decoys(level: 40) == 2 && Tuning.decoys(level: 60) == 3 && Tuning.decoys(level: 900) == 3)
        #expect(Tuning.givenFraction(level: 1) < 0.5 && Tuning.givenFraction(level: 50) == 0.25)
        for level in 2...300 {
            #expect(Tuning.entries(level: level) >= Tuning.entries(level: level - 1))
            #expect(Tuning.givenFraction(level: level) <= Tuning.givenFraction(level: level - 1))
            #expect(Tuning.maxTier(level: level) >= Tuning.maxTier(level: level - 1))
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
