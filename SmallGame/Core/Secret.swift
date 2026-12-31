import CoreGraphics
import Foundation

/// A trick the player switches on by flicking the picture on the pause card
/// in the right order. It lasts until the game is left; nothing about it is
/// ever saved.
enum Secret: String, CaseIterable {
    // Every game: only the picture changes.
    case handheld, mirror, upsideDown
    // One game each: its rules change, so the run sets no record.
    case moonShoes, parasol, giantFish, bigSnowballs, doublePay, fullBag, toughPlane
    case ghostTrain, endlessSweets, bouncyFruit, waitingTruck, springLegs, unseenCat, pump

    enum Flick: CaseIterable {
        case up, down, left, right

        /// Which way a finger went, or which side of a picture `side` wide it
        /// tapped; nil for a tap in the middle. y points down.
        init?(from start: CGPoint, by move: CGSize, side: CGFloat) {
            var way = CGVector(dx: move.width, dy: move.height)
            var least: CGFloat = 14
            if hypot(way.dx, way.dy) < least {
                way = CGVector(dx: start.x - side / 2, dy: start.y - side / 2)
                least = 10
            }
            guard hypot(way.dx, way.dy) >= least else { return nil }
            if abs(way.dx) > abs(way.dy) {
                self = way.dx > 0 ? .right : .left
            } else {
                self = way.dy > 0 ? .down : .up
            }
        }

        /// Unit step, y down.
        var step: CGVector {
            switch self {
            case .up: CGVector(dx: 0, dy: -1)
            case .down: CGVector(dx: 0, dy: 1)
            case .left: CGVector(dx: -1, dy: 0)
            case .right: CGVector(dx: 1, dy: 0)
            }
        }

        var nameKey: LocalizedStringResource {
            switch self {
            case .up: LocalizedStringResource("secret.flick.up")
            case .down: LocalizedStringResource("secret.flick.down")
            case .left: LocalizedStringResource("secret.flick.left")
            case .right: LocalizedStringResource("secret.flick.right")
            }
        }
    }

    /// All as long as each other, so none can turn up inside another.
    static let length = 5

    var flicks: [Flick] {
        switch self {
        case .handheld: [.up, .up, .down, .down, .left]
        case .mirror: [.left, .right, .left, .right, .down]
        case .upsideDown: [.up, .down, .up, .down, .right]
        case .moonShoes: [.up, .up, .right, .up, .left]
        case .parasol: [.down, .down, .left, .down, .right]
        case .giantFish: [.down, .left, .right, .down, .up]
        case .bigSnowballs: [.up, .right, .right, .up, .left]
        case .doublePay: [.left, .left, .down, .right, .up]
        case .fullBag: [.right, .down, .left, .up, .right]
        case .toughPlane: [.up, .left, .up, .right, .up]
        case .ghostTrain: [.right, .right, .down, .down, .left]
        case .endlessSweets: [.left, .right, .down, .up, .left]
        case .bouncyFruit: [.down, .down, .up, .up, .down]
        case .waitingTruck: [.left, .right, .right, .left, .up]
        case .springLegs: [.right, .up, .right, .up, .right]
        case .unseenCat: [.left, .up, .right, .down, .left]
        case .pump: [.down, .right, .down, .left, .down]
        }
    }

    /// The one game it works in; nil works in all of them.
    var game: GameID? {
        switch self {
        case .handheld, .mirror, .upsideDown: nil
        case .moonShoes: .tower
        case .parasol: .shaft
        case .giantFish: .fishing
        case .bigSnowballs: .snowball
        case .doublePay: .defense
        case .fullBag: .swarm
        case .toughPlane: .raid
        case .ghostTrain: .train
        case .endlessSweets: .sweets
        case .bouncyFruit: .fruit
        case .waitingTruck: .dash
        case .springLegs: .rooftop
        case .unseenCat: .alley
        case .pump: .flood
        }
    }

    var changesRules: Bool { game != nil }

    var name: String { String(localized: String.LocalizationValue("secret." + rawValue)) }

    /// The secret the last flicks spell in `game`.
    static func spelled(by flicks: [Flick], in game: GameID) -> Secret? {
        allCases.first { ($0.game == nil || $0.game == game) && $0.flicks == flicks.suffix(length) }
    }
}
