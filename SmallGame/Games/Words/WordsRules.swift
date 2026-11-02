import Foundation

/// Letter Cross's word list and difficulty curve. The puzzle itself — layout,
/// givens, bank, uniqueness, play — is `CrossFillRules`.
enum WordsRules {
    /// Three letters is the shortest that reads as a word; seven still crosses
    /// others inside a nine-cell board.
    static let lengths = 3...7

    /// The bundled list, uppercased: capitals read better in small cells.
    static let lexicon = CrossFillRules.Lexicon(entries(from: bundledList))

    static var bundledList: String {
        Bundle.main.url(forResource: "words_en", withExtension: "txt")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }

    /// `word<TAB>tier` lines (tools/make_wordlists.py), the playable lengths only.
    static func entries(from list: String) -> [CrossFillRules.Entry] {
        list.split(separator: "\n").compactMap { line in
            let fields = line.split(separator: "\t")
            guard fields.count == 2, let tier = Int(fields[1]), lengths.contains(fields[0].count) else { return nil }
            return CrossFillRules.Entry(text: Array(fields[0].uppercased()), tier: tier)
        }
    }

    static func puzzle(level: Int) -> CrossFillRules.Puzzle {
        CrossFillRules.puzzle(Tuning.spec(level: level), lexicon: lexicon)
    }

    /// Difficulty by level number, every knob on `DifficultyCurve`: the first
    /// forty levels are three short curriculum words with most letters
    /// printed, the full board of eight words arrives at 325. Discrete knobs
    /// are whole stages of the curve; their ranges are picked so no stage
    /// edge falls on the exact 0.05 marks the curve steps to past 200.
    enum Tuning {
        /// Three words to learn the taps; four from level 62, then one more
        /// every sixth of the curve, eight from 325.
        static func entries(level: Int) -> Int {
            min(8, Int(DifficultyCurve.value(at: level, from: 3, to: 9)))
        }

        /// Three- and four-letter words to start, seven letters from 325.
        static func lengths(level: Int) -> ClosedRange<Int> {
            3...Int(DifficultyCurve.value(at: level, from: 4.5, to: 7.5))
        }

        /// The curriculum's words alone until a third of the curve (level
        /// 115), then SCOWL's most common, the rest from 250.
        static func maxTier(level: Int) -> Int {
            min(3, 1 + Int(DifficultyCurve.value(at: level, from: 0, to: 3)))
        }

        /// 60% of the letters at first, a quarter at the top.
        static func givenFraction(level: Int) -> Double {
            DifficultyCurve.value(at: level, from: 0.6, to: 0.25)
        }

        /// None in the first ninety-odd levels, three from 325.
        static func decoys(level: Int) -> Int {
            Int(DifficultyCurve.value(at: level, from: 0, to: 3.6))
        }

        static func spec(level: Int) -> CrossFillRules.Spec {
            CrossFillRules.Spec(seed: UInt64(max(level, 1)), entries: entries(level: level),
                                lengths: lengths(level: level), maxTier: maxTier(level: level),
                                givenFraction: givenFraction(level: level),
                                givesCrossingsFirst: level <= DifficultyCurve.easyUntil,
                                decoys: decoys(level: level))
        }
    }
}
