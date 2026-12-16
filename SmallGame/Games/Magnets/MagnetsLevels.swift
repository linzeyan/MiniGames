import Foundation

/// Level generation, worked backwards from an answer: magnets first, the
/// ball's roll simulated, the cup set down on that roll, then the things
/// that block the easy ways in. A level is only dealt if the answer clears
/// it, still clears it nudged a little, and the bare desk doesn't.
extension MagnetsRules {
    /// What a level can hold, each first met at its `debut` level, where a
    /// one-line hint introduces it.
    enum Feature: String, CaseIterable {
        case magnet
        case obstacle
        case iron
        case relay
        case teacher
        case pusher
        case straw
        case bell
        case book
        case still
        case turntable
        case limit

        var debut: Int {
            switch self {
            case .magnet: 1
            case .obstacle: 3
            case .iron: 6
            case .relay: 8
            case .teacher: 10
            case .pusher: 14
            case .straw: 18
            case .bell: 22
            case .book: 26
            case .still: 31
            case .turntable: 36
            case .limit: 42
            }
        }

        /// Turn up now and then once met, beyond the level that introduces them.
        static let extras: [Feature] = [.iron, .teacher, .pusher, .straw, .bell, .book, .still, .turntable, .limit]
    }

    struct Level {
        var number: Int
        var board: Board
        /// The magnets the level was built from: one known way through.
        var answer: [Magnet]
        var features: Set<Feature>
        /// Sub-seeds tried before this one passed.
        var attempts: Int

        /// The feature this level introduces, if any.
        var debut: Feature? { Feature.allCases.first { $0.debut == number } }
    }

    struct Knobs {
        var magnets: Int
        var obstacles: Int
        var features: Set<Feature>
        var slack: Double
        var cupRadius: Double
        var bells: Int
    }

    static let attemptLimit = 600
    /// Sub-seeds that keep the level's own pick of features and counts
    /// before each sub-seed draws its own.
    static let keepPlanFor = 300

    static func knobs(_ number: Int, rng: inout SeededRandom) -> Knobs {
        let number = max(1, number)
        var features = Set(Feature.allCases.filter { $0.debut == number })
        var unlocked = Feature.extras.filter { $0.debut < number }
        for index in unlocked.indices.reversed() where index > 0 {
            unlocked.swapAt(index, Int(rng.next() % UInt64(index + 1)))
        }
        let chance = number <= DifficultyCurve.easyUntil ? 0.3 : DifficultyCurve.value(at: number, from: 0.3, to: 0.6)
        let room = number <= DifficultyCurve.easyUntil ? 1 : Int(DifficultyCurve.value(at: number, from: 1.2, to: 3.99))
        var extras = 0
        for feature in unlocked where extras < room && rng.unit() < chance {
            features.insert(feature)
            extras += 1
        }
        var magnets = 1
        if number >= Feature.relay.debut {
            magnets = max(1, Int(DifficultyCurve.value(at: number, from: 1.4, to: 3.5) + rng.unit() * 0.7))
        }
        if features.contains(.relay) { magnets = max(magnets, 2) }
        if features.contains(.still) { magnets = number < 120 ? 1 : min(magnets, 2) }
        let obstacles = number < Feature.obstacle.debut ? 0
            : Int(DifficultyCurve.value(at: number, from: 1.3, to: 6.99) + rng.unit() * 0.5)
        let bells = features.contains(.bell) ? (number < 80 ? 1 : 1 + Int(rng.unit() * 2)) : 0
        return Knobs(magnets: magnets, obstacles: obstacles, features: features,
                     slack: DifficultyCurve.value(at: number, from: 1.6, to: 1.12),
                     cupRadius: DifficultyCurve.value(at: number, from: 64, to: 44), bells: bells)
    }

    /// Level `number`, the same for every player: sub-seed `number × 1000 + k`
    /// for the first `k` that passes the three checks. The features and
    /// counts come from sub-seed 0, so a level that's hard to build still
    /// gets what it was dealt.
    static func level(_ number: Int) -> Level {
        let number = max(1, number)
        var first = SeededRandom(seed: mix(UInt64(number) &* 1000))
        let planned = knobs(number, rng: &first)
        for attempt in 0..<attemptLimit {
            var rng = SeededRandom(seed: mix(UInt64(number) &* 1000 &+ UInt64(attempt)))
            let drawn = knobs(number, rng: &rng)
            let knobs = attempt < keepPlanFor ? planned : drawn
            var builder = MagnetsBuilder(knobs: knobs, rng: rng)
            if let (board, answer) = builder.build(), isSound(board, answer: answer) {
                return Level(number: number, board: board, answer: answer, features: knobs.features,
                             attempts: attempt + 1)
            }
        }
        return Level(number: number, board: spare.board, answer: spare.answer, features: [.magnet],
                     attempts: attemptLimit)
    }

    /// SplitMix64's finalizer: neighboring sub-seeds would otherwise start
    /// xorshift on nearly the same first draws.
    static func mix(_ seed: UInt64) -> UInt64 {
        var mixed = seed &+ 0x9E37_79B9_7F4A_7C15
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }

    /// The last resort when no sub-seed passes: one magnet, an open desk.
    static let spare: (board: Board, answer: [Magnet]) = (
        Board(launch: Launch(position: Vec(x: 397, y: 130), velocity: Vec(x: -1.2, y: 380)),
              cup: Cup(center: Vec(x: 136, y: 1445), radius: 64), budget: 1.35),
        [Magnet(position: Vec(x: 154, y: 889), power: 0.83)]
    )

    /// The three checks: the answer fits and clears; nudged ±8 or ±5 % it
    /// still clears; no magnets at all doesn't.
    static func isSound(_ board: Board, answer: [Magnet]) -> Bool {
        guard simulate(board, magnets: [], record: false).outcome != .cleared,
              fits(answer, on: board),
              simulate(board, magnets: answer, record: false).outcome == .cleared else { return false }
        return nudges(of: answer).allSatisfy { simulate(board, magnets: $0, record: false).outcome == .cleared }
    }

    /// Whether the magnets could be set down one by one within the bar,
    /// the count and the room on the desk.
    static func fits(_ magnets: [Magnet], on board: Board) -> Bool {
        if let limit = board.limit, magnets.count > limit { return false }
        guard magnets.reduce(0, { $0 + $1.power }) <= board.budget + 1e-9 else { return false }
        for (index, magnet) in magnets.enumerated() {
            let others = Array(magnets[..<index])
            if space(at: magnet.position, on: board, magnets: others) + 1e-9 < magnet.power { return false }
        }
        return true
    }

    static let nudge = 8.0
    static let powerNudge = 0.05

    /// Each magnet moved 8 in eight directions, and made 5 % weaker and stronger.
    static func nudges(of answer: [Magnet]) -> [[Magnet]] {
        var all: [[Magnet]] = []
        for index in answer.indices {
            for turn in 0..<8 {
                var moved = answer
                moved[index].position += Vec.polar(nudge, Double(turn) * .pi / 4)
                all.append(moved)
            }
            for scale in [1 - powerNudge, 1 + powerNudge] {
                var scaled = answer
                scaled[index].power *= scale
                all.append(scaled)
            }
        }
        return all
    }
}
