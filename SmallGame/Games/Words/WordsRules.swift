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

    /// Difficulty by level number. Paper estimates, to tune on a device.
    enum Tuning {
        /// Three words to learn the taps, one more every eight levels, up to eight.
        static func entries(level: Int) -> Int {
            min(8, 3 + level / 8)
        }

        static func lengths(level: Int) -> ClosedRange<Int> {
            level <= 10 ? 3...5 : WordsRules.lengths
        }

        /// The curriculum's words alone for twenty levels, then SCOWL's most
        /// common, then the rest.
        static func maxTier(level: Int) -> Int {
            level <= 20 ? 1 : level <= 60 ? 2 : 3
        }

        /// Half the letters at first, a quarter from level 50.
        static func givenFraction(level: Int) -> Double {
            max(0.25, 0.5 - 0.005 * Double(level))
        }

        static func decoys(level: Int) -> Int {
            level >= 60 ? 3 : level >= 40 ? 2 : level >= 20 ? 1 : 0
        }

        static func spec(level: Int) -> CrossFillRules.Spec {
            CrossFillRules.Spec(seed: UInt64(max(level, 1)), entries: entries(level: level),
                                lengths: lengths(level: level), maxTier: maxTier(level: level),
                                givenFraction: givenFraction(level: level), givesCrossingsFirst: level <= 10,
                                decoys: decoys(level: level))
        }
    }
}
