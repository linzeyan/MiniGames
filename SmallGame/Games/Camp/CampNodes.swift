import SpriteKit

/// Textures and small node factories for the camp.
enum CampStyle {
    /// Everything at or over this z draws over the night shade.
    static let overNight: CGFloat = 100
    static let tree = SKTexture(imageNamed: "camp_tree")
    static let stump = SKTexture(imageNamed: "camp_stump")
    static let rock = SKTexture(imageNamed: "camp_rock")
    static let rubble = SKTexture(imageNamed: "camp_rubble")
    static let fruitTree = SKTexture(imageNamed: "camp_fruit_tree")
    static let fruitBare = SKTexture(imageNamed: "camp_fruit_bare")
    static let boulder = SKTexture(imageNamed: "camp_boulder")
    static let fire = SKTexture(imageNamed: "camp_fire")
    static let tent = SKTexture(imageNamed: "camp_tent")
    static let workbench = SKTexture(imageNamed: "camp_workbench")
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

    static func pill(_ rect: CGRect, alpha: CGFloat = 0.45) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: min(rect.height / 2, 18))
        pill.fillColor = UIColor(white: 0, alpha: alpha)
        pill.strokeColor = .clear
        return pill
    }

    static func label(_ text: String = "", size: CGFloat, bold: Bool = true, color: UIColor = .white) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: bold ? "AvenirNext-Bold" : "AvenirNext-DemiBold")
        label.text = text
        label.fontSize = size
        label.fontColor = color
        label.verticalAlignmentMode = .center
        return label
    }

    /// A message on a pill that fades after `duration`.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval = 2.4) -> SKNode {
        let label = label(text, size: 17)
        let width = label.frame.width + 36
        let banner = pill(CGRect(x: -width / 2, y: -21, width: width, height: 42), alpha: 0.6)
        banner.addChild(label)
        banner.position = position
        // Over the HUD and the Build sheet: a build's banner shows while it's open.
        banner.zPosition = 320
        banner.alpha = 0
        banner.run(.sequence([.fadeIn(withDuration: 0.2), .wait(forDuration: duration),
                              .fadeOut(withDuration: 0.4), .removeFromParent()]))
        return banner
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

/// The night: a deep-blue shade over the whole map with a soft-edged hole
/// for every light and a warm rim on each hole's edge, so the safe ground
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
            // A lit cell is one whose center is in range, so the hole reaches
            // half a cell past the radius to take in the whole of the edge cells.
            let circles = lights.filter { $0.value > 0 }.map { cell, radius in
                let center = CGPoint(x: (CGFloat(cell.x) + 0.5) * scale, y: side - (CGFloat(cell.y) + 0.5) * scale)
                let edge = (CGFloat(radius) + 0.5) * scale
                return CGRect(x: center.x - edge, y: center.y - edge, width: 2 * edge, height: 2 * edge)
            }
            // Rims first, then every hole cut inside them: where two lights
            // overlap, only the outline of the lit ground as a whole is left.
            let rim = scale * 0.3
            cg.setStrokeColor(UIColor(red: 1, green: 0.72, blue: 0.32, alpha: 0.7).cgColor)
            cg.setLineWidth(rim)
            for circle in circles {
                cg.strokeEllipse(in: circle)
            }
            cg.setBlendMode(.destinationOut)
            cg.setFillColor(UIColor.black.cgColor)
            for circle in circles {
                cg.fillEllipse(in: circle.insetBy(dx: rim / 2, dy: rim / 2))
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
        let label = CampStyle.label("+\(amount)", size: 16)
        label.horizontalAlignmentMode = .left
        label.position = CGPoint(x: 1, y: 0)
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
