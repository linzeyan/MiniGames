import Foundation

enum RooftopRules {
    static let step = 1.0 / 120

    static let gravity = 32.0
    static let jumpSpeed = 9.0
    static let holdTime = 0.22
    static let kickSpeed = 10.0
    static let kickForward = 3.5
    static let bounceSpeed = 12.5
    static let fastFallSpeed = 16.0
    static let clingTime = 0.35
    static let coyoteTime = 0.08
    static let bufferTime = 0.1
    static let tapDelay = 0.05
    static let slideTime = 0.55

    static let width = 0.5
    static let standHeight = 1.4
    static let slideHeight = 0.6
    static let stepUp = 0.35
    static let mantle = 0.55
    static let snapDown = 0.35
    static let fallDepth = 4.0

    static let startSpeed = 6.5
    static let topSpeed = 11.0
    static let speedCap = 11.5
    static let acceleration = 3.0
    static let slopeAcceleration = 6.0
    static let slowDown = 1.5
    static let stumbleFactor = 0.6
    static let stumbleFloor = 2.0
    static let stumbleTime = 0.4

    static let viewWidth = 11.0
    static let runnerAt = 0.15
    static let farthestZoom = 0.67
    static let figureHeight = 1.5

    static func targetSpeed(level: Int) -> Double {
        DifficultyCurve.value(at: level, from: startSpeed, to: topSpeed)
    }

    static func zoom(speed: Double) -> Double {
        let along = min(1, max(0, (speed - startSpeed) / (speedCap - startSpeed)))
        return 1 - (1 - farthestZoom) * along
    }

    static func pointsPerMeter(screenWidth: Double, zoom: Double) -> Double {
        screenWidth / (viewWidth / zoom)
    }

    static func secondsAhead(speed: Double) -> Double {
        viewWidth / zoom(speed: speed) * (1 - runnerAt) / max(speed, 0.1)
    }

    static let fullJumpApex = jumpSpeed * holdTime + jumpSpeed * jumpSpeed / (2 * gravity)

    /// Seconds after take-off at which a held jump comes down through `rise`
    /// meters above its take-off height; nil when it never gets that high.
    static func fallTime(rise: Double) -> Double? {
        guard rise <= fullJumpApex else { return nil }
        return holdTime + jumpSpeed / gravity + (2 * (fullJumpApex - rise) / gravity).squareRoot()
    }

    /// Meters a held jump at `speed` carries before it lands `rise` meters
    /// above where it left.
    static func reach(speed: Double, rise: Double) -> Double {
        guard let time = fallTime(rise: rise) else { return 0 }
        return speed * time
    }

    static let gapShare = 0.8
}

extension RooftopRules {
    enum Surface: Equatable {
        case roof
        case shed
        case slope
    }

    struct Block: Equatable {
        var x0: Double
        var x1: Double
        var top: Double
        var drop = 0.0
        var surface = Surface.roof

        func height(at x: Double) -> Double {
            guard drop != 0 else { return top }
            let along = min(1, max(0, (x - x0) / (x1 - x0)))
            return top - drop * along
        }

        var end: Double { top - drop }
    }

    enum LedgeKind: Equatable {
        case awning
        case grille
    }

    struct Ledge: Equatable {
        var x0: Double
        var x1: Double
        var y: Double
        var kind: LedgeKind
    }

    enum ObstacleKind: String, CaseIterable {
        case tank
        case aircon
        case plants
        case laundry
        case quilt

        var isHigh: Bool { self == .laundry || self == .quilt }

        var width: Double {
            switch self {
            case .tank: 1.3
            case .aircon: 0.95
            case .plants: 0.95
            case .laundry: 2.2
            case .quilt: 1.7
            }
        }

        var bottom: Double { isHigh ? 0.85 : 0 }

        var top: Double {
            switch self {
            case .tank: 0.87
            case .aircon: 0.875
            case .plants: 0.9
            case .laundry: 1.9
            case .quilt: 2.0
            }
        }
    }

    struct Obstacle: Equatable {
        let id: Int
        var kind: ObstacleKind
        var x0: Double
        var base: Double

        var x1: Double { x0 + kind.width }
        var bottom: Double { base + kind.bottom }
        var top: Double { base + kind.top }
    }

    struct Building: Equatable {
        var level: Int
        var blocks: [Block]
        var ledges: [Ledge] = []
        var obstacles: [Obstacle] = []
        var coops: [Double] = []

        var x0: Double { blocks.first?.x0 ?? 0 }
        var x1: Double { blocks.last?.x1 ?? 0 }
        var startHeight: Double { blocks.first?.top ?? 0 }
        var endHeight: Double { blocks.last?.end ?? 0 }
        var base: Double { blocks.map(\.end).min() ?? 0 }
    }
}
