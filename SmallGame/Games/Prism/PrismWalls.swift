import Foundation

/// Where the pots go from level 41: across the routes a shortcut would take.
extension PrismRules {
    /// `count` of the dark squares `open`, picked to wall off shortcuts.
    /// First the boards one move from the solution that light every
    /// lantern with a lifted piece left out: each wall goes where it breaks
    /// the most of them. Then the routes the light would take with a lifted
    /// piece left out or an optic turned: where most of them run, nearest
    /// the solution. Any left over, at random. `blocked` when no shortcut is
    /// left.
    static func blockShortcuts(_ count: Int, of open: [Int], solved: Board, lifted: [Int],
                               using rng: inout SeededRandom) -> (cells: [Int], blocked: Bool) {
        let optics = solved.cells.indices.filter { solved.cells[$0]?.kind.isOptic == true }
        var routes = lifted.map { index in
            var route = solved
            route.cells[index] = nil
            return route
        }
        for index in optics {
            guard let piece = solved.cells[index] else { continue }
            for turn in 0..<piece.kind.turns where turn != piece.turn {
                var route = solved
                route.cells[index]?.turn = turn
                routes.append(route)
            }
        }
        func distance(_ index: Int) -> Int {
            let cell = solved.cell(index)
            return optics.map { abs(solved.cell($0).x - cell.x) + abs(solved.cell($0).y - cell.y) }.min() ?? 0
        }
        let wall = Piece(kind: .wall, isFixed: true)
        var cuts = shortcuts(of: solved, lifted: lifted)
        var open = shuffled(open, using: &rng)
        var walls: [Int] = []
        func build(_ index: Int) {
            walls.append(index)
            open.removeAll { $0 == index }
            for cut in cuts.indices { cuts[cut].cells[index] = wall }
            for route in routes.indices { routes[route].cells[index] = wall }
            cuts.removeAll { !lanternsLit($0) }
        }
        while walls.count < count, !cuts.isEmpty {
            let lit = cuts.map { trace($0).crossings }
            let scored = open.filter { index in lit.contains { $0[index] != 0 } }.map { index in
                (index, cuts.filter { cut in
                    var walled = cut
                    walled.cells[index] = wall
                    return !lanternsLit(walled)
                }.count, -distance(index))
            }
            guard let best = scored.max(by: { ($0.1, $0.2) < ($1.1, $1.2) }), best.1 > 0 else { break }
            build(best.0)
        }
        while walls.count < count {
            let lit = routes.map { trace($0).crossings }
            let scored = open.map { index in (index, lit.filter { $0[index] != 0 }.count, -distance(index)) }
            guard let best = scored.max(by: { ($0.1, $0.2) < ($1.1, $1.2) }), best.1 > 0 else { break }
            build(best.0)
        }
        return (walls + open.prefix(count - walls.count), cuts.isEmpty)
    }

    /// Boards one move from `solved` that light every lantern with one of
    /// the `lifted` pieces left out: another lifted piece moved onto a lit
    /// square, or an optic turned.
    static func shortcuts(of solved: Board, lifted: [Int]) -> [Board] {
        var found: [Board] = []
        for left in lifted {
            var without = solved
            without.cells[left] = nil
            for index in without.cells.indices {
                guard let piece = without.cells[index], piece.kind.isOptic else { continue }
                for turn in 0..<piece.kind.turns where turn != piece.turn {
                    var turned = without
                    turned.cells[index]?.turn = turn
                    if lanternsLit(turned) { found.append(turned) }
                }
                guard lifted.contains(index) else { continue }
                var bare = without
                bare.cells[index] = nil
                let lit = trace(bare).crossings
                for spot in bare.cells.indices where spot != index && bare.cells[spot] == nil && lit[spot] != 0 {
                    for turn in 0..<piece.kind.turns {
                        var moved = bare
                        moved.cells[spot] = Piece(kind: piece.kind, turn: turn)
                        if lanternsLit(moved) { found.append(moved) }
                    }
                }
            }
        }
        return found
    }
}
