import SpriteKit
import UIKit

/// Island Tycoon's palette, fonts and names: a seaside paper board, five
/// group colors, eight seat colors.
enum IslandStyle {
    static let font = "PingFangTC-Semibold"
    static let ink = UIColor(red: 0.15, green: 0.2, blue: 0.26, alpha: 1)
    static let paper = UIColor(red: 0.99, green: 0.97, blue: 0.91, alpha: 1)
    static let accent = UIColor(red: 0.89, green: 0.35, blue: 0.2, alpha: 1)
    static let sea = UIColor(red: 0.16, green: 0.5, blue: 0.6, alpha: 1)
    static let plate = UIColor(red: 0.06, green: 0.36, blue: 0.46, alpha: 1)

    static let versus = VersusStyle(ink: ink, paper: paper, accent: accent, cardFill: .white, plate: plate)

    /// One per color group, in ring order.
    static let groupColors = [
        UIColor(red: 0.33, green: 0.66, blue: 0.86, alpha: 1),
        UIColor(red: 0.42, green: 0.7, blue: 0.34, alpha: 1),
        UIColor(red: 0.96, green: 0.68, blue: 0.2, alpha: 1),
        UIColor(red: 0.88, green: 0.36, blue: 0.4, alpha: 1),
        UIColor(red: 0.56, green: 0.4, blue: 0.76, alpha: 1)
    ]

    /// One per seat: a player's token ring, flags and rows.
    static let seatColors = [
        UIColor(red: 0.86, green: 0.22, blue: 0.2, alpha: 1),
        UIColor(red: 0.2, green: 0.44, blue: 0.86, alpha: 1),
        UIColor(red: 0.18, green: 0.62, blue: 0.32, alpha: 1),
        UIColor(red: 0.93, green: 0.7, blue: 0.08, alpha: 1),
        UIColor(red: 0.58, green: 0.3, blue: 0.76, alpha: 1),
        UIColor(red: 0.96, green: 0.48, blue: 0.12, alpha: 1),
        UIColor(red: 0.9, green: 0.38, blue: 0.64, alpha: 1),
        UIColor(red: 0.36, green: 0.36, blue: 0.4, alpha: 1)
    ]

    static func label(_ text: String = "", size: CGFloat, color: UIColor = ink) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: font)
        label.text = text
        label.fontSize = size
        label.fontColor = color
        label.verticalAlignmentMode = .center
        return label
    }

    /// Shrinks a label until it fits `width`.
    static func fit(_ label: SKLabelNode, width: CGFloat) {
        label.setScale(1)
        label.setScale(min(1, width / max(1, label.frame.width)))
    }

    static func money(_ amount: Int) -> String {
        "$" + amount.formatted(.number.grouping(.automatic))
    }

    static func localized(_ key: String) -> String {
        String(localized: String.LocalizationValue(key))
    }

    static func name(of character: IslandContent.Character) -> String {
        localized("island.\(character.rawValue)")
    }

    static func skill(of character: IslandContent.Character) -> String {
        localized("island.\(character.rawValue).skill")
    }

    static func name(ofMap map: Int) -> String { localized("island.\(IslandContent.maps[map].id)") }

    static func name(ofLand land: Int, map: Int) -> String {
        localized("island.\(IslandContent.maps[map].lands[land])")
    }

    static func text(of card: IslandContent.Card) -> String { localized("island.\(card.rawValue)") }

    /// A character's piece: the painted figure, or its initial on a disk
    /// while the art is missing.
    static func pieceTexture(_ character: IslandContent.Character) -> SKTexture? { pieces[character] }

    private static let pieces: [IslandContent.Character: SKTexture] = {
        var textures: [IslandContent.Character: SKTexture] = [:]
        for character in IslandContent.Character.allCases {
            let name = "island_" + character.rawValue.replacingOccurrences(of: "char.", with: "")
            textures[character] = UIImage(named: name).map { SKTexture(image: $0) }
        }
        return textures
    }()

    private static var pictures: [String: SKTexture] = [:]

    /// A board picture (corner, chance card, house) by asset name.
    static func picture(_ name: String) -> SKTexture {
        if let cached = pictures[name] { return cached }
        let texture = SKTexture(imageNamed: name)
        pictures[name] = texture
        return texture
    }

    /// The asset name of a land's landmark picture: `island_land_<slug>`.
    static func landPictureName(_ land: Int, map: Int) -> String {
        let id = IslandContent.maps[map].lands[land]
        return "island_land_" + (id.split(separator: ".").last.map(String.init) ?? id)
    }

    /// A paper card with a soft shadow; `fill` overrides the paper.
    static func card(_ rect: CGRect, radius: CGFloat = 14, fill: UIColor = paper) -> SKShapeNode {
        let card = versus.card(rect, cornerRadius: radius)
        card.fillColor = fill
        return card
    }
}
