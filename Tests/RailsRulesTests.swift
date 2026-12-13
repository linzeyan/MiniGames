import Testing
@testable import SmallGame

struct RailsRulesTests {
    private typealias Rules = RailsRules
    private typealias Cell = RailsRules.Cell

    private func close(_ first: SIMD3<Double>, _ second: SIMD3<Double>, within: Double = 1e-9) -> Bool {
        let gap = first - second
        return (gap * gap).sum() < within * within
    }

    private func vector(_ cell: Cell) -> SIMD3<Double> {
        SIMD3(Double(cell.x), Double(cell.y), Double(cell.z))
    }

    private func length(_ vector: SIMD3<Double>) -> Double { (vector * vector).sum().squareRoot() }

    /// Every pose of every kind, away from the origin.
    private var everyPiece: [Rules.Piece] {
        Rules.Kind.allCases.flatMap { kind in
            Rules.poses[kind.rawValue].indices.map { Rules.Piece(kind: kind, pose: $0, cell: Cell(2, 1, 3)) }
        }
    }

    // MARK: - Blocks

    @Test func thereAreTwentyFourTurnsOfACube() {
        #expect(Rules.Rotation.all.count == 24)
        #expect(Set(Rules.Rotation.all).count == 24)
    }

    /// Turns that only swap a block's ends are the same block: a straight end
    /// for end, a valley or crest flipped over its diagonal, a cross any
    /// quarter turn on its face. A curve's arc hugs one corner of its plate,
    /// so all 24 turns differ.
    @Test func eachKindHasItsDistinctPoses() {
        #expect(Rules.poses.map(\.count) == [12, 6, 24, 12, 12])
    }

    /// Turns that give a block the same ends, in the same pairs, also give it
    /// the same cells: two blocks that join the same way are the same block.
    @Test func turnsWithTheSameEndsAreTheSameBlock() {
        func pairs(_ ends: [Rules.JointSide]) -> Set<Set<Rules.JointSide>> {
            Set(stride(from: 0, to: ends.count, by: 2).map { Set([ends[$0], ends[$0 + 1]]) })
        }
        for kind in Rules.Kind.allCases {
            let shape = Rules.shape(kind)
            for rotation in Rules.Rotation.all {
                let ends = shape.ends.map(rotation.apply)
                let pose = Rules.poses[kind.rawValue].first { Set($0.ends) == Set(ends) }
                #expect(pose.map { pairs($0.ends) } == pairs(ends), "\(kind)")
                #expect(pose.map { Set($0.solid) } == Set(shape.solid.map(rotation.apply)), "\(kind)")
                #expect(pose.map { Set($0.open) } == Set(shape.open.map(rotation.apply)), "\(kind)")
            }
        }
    }

    /// What each block fills and keeps clear, and its ends, agree: the car
    /// comes in over the block's own cell at every end and leaves over the
    /// next one's; along the whole track it needs only the cells the block
    /// keeps clear (the valley's car rides through its own scooped cell).
    @Test func eachBlocksCellsAndEndsAgree() {
        let sizes: [Rules.Kind: [Int]] = [.straight: [1, 1], .cross: [1, 1], .curve: [4, 4], .valley: [4, 0],
                                          .crest: [1, 3]]
        for piece in everyPiece {
            let solid = Set(piece.solid), open = Set(piece.open)
            #expect([solid.count, open.count] == sizes[piece.kind], "\(piece.kind) cells")
            #expect(solid.isDisjoint(with: open))
            for end in piece.ends {
                #expect(solid.contains(Rules.inLine(end)), "\(piece.kind) \(piece.pose) comes in over itself")
                #expect(!solid.contains(Rules.inLine(end.turned)), "\(piece.kind) \(piece.pose) leaves itself")
            }
            let room = piece.kind == .valley ? open.union([piece.cell]) : open
            for pair in 0..<piece.ends.count / 2 {
                for sample in Rules.path(of: Rules.Step(piece: piece, entry: 2 * pair)).dropFirst().dropLast() {
                    let car = sample.position + sample.normal * 0.3
                    let cell = Cell(Int(car.x.rounded()), Int(car.y.rounded()), Int(car.z.rounded()))
                    #expect(room.contains(cell), "\(piece.kind) \(piece.pose): the car has room at \(cell)")
                }
            }
        }
    }

