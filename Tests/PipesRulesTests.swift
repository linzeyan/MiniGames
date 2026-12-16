import Testing
@testable import SmallGame

struct PipesRulesTests {
    private typealias Rules = PipesRules
    private typealias Cell = PipesRules.Cell
    private typealias Pipe = PipesRules.Pipe

    private func at(_ x: Int, _ y: Int) -> Cell { Cell(x: x, y: y) }

    /// A board from rows drawn top to bottom: `A`/`B` tanks and `a`/`b` taps
    /// opening to the side given in `ends`, box-drawing pipes, `╬` a bridge.
    private func board(_ rows: [String], ends: [Cell: Int] = [:], locked: Set<Cell> = []) -> Rules.Board {
        let masks: [Character: Int] = ["│": 5, "─": 10, "└": 3, "┌": 6, "┐": 12, "┘": 9, "├": 7, "┬": 14, "┤": 13,
                                       "┴": 11, "┼": 15]
        var board = Rules.Board(width: rows[0].count, height: rows.count)
        for (row, line) in rows.enumerated() {
            for (x, char) in line.enumerated() {
                let cell = at(x, rows.count - 1 - row)
                var pipe: Pipe
                switch char {
                case "╬": pipe = Pipe(shape: .bridge)
                case "A", "B", "a", "b":
                    let tank = char == "A" || char == "a" ? 0 : 1
                    pipe = Pipe(shape: .end, turn: ends[cell] ?? 0,
                                role: char.isUppercase ? .tank(tank) : .faucet(tank))
                default:
                    guard let mask = masks[char] else { continue }
                    let fit = Rules.Shape.fitting(mask)
                    pipe = Pipe(shape: fit.shape, turn: fit.turn)
                }
                pipe.isLocked = locked.contains(cell)
                board[cell] = pipe
            }
        }
        return board
    }

    private func solved(_ puzzle: Rules.Puzzle) -> Rules.Board {
        var board = puzzle.board
        for index in board.cells.indices {
            guard var pipe = board.cells[index], pipe.shape != .bridge else { continue }
            pipe.turn = Rules.Shape.fitting(puzzle.solution[index]).turn
            board.cells[index] = pipe
        }
        return board
    }

    // MARK: - Water

    /// Turning is clockwise: a quarter turn takes an opening from up to right.
    @Test func aQuarterTurnIsClockwise() {
        #expect(Rules.rotated(0b0001, by: 1) == 0b0010)
        #expect(Rules.rotated(0b1001, by: 1) == 0b0011)
        #expect(Rules.Shape.fitting(0b1010) == (.straight, 1))
        #expect(Rules.Shape.fitting(0b1100) == (.elbow, 2))
    }

    /// Water fills only pipes whose openings meet; one tap fed and nothing
    /// open is a solved board.
    @Test func waterRunsWhereOpeningsMeet() {
        let solved = board(["A─┐", "  │", "  a"], ends: [at(0, 2): 1, at(2, 0): 0])
        #expect(Rules.isSolved(solved))
        var turned = solved
        turned[at(1, 2)]?.turn = 0
        let flow = Rules.flow(turned)
        #expect(!flow.isWet(turned.index(at(2, 2))) && !Rules.isSolved(turned))
    }

    /// An opening facing the edge, or a pipe without the matching opening,
    /// leaks — even if every tap runs, the board isn't solved.
    @Test func everyOpenEndLeaks() {
        let spill = board(["A┬a"], ends: [at(0, 0): 1, at(2, 0): 3])
        let flow = Rules.flow(spill)
        #expect(flow.water[spill.index(at(2, 0)) * 2] == 1)
        #expect(flow.leaks == [Rules.Leak(cell: at(1, 0), dir: 2)])
        #expect(!Rules.isSolved(spill, flow))
        let wall = board(["A│a"], ends: [at(0, 0): 1, at(2, 0): 3])
        #expect(Rules.flow(wall).leaks == [Rules.Leak(cell: at(0, 0), dir: 1)])
    }

    /// Two tanks' water must never meet, and a tap only counts with water
    /// from its own tank.
    @Test func twoTanksNeverMix() {
        let joined = board(["A─B"], ends: [at(0, 0): 1, at(2, 0): 3])
        #expect(Set(Rules.flow(joined).mixed) == [0, 1, 2] && !Rules.isSolved(joined))
        let wrongTap = board(["A─b"], ends: [at(0, 0): 1, at(2, 0): 3])
        #expect(!Rules.isSolved(wrongTap))
        let right = board(["A─a", "B─b"], ends: [at(0, 1): 1, at(2, 1): 3, at(0, 0): 1, at(2, 0): 3])
        #expect(Rules.isSolved(right))
    }

