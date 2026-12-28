import SpriteKit

/// Textures and node factories for the snowball fight. Kept out of the scene
/// so it holds gameplay state only — none of this needs to know the rules.
enum SnowballStyle {
    static let player = SKTexture(imageNamed: "snow_player_stand")
    static let playerThrow = SKTexture(imageNamed: "snow_player_throw")
    static let playerHit = SKTexture(imageNamed: "snow_player_hit")
    static let ball = SKTexture(imageNamed: "snowball_ball")
    static let fort = SKTexture(imageNamed: "snowball_fort")
    static let snowman = SKTexture(imageNamed: "snowball_snowman")
    static let plate = GameID.snowball.plateColor

    /// The rival squad: the same kid in three cool colors.
    struct Look {
        let stand: SKTexture
        let hit: SKTexture
        let toss: SKTexture
    }

    static let looks = [
        Look(stand: SKTexture(imageNamed: "enemy_stand"), hit: SKTexture(imageNamed: "enemy_hit"),
             toss: SKTexture(imageNamed: "snow_enemy_throw")),
        Look(stand: SKTexture(imageNamed: "snow_enemy_b_stand"), hit: SKTexture(imageNamed: "snow_enemy_b_hit"),
             toss: SKTexture(imageNamed: "snow_enemy_b_throw")),
        Look(stand: SKTexture(imageNamed: "snow_enemy_c_stand"), hit: SKTexture(imageNamed: "snow_enemy_c_hit"),
             toss: SKTexture(imageNamed: "snow_enemy_c_throw"))
    ]

    /// Scenery on the field. It never stops a ball: the fight's rules have no cover.
    static func scenery(size: CGSize) -> [SKSpriteNode] {
        struct Piece {
            let texture: SKTexture
            let width: CGFloat
            let spot: CGPoint
            let base: CGFloat
        }
        let pieces = [
            Piece(texture: fort, width: 104, spot: CGPoint(x: 0.17, y: 0.53), base: 0.22),
            Piece(texture: fort, width: 96, spot: CGPoint(x: 0.83, y: 0.535), base: 0.22),
            Piece(texture: snowman, width: 58, spot: CGPoint(x: 0.09, y: 0.27), base: 0.45),
            Piece(texture: snowman, width: 50, spot: CGPoint(x: 0.92, y: 0.33), base: 0.45)
        ]
        return pieces.map { piece in
            let (texture, width, spot, base) = (piece.texture, piece.width, piece.spot, piece.base)
            let aspect = texture.size().height / max(1, texture.size().width)
            let node = SKSpriteNode(texture: texture, size: CGSize(width: width, height: width * aspect))
            node.position = CGPoint(x: size.width * spot.x, y: size.height * spot.y)
            node.zPosition = 1 - spot.y
            node.addContactShadow(width: width * 0.9, below: width * aspect * base, alpha: 0.18)
            return node
        }
    }

    /// Dotted trajectory preview; the scene positions them while aiming.
    static func aimDots(count: Int) -> [SKSpriteNode] {
        (0..<count).map { _ in
            let dot = SKSpriteNode(texture: ball, size: CGSize(width: 9, height: 9))
            dot.alpha = 0
            dot.zPosition = 5
            return dot
        }
    }

    /// Five hearts on a plate, emptied from the right as the hero is hit.
    static func hearts() -> (SKSpriteNode, [SKSpriteNode]) {
        let side: CGFloat = 22
        let gap: CGFloat = 4
        let count = SnowballRules.playerMaxHP
        let width = CGFloat(count) * (side + Chrome.outline * 2) + CGFloat(count - 1) * gap + 24
        let plate = Chrome.plateNode(size: CGSize(width: width, height: 40), fill: plate)
        let icons = (0..<count).map { index -> SKSpriteNode in
            let icon = Chrome.iconNode(.heart, size: side)
            icon.position = CGPoint(x: -width / 2 + 12 + icon.size.width / 2
                                        + CGFloat(index) * (icon.size.width + gap), y: 0)
            icon.zPosition = 1
            plate.addChild(icon)
            return icon
        }
        return (plate, icons)
    }
}
