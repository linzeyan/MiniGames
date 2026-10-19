import Foundation

/// Idiom Cross's list and difficulty curve. The puzzle itself — layout,
/// givens, bank, uniqueness, play — is `CrossFillRules`.
enum IdiomsRules {
    /// Nearly every idiom has four characters; an entry of any other length —
    /// a three-character idiom, a saying of up to nine — is a long one.
    static let usualLength = 4

    /// A headword and its definition from one of the MOE dictionaries, as
    /// tools/make_wordlists.py wrote them: both verbatim, as the license asks.
    struct Record: Decodable {
        enum Source: String, Decodable {
            /// 《成語典》
            case idioms
            /// 《重編國語辭典修訂本》, its sayings
            case revised
        }

        let headword: String
        let source: Source
        /// 1 the dictionary's main idioms, 2 the sayings, 3 its other entries —
        /// variant and clipped forms (紙上譚兵, 無可奈) whose definitions mostly
        /// point at another entry: never dealt, but known to the solver, so a
        /// variant the player knows can't make a second fill.
        let tier: Int
        let definition: String
    }

    static let records = bundledRecords

    static var bundledRecords: [Record] {
        Bundle.main.url(forResource: "idioms_zh", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode([Record].self, from: $0) } ?? []
    }

    static let lexicon = CrossFillRules.Lexicon(records.map {
        CrossFillRules.Entry(text: Array($0.headword), tier: $0.tier)
    })

    private static let byHeadword = Dictionary(records.map { ($0.headword, $0) }) { first, _ in first }

    /// The dictionary entry behind an answer: what tapping it locked shows.
    static func record(_ answer: [Character]) -> Record? {
        byHeadword[String(answer)]
    }

    static func puzzle(level: Int) -> CrossFillRules.Puzzle {
        CrossFillRules.puzzle(Tuning.spec(level: level), lexicon: lexicon)
    }

    /// Difficulty by level number. Paper estimates, to tune on a device.
    enum Tuning {
        /// From here on a board may hold one long entry.
        static let longFrom = 30
        /// The main idioms and the sayings, at every level: the sayings are
        /// all long, so `lengths` keeps them back until `longFrom`.
        static let dealtTier = 2

        /// Three idioms to learn the taps, one more every ten levels, up to eight.
        static func entries(level: Int) -> Int {
            min(8, 3 + level / 10)
        }

        static func lengths(level: Int) -> ClosedRange<Int> {
            level < longFrom ? usualLength...usualLength : 3...9
        }

        /// Half the characters at first, 30% from level 50.
        static func givenFraction(level: Int) -> Double {
            max(0.3, 0.5 - 0.004 * Double(level))
        }

        /// One from level 15, one more every fifteen levels, up to four.
        static func decoys(level: Int) -> Int {
            min(4, level / 15)
        }

        static func spec(level: Int) -> CrossFillRules.Spec {
            var spec = CrossFillRules.Spec(seed: UInt64(max(level, 1)), entries: entries(level: level),
                                           lengths: lengths(level: level), maxTier: dealtTier,
                                           givenFraction: givenFraction(level: level),
                                           givesCrossingsFirst: level <= 10, decoys: decoys(level: level))
            spec.usualLength = usualLength
            // Two different idioms crossing share one character, rarely two;
            // near twins share three (銳不可當, 勢不可當) and give each other away.
            spec.maxShared = 2
            spec.scanLimit = .max
            return spec
        }
    }
}
