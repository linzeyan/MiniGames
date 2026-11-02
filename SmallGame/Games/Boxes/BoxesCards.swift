import SpriteKit
import UIKit

extension BoxesStyle {
    /// Box Battle's paper and pens for the shared opponent cards and result.
    static let versus = VersusStyle(font: "Menlo-Bold", ink: ink, paper: paperColor, accent: pen(.circle),
                                    cardFill: .white)

    /// The four cards in `Opponent` order: the computer's ✕, or ○✕ for two
    /// players.
    static func pickerCards() -> [OpponentPicker.Card] {
        BoxesRules.Opponent.allCases.map { opponent in
            let icon = SKNode()
            let players: [BoxesRules.Player] = opponent == .friend ? [.circle, .cross] : [.cross]
            for (index, player) in players.enumerated() {
                let stroke = mark(player, size: player == .circle ? 13 : 11, progress: 1)
                stroke.position = CGPoint(x: CGFloat(index) * 34 - CGFloat(players.count - 1) * 17, y: 0)
                icon.addChild(stroke)
            }
            return OpponentPicker.Card(icon: icon, name: name(of: opponent), level: level(of: opponent))
        }
    }

    static func name(of opponent: BoxesRules.Opponent) -> String {
        switch opponent {
        case .deskmate: String(localized: "boxes.opponent.deskmate")
        case .leader: String(localized: "boxes.opponent.leader")
        case .tutor: String(localized: "boxes.opponent.tutor")
        case .friend: String(localized: "boxes.opponent.friend")
        }
    }

    static func level(of opponent: BoxesRules.Opponent) -> String {
        switch opponent {
        case .deskmate: String(localized: "versus.level.easy")
        case .leader: String(localized: "versus.level.normal")
        case .tutor: String(localized: "versus.level.hard")
        case .friend: String(localized: "versus.level.two_players")
        }
    }
}
