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

    /// Difficulty by level number, every knob on `DifficultyCurve`: the first
    /// forty levels are three four-character idioms with most characters
    /// printed, the full board of eight arrives at 325. Discrete knobs are
    /// whole stages of the curve; their ranges are picked so no stage edge
    /// falls on the exact 0.05 marks the curve steps to past 200.
    enum Tuning {
        /// From here on a board may hold one long entry: a third of the way
        /// up the curve, where boards grow to five idioms.
        static let longFrom = 115
        /// The main idioms and the sayings, at every level: the sayings are
        /// all long, so `lengths` keeps them back until `longFrom`.
        static let dealtTier = 2

        /// Three idioms to learn the taps; four from level 62, then one more
        /// every sixth of the curve, eight from 325.
        static func entries(level: Int) -> Int {
            min(8, Int(DifficultyCurve.value(at: level, from: 3, to: 9)))
        }

        static func lengths(level: Int) -> ClosedRange<Int> {
            level < longFrom ? usualLength...usualLength : 3...9
        }

        /// 60% of the characters at first, 30% at the top.
        static func givenFraction(level: Int) -> Double {
            DifficultyCurve.value(at: level, from: 0.6, to: 0.3)
        }

        /// None in the first seventy-odd levels, four from 350.
        static func decoys(level: Int) -> Int {
            min(4, Int(DifficultyCurve.value(at: level, from: 0, to: 4.6)))
        }

        static func spec(level: Int) -> CrossFillRules.Spec {
            var spec = CrossFillRules.Spec(seed: UInt64(max(level, 1)), entries: entries(level: level),
                                           lengths: lengths(level: level), maxTier: dealtTier,
                                           givenFraction: givenFraction(level: level),
                                           givesCrossingsFirst: level <= DifficultyCurve.easyUntil,
                                           decoys: decoys(level: level))
            spec.usualLength = usualLength
            // Two different idioms crossing share one character, rarely two;
            // near twins share three (銳不可當, 勢不可當) and give each other away.
            spec.maxShared = 2
            spec.scanLimit = .max
            return spec
        }
    }
}
