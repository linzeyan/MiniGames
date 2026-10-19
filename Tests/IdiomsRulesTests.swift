import CoreText
import Testing
@testable import SmallGame

struct IdiomsRulesTests {
    private typealias Tuning = IdiomsRules.Tuning

    /// The shipped list as tools/make_wordlists.py wrote it: Han characters
    /// only — no punctuation, nothing a tile can't show — three to nine of
    /// them, each headword once, in the tiers the dictionaries give. A change
    /// in the sources or the filters shows up here first.
    @Test func listIsCleanAndTiered() {
        let records = IdiomsRules.records
        #expect(Set(records.map(\.headword)).count == records.count)
        for record in records {
            #expect(record.headword.unicodeScalars.allSatisfy(isHan), "\(record.headword)")
            #expect((3...9).contains(record.headword.count), "\(record.headword)")
            #expect(!record.definition.isEmpty, "\(record.headword)")
        }
        let tiers = Dictionary(grouping: records, by: \.tier)
        #expect(Set(tiers.keys) == [1, 2, 3])
        // 《成語典》's main idioms: the idioms the game deals.
        #expect((1600...1700).contains(tiers[1]?.count ?? 0))
        #expect(tiers[1]?.allSatisfy { $0.source == .idioms } == true)
        // The reviewed sayings, as the dictionary tags them.
        #expect(tiers[2]?.count == 151)
        #expect(tiers[2]?.allSatisfy { $0.source == .revised && $0.definition.hasPrefix("（諺語）") } == true)
        // Every other 《成語典》 entry, variants and clipped forms of every
        // length: only the solver needs them, so a variant the player knows
        // can't make a second fill.
        #expect((3700...3900).contains(tiers[3]?.count ?? 0))
        #expect(tiers[3]?.allSatisfy { $0.source == .idioms } == true)
        #expect(tiers[3]?.contains { $0.headword == "紙上譚兵" } == true)
    }

    /// Every character on every tile has a glyph in the face the board draws
    /// with: a missing one would fall back to another font, or a box.
    @Test func everyCharacterHasAGlyphInPingFang() throws {
        let font = CTFontCreateWithName(IdiomsStyle.fontName as CFString, 20, nil)
        // CoreText hands back a fallback for an unknown name; this proves the
        // checks below ran against PingFang itself.
        try #require(CTFontCopyPostScriptName(font) as String == IdiomsStyle.fontName)
        let characters = Set(IdiomsRules.records.flatMap(\.headword))
        #expect(characters.count > 2000)
        for character in characters {
            var units = Array(String(character).utf16)
            var glyphs = [CGGlyph](repeating: 0, count: units.count)
            let found = CTFontGetGlyphsForCharacters(font, &units, &glyphs, units.count)
            #expect(found && !glyphs.contains(0), "\(character)")
        }
    }

    /// The license (CC BY-ND 3.0 TW) allows no edits: definitions ship as
    /// the dictionaries wrote them, Excel's line breaks turned back into
    /// line breaks and nothing else — not even trailing spaces.
    @Test func definitionsAreVerbatim() {
        let samples = [
            ("一毛不拔", "一根毫毛也不願意拔取。比喻自私自利，不肯貢獻出些微的力量。語本《孟子．盡心上》。"
                + "後亦用「一毛不拔」形容人非常吝嗇。 \n△「愛財如命」、「摩頂放踵」"),
            ("破天荒", "「天荒」，形容偏遠尚未開發的狀態。「破天荒」即打破原始未開發的狀態。形容從來沒有過的事，"
                + "或第一次出現的事。＃語出五代漢．王定保《唐摭言．卷二．海述解送》。"),
            ("醉翁之意不在酒", "本指喝酒時意不在酒，而在寄情於山水中。語出宋．歐陽修〈醉翁亭記〉。"
                + "後也用「醉翁之意不在酒」比喻別有用心。"),
            ("玉石俱碎", "猶「玉石俱焚」。見「玉石俱焚」條。01.三國魏．陳琳〈檄吳將校部曲文〉："
                + "「大兵一放，玉石俱碎，雖欲救之，亦無及已。」\u{3000}"),
            ("病急亂投醫", "（諺語）比喻事情緊急，到處求人解決。《冷眼觀》第二五回：「一時人多語雜，議論紛紜。"
                + "宸章此刻也是病急亂投醫，誰說誰好。」也作「病篤亂投醫」。"),
            ("天下沒有不散的筵席", "（諺語）比喻世事無常，有聚必有散，分離是不可避免的。如：「天下沒有不散的筵席，"
                + "鳳凰花開，驪歌又起，同學們互道珍重，各奔前程。」也作「天下無不散的筵席」。")
        ]
        for (headword, definition) in samples {
            #expect(IdiomsRules.record(Array(headword))?.definition == definition, "\(headword)")
        }
        #expect(IdiomsRules.record(Array("一毛不拔"))?.source == .idioms)
        #expect(IdiomsRules.record(Array("病急亂投醫"))?.source == .revised)
    }