    /// A bridge carries two lines across without joining them: each tank's
    /// water goes straight over, and neither reaches the other's tap.
    @Test func bridgesDontConnect() {
        let crossing = board([" b ", "A╬a", " B "], ends: [at(1, 2): 2, at(0, 1): 1, at(2, 1): 3, at(1, 0): 0])
        let flow = Rules.flow(crossing)
        let bridge = crossing.index(at(1, 1))
        #expect(flow.water[bridge * 2] == 1 && flow.water[bridge * 2 + 1] == 2)
        #expect(flow.mixed.isEmpty && flow.leaks.isEmpty && Rules.isSolved(crossing, flow))
    }

    /// Locked pipes, tanks, crosses and bridges don't turn, and a refused
    /// turn leaves nothing to undo.
    @Test func lockedPipesDontTurn() {
        let start = board(["A─┐", "  a"], ends: [at(0, 1): 1, at(2, 0): 1], locked: [at(1, 1)])
        let puzzle = Rules.Puzzle(number: 0, board: start, solution: start.cells.map { $0?.mask ?? 0 },
                                  order: start.cells.indices.map { $0 })
        var session = Rules.PuzzleSession(puzzle: puzzle)
        let lockedTurned = session.rotate(at(1, 1))
        let tankTurned = session.rotate(at(0, 1))
        #expect(!lockedTurned && !tankTurned && !session.canUndo)
        let elbowTurned = session.rotate(at(2, 1))
        #expect(elbowTurned && session.canUndo)
        #expect(!Rules.Pipe(shape: .bridge).canTurn && !Rules.Pipe(shape: .cross).canTurn)
    }

    // MARK: - Puzzle levels

    private static let sampled = Array(1...200) + Array(stride(from: 207, through: 2000, by: 7))

    /// Every level is solvable the way it was built, every tap on the way
    /// gets its own tank's water, and the dealt board is never already done.
    @Test func everyLevelIsSolvableAndDealtUnsolved() {
        for level in Self.sampled {
            let puzzle = Rules.puzzle(level)
            let board = solved(puzzle)
            let flow = Rules.flow(board)
            #expect(Rules.isSolved(board, flow), "level \(level) solution")
            #expect(!Rules.isSolved(puzzle.board), "level \(level) dealt solved")
            #expect(board.faucets.allSatisfy { flow.water[$0.index * 2] == UInt8(1) << $0.tank }, "level \(level)")
        }
    }

    /// The knobs show up on the board: bridges, locks and second tanks
    /// arrive when the plan says, and the board only grows.
    @Test func levelsCarryTheirKnobs() {
        var last = (width: 0, height: 0)
        for level in Self.sampled {
            let board = Rules.puzzle(level).board
            #expect(board.width >= last.width && board.height >= last.height, "level \(level) shrank")
            last = (board.width, board.height)
            #expect(board.cells.filter { $0?.shape == .bridge }.count == Rules.bridges(level: level), "level \(level)")
            #expect(board.cells.filter { $0?.isLocked == true }.count == Rules.locks(level: level), "level \(level)")
            #expect(board.tanks.count == Rules.tanks(level: level), "level \(level)")
        }
        #expect(Rules.size(level: 1) == (4, 5) && Rules.size(level: 400) == (8, 11))
        #expect(Rules.locks(level: 40) == 0 && Rules.locks(level: 41) > 0)
        #expect(Rules.bridges(level: 60) == 0 && Rules.bridges(level: 61) > 0)
        #expect(Rules.tanks(level: 89) == 1 && Rules.tanks(level: 91) == 2)
    }

    /// Level N is the same board for everyone, every time.
    @Test func levelsArePinnedByNumber() {
        for level in [1, 41, 61, 91, 300] {
            #expect(Rules.puzzle(level).board == Rules.puzzle(level).board)
            #expect(Rules.puzzle(level).solution == Rules.puzzle(level).solution)
        }
        #expect(Rules.puzzle(5).board != Rules.puzzle(6).board)
    }

