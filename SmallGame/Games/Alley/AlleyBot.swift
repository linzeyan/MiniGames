import Foundation

enum AlleyBot {
    static let margin = 1.0
    static let chaseFrightLeft = 1.5

    typealias Cell = AlleyRules.Cell
    typealias Maze = AlleyRules.Maze
    typealias Direction = AlleyRules.Direction

    static func direction(for game: AlleyRules.Game) -> Direction? {
        guard game.stage == .playing else { return nil }
        let cat = game.cat
        let field = Field(game)
        guard cat.progress > 0 else {
            let found = field.explore(from: cat.cell, at: 0, behind: nil, heading: cat.heading)
            return found.goal ?? roomiest(found.room)
        }
        let back = AlleyRules.opposite(cat.heading)
        let forward = field.explore(from: cat.ahead, at: 1 - cat.progress, behind: cat.cell, heading: cat.heading)
        if let goal = forward.goal {
            return goal
        }
        let behind = field.explore(from: cat.cell, at: cat.progress, behind: cat.ahead, heading: cat.heading)
        if let turn = behind.goal {
            return turn != cat.heading && cat.progress < AlleyRules.lateTurn ? turn : back
        }
        if behind.room.values.reduce(0, +) > forward.room.values.reduce(0, +) {
            return back
        }
        return roomiest(forward.room) ?? cat.heading
    }

    private static func roomiest(_ room: [Direction: Int]) -> Direction? {
        AlleyRules.directions.filter { room[$0] != nil }.max { room[$0, default: 0] < room[$1, default: 0] }
    }

    private struct Field {
        let game: AlleyRules.Game
        let dogTime: [Double]
        let prey: [Cell]

        init(_ game: AlleyRules.Game) {
            self.game = game
            prey = game.fright > AlleyBot.chaseFrightLeft
                ? game.dogs.filter { $0.state == .scared }.map(\.mover.ahead) : []
            let threats = game.dogs.filter { [.roaming, .leaving].contains($0.state) }
            var times = [Double](repeating: .infinity, count: Maze.width * Maze.height)
            for cell in game.maze.cells {
                for dog in threats {
                    let steps = dog.mover.cell == cell ? 0 : game.maze.distance(dog.mover.ahead, cell)
                    times[Maze.index(cell)] = min(times[Maze.index(cell)], Double(steps) / game.tuning.dogSpeed)
                }
            }
            dogTime = times
        }

        func isGoal(_ cell: Cell) -> Bool {
            game.fish.contains(cell) || game.flakes.contains(cell) || cell == game.snack?.cell || prey.contains(cell)
        }

        func isSafe(_ cell: Cell, at time: Double) -> Bool {
            time + AlleyBot.margin < dogTime[Maze.index(cell)]
        }

        func explore(from start: Cell, at time: Double, behind: Cell?,
                     heading: Direction) -> (goal: Direction?, room: [Direction: Int]) {
            guard isSafe(start, at: time) else { return (nil, [:]) }
            if isGoal(start) {
                return (heading, [heading: 1])
            }
            var seen = [Bool](repeating: false, count: dogTime.count)
            seen[Maze.index(start)] = true
            if let behind {
                seen[Maze.index(behind)] = true
            }
            var room: [Direction: Int] = [:]
            var queue: [(cell: Cell, time: Double, first: Direction?)] = [(start, time, nil)]
            var head = 0
            while head < queue.count {
                let node = queue[head]
                head += 1
                if let first = node.first {
                    if isGoal(node.cell) {
                        return (first, room)
                    }
                    room[first, default: 0] += 1
                }
                for direction in game.maze.exits(from: node.cell) {
                    let next = Maze.neighbor(of: node.cell, toward: direction)
                    guard !seen[Maze.index(next)], isSafe(next, at: node.time + 1) else { continue }
                    seen[Maze.index(next)] = true
                    queue.append((next, node.time + 1, node.first ?? direction))
                }
            }
            return (nil, room)
        }
    }
}
