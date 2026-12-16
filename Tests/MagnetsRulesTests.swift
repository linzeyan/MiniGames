import Foundation
import Testing
@testable import SmallGame

struct MagnetsRulesTests {
    private typealias Rules = MagnetsRules
    private typealias Vec = MagnetsRules.Vec

    private func vec(_ x: Double, _ y: Double) -> Vec { Vec(x: x, y: y) }

    /// A ball shot straight up the middle of the desk at `speed`, the cup far
    /// away in a corner unless one is given.
    private func board(from start: Vec = Vec(x: 450, y: 150), velocity: Vec = Vec(x: 0, y: 400),
                       cup: Rules.Cup = Rules.Cup(center: Vec(x: 120, y: 1500), radius: 60)) -> Rules.Board {
        Rules.Board(launch: Rules.Launch(position: start, velocity: velocity), cup: cup, budget: 3)
    }

    /// Levels the generator promises are checked: all of 1–100, then every
    /// ninth up to 1000.
    private static let checkedLevels = Array(1...100) + Array(stride(from: 101, through: 1000, by: 9))

    // MARK: - Generated levels

    /// Every dealt level has a way through that isn't a knife edge, and the
    /// bare desk doesn't clear it: the answer clears; moving any one of its
    /// magnets 8 units in any of eight directions, or making it 5 % weaker
    /// or stronger, still clears; launching with no magnets never does.
    /// Checked here by simulating, not by asking the generator's own check.
    @Test func everyLevelHasASturdyAnswerAndNeedsMagnets() {
        for number in Self.checkedLevels {
            let level = Rules.level(number)
            #expect(level.attempts < Rules.attemptLimit, "level \(number) fell back to the spare")
            let board = level.board
            #expect(Rules.simulate(board, magnets: level.answer).outcome == .cleared, "level \(number) answer")
            #expect(Rules.simulate(board, magnets: []).outcome != .cleared, "level \(number) bare desk")
            for (index, magnet) in level.answer.enumerated() {
                for turn in 0..<8 {
                    var moved = level.answer
                    moved[index].position = magnet.position + Vec.polar(8, Double(turn) * .pi / 4)
                    #expect(Rules.simulate(board, magnets: moved).outcome == .cleared,
                            "level \(number) magnet \(index) moved \(turn)")
                }
                for scale in [0.95, 1.05] {
                    var scaled = level.answer
                    scaled[index].power = magnet.power * scale
                    #expect(Rules.simulate(board, magnets: scaled).outcome == .cleared,
                            "level \(number) magnet \(index) ×\(scale)")
                }
            }
        }
    }

    /// The answer can actually be put down by hand: within the bar, the
    /// count and the room the desk leaves, one magnet after another.
    @Test func everyAnswerFitsTheBarTheCountAndTheDesk() {
        for number in Self.checkedLevels {
            let level = Rules.level(number)
            var session = Rules.Session(level: level)
            for magnet in level.answer {
                #expect(session.capacity(at: magnet.position) + 1e-9 >= magnet.power, "level \(number)")
                session.place(at: magnet.position, power: magnet.power)
            }
            #expect(session.magnets == level.answer, "level \(number)")
            #expect(session.launch().outcome == .cleared, "level \(number)")
        }
    }

    /// Level N is the same for every player and every time it's dealt.
    @Test func theSameNumberDealsTheSameLevel() {
        for number in [1, 2, 37, 250, 999] {
            #expect(Rules.level(number).board == Rules.level(number).board)
            #expect(Rules.level(number).answer == Rules.level(number).answer)
        }
        #expect(Rules.level(5).board != Rules.level(6).board)
    }

    /// The first levels are pinned: a generator change that reshuffles the
    /// levels players already know shows up here.
    @Test func theFirstLevelsArePinned() {
        let fingerprints = (1...3).map { number in
            let level = Rules.level(number)
            let board = level.board
            return "\(Int(board.launch.position.x)),\(Int(board.launch.position.y)) "
                + "cup \(Int(board.cup.center.x)),\(Int(board.cup.center.y)) "
                + "magnets \(level.answer.count) obstacles \(board.obstacles.count)"
        }
        #expect(fingerprints == [
            "560,130 cup 208,1150 magnets 1 obstacles 0",
            "339,130 cup 342,805 magnets 1 obstacles 0",
            "347,130 cup 479,1389 magnets 1 obstacles 1"
        ])
    }

    /// Each thing on the desk turns up first on its own level, where the
    /// hint line introduces it, and that level really has it.
    @Test func eachFeatureDebutsOnItsLevel() {
        for feature in Rules.Feature.allCases {
            let level = Rules.level(feature.debut)
            #expect(level.debut == feature)
            #expect(level.features.contains(feature), "\(feature)")
            let board = level.board
            switch feature {
            case .magnet: #expect(level.answer.count == 1)
            case .obstacle: #expect(!board.obstacles.isEmpty)
            case .iron: #expect(board.bodies.contains { $0.kind == .iron })
            case .relay: #expect(level.answer.count >= 2)
            case .teacher: #expect(board.bodies.contains { $0.kind == .teacher })
            case .pusher: #expect(board.bodies.contains { $0.kind == .pusher })
            case .straw: #expect(board.straws.count == 1)
            case .bell: #expect(!board.bells.isEmpty)
            case .book: #expect(!board.books.isEmpty)
            case .still: #expect(board.launch.isStill)
            case .turntable: #expect(board.cup.isTurning)
            case .limit: #expect(board.limit == level.answer.count)
            }
        }
        #expect(Rules.level(2).debut == nil)
    }

    /// The fallback the generator keeps for a level no sub-seed can build
    /// must itself pass the three checks.
    @Test func theSpareLevelIsSound() {
        #expect(Rules.isSound(Rules.spare.board, answer: Rules.spare.answer))
    }

    // MARK: - The roll

    /// Fixed steps: the same magnets roll the same path every time, and
    /// whether the path is recorded (the scene) or not (the generator's
    /// checks) the ball ends the same way at the same moment.
    @Test func theSameMagnetsAlwaysRollTheSamePath() {
        let level = Rules.level(140)
        let first = Rules.simulate(level.board, magnets: level.answer)
        let second = Rules.simulate(level.board, magnets: level.answer)
        #expect(first.path == second.path && first.time == second.time && first.outcome == second.outcome)
        let quiet = Rules.simulate(level.board, magnets: level.answer, record: false)
        #expect(quiet.outcome == first.outcome && quiet.time == first.time && quiet.end == first.end)
        let steps = Int((first.time / Rules.step).rounded())
        #expect(first.path.count == (steps + Rules.sampleEvery - 1) / Rules.sampleEvery + 1)
    }

    /// A magnet bends the ball toward it; roll onto its body and it sticks.
    @Test func aMagnetBendsTheBallAndHoldsItOnContact() {
        let straight = Rules.simulate(board(), magnets: [])
        #expect(straight.outcome == .offTable && abs(straight.end.x - 450) < 1e-6)
        let bent = Rules.simulate(board(), magnets: [Rules.Magnet(position: vec(650, 800), power: 0.5)])
        #expect(bent.path.contains { $0.x > 470 })
        let ahead = Rules.Magnet(position: vec(450, 700), power: 0.5)
        let stuck = Rules.simulate(board(), magnets: [ahead])
        #expect(stuck.outcome == .stuck && stuck.contact == ahead.position)
    }

    /// A same-pole magnet pushes the ball away instead.
    @Test func aSamePoleMagnetPushesTheBallAway() {
        var desk = board()
        desk.bodies = [Rules.Body(kind: .pusher, position: vec(560, 800), power: Rules.pusherPower)]
        #expect(Rules.simulate(desk, magnets: []).path.contains { $0.x < 430 })
    }

    @Test func anythingSolidStopsTheBall() {
        var desk = board()
        desk.obstacles = [Rules.Obstacle(prop: .pencilCase, center: vec(450, 900), size: vec(236, 95))]
        let run = Rules.simulate(desk, magnets: [])
        #expect(run.outcome == .crashed && run.end.y < 900)
    }

    /// Twenty seconds without the cup is a miss, even on the desk.
    @Test func aBallThatNeverArrivesRunsOutOfTime() {
        let slow = Rules.simulate(board(velocity: vec(10, 0)), magnets: [])
        #expect(slow.outcome == .timeUp && slow.time == Rules.timeLimit)
        let still = Rules.simulate(board(velocity: .zero), magnets: [])
        #expect(still.outcome == .timeUp && still.end == vec(450, 150))
    }

    /// The cup only counts once every bell has rung: a ball that rolls over
    /// the cup first, then rings the bell, is not in.
    @Test func theCupCountsOnlyAfterEveryBell() {
        let cup = Rules.Cup(center: vec(450, 1000), radius: 60)
        var before = board(cup: cup)
        before.bells = [vec(450, 600)]
        let rung = Rules.simulate(before, magnets: [])
        #expect(rung.outcome == .cleared && rung.rung[0] != nil)
        var after = board(cup: cup)
        after.bells = [vec(450, 1300)]
        let early = Rules.simulate(after, magnets: [])
        #expect(early.outcome == .offTable && early.rung[0] != nil)
        var aside = board(cup: cup)
        aside.bells = [vec(750, 600)]
        #expect(Rules.simulate(aside, magnets: []).outcome == .offTable)
    }

    /// In one straw hole, out of the other at the same speed and heading,
    /// either way round; the hole it came out of doesn't swallow it back.
    @Test func aStrawSendsTheBallOnFromItsOtherEnd() {
        var desk = board()
        desk.straws = [Rules.Straw(first: vec(450, 500), second: vec(200, 300))]
        let run = Rules.simulate(desk, magnets: [])
        #expect(run.breaks.count == 1)
        let out = run.path[run.breaks[0]]
        #expect(abs(out.x - 200) < 1e-6 && out.y >= 300 && out.y < 320)
        #expect(run.outcome == .offTable && abs(run.end.x - 200) < 1e-6)
        desk.straws = [Rules.Straw(first: vec(200, 300), second: vec(450, 500))]
        #expect(abs(Rules.simulate(desk, magnets: []).end.x - 200) < 1e-6)
    }

    /// A cup on a turntable is only there at its moment: the same roll
    /// lands in it or misses depending on where the turn has carried it.
    @Test func aTurningCupHasToBeMetInTime() {
        let arrival = (1000.0 - 150) / 400
        let spin = 0.6
        let onTime = Rules.Cup(center: vec(450, 900), radius: 50, orbit: 100, spin: spin,
                               phase: .pi / 2 - spin * arrival)
        #expect(Rules.simulate(board(cup: onTime), magnets: []).outcome == .cleared)
        var late = onTime
        late.phase += .pi / 2
        #expect(Rules.simulate(board(cup: late), magnets: []).outcome == .offTable)
    }

    // MARK: - Setting magnets down

    /// A magnet's body can't reach the desk's edge, the launcher, the book
    /// or another magnet: the room left decides how strong it can grow.
    @Test func roomOnTheDeskCapsAMagnet() {
        var desk = board()
        desk.books = [Rules.Book(center: vec(700, 700), size: vec(200, 160))]
        #expect(Rules.space(at: vec(700, 700), on: desk, magnets: []) == 0)
        #expect(Rules.space(at: vec(450, 180), on: desk, magnets: []) == 0)
        #expect(Rules.space(at: vec(10, 900), on: desk, magnets: []) == 0)
        let open = Rules.space(at: vec(300, 1000), on: desk, magnets: [])
        #expect(open == Rules.maxPower)
        let crowded = Rules.space(at: vec(300, 1000), on: desk,
                                  magnets: [Rules.Magnet(position: vec(300, 1090), power: 0.5)])
        #expect(crowded > 0 && crowded < open)
        let edge = Rules.space(at: vec(60, 1000), on: desk, magnets: [])
        #expect(Rules.radius(power: edge) <= 60 - Rules.gap + 1e-9)
    }

    /// The bar and the count are shared by every magnet on the desk, and a
    /// magnet asked to grow past them is set down at what's left.
    @Test func theBarAndTheCountLimitTheMagnets() {
        var desk = board()
        desk.budget = 1
        desk.limit = 2
        var session = Rules.Session(level: Rules.Level(number: 1, board: desk, answer: [], features: [], attempts: 1))
        let first = session.place(at: vec(300, 1000), power: 0.7)
        let second = session.place(at: vec(600, 1000), power: 0.7)
        #expect(first && second)
        #expect(abs(session.magnets[1].power - 0.3) < 1e-9 && session.left < 1e-9)
        #expect(session.refusal(at: vec(450, 1300)) == .limit)
        session.remove(1)
        #expect(session.refusal(at: vec(450, 1300)) == nil)
        desk.books = [Rules.Book(center: vec(450, 1300), size: vec(200, 160))]
        let booked = Rules.Session(level: Rules.Level(number: 1, board: desk, answer: [], features: [], attempts: 1))
        #expect(booked.refusal(at: vec(450, 1300)) == .book)
    }

    /// A magnet dragged where it doesn't fit stays where it was.
    @Test func aMagnetOnlyMovesWhereItFits() {
        var session = Rules.Session(level: Rules.Level(number: 1, board: board(), answer: [], features: [],
                                                       attempts: 1))
        session.place(at: vec(300, 1000), power: 0.6)
        session.place(at: vec(600, 1000), power: 0.6)
        let crowded = session.move(0, to: vec(590, 1010))
        #expect(!crowded && session.magnets[0].position == vec(300, 1000))
        let open = session.move(0, to: vec(300, 1200))
        #expect(open && session.magnets[0].position == vec(300, 1200))
        #expect(session.magnet(at: vec(305, 1195), reach: 10) == 0)
    }

    /// A miss changes nothing on the desk: the magnets stay and the roll
    /// stays as the trail to adjust by; a clear leaves no trail.
    @Test func aMissKeepsTheMagnetsAndTheTrail() {
        let level = Rules.level(4)
        var session = Rules.Session(level: level)
        let miss = session.launch()
        #expect(miss.outcome != .cleared && session.trail?.path == miss.path)
        for magnet in level.answer { session.place(at: magnet.position, power: magnet.power) }
        let before = session.magnets
        #expect(session.launch().outcome == .cleared)
        #expect(session.magnets == before && session.trail == nil)
    }

    /// The hint shows one magnet of the answer at a time, the next one once
    /// that one is down.
    @Test func theHintShowsTheNextAnswerMagnetNotYetDown() {
        let level = Rules.level(Rules.Feature.relay.debut)
        var session = Rules.Session(level: level)
        #expect(session.hint == level.answer[0])
        session.place(at: level.answer[0].position + vec(3, -3), power: level.answer[0].power)
        #expect(session.hint == level.answer[1])
        session.place(at: level.answer[1].position, power: level.answer[1].power)
        #expect(session.hint == nil)
    }

    // MARK: - Record

    /// The record is levels cleared, stored like every other game's best:
    /// a player's saved count reads back unchanged, so they pick up at the
    /// next level after any update.
    @Test func theRecordIsLevelsClearedUnderItsKey() {
        let suite = "MagnetsRulesTests.record"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defaults.set(12, forKey: "highscore.magnets")
        let store = ScoreStore(defaults: defaults, cloud: nil)
        #expect(store.highScore(for: .magnets) == 12)
        #expect(!store.submit(11, for: .magnets) && store.submit(13, for: .magnets))
        #expect(GameID.magnets.category == .puzzle)
    }
}