    /// The curve turns round its plate's outer corner at one and a half
    /// cells: in at the middle of the first cell's edge, out at the middle of
    /// the far cell's side. The crest rolls over a 0.65 rounded edge.
    @Test func theCurveTurnsOnARadiusOfOneAndAHalf() {
        let curve = Rules.path(.curve, steps: 24)
        for sample in curve {
            #expect(abs(length(sample.position - SIMD3(1.5, 0.5, -0.5)) - 1.5) < 1e-9)
        }
        #expect(close(curve[0].position, SIMD3(0, 0.5, -0.5)))
        #expect(close(curve[24].position, SIMD3(1.5, 0.5, 1)))
        let edge = Rules.path(.crest, steps: 64).filter { $0.position.y > -0.15 && $0.position.z > -0.15 }
        #expect(edge.count > 20)
        for sample in edge {
            #expect(abs(length(sample.position - SIMD3(0, -0.15, -0.15)) - 0.65) < 1e-9)
        }
    }

    /// The drawn track (and the car's path) starts and ends exactly on the
    /// block's joints, standing on the right face and leaving the right way,
    /// without jumps, along each pair of ends and from either end.
    @Test func everyPoseDrawsTrackBetweenItsJoints() {
        for piece in everyPiece {
            for entry in piece.ends.indices {
                let path = Rules.path(of: Rules.Step(piece: piece, entry: entry))
                let start = piece.ends[entry], end = piece.ends[Rules.partner(entry)]
                let name = "\(piece.kind) \(piece.pose) from \(entry)"
                #expect(close(path[0].position, vector(start.point) / 2), "\(name) first end")
                #expect(close(path[path.count - 1].position, vector(end.point) / 2), "\(name) second end")
                #expect(close(path[0].normal, vector(start.normal)))
                #expect(close(path[path.count - 1].normal, vector(end.normal)))
                let leaving = path[1].position - path[0].position
                #expect((leaving * vector(start.heading)).sum() > 0, "\(name) heads into the block")
                let arriving = path[path.count - 1].position - path[path.count - 2].position
                #expect((arriving * vector(end.heading)).sum() < 0, "\(name) heads out of the block")
                for (first, second) in zip(path, path.dropFirst()) {
                    #expect(length(second.position - first.position) < 0.2, "\(name) has no jumps")
                }
            }
        }
    }

    /// Wherever a block's end is, each block the car could roll into next
    /// picks the track up at the same spot, on the same face, without a kink.
    @Test func joinedBlocksMeetAtTheSamePoint() {
        for piece in everyPiece {
            for entry in piece.ends.indices {
                let out = Rules.path(of: Rules.Step(piece: piece, entry: entry))
                let exit = piece.ends[Rules.partner(entry)].turned
                let leaving = out[out.count - 1].position - out[out.count - 2].position
                for next in Rules.pieces(entering: exit) {
                    guard let index = next.ends.firstIndex(of: exit) else {
                        Issue.record("\(next.kind) \(next.pose) has no end at the joint")
                        continue
                    }
                    let into = Rules.path(of: Rules.Step(piece: next, entry: index))
                    let name = "\(piece.kind) \(piece.pose) → \(next.kind) \(next.pose)"
                    #expect(close(out[out.count - 1].position, into[0].position, within: 1e-6), "\(name)")
                    #expect(close(out[out.count - 1].normal, into[0].normal, within: 1e-6), "\(name)")
                    let entering = into[1].position - into[0].position
                    #expect((leaving * entering).sum() / length(leaving) / length(entering) > 0.99, "\(name) kinks")
                }
            }
        }
    }

    /// Each end of each block: the car going in there comes out the other end
    /// of its pair, and with nothing beyond it, comes off the track.
    @Test func theCarRidesEachBlockFromEitherEnd() {
        for piece in everyPiece {
            for (index, end) in piece.ends.enumerated() {
                #expect(Rules.pieces(entering: end).contains(piece))
                let run = Rules.run([piece], from: end, stations: [])
                #expect(run.steps == [Rules.Step(piece: piece, entry: index)])
                #expect(run.outcome == .derailed)
            }
        }
    }

    // MARK: - Hand-built tracks

    private let east = Cell(1, 0, 0), south = Cell(0, 0, 1), west = Cell(-1, 0, 0), north = Cell(0, 0, -1)

    /// The block of `kind` lying flat that the car rolls into from `side`,
    /// leaving heading `heading`, and the side it leaves by.
    private func lay(_ kind: Rules.Kind, from side: Rules.JointSide,
                     heading: Cell) -> (piece: Rules.Piece, next: Rules.JointSide)? {
        Rules.moves(entering: side, kinds: [kind]).first { move in
            move.piece.ends.allSatisfy { $0.normal == Rules.up } && move.next.heading == heading
        }
    }

