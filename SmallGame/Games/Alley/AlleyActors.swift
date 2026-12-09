import Foundation

extension AlleyRules {
    enum Kind: Int, CaseIterable {
        case blackie, yellow, spots, chubby

        var home: Cell {
            switch self {
            case .blackie: Maze.corners[3]
            case .yellow: Maze.corners[2]
            case .spots: Maze.corners[1]
            case .chubby: Maze.corners[0]
            }
        }

        var speedShare: Double { self == .chubby ? 0.9 : 1 }
        static let guardRange = 5
        static let leadCells = 3
    }

    enum DogState: Equatable {
        case penned, leaving, roaming, scared, returning
    }

    struct Mover: Equatable {
        var cell: Cell
        var heading: Direction
        var progress: Double = 0
        var moving = true

        var position: (x: Double, y: Double) {
            let step = AlleyRules.offset(heading)
            return (Double(cell.x) + Double(step.dx) * progress, Double(cell.y) + Double(step.dy) * progress)
        }

        var ahead: Cell {
            progress > 0 ? Maze.neighbor(of: cell, toward: heading) : cell
        }

        mutating func walk(_ distance: Double, queued: inout Direction?, in maze: Maze) -> [Cell] {
            if let wanted = queued, moving, wanted != heading {
                if wanted == AlleyRules.opposite(heading) {
                    reverse()
                    queued = nil
                } else if progress < AlleyRules.lateTurn, maze.isOpen(Maze.neighbor(of: cell, toward: wanted)) {
                    heading = wanted
                    queued = nil
                }
            }
            if !moving {
                guard let wanted = queued, maze.isOpen(Maze.neighbor(of: cell, toward: wanted)) else { return [] }
                heading = wanted
                moving = true
                queued = nil
            }
            var reached: [Cell] = []
            var travel = distance
            while travel > 0 {
                if travel < 1 - progress {
                    progress += travel
                    break
                }
                travel -= 1 - progress
                cell = Maze.neighbor(of: cell, toward: heading)
                progress = 0
                reached.append(cell)
                if let wanted = queued, maze.isOpen(Maze.neighbor(of: cell, toward: wanted)) {
                    heading = wanted
                    queued = nil
                }
                if !maze.isOpen(Maze.neighbor(of: cell, toward: heading)) {
                    moving = false
                    break
                }
            }
            return reached
        }

        mutating func reverse() {
            if progress > 0 {
                cell = Maze.neighbor(of: cell, toward: heading)
                progress = 1 - progress
            }
            heading = AlleyRules.opposite(heading)
        }
    }

    struct Dog: Equatable {
        let kind: Kind
        var mover: Mover
        var state: DogState
        var penTime: Double
    }

    enum Mode: Equatable {
        case patrol, chase
    }

    enum Stage: Equatable {
        case ready, playing, caught, cleared, over
    }

    struct Snack: Equatable {
        let kind: Int
        let cell: Cell
        var timeLeft: Double
    }

    enum Event: Equatable {
        case go
        case ate(Cell)
        case flakes(Cell)
        case snackAppeared
        case snack(points: Int)
        case chasedOff(dog: Int, points: Int)
        case calmed
        case caught
        case extraLife
        case cleared
        case reset
        case nextLevel
        case gameOver
    }
}
