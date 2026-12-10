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

    // MARK: - Blocks

    @Test func thereAreTwentyFourTurnsOfACube() {
        #expect(Rules.Rotation.all.count == 24)
        #expect(Set(Rules.Rotation.all).count == 24)
    }

    /// A straight or a crest or a valley turned end for end is the same
    /// block, a curve isn't (its arc sits in one corner of the face).
    @Test func eachKindHasItsDistinctPoses() {
        #expect(Rules.poses[Rules.Kind.straight.rawValue].count == 12)
        #expect(Rules.poses[Rules.Kind.curve.rawValue].count == 24)
        #expect(Rules.poses[Rules.Kind.valley.rawValue].count == 12)
        #expect(Rules.poses[Rules.Kind.crest.rawValue].count == 12)
    }

    /// The drawn track (and the car's path) starts and ends exactly on the
    /// block's two joints, standing on the right face and leaving the right
    /// way, without jumps: blocks drawn side by side line up.
    @Test func everyPoseDrawsTrackBetweenItsJoints() {
        for kind in Rules.Kind.allCases {
            for pose in Rules.poses[kind.rawValue].indices {
                let piece = Rules.Piece(kind: kind, pose: pose, cell: Cell(2, 1, 3))
                let path = Rules.path(of: Rules.Step(piece: piece, entry: 0))
                let ends = piece.ends
                #expect(close(path[0].position, vector(ends[0].point) / 2), "\(kind) \(pose) first end")
                #expect(close(path[path.count - 1].position, vector(ends[1].point) / 2), "\(kind) \(pose) second end")
                #expect(close(path[0].normal, vector(ends[0].normal)))
                #expect(close(path[path.count - 1].normal, vector(ends[1].normal)))
                let leaving = path[1].position - path[0].position
                #expect((leaving * vector(ends[0].heading)).sum() > 0, "\(kind) \(pose) heads into the block")
                let arriving = path[path.count - 1].position - path[path.count - 2].position
                #expect((arriving * vector(ends[1].heading)).sum() < 0, "\(kind) \(pose) heads out of the block")
                for (first, second) in zip(path, path.dropFirst()) {
                    let gap = second.position - first.position
                    #expect((gap * gap).sum() < 0.04, "\(kind) \(pose) has no jumps")
                }
            }
        }
    }

    /// Wherever a block's end is, each block the car could roll into next
    /// picks the track up at the same spot, on the same face.
    @Test func joinedBlocksMeetAtTheSamePoint() {
        for kind in Rules.Kind.allCases {
            for pose in Rules.poses[kind.rawValue].indices {
                let piece = Rules.Piece(kind: kind, pose: pose, cell: Cell(3, 3, 3))
                let out = Rules.path(of: Rules.Step(piece: piece, entry: 0)).last
                #expect(out != nil)
                for next in Rules.pieces(entering: piece.ends[1].turned) {
                    let entry = next.ends.firstIndex(of: piece.ends[1].turned) ?? -1
                    #expect(entry >= 0)
                    let into = Rules.path(of: Rules.Step(piece: next, entry: entry)).first
                    guard let out, let into else { continue }
                    #expect(close(out.position, into.position, within: 1e-6), "\(kind) \(pose) → \(next.kind)")
                    #expect(close(out.normal, into.normal, within: 1e-6))
                }
            }
        }
    }

    /// Each end of each block: the car going in there comes out the other
    /// end, and with nothing beyond it, comes off the track.
    @Test func theCarRidesEachBlockFromEitherEnd() {
        for kind in Rules.Kind.allCases {
            for pose in Rules.poses[kind.rawValue].indices {
                let piece = Rules.Piece(kind: kind, pose: pose, cell: Cell(1, 1, 1))
                for (index, end) in piece.ends.enumerated() {
                    #expect(Rules.pieces(entering: end).contains(piece))
                    let run = Rules.run([piece], from: end, stations: [])
                    #expect(run.steps == [Rules.Step(piece: piece, entry: index)])
                    #expect(run.outcome == .derailed)
                }
            }
        }
    }

    // MARK: - A hand-built ring

    /// The block of `kind` the car rolls into from `side` on the ground,
    /// leaving heading `heading`.
    private func next(_ kind: Rules.Kind, from side: Rules.JointSide, heading: Cell) -> Rules.Piece? {
        Rules.pieces(entering: side, kinds: [kind]).first { piece in
            piece.ends.allSatisfy { $0.normal == Rules.up } && piece.ends.contains { $0.turned.heading == heading }
                && piece.ends.contains(side)
        }
    }

    /// A flat ring of six blocks round a 3×2 patch, the platform first.
    private func ring() -> (pieces: [Rules.Piece], start: Rules.JointSide)? {
        let east = Cell(1, 0, 0), south = Cell(0, 0, 1)
        let turns: [(Rules.Kind, Cell)] = [(.straight, east), (.curve, south), (.curve, Cell(-1, 0, 0)),
                                           (.straight, Cell(-1, 0, 0)), (.curve, Cell(0, 0, -1)), (.curve, east)]
        let start = Rules.JointSide(point: Cell(1, 1, 0), normal: Rules.up, heading: east)
        var side = start
        var pieces: [Rules.Piece] = []
        for (kind, heading) in turns {
            guard let piece = next(kind, from: side, heading: heading),
                  let entry = piece.ends.firstIndex(of: side) else { return nil }
            pieces.append(piece)
            side = piece.ends[1 - entry].turned
        }
        return side == start ? (pieces, start) : nil
    }

    /// One lap and the car is home: every block once, then it stops.
    @Test func oneLapEndsAtThePlatform() throws {
        let ring = try #require(ring())
        let run = Rules.run(ring.pieces, from: ring.start, stations: [ring.pieces[3].cell])
        #expect(run.outcome == .cleared)
        #expect(run.steps.map(\.piece) == ring.pieces, "each block once, in order, no second lap")
    }

    @Test func aStationOffTheTrackIsMissed() throws {
        let ring = try #require(ring())
        let away = Cell(5, 0, 5)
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
        let run = Rules.run(ring.pieces + [spur], from: spur.ends[1 - entry], stations: [])
        #expect(run.outcome == .looped)
    }
}
