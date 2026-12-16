import Testing
@testable import SmallGame

/// One behaviour per Chain Reaction part, each on the smallest machine
/// that shows it: the first ball drops straight down from the hopper.
nonisolated struct MachinePartsTests {
    private typealias Rules = MachineRules
    private typealias Piece = MachineRules.Piece
    private typealias Cell = MachineRules.Cell

    private func piece(_ kind: Rules.Kind, _ x: Int, _ y: Int, pose: Int = 0, partner: Cell? = nil) -> Piece {
        Piece(kind: kind, cell: Cell(x: x, y: y), pose: pose, partner: partner)
    }

    private func ball(of piece: Piece, in world: Rules.World) -> Int {
        world.index(of: piece).flatMap { world.homes[$0] } ?? -1
    }

    /// A ramp turns a fall into a roll along its slope, and its mirror rolls the other way.
    @Test func aRampSendsTheBallDownItsSlope() {
        let hopper = piece(.hopper, 2, 13)
        for (ramp, sign) in [(piece(.ramp, 2, 9, pose: 0), 1.0), (piece(.ramp, 1, 9, pose: 3), -1.0)] {
            let world = Rules.run([hopper, ramp], tracks: true)
            let leaving = world.paths[ball(of: hopper, in: world)].first { $0.position.y < 9.3 }
            #expect((leaving?.velocity.x ?? 0) * sign > 2, "pose \(ramp.pose)")
        }
    }

    /// A spring sends the ball back off its face at its own fixed speed,
    /// however far the ball fell: a square hit bounces in place for ever,
    /// which is why the generator only uses springs met at a slant.
    @Test func aSpringBouncesTheBallBackAtItsOwnSpeed() {
        let hopper = piece(.hopper, 2, 13)
        for row in [4, 9] {
            let spring = piece(.spring, 2, row)
            let world = Rules.run([hopper, spring], tracks: true)
            let path = world.paths[ball(of: hopper, in: world)]
            let bounce = path.first { $0.velocity.y > 0 }
            #expect(abs((bounce?.velocity.y ?? 0) - Rules.Physics.springSpeed) < 0.2, "spring at row \(row)")
            #expect(world.outcome == .timedOut)
        }
    }

    /// A fan pushes a ball crossing its wind; a part in the way stops the wind.
    @Test func aFanPushesUntilSomethingBlocksIt() {
        let hopper = piece(.hopper, 2, 13)
        let fan = piece(.fan, 0, 8, pose: Rules.Dir.right.rawValue)
        let blown = Rules.run([hopper, fan], tracks: true)
        #expect((below(5, blown.paths[ball(of: hopper, in: blown)])?.velocity.x ?? 0) > 1)
        let blocked = Rules.run([hopper, fan, piece(.block, 1, 8)], tracks: true)
        #expect(blocked.paths[ball(of: hopper, in: blocked)].allSatisfy { $0.velocity.x == 0 })
        #expect(blocked.winds.isEmpty)
    }

    private func below(_ height: Double, _ path: [Rules.Sample]) -> Rules.Sample? {
        path.first { $0.position.y < height }
    }

    /// Hit one domino and the row falls in order, one gap apart; when the
    /// last is down the ball beside it rolls off at the push speed.
    @Test func dominoesFallInOrderAndPushTheNextBall() {
        let row = piece(.dominoes, 1, 5)
        var world = Rules.World(pieces: [piece(.hopper, 2, 13), row])
        let index = world.index(of: row) ?? -1
        let waiting = ball(of: row, in: world)
        var fell: [Double?] = Array(repeating: nil, count: Rules.dominoSpots.count)
        while world.outcome == nil {
            world.advance()
            for order in fell.indices where fell[order] == nil && !world.isStanding(.domino(order), index) {
                fell[order] = world.time
            }
            if world.woke[waiting] != nil { break }
        }
        let times = fell.compactMap { $0 }
        #expect(times.count == Rules.dominoSpots.count)
        for (first, second) in zip(times, times.dropFirst()) {
            #expect(abs(second - first - Rules.Physics.dominoGap) < 2 * Rules.Physics.step)
        }
        let start = world.toppled[index] ?? 0
        #expect(abs((world.woke[waiting] ?? 0) - start - Rules.World.pushDelay) < 2 * Rules.Physics.step)
        #expect(abs(world.balls[waiting].velocity.x - Rules.Physics.pushSpeed) < 0.2)
    }

    /// Drop a ball on the seesaw's raised end and the ball waiting on the
    /// lowered end flies up.
    @Test func aSeesawThrowsTheWaitingBall() {
        let seesaw = piece(.seesaw, 1, 5)
        let world = Rules.run([piece(.hopper, 3, 13), seesaw], tracks: true)
        let index = world.index(of: seesaw) ?? -1
        #expect(world.tilt[index] == 1, "the right end came down")
        let thrown = world.paths[ball(of: seesaw, in: world)]
        #expect((thrown.map(\.position.y).max() ?? 0) > 7.5)
    }

    /// The gate holds its ball until a ball sits in its button, then lets it roll.
    @Test func aGateOpensWhenItsButtonIsPressed() {
        let gate = piece(.gate, 5, 10, partner: Cell(x: 2, y: 4))
        let pressed = Rules.run([piece(.hopper, 2, 13), gate], tracks: true)
        let index = pressed.index(of: gate) ?? -1
        #expect(pressed.open[index])
        let held = ball(of: gate, in: pressed)
        #expect((pressed.paths[held].map(\.position.x).max() ?? 0) > 7)
        #expect((pressed.woke[held] ?? 0) >= (pressed.touches[index]?.first ?? .infinity))
        let missed = Rules.run([piece(.hopper, 0, 13), gate], tracks: true)
        #expect(!missed.open[index] && missed.woke[held] == nil, "no press, no release")
    }

    /// A ball dropping into a test tube leaves its other end at the speed it went in, pointing out of the tube.
    @Test func aTubeKeepsTheBallsSpeed() {
        let tube = piece(.tube, 2, 9, pose: 2, partner: Cell(x: 6, y: 5))
        var world = Rules.World(pieces: [piece(.hopper, 2, 13), tube])
        var before = Rules.Vec.zero
        while world.outcome == nil, !world.events.contains(.tube(world.index(of: tube) ?? -1)) {
            before = world.balls[0].velocity
            world.advance()
        }
        let arriving = (before + Rules.Vec(x: 0, y: -Rules.Physics.gravity * Rules.Physics.step)).length
        #expect(abs(world.balls[0].velocity.length - arriving) < 1e-9)
        #expect(world.balls[0].velocity.y == 0 && world.balls[0].velocity.x > 0)
        #expect(world.balls[0].position.cell == Cell(x: 6, y: 5))
    }

    /// A belt carries the ball at its own speed, the way it is set to run.
    @Test func aBeltCarriesTheBallEitherWay() {
        let hopper = piece(.hopper, 2, 13)
        for (pose, sign) in [(0, 1.0), (1, -1.0)] {
            let world = Rules.run([hopper, piece(.belt, 2, 6, pose: pose)], tracks: true)
            let path = world.paths[ball(of: hopper, in: world)]
            let leaving = path.first { $0.position.y < 6.6 && $0.time > 1 }
            #expect(abs((leaving?.velocity.x ?? 0) - sign * Rules.Physics.beltSpeed) < 0.4, "pose \(pose)")
        }
    }

    /// A funnel gathers a ball falling anywhere over it into its middle cell.
    @Test func aFunnelNarrowsTheFallToOneCell() {
        let hopper = piece(.hopper, 0, 13)
        let world = Rules.run([hopper, piece(.funnel, 0, 6)], tracks: true)
        let out = below(5.9, world.paths[ball(of: hopper, in: world)])?.position.x ?? 0
        #expect(out > 1.2 && out < 1.8)
    }

    /// A ball dropped in the beaker ends the run caught; next to it, not.
    @Test func theBeakerCatchesOnlyWhatFallsIn() {
        #expect(Rules.run([piece(.hopper, 4, 13), piece(.beaker, 4, 0)]).outcome == .caught)
        #expect(Rules.run([piece(.hopper, 4, 13), piece(.beaker, 6, 0)]).outcome == .stalled)
    }
}