    /// Four-character idioms only until level 30; from there a board may
    /// hold one long entry — never two — and some boards do.
    @Test func longEntriesWaitThenComeOneAtATime() {
        var longBoards = 0
        for (level, puzzle, _) in CrossFillFixture.idioms.generated {
            let longs = puzzle.slots.filter { $0.answer.count != IdiomsRules.usualLength }.count
            #expect(longs <= (level < Tuning.longFrom ? 0 : 1), "level \(level)")
            if longs > 0 { longBoards += 1 }
        }
        #expect(longBoards > 10)
    }

    /// Only main idioms and sayings reach a board — never a variant form —
    /// and the sayings, all long, only from level 30. Each answer dealt has
    /// its definition to show.
    @Test func onlyMainIdiomsAndSayingsAreDealt() {
        var tiers: Set<Int> = []
        for (level, puzzle, _) in CrossFillFixture.idioms.generated {
            for slot in puzzle.slots {
                let record = IdiomsRules.record(slot.answer)
                #expect(record != nil, "level \(level): \(String(slot.answer))")
                let tier = record?.tier ?? .max
                #expect(tier <= (level < Tuning.longFrom ? 1 : 2), "level \(level): \(String(slot.answer))")
                tiers.insert(tier)
            }
        }
        #expect(tiers == [1, 2])
    }

    /// Levels 1–3 pinned: a change to the generator, the RNG or the list
    /// changes every level for every player. If this fails on purpose, update
    /// the pins — and expect saved progress to land on different boards.
    @Test func firstLevelsArePinned() {
        let pins = [
            "順手牽羊-1,0 手舞足蹈|2,0 循規蹈矩-0,3 / 2,0 3,0 4,0 1,3 2,3 / 矩足循舞順",
            "杳如黃鶴|0,0 如膠似漆-0,1 鶴立雞群-0,3 / 0,1 3,1 0,2 0,3 1,3 / 膠杳似群雞",
            "守望相助-0,0 望梅止渴|1,0 臨渴掘井-0,3 / 0,0 1,0 1,3 2,3 3,3 / 止梅助臨相"
        ]
        for (index, pin) in pins.enumerated() {
            #expect(fingerprint(IdiomsRules.puzzle(level: index + 1)) == pin, "level \(index + 1)")
        }
    }

    /// Three idioms to learn the taps; more idioms, fewer givens and some
    /// decoys as the levels climb, each leveling off.
    @Test func difficultyRisesThenLevelsOff() {
        #expect(Tuning.entries(level: 1) == 3)
        #expect(Tuning.entries(level: 50) == 8 && Tuning.entries(level: 500) == 8)
        #expect(Tuning.lengths(level: 29) == 4...4 && Tuning.lengths(level: 30) == 3...9)
        #expect(Tuning.decoys(level: 14) == 0 && Tuning.decoys(level: 15) == 1)
        #expect(Tuning.decoys(level: 60) == 4 && Tuning.decoys(level: 900) == 4)
        #expect(Tuning.givenFraction(level: 1) < 0.5 && Tuning.givenFraction(level: 60) == 0.3)
        for level in 2...300 {
            #expect(Tuning.entries(level: level) >= Tuning.entries(level: level - 1))
            #expect(Tuning.givenFraction(level: level) <= Tuning.givenFraction(level: level - 1))
        }
    }

    /// The ranges tools/make_wordlists.py lets through: the unified
    /// ideographs, extension A and the compatibility block.
    private func isHan(_ scalar: Unicode.Scalar) -> Bool {
        (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value)
            || (0xF900...0xFAFF).contains(scalar.value)
    }

    private func fingerprint(_ puzzle: CrossFillRules.Puzzle) -> String {
        let slots = puzzle.slots.map { slot in
            "\(String(slot.answer))\(slot.axis == .across ? "-" : "|")\(slot.start.column),\(slot.start.row)"
        }
        let given = puzzle.given.sorted().map { "\($0.column),\($0.row)" }
        return slots.joined(separator: " ") + " / " + given.joined(separator: " ") + " / " + String(puzzle.bank)
    }
}
