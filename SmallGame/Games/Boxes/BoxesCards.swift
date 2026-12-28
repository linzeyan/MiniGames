import SpriteKit
import UIKit

extension BoxesStyle {
    /// Box Battle's paper and pens for the shared opponent cards and result.
    static let versus = VersusStyle(ink: ink, paper: paperColor,
                                    accent: pen(.circle), cardFill: .white, plate: GameID.boxes.plateColor)

    /// The four cards in `Opponent` order: the classmate's face with their
    /// ✕ on its shoulder, or ○✕ for two players.
    static func pickerCards() -> [OpponentPicker.Card] {
        BoxesRules.Opponent.allCases.map { opponent in
            let icon = SKNode()
            if let face = face(of: opponent) {
                let portrait = SKSpriteNode(texture: face, size: CGSize(width: 64, height: 64))
                portrait.position = CGPoint(x: 0, y: 4)
                icon.addChild(portrait)
                portrait.addContactShadow(width: 50, below: 30, alpha: 0.2)
                let stroke = mark(.cross, size: 8, progress: 1, seed: opponent.rawValue)
                stroke.position = CGPoint(x: 34, y: -18)
                icon.addChild(stroke)
                return OpponentPicker.Card(icon: icon, name: name(of: opponent), level: level(of: opponent))
            }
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
