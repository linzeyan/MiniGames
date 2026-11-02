import Foundation

/// Capsule Pals' content: the forms a pet grows through and the numbers its
/// day runs on. Forms are saved by string id (`pet.<line>_<stage>`), so a
/// form can be added or retired without breaking a save.
nonisolated enum PetContent {
    enum Stage: String, CaseIterable, Comparable {
        case egg, baby, child, teen, legend

        static func < (lhs: Stage, rhs: Stage) -> Bool {
            allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
        }
    }

    /// The five teen and legend lines. The first four follow the ability
    /// trained most; the yard chicken is what a neglected child grows into.
    enum Line: String, CaseIterable {
        case bear, cat, pangolin, owl, chicken
    }

    /// The four abilities training raises; each one leads to a line.
    enum Stat: String, CaseIterable {
        case power, speed, stamina, wit

        var line: Line {
            switch self {
            case .power: .bear
            case .speed: .cat
            case .stamina: .pangolin
            case .wit: .owl
            }
        }
    }

    /// A child's nature, set by how its baby days went.
    enum Temper: String, CaseIterable {
        case calm, wild

        /// The line an untrained child drifts toward: a calm one reads, a
        /// wild one runs.
        var leaning: Stat { self == .calm ? .wit : .speed }
    }

    struct Form: Equatable {
        let id: String
        let stage: Stage
        let line: Line?
        let temper: Temper?
    }

    static let egg = "pet.egg"
    static let baby = "pet.baby"

    static func child(_ temper: Temper) -> String { "pet.child_" + temper.rawValue }
    static func teen(_ line: Line) -> String { "pet." + line.rawValue + "_teen" }
    static func legend(_ line: Line) -> String { "pet." + line.rawValue + "_legend" }

    /// Every form in the order the book shows them; the egg first, though
    /// the book leaves it out.
    static let forms: [Form] = [Form(id: egg, stage: .egg, line: nil, temper: nil),
                                Form(id: baby, stage: .baby, line: nil, temper: nil)]
        + Temper.allCases.map { Form(id: child($0), stage: .child, line: nil, temper: $0) }
        + Line.allCases.map { Form(id: teen($0), stage: .teen, line: $0, temper: nil) }
        + Line.allCases.map { Form(id: legend($0), stage: .legend, line: $0, temper: nil) }

    /// The book: every form a pet can hatch or grow into. The egg doesn't count.
    static let dex: [String] = forms.filter { $0.stage != .egg }.map(\.id)

    private static let byID = Dictionary(uniqueKeysWithValues: forms.map { ($0.id, $0) })

    static func form(_ id: String) -> Form? { byID[id] }

    static func stage(of id: String) -> Stage { byID[id]?.stage ?? .baby }

    /// The sprite for a form: `pet.bear_teen` is `pet_bear_teen`.
    static func picture(_ id: String) -> String { id.replacingOccurrences(of: ".", with: "_") }

    /// What a form id this version no longer knows becomes: the same stage
    /// on the line its best ability leads to, so a retired form never costs
    /// the player the pet itself.
    static func closestForm(to id: String, best: Stat) -> String {
        if form(id) != nil { return id }
        if id.hasSuffix("_legend") { return legend(best.line) }
        if id.hasSuffix("_teen") { return teen(best.line) }
        if id.hasPrefix("pet.child") { return child(.calm) }
        return baby
    }

    /// Opponents wear the forms already drawn, the weakest first: children
    /// early on the ladder, teens through the middle, legends at the top.
    static func opponentForm(_ number: Int) -> String {
        let pool: [String] = switch number {
        case ...12: Temper.allCases.map(child) + [baby]
        case ...120: Line.allCases.map(teen)
        default: Line.allCases.map(legend)
        }
        return pool[(number * 7 + 3) % pool.count]
    }
}

/// The numbers a pet's day runs on, all in real seconds.
nonisolated enum PetTuning {
    static let hatch: TimeInterval = 60
    static let babyDays: TimeInterval = 30 * 60
    static let childDays: TimeInterval = 6 * 3600
    static let teenDays: TimeInterval = 24 * 3600

    static let hearts = 4

    /// How long a heart of fullness lasts. A baby's half hour is the
    /// hatching session: it gets hungry every few minutes, so whether the
    /// player stays to look after it decides its temper. A child keeps the
    /// classic hour; teens and legends slow down, so three look-ins a day
    /// can still raise a legend.
    static func hungerHeart(_ stage: PetContent.Stage) -> TimeInterval {
        switch stage {
        case .egg, .baby: 6 * 60
        case .child: 60 * 60
        case .teen, .legend: 90 * 60
        }
    }

    /// How long a heart of cheer lasts.
    static func moodHeart(_ stage: PetContent.Stage) -> TimeInterval {
        switch stage {
        case .egg, .baby: 7 * 60
        case .child: 75 * 60
        case .teen, .legend: 120 * 60
        }
    }

    /// An empty gauge left this long is a care mistake, and another each
    /// `emptyRepeat` it stays empty; a baby gets less slack.
    static func emptyGrace(_ stage: PetContent.Stage) -> TimeInterval {
        stage <= .baby ? 5 * 60 : 15 * 60
    }

    static let emptyRepeat: TimeInterval = 60 * 60
    static let poopEvery: TimeInterval = 3 * 3600
    /// The poop count that makes a pet sick when another one lands.
    static let sickPoops = 3
    static let maxPoops = 4
    /// Each stretch this long sick and untreated is a care mistake.
    static let sickMistake: TimeInterval = 6 * 3600
    /// Asleep with the lights on this long is a care mistake (once a night).
    static let lightsGrace: TimeInterval = 30 * 60
    /// Local time: asleep from 22:00, awake at 07:00; from 19:00 the lamp
    /// may go off ahead of bedtime, so an evening look-in can see to it.
    static let bedtime = 22
    static let wakeUp = 7
    static let dusk = 19

    /// A gap longer than this between two settlements is an absence, and
    /// one absence adds at most `awayMistakes`, however long it was.
    static let away: TimeInterval = 5 * 60
    static let awayMistakes = 2

    /// A baby with at most this many mistakes grows calm, otherwise wild.
    static let calmMistakes = 1
    /// A child with at least this many mistakes grows into a yard chicken.
    static let chickenMistakes = 4
    static let legendWins = 5
    static let legendMistakes = 3

    /// Kilograms on entering each stage; this many over it makes a pet sick.
    static func baseWeight(_ stage: PetContent.Stage) -> Int {
        switch stage {
        case .egg: 0
        case .baby: 5
        case .child: 12
        case .teen: 25
        case .legend: 40
        }
    }

    static let fatMargin = 8
    static let overfeedWeight = 2

    /// Starting hearts of a newly hatched baby: enough for its first half
    /// hour, low enough that feeding it is the first thing the player does.
    static let hatchHearts = 3

    /// The longest step `advance` takes; boundaries (bedtime, waking) are
    /// always stepped to exactly.
    static let step: TimeInterval = 60
}