    /// The hint locks one cell the right way; undo and restart keep it, so a
    /// hint is never lost to a stray tap.
    @Test func hintsSurviveUndoAndRestart() throws {
        var session = Rules.PuzzleSession(puzzle: Rules.puzzle(12))
        let target = try #require(session.nextWrong)
        let later = session.puzzle.order.drop { $0 != target }.dropFirst()
        let other = try #require(later.first { session.board.cells[$0]?.canTurn == true })
        let turned = session.rotate(session.board.cell(other))
        #expect(turned)
        let hinted = session.hint()
        #expect(hinted == session.board.cell(target))
        let turnedHinted = session.rotate(session.board.cell(target))
        #expect(session.isRight(target) && !turnedHinted)
        session.undo()
        #expect(session.isRight(target) && session.board.cells[target]?.isLocked == true)
        session.restart()
        #expect(session.isRight(target) && session.board.cells[target]?.isLocked == true)
    }

    /// Following the hint order cell by cell solves a level: the demo can
    /// always finish, and so can a player leaning on hints.
    @Test func turningTheWrongCellsSolves() {
        for level in [1, 45, 95, 260] {
            var session = Rules.PuzzleSession(puzzle: Rules.puzzle(level))
            var taps = 0
            while let wrong = session.nextWrong, taps < 1000 {
                _ = session.rotate(session.board.cell(wrong))
                taps += 1
            }
            #expect(session.isSolved, "level \(level)")
        }
    }

    // MARK: - Rush

    /// The same seed deals the same queue and the same roofs, so a run can be
    /// replayed (the demo, the tests); another seed deals another.
    @Test func theQueueIsSeeded() {
        var one = PipesRush.Run(seed: 7)
        var two = PipesRush.Run(seed: 7)
        #expect(one.queue == two.queue && one.round == two.round)
        for x in 0..<5 {
            _ = one.place(at: at(x, 0))
            _ = two.place(at: at(x, 0))
        }
        #expect(one.queue == two.queue && one.cells == two.cells)
        #expect(PipesRush.Run(seed: 8).queue != PipesRush.Run(seed: 7).queue)
    }

    /// A run on a fixed roof: the tank at (3, 4) opening right, the pipes given.
    private func run(_ pieces: [(Cell, Pipe)], tank: Cell = Cell(x: 3, y: 4), target: Int = 8) -> PipesRush.Run {
        let round = PipesRush.Round(number: 1, tank: tank, outlet: 1, blocked: [], target: target, secondsPerCell: 1,
                                    countdown: 10)
        return PipesRush.Run(seed: 1, round: round, layout: Dictionary(uniqueKeysWithValues: pieces))
    }

    private func advance(_ run: inout PipesRush.Run, seconds: Double) -> [PipesRush.Event] {
        var events: [PipesRush.Event] = []
        for _ in 0..<Int(seconds * 60) {
            events += run.advance(1.0 / 60)
        }
        return events
    }

    private let across = Pipe(shape: .straight, turn: 1)

    /// Water fills pipe after pipe and ends where nothing takes it; a pipe it
    /// has reached can't be laid over, a dry one can.
    @Test func waterCantBeBuiltOver() {
        var line = run([(at(4, 4), across), (at(5, 4), across)])
        line.openValve()
        _ = advance(&line, seconds: 0.1)
        #expect(line.phase == .flowing && line.water?.cell == at(4, 4))
        let overWet = line.place(at: at(4, 4))
        let overDry = line.place(at: at(5, 4))
        #expect(overWet == .refused && overDry == .replaced)
        let events = advance(&line, seconds: 3)
        #expect(events.contains(.filled(at(4, 4), count: 1)))
        let afterOver = line.place(at: at(0, 0))
        #expect(line.isOver && afterOver == .refused)
    }

    /// Ten points a pipe up to the target and fifty past it; laying over a
    /// dry pipe costs twenty, never below nothing.
    @Test func scoringFollowsTheRules() {
        var line = run((4...6).map { (at($0, 4), across) } + [(at(0, 0), across)], target: 2)
        line.openValve()
        _ = advance(&line, seconds: 2.5)
        #expect(line.filled == 2 && line.score == 20)
        _ = advance(&line, seconds: 1.5)
        #expect(line.isOver && line.isCleared && line.filled == 3 && line.score == 10 + 10 + 50)
        let upward = Pipe(shape: .straight, turn: 0)
        var fixing = run([(at(4, 4), across), (at(5, 4), across), (at(6, 4), Pipe(shape: .elbow, turn: 3)),
                          (at(6, 5), upward), (at(6, 6), upward), (at(0, 0), across)], target: 9)
        fixing.openValve()
        _ = advance(&fixing, seconds: 3.5)
        #expect(fixing.score == 30)
        let once = fixing.place(at: at(0, 0))
        #expect(once == .replaced && fixing.score == 10)
        let twice = fixing.place(at: at(0, 0))
        #expect(twice == .replaced && fixing.score == 0)
    }

