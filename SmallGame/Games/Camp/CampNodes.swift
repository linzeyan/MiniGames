import SpriteKit

/// Textures and small node factories for the camp.
enum CampStyle {
    /// Everything at or over this z draws over the night shade.
    static let overNight: CGFloat = 100
    static let tree = SKTexture(imageNamed: "camp_tree")
    /// The broadleaf, a Taiwan cypress and a bamboo clump, picked per cell.
    static let trees = [tree, SKTexture(imageNamed: "camp_tree_pine"), SKTexture(imageNamed: "camp_tree_bamboo")]
    static let stump = SKTexture(imageNamed: "camp_stump")
    static let rock = SKTexture(imageNamed: "camp_rock")
    static let rubble = SKTexture(imageNamed: "camp_rubble")
    static let fruitTree = SKTexture(imageNamed: "camp_fruit_tree")
    static let fruitBare = SKTexture(imageNamed: "camp_fruit_bare")
    static let boulder = SKTexture(imageNamed: "camp_boulder")
    static let fire = SKTexture(imageNamed: "camp_fire")
    static let tent = SKTexture(imageNamed: "camp_tent")
    static let workbench = SKTexture(imageNamed: "camp_workbench")
    static let clearing = SKTexture(imageNamed: "camp_clearing")
    private static let tiers: [CampRules.Building: [SKTexture]] = [
        .tent: [tent, SKTexture(imageNamed: "camp_tent_2"), SKTexture(imageNamed: "camp_tent_3")],
        .workbench: [workbench, SKTexture(imageNamed: "camp_workbench_2"), SKTexture(imageNamed: "camp_workbench_3")],
        .campfire: [fire, SKTexture(imageNamed: "camp_fire_2"), SKTexture(imageNamed: "camp_fire_3")]
    ]

    /// Levels 1–2, 3–4 and 5 look different: a camp grows where it shows.
    static func tier(_ level: Int) -> Int {
        level >= 5 ? 2 : level >= 3 ? 1 : 0
    }

    /// A building's look at `level` and its side in points, larger each tier.
    static func look(_ building: CampRules.Building, level: Int) -> (SKTexture, CGFloat) {
        let tier = tier(level)
        let sides: [CGFloat] = switch building {
        case .tent: [76, 88, 100]
        case .workbench: [56, 66, 78]
        default: [48, 58, 68]
        }
        return (tiers[building]?[tier] ?? icon(building), sides[tier])
    }
    static let fence = SKTexture(imageNamed: "camp_fence")
    static let lantern = SKTexture(imageNamed: "camp_lantern")
    static let scout = SKTexture(imageNamed: "camp_scout")
    /// Standing, then the two strides, for his front, back and side. The
    /// side has one stride drawing, so it takes turns with the stand: the
    /// image model drew every other-foot profile as the same stride.
    private static let scoutViews: [[SKTexture]] = {
        let side = SKTexture(imageNamed: "camp_scout_side")
        return [[scout, SKTexture(imageNamed: "camp_scout_front_a"), SKTexture(imageNamed: "camp_scout_front_b")],
                [SKTexture(imageNamed: "camp_scout_back"), SKTexture(imageNamed: "camp_scout_back_a"),
                 SKTexture(imageNamed: "camp_scout_back_b")],
                [side, SKTexture(imageNamed: "camp_scout_side_a"), side]]
    }()

    /// The scout facing `heading`: standing when `step` is nil, else that
    /// step's stride, the two strides taking turns.
    static func scout(_ heading: CampHeading, step: Int?) -> SKTexture {
        let view = scoutViews[heading == .front ? 0 : heading == .back ? 1 : 2]
        return step.map { view[1 + $0 % 2] } ?? view[0]
    }

