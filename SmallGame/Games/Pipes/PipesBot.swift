import Foundation

/// Plays the rush for the demo and the tests: follows the pipes from the
/// tank to where the line stops, lays the next piece there when it carries
/// the line on toward the most open roof, and drops it in the farthest free
/// corner when it doesn't. Opens the gate once the line is past the target.
nonisolated enum PipesBot {
    typealias Cell = PipesRules.Cell

    enum Action: Equatable {
        case place(Cell)
        case openValve
        case wait
    }

    /// Where the line of pipes from the tank stops: the free cell it runs
    /// into and the side it enters by, or nil when it runs into something.
    struct LineEnd: Equatable {
        let cell: Cell?
        let from: Int
        let length: Int
        let cells: Set<Cell>
    }

    static func lineEnd(_ run: PipesRush.Run) -> LineEnd {
        var cell = run.round.start
        var from = PipesRules.opposite(run.round.outlet)
        var length = 0
        var seen: Set<[Int]> = []
        var cells: Set<Cell> = [run.round.tank]
        while PipesRush.Run.contains(cell), !run.round.blocked.contains(cell), cell != run.round.tank {
            guard let pipe = run[cell] else { return LineEnd(cell: cell, from: from, length: length, cells: cells) }
            guard let exit = pipe.exit(from: from),
                  seen.insert([cell.x, cell.y, pipe.channel(from)]).inserted else { break }
            cells.insert(cell)
            length += 1
            cell = Cell(x: cell.x + PipesRules.steps[exit].x, y: cell.y + PipesRules.steps[exit].y)
            from = PipesRules.opposite(exit)
        }
        return LineEnd(cell: nil, from: from, length: length, cells: cells)
    }

    static func move(_ run: PipesRush.Run) -> Action {
        guard !run.isOver, let piece = run.queue.first else { return .wait }
        let end = lineEnd(run)
        if end.length >= run.round.target + 2, run.phase == .building { return .openValve }
        guard let open = end.cell else {
            if run.phase == .flowing, !run.isFast { return .openValve }
            return dump(run, avoiding: end.cells, near: nil).map(Action.place) ?? .wait
        }
        if let exit = piece.exit(from: end.from) {
            let next = Cell(x: open.x + PipesRules.steps[exit].x, y: open.y + PipesRules.steps[exit].y)
            if room(run, from: next, without: end.cells.union([open])) >= 2 { return .place(open) }
        }
        return dump(run, avoiding: end.cells.union([open]), near: open).map(Action.place) ?? .wait
    }

    /// Free cells reachable from `start` without crossing `taken`.
    static func room(_ run: PipesRush.Run, from start: Cell, without taken: Set<Cell>) -> Int {
        guard isFree(run, start), !taken.contains(start) else { return 0 }
        var seen: Set<Cell> = [start]
        var stack = [start]
        while let cell = stack.popLast() {
            for step in PipesRules.steps {
                let next = Cell(x: cell.x + step.x, y: cell.y + step.y)
                if isFree(run, next), !taken.contains(next), seen.insert(next).inserted { stack.append(next) }
            }
        }
        return seen.count
    }

    private static func isFree(_ run: PipesRush.Run, _ cell: Cell) -> Bool {
        PipesRush.Run.contains(cell) && cell != run.round.tank && !run.round.blocked.contains(cell) && run[cell] == nil
    }

    /// The free cell farthest from the line's end, preferring ones hemmed in
    /// already, so a piece that doesn't fit spoils as little roof as it can.
    private static func dump(_ run: PipesRush.Run, avoiding taken: Set<Cell>, near end: Cell?) -> Cell? {
        var best: (cell: Cell, score: Int)?
        for y in 0..<PipesRush.height {
            for x in 0..<PipesRush.width {
                let cell = Cell(x: x, y: y)
                guard isFree(run, cell), !taken.contains(cell) else { continue }
                let distance = end.map { abs($0.x - x) + abs($0.y - y) } ?? 0
                let open = PipesRules.steps.filter { isFree(run, Cell(x: x + $0.x, y: y + $0.y)) }.count
                let score = distance * 4 - open
                if best.map({ score > $0.score }) ?? true { best = (cell, score) }
            }
        }
        return best?.cell
    }
}