    private func lay(_ turns: [(Rules.Kind, Cell)],
                     from start: Rules.JointSide) -> (pieces: [Rules.Piece], end: Rules.JointSide)? {
        var side = start
        var pieces: [Rules.Piece] = []
        for (kind, heading) in turns {
            guard let move = lay(kind, from: side, heading: heading) else { return nil }
            pieces.append(move.piece)
            side = move.next
        }
        return (pieces, side)
    }

    /// A flat ring of six blocks, the platform first: two straights and four
    /// 2×2 curves round a 5×4 patch.
    private func ring() -> (pieces: [Rules.Piece], start: Rules.JointSide)? {
        let start = Rules.JointSide(point: Cell(1, 1, 0), normal: Rules.up, heading: east)
        let turns: [(Rules.Kind, Cell)] = [(.straight, east), (.curve, south), (.curve, west), (.straight, west),
                                           (.curve, north), (.curve, east)]
        guard let laid = lay(turns, from: start), laid.end == start else { return nil }
        return (laid.pieces, start)
    }

    /// One lap and the car is home: every block once, then it stops.
    @Test func oneLapEndsAtThePlatform() throws {
        let ring = try #require(ring())
        let cells = ring.pieces.flatMap(\.solid)
        #expect(Set(cells).count == cells.count && cells.count == 18)
        let run = Rules.run(ring.pieces, from: ring.start, stations: [ring.pieces[3].cell])
        #expect(run.outcome == .cleared)
        #expect(run.steps.map(\.piece) == ring.pieces, "each block once, in order, no second lap")
    }

    /// A figure eight that crosses itself on a cross: the car rides the cross
    /// twice, once each way across, and comes home.
    @Test func aFigureEightRidesTheCrossTwice() throws {
        let start = Rules.JointSide(point: Cell(-1, 1, 0), normal: Rules.up, heading: east)
        let cross = try #require(lay(.cross, from: start, heading: east))
        let first = try #require(lay([(.straight, east), (.curve, north), (.curve, west), (.curve, south),
                                      (.straight, south)], from: cross.next))
        let entry = try #require(cross.piece.ends.firstIndex(of: first.end), "back at the cross")
        let second = try #require(lay([(.straight, south), (.curve, west), (.curve, north), (.curve, east),
                                       (.straight, east)], from: cross.piece.ends[Rules.partner(entry)].turned))
        #expect(second.end == start)
        let pieces = [cross.piece] + first.pieces + second.pieces
        let solid = pieces.flatMap(\.solid)
        #expect(Set(solid).count == solid.count, "no two blocks share a cell")
        #expect(Set(pieces.flatMap(\.open)).isDisjoint(with: solid))
        let run = Rules.run(pieces, from: start, stations: [])
        #expect(run.outcome == .cleared)
        let crossings = run.steps.filter { $0.piece == cross.piece }
        #expect(crossings.count == 2 && run.steps.count == pieces.count + 1)
        #expect(Set(crossings.map { $0.entry / 2 }) == [0, 1], "once each way across")
    }

    @Test func aStationOffTheTrackIsMissed() throws {
        let ring = try #require(ring())
        let away = Cell(9, 0, 9)
        let run = Rules.run(ring.pieces, from: ring.start, stations: [ring.pieces[3].cell, away])
        #expect(run.outcome == .missed([away]))
    }

    /// A gap: the car comes off at the block before it.
    @Test func aGapDerailsTheCar() throws {
        let ring = try #require(ring())
        var broken = ring.pieces
        broken.remove(at: 3)
        let run = Rules.run(broken, from: ring.start, stations: [])
        #expect(run.outcome == .derailed)
        #expect(run.steps.map(\.piece) == Array(ring.pieces.prefix(3)))
    }

    /// A spur running into the ring sends the car round and round without
    /// ever reaching where it started: that's caught, not an endless ride.
    @Test func goingRoundForeverIsCaught() throws {
        let ring = try #require(ring())
        let joint = ring.pieces[2].ends[0]
        let spur = try #require(Rules.pieces(entering: joint).first { $0 != ring.pieces[2] })
        let entry = try #require(spur.ends.firstIndex(of: joint))
        let run = Rules.run(ring.pieces + [spur], from: spur.ends[Rules.partner(entry)], stations: [])
        #expect(run.outcome == .looped)
    }
}