    static let spirit = SKTexture(imageNamed: "camp_spirit")
    /// A warm radial glow, bright in the middle and gone at the edge.
    static let glowTexture: SKTexture = {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128)).image { context in
            let colors = [UIColor(red: 1, green: 0.6, blue: 0.25, alpha: 0.55),
                          UIColor(red: 1, green: 0.5, blue: 0.2, alpha: 0)]
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                            colors: colors.map(\.cgColor) as CFArray, locations: [0, 1]) else { return }
            context.cgContext.drawRadialGradient(gradient, startCenter: CGPoint(x: 64, y: 64), startRadius: 0,
                                                 endCenter: CGPoint(x: 64, y: 64), endRadius: 64, options: [])
        }
        return SKTexture(image: image)
    }()
    static let axe = SKTexture(imageNamed: "camp_axe")
    static let backpack = SKTexture(imageNamed: "camp_backpack")
    static let ink = UIColor(red: 0.27, green: 0.18, blue: 0.1, alpha: 1)
    static let glow = UIColor(red: 1, green: 0.78, blue: 0.3, alpha: 1)

    private static let wood = SKTexture(imageNamed: "camp_wood")
    private static let stone = SKTexture(imageNamed: "camp_stone")
    private static let berry = SKTexture(imageNamed: "camp_berry")
    private static let water = SKTexture(imageNamed: "bg_camp_water.jpg")
    /// A quarter of the water texture each way, so 4×4 cells show it whole
    /// and the stream reads as one surface rather than a grid of tiles.
    static let waterTiles = (0..<16).map { index in
        SKTexture(rect: CGRect(x: CGFloat(index % 4) / 4, y: CGFloat(index / 4) / 4, width: 0.25, height: 0.25),
                  in: water)
    }

    static func icon(_ item: CampRules.Item) -> SKTexture {
        switch item {
        case .wood: wood
        case .stone: stone
        case .fruit: berry
        }
    }

    static func icon(_ building: CampRules.Building) -> SKTexture {
        switch building {
        case .axe: axe
        case .backpack: backpack
        case .campfire: fire
        case .tent: tent
        case .workbench: workbench
        case .fence: fence
        case .lantern: lantern
        }
    }

    /// A node's sprite and its side in points: trees stand taller than a cell.
    static func node(_ kind: CampRules.NodeKind, ready: Bool) -> (SKTexture, CGFloat) {
        switch kind {
        case .tree: ready ? (tree, 56) : (stump, 34)
        case .rock: ready ? (rock, 34) : (rubble, 30)
        case .fruitTree: (ready ? fruitTree : fruitBare, 48)
        }
    }

    static func name(_ building: CampRules.Building) -> String {
        switch building {
        case .axe: String(localized: "camp.building.axe")
        case .backpack: String(localized: "camp.building.backpack")
        case .campfire: String(localized: "camp.building.campfire")
        case .tent: String(localized: "camp.building.tent")
        case .workbench: String(localized: "camp.building.workbench")
        case .fence: String(localized: "camp.building.fence")
        case .lantern: String(localized: "camp.building.lantern")
        }
    }

    /// What `building` does at `level`, in a few words.
    static func effect(_ building: CampRules.Building, level: Int) -> String {
        switch building {
        case .axe:
            String(localized: "camp.effect.axe \(String(format: "%.1f", CampRules.gatherTime(axe: level)))")
        case .backpack: String(localized: "camp.effect.backpack \(CampRules.capacity(backpack: level))")
        case .campfire: String(localized: "camp.effect.campfire \(Int(CampRules.fireRadius(campfire: level)))")
        case .tent: String(localized: "camp.effect.tent \(Int((CampRules.keptShare(tent: level) * 100).rounded()))")
        case .workbench: String(localized: "camp.effect.workbench \(level + 1)")
        case .fence:
            CampRules.fenceRing(fence: level).map { String(localized: "camp.effect.fence \(2 * $0 - 1)") }
                ?? String(localized: "camp.effect.no_fence")
        case .lantern: String(localized: "camp.effect.lantern \(CampRules.lanternCount(lantern: level))")
        }
    }

    /// Plain text in the HUD's rounded type, for the Build sheet's dark-on-cream rows.
    static func label(_ text: String = "", size: CGFloat, bold: Bool = true, color: UIColor = .white) -> SKLabelNode {
        let label = SKLabelNode()
        label.attributedText = NSAttributedString(string: text, attributes: [
            .font: bold ? Chrome.textFont(size: size) : UIFont.systemFont(ofSize: size, weight: .semibold),
            .foregroundColor: color
        ])
        label.verticalAlignmentMode = .center
        return label
    }

    /// A message on a sticker plate that fades after `duration`, scaled down
    /// to fit when the words run long.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval = 2.4) -> SKNode {
        let banner = Chrome.banner(text, fill: GameID.camp.plateColor, at: .zero, duration: duration)
        let holder = SKNode()
        holder.addChild(banner)
        holder.position = position
        // Over the HUD and the Build sheet: a build's banner shows while it's open.
        holder.zPosition = 320
        holder.setScale(min(1, 370 / max(1, banner.frame.width)))
        holder.run(.sequence([.wait(forDuration: duration + 0.6), .removeFromParent()]))
        return holder
    }
}

