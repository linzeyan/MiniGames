import Foundation

/// How many blocks apart two joint sides are: every side the car can reach
/// within a few blocks of one standard side, found once and read in the
/// frame of whichever side asks.
nonisolated extension RailsRules {
    /// The table holds every side up to this many blocks away.
    static let gapDepth = 7

    /// The fewest blocks that could take the car heading through `side`
    /// on to heading through `target`, ignoring anything in the way: exact
    /// up to `gapDepth`, a lower bound past it.
    static func gap(from side: JointSide, to target: JointSide) -> Int {
        if side == target { return 0 }
        let offset = target.point &- side.point
        let fallback = max(gapDepth + 1, (abs(offset.x) + abs(offset.y) + abs(offset.z) + 5) / 6)
        guard let turn = frames[frameKey(side.normal, side.heading)],
              let key = gapKey(turn.apply(offset), turn.apply(target.normal), turn.apply(target.heading)),
              let found = gaps[key] else { return fallback }
        return Int(found)
    }

    private static let origin = JointSide(point: Cell(0, 1, -1), normal: up, heading: Cell(0, 0, 1))

    private static func direction(_ vector: Cell) -> Int {
        vector.x != 0 ? (vector.x > 0 ? 0 : 1) : vector.y != 0 ? (vector.y > 0 ? 2 : 3) : (vector.z > 0 ? 4 : 5)
    }

    private static func frameKey(_ normal: Cell, _ heading: Cell) -> Int { direction(normal) * 6 + direction(heading) }

    private static func gapKey(_ offset: Cell, _ normal: Cell, _ heading: Cell) -> Int? {
        guard abs(offset.x) < 64, abs(offset.y) < 64, abs(offset.z) < 64 else { return nil }
        return (offset.x + 64) | (offset.y + 64) << 7 | (offset.z + 64) << 14 | direction(normal) << 21
            | direction(heading) << 24
    }

    /// The turn that brings each (normal, heading) to the origin's (up, +z).
    private static let frames: [Int: Rotation] = Dictionary(uniqueKeysWithValues: Rotation.all.map {
        (frameKey($0.rows[1], $0.rows[2]), $0)
    })

    private static let gaps: [Int: UInt8] = {
        var table: [Int: UInt8] = [:]
        var seen: Set<JointSide> = [origin]
        var frontier = [origin]
        for depth in 1...gapDepth {
            var next: [JointSide] = []
            for side in frontier {
                for piece in pieces(entering: side, kinds: [.straight, .curve, .valley, .crest]) {
                    let out = piece.ends[partner(piece.ends.firstIndex(of: side) ?? 0)].turned
                    guard seen.insert(out).inserted else { continue }
                    next.append(out)
                    if let key = gapKey(out.point &- origin.point, out.normal, out.heading) {
                        table[key] = UInt8(depth)
                    }
                }
            }
            frontier = next
        }
        return table
    }()
}