    /// A bridge the water crosses both ways scores a hundred more, and the
    /// two crossings fill two channels of one cell without joining them.
    @Test func crossingABridgeBothWaysScores() {
        let loop = [(at(3, 4), Pipe(shape: .bridge)), (at(4, 4), Pipe(shape: .elbow, turn: 2)),
                    (at(4, 3), Pipe(shape: .elbow, turn: 3)), (at(3, 3), Pipe(shape: .elbow, turn: 0)),
                    (at(3, 5), Pipe(shape: .straight, turn: 0))]
        var crossing = run(loop.map { ($0.0, $0.1) }, tank: at(2, 4), target: 99)
        crossing.openValve()
        let events = advance(&crossing, seconds: 7)
        #expect(events.contains(.crossed(at(3, 4))))
        #expect(crossing.filled == 6 && crossing.score == 6 * 10 + 100)
    }

    /// Water that leaves the tank into nothing ends the round at once.
    @Test func anEmptyOutletLeaksAtOnce() {
        var dry = run([])
        dry.openValve()
        let events = dry.advance(0.01)
        #expect(events == [.opened, .leaked(at(3, 4), dir: 1)] && dry.isOver && !dry.isCleared)
    }

    /// Later rounds run the water faster, give less time before the gate
    /// opens and ask for longer lines; obstacles come from round three.
    @Test func roundsGetFaster() {
        for round in 1..<30 {
            #expect(PipesRush.secondsPerCell(round: round + 1) <= PipesRush.secondsPerCell(round: round))
            #expect(PipesRush.countdown(round: round + 1) <= PipesRush.countdown(round: round))
            #expect(PipesRush.target(round: round + 1) >= PipesRush.target(round: round))
        }
        #expect(PipesRush.secondsPerCell(round: 20) < PipesRush.secondsPerCell(round: 1) / 2)
        #expect(PipesRush.obstacles(round: 2) == 0 && PipesRush.obstacles(round: 3) > 0)
    }

    /// Every roof leaves room for the round's line: obstacles never wall the
    /// tank in (a simple path from the first cell at least as long as the target).
    @Test func everyRoofHasRoomForTheTarget() {
        for seed in 1...10 {
            var rng = SeededRandom(seed: UInt64(seed))
            for number in 1...20 {
                let round = PipesRush.round(number, using: &rng)
                #expect(longestPath(round) >= round.target, "seed \(seed) round \(number)")
            }
        }
    }

    private func longestPath(_ round: PipesRush.Round) -> Int {
        var used = round.blocked.union([round.tank, round.start])
        var best = 0
        var visits = 0
        func walk(_ cell: Cell, _ length: Int) {
            visits += 1
            best = max(best, length)
            guard best < round.target, visits < 100_000 else { return }
            for step in Rules.steps {
                let next = Cell(x: cell.x + step.x, y: cell.y + step.y)
                guard PipesRush.Run.contains(next), !used.contains(next) else { continue }
                used.insert(next)
                walk(next, length + 1)
                used.remove(next)
            }
        }
        walk(round.start, 1)
        return best
    }

    /// The demo's bot, laying only the queue's next piece, clears the first
    /// round on every seed tried: the opening round is always within reach.
    @Test func theBotClearsTheFirstRound() {
        for seed in 1...20 {
            var run = PipesRush.Run(seed: UInt64(seed))
            var clock = 0.0
            var nextMove = 0.0
            while !run.isOver, clock < 300 {
                clock += 1.0 / 30
                if clock >= nextMove {
                    nextMove = clock + 0.6
                    switch PipesBot.move(run) {
                    case .place(let cell): _ = run.place(at: cell)
                    case .openValve: run.openValve()
                    case .wait: break
                    }
                }
                _ = run.advance(1.0 / 30)
            }
            #expect(run.isCleared, "seed \(seed)")
        }
    }
}
