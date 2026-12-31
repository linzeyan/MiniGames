import SpriteKit

/// The map under the camera: grass tiles, the camp clearing, and one sprite
/// per occupied cell — water, boulders, trees, rocks, fruit trees, fence —
/// but only for the cells around the camera. A 40×40 map holds hundreds of
/// those; sprites leaving the view go back to a pool, so the node count
/// follows the screen, not the map. Sprites stack by row: lower on the
/// screen is in front.
final class CampWorldNode: SKNode {
    static let cell: CGFloat = 36
    static var side: CGFloat { cell * CGFloat(CampRules.size) }

    /// What's drawn on a cell, so a sprite is only retextured on a change.
    private enum Look: Equatable {
        case water, boulder, fence
        case node(CampRules.NodeKind, ready: Bool)
    }

    private var shown: [Int: (sprite: SKSpriteNode, look: Look)] = [:]
    private var pool: [SKSpriteNode] = []
    private var lanterns: [SKSpriteNode] = []
    private let tent = SKSpriteNode(texture: CampStyle.tent, size: CGSize(width: 60, height: 60))
    private let workbench = SKSpriteNode(texture: CampStyle.workbench, size: CGSize(width: 50, height: 50))

    static func point(_ cell: CampRules.Cell) -> CGPoint {
        CGPoint(x: (CGFloat(cell.x) + 0.5) * self.cell, y: (CGFloat(cell.y) + 0.5) * self.cell)
    }

    static func point(x: Double, y: Double) -> CGPoint {
        CGPoint(x: (CGFloat(x) + 0.5) * cell, y: (CGFloat(y) + 0.5) * cell)
    }

    static func cell(at point: CGPoint) -> CampRules.Cell {
        CampRules.Cell(x: Int(floor(point.x / cell)), y: Int(floor(point.y / cell)))
    }

    /// Front-to-back order for anything standing at row `y`.
    static func depth(_ y: Double) -> CGFloat {
        10 + CGFloat(CampRules.size) - CGFloat(y) * 0.999
    }