/// Which way the scout is seen walking: up the map shows his back, down it
/// his face, and left and right his side (one drawing, flipped for left).
enum CampHeading {
    case front, back, left, right

    /// The way a move of `dx`, `dy` points goes, nil for none at all.
    init?(dx: CGFloat, dy: CGFloat) {
        guard hypot(dx, dy) > Gait.still else { return nil }
        if abs(dx) >= abs(dy) {
            self = dx < 0 ? .left : .right
        } else {
            self = dy > 0 ? .back : .front
        }
    }
}

/// The night: a deep-blue shade over the whole map, thinned to a warm glow
/// around every light and fading out past its reach, so the safe ground
/// reads at a glance. Drawn once per change of lights, not per frame: the
/// shade lives in world space and simply scrolls with the map.
final class CampNightNode: SKSpriteNode {
    private static let pixelsPerCell: CGFloat = 16
    private var drawn: [CampRules.Cell: Double]?

    init() {
        super.init(texture: nil, color: .clear, size: CGSize(width: CampWorldNode.side, height: CampWorldNode.side))
        anchorPoint = .zero
        zPosition = CampStyle.overNight - 1
        alpha = 0
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(_ game: CampGame) {
        var lights: [CampRules.Cell: Double] = [:]
        lights[CampRules.center] = CampRules.fireRadius(campfire: game.levels[.campfire, default: 0])
        for lantern in game.lanterns {
            lights[lantern] = CampRules.lanternRadius
        }
        guard lights != drawn else { return }
        drawn = lights
        let scale = Self.pixelsPerCell
        let side = CGFloat(CampRules.size) * scale
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return format
        }()).image { context in
            let cg = context.cgContext
            cg.setFillColor(UIColor(red: 0.03, green: 0.05, blue: 0.16, alpha: 1).cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: side, height: side))
            // A lit cell is one whose center is in range; the light is full
            // to half a cell inside that and fades out half a cell past it,
            // so the safe ground still reads but the edge is soft.
            let lit = lights.filter { $0.value > 0 }.map { cell, radius in
                (CGPoint(x: (CGFloat(cell.x) + 0.5) * scale, y: side - (CGFloat(cell.y) + 0.5) * scale),
                 CGFloat(radius) * scale)
            }
            let space = CGColorSpaceCreateDeviceRGB()
            func glow(_ colors: [UIColor], _ stops: [CGFloat], at center: CGPoint, reach: CGFloat) {
                guard let gradient = CGGradient(colorsSpace: space, colors: colors.map(\.cgColor) as CFArray,
                                                locations: stops) else { return }
                cg.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center,
                                      endRadius: reach, options: [])
            }
            // The night keeps a trace of blue even by the fire: lit ground
            // turns warm, not noon-bright.
            cg.setBlendMode(.destinationOut)
            for (center, radius) in lit {
                let reach = radius + scale
                glow([.black.withAlphaComponent(0.8), .black.withAlphaComponent(0.8), .black.withAlphaComponent(0)],
                     [0, (radius - scale * 0.2) / reach, 1], at: center, reach: reach)
            }
            cg.setBlendMode(.normal)
            let warm = UIColor(red: 1, green: 0.62, blue: 0.25, alpha: 1)
            for (center, radius) in lit {
                let reach = radius + scale * 1.2
                glow([warm.withAlphaComponent(0.08), warm.withAlphaComponent(0.14), warm.withAlphaComponent(0)],
                     [0, (radius + scale * 0.3) / reach, 1], at: center, reach: reach)
            }
        }
        let texture = SKTexture(image: image)
        texture.filteringMode = .linear
        self.texture = texture
    }
}

