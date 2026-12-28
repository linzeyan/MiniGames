import SpriteKit

/// One of the tower's platforms: its hit box (`size`) and the painted ledge
/// over it; the wide ground at the start is a row of ledges.
final class TowerPlatformNode: SKNode {
    /// Where the walkable top sits in each ledge's art, from its top edge.
    static let ledgeTop: CGFloat = 0.2
    static let movingSpeed: CGFloat = 70

    private enum Tex {
        static let grass = SKTexture(imageNamed: "climb_grass")
        static let snow = SKTexture(imageNamed: "climb_snow")
        static let planet = SKTexture(imageNamed: "tower_planet")
    }

    let kind: PlatformKind
    let index: Int
    let size: CGSize
    let art: SKSpriteNode
    var vx: CGFloat = 0

    init(kind: PlatformKind, index: Int, size: CGSize, ground: Bool = false) {
        self.kind = kind
        self.index = index
        self.size = size
        let texture = switch kind {
        case .fragile: Tex.snow
        case .conveyor: Tex.planet // moving platform
        default: Tex.grass
        }
        art = ClimbArt.ledge(texture, width: size.width, hitHeight: size.height, top: Self.ledgeTop)
        super.init()
        if ground {
            addChild(ClimbArt.ledgeRow(texture, width: size.width, piece: TowerRules.platformSize.width + 30,
                                       hitHeight: size.height, top: Self.ledgeTop))
        } else {
            addChild(art)
        }
        if kind == .conveyor {
            vx = Bool.random() ? Self.movingSpeed : -Self.movingSpeed
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