    override init() {
        super.init()
        let tile = SKTexture(imageNamed: "bg_camp.jpg")
        let span = Self.cell * 8
        for row in 0..<5 {
            for column in 0..<5 {
                let grass = SKSpriteNode(texture: tile, size: CGSize(width: span, height: span))
                grass.anchorPoint = .zero
                grass.position = CGPoint(x: CGFloat(column) * span, y: CGFloat(row) * span)
                grass.zPosition = 0
                addChild(grass)
            }
        }
        // Trampled earth a little wider than the camp, its ragged edge
        // fading into the grass.
        let across = (2 * CGFloat(CampRules.campRadius) + 2.2) * Self.cell
        let clearing = SKSpriteNode(texture: CampStyle.clearing, size: CGSize(width: across, height: across))
        clearing.position = Self.point(CampRules.center)
        clearing.zPosition = 1
        addChild(clearing)
        if let arrows = SecretClue.arrows(on: "clearing", in: CGRect(x: -across / 2, y: -across / 2,
                                                                     width: across, height: across)) {
            arrows.zPosition = 0.5
            clearing.addChild(arrows)
        }
        for structure in [tent, workbench] {
            structure.anchorPoint = CGPoint(x: 0.5, y: 0.2)
            structure.isHidden = true
            addChild(structure)
        }
        tent.position = Self.point(CampRules.tentCell)
        tent.zPosition = Self.depth(Double(CampRules.tentCell.y))
        workbench.position = Self.point(CampRules.workbenchCell)
        workbench.zPosition = Self.depth(Double(CampRules.workbenchCell.y))
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Brings the sprites in line with `game` for the cells in `view`
    /// (a world rect), plus a margin for tall trees.
    func update(_ game: CampGame, view: CGRect) {
        let low = Self.cell(at: CGPoint(x: view.minX, y: view.minY))
        let high = Self.cell(at: CGPoint(x: view.maxX, y: view.maxY))
        let columns = max(0, low.x - 1)...min(CampRules.size - 1, high.x + 1)
        let rows = max(0, low.y - 2)...min(CampRules.size - 1, high.y + 1)
        for (index, entry) in shown {
            let cell = CampRules.Cell(x: index % CampRules.size, y: index / CampRules.size)
            if !columns.contains(cell.x) || !rows.contains(cell.y) || look(game, cell) == nil {
                entry.sprite.removeFromParent()
                pool.append(entry.sprite)
                shown[index] = nil
            }
        }
        for y in rows {
            for x in columns {
                let cell = CampRules.Cell(x: x, y: y)
                guard let look = look(game, cell) else { continue }
                if let entry = shown[cell.index] {
                    if entry.look != look {
                        dress(entry.sprite, as: look, at: cell)
                        shown[cell.index] = (entry.sprite, look)
                    }
                } else {
                    let sprite = pool.popLast() ?? SKSpriteNode()
                    dress(sprite, as: look, at: cell)
                    addChild(sprite)
                    shown[cell.index] = (sprite, look)
                }
            }
        }
        for (building, sprite) in [(CampRules.Building.tent, tent), (.workbench, workbench)] {
            let level = game.levels[building, default: 0]
            sprite.isHidden = level == 0
            guard level > 0 else { continue }
            let (texture, side) = CampStyle.look(building, level: level)
            if sprite.texture !== texture {
                sprite.texture = texture
                sprite.size = CGSize(width: side, height: side)
                sprite.addContactShadow(width: side * 0.8, below: side * 0.12, alpha: 0.3)
            }
        }
        updateLanterns(game)
    }

    /// The sprite on the node being gathered, to shake while it's worked.
    func sprite(at cell: CampRules.Cell) -> SKSpriteNode? {
        shown[cell.index]?.sprite
    }

    var spriteCount: Int { shown.count }

    private func look(_ game: CampGame, _ cell: CampRules.Cell) -> Look? {
        if let index = game.node(at: cell) {
            let node = game.nodes[index]
            return .node(node.kind, ready: node.isReady)
        }
        switch game.terrain(at: cell) {
        case .water: return .water
        case .boulder: return .boulder
        case .grass: return game.isFence(cell) ? .fence : nil
        }
    }

    private func dress(_ sprite: SKSpriteNode, as look: Look, at cell: CampRules.Cell) {
        sprite.removeAllActions()
        sprite.zRotation = 0
        sprite.alpha = 1
        sprite.setScale(1)
        sprite.position = Self.point(cell)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0.2)
        sprite.zPosition = Self.depth(Double(cell.y))
        // The same few drawings, each cell's own variant, size, facing and
        // nudge off the grid's center, so the forest doesn't read as a stamp.
        let roll = Self.roll(cell)
        switch look {
        case .water:
            sprite.texture = CampStyle.waterTiles[cell.y % 4 * 4 + cell.x % 4]
            sprite.size = CGSize(width: Self.cell + 0.5, height: Self.cell + 0.5)
            sprite.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            sprite.zPosition = 2
            sprite.childNode(withName: "contactShadow")?.removeFromParent()
            return
        case .boulder:
            sprite.texture = CampStyle.boulder
            sprite.size = CGSize(width: 44, height: 44)
        case .fence:
            sprite.texture = CampStyle.fence
            sprite.size = CGSize(width: 40, height: 40)
        case let .node(kind, ready):
            let (texture, side) = CampStyle.node(kind, ready: ready)
            sprite.texture = kind == .tree && ready ? CampStyle.trees[roll % CampStyle.trees.count] : texture
            sprite.size = CGSize(width: side, height: side)
            sprite.xScale = roll / 3 % 2 == 0 ? 1 : -1
            sprite.yScale = 0.9 + CGFloat(roll / 6 % 5) * 0.05
            sprite.xScale *= sprite.yScale
            sprite.position.x += CGFloat(roll / 30 % 9) - 4
            sprite.position.y += CGFloat(roll / 270 % 5) - 2
        }
        sprite.addContactShadow(width: sprite.size.width * 0.72, below: sprite.size.height * 0.1, alpha: 0.28)
    }

    /// A fixed number per cell, the same every visit.
    private static func roll(_ cell: CampRules.Cell) -> Int {
        var mix = UInt64(cell.index) &* 0x9E37_79B9_7F4A_7C15
        mix ^= mix >> 29
        mix = mix &* 0xBF58_476D_1CE4_E5B9
        return Int(truncatingIfNeeded: (mix ^ (mix >> 32)) & 0x7FFF_FFFF)
    }

    private func updateLanterns(_ game: CampGame) {
        while lanterns.count < game.lanterns.count {
            let lantern = SKSpriteNode(texture: CampStyle.lantern, size: CGSize(width: 34, height: 34))
            lantern.anchorPoint = CGPoint(x: 0.5, y: 0.15)
            addChild(lantern)
            lanterns.append(lantern)
        }
        while lanterns.count > game.lanterns.count {
            lanterns.removeLast().removeFromParent()
        }
        for (lantern, cell) in zip(lanterns, game.lanterns) {
            lantern.position = Self.point(cell)
            // Over the night shade: a lantern is a light, not something it hides.
            lantern.zPosition = CampStyle.overNight + Self.depth(Double(cell.y))
        }
    }
}