/// Short-lived marks on the map.
enum CampFloat {
    /// "+1" and the item's icon rising off a gathered node.
    static func make(item: CampRules.Item, amount: Int, at point: CGPoint) -> SKNode {
        let node = SKNode()
        node.position = CGPoint(x: point.x, y: point.y + 30)
        node.zPosition = CampStyle.overNight + 80
        let icon = SKSpriteNode(texture: CampStyle.icon(item), size: CGSize(width: 22, height: 22))
        icon.position = CGPoint(x: -12, y: 0)
        node.addChild(icon)
        let label = Chrome.label("+\(amount)", font: Chrome.numberFont(size: 18))
        label.position = CGPoint(x: 2 + label.frame.width / 2, y: 0)
        node.addChild(label)
        node.run(.sequence([.group([.moveBy(x: 0, y: 28, duration: 0.8),
                                    .sequence([.wait(forDuration: 0.4), .fadeOut(withDuration: 0.4)])]),
                            .removeFromParent()]))
        return node
    }

    /// A ring where the scout was sent.
    static func marker(at point: CGPoint) -> SKNode {
        let ring = SKShapeNode(circleOfRadius: 14)
        ring.strokeColor = .white
        ring.lineWidth = 2.5
        ring.position = point
        ring.zPosition = 9
        ring.run(.sequence([.group([.scale(to: 1.5, duration: 0.45), .fadeOut(withDuration: 0.45)]),
                            .removeFromParent()]))
        return ring
    }
}

/// The campfire at the center: its sprite for the level and its warm glow
/// on the ground after dark, flickering unless Reduce Motion is on.
final class CampFireNode: SKNode {
    private let flame = SKSpriteNode(texture: CampStyle.fire, size: CGSize(width: 46, height: 46))
    private let glow = SKSpriteNode(texture: CampStyle.glowTexture)
    private var level = 0

    override init() {
        super.init()
        position = CampWorldNode.point(CampRules.center)
        flame.anchorPoint = CGPoint(x: 0.5, y: 0.25)
        flame.zPosition = CampStyle.overNight + CampWorldNode.depth(Double(CampRules.center.y))
        flame.run(.repeatForever(.sequence([.scaleX(to: 1.05, y: 0.95, duration: 0.25),
                                            .scaleX(to: 0.97, y: 1.04, duration: 0.3)])))
        glow.zPosition = CampStyle.overNight - 0.5
        glow.blendMode = .add
        glow.alpha = 0
        addChild(glow)
        addChild(flame)
        if !UIAccessibility.isReduceMotionEnabled {
            glow.run(.repeatForever(.sequence([.scale(to: 1.04, duration: 0.17), .scale(to: 0.97, duration: 0.23),
                                               .scale(to: 1.02, duration: 0.15), .scale(to: 1, duration: 0.2)])))
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(level: Int, night: CGFloat) {
        if level != self.level {
            self.level = level
            let (texture, side) = CampStyle.look(.campfire, level: level)
            flame.texture = texture
            flame.size = CGSize(width: side, height: side)
            let reach = (CampRules.fireRadius(campfire: level) + 0.5) * 2 * CampWorldNode.cell
            glow.size = CGSize(width: reach, height: reach)
        }
        glow.alpha = night * 0.32
    }
}
