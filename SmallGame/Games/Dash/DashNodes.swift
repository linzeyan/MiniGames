import SpriteKit
import UIKit

/// A sprite standing in the alley. The track places it every frame from
/// where it is in the world; its `size` is its size at the runner's
/// distance, and the projection's scale shrinks it from there.
class DashWorldNode: SKSpriteNode {
    /// Meters right of the alley's middle.
    var side = 0.0
    /// Meters along the alley from the start of the run.
    var mark = 0.0
    /// Meters its anchor sits above the road.
    var lift = 0.0
    /// Drawn flipped left to right.
    var isMirrored = false
}

final class DashObstacleNode: DashWorldNode {
    var kind = DashRules.Obstacle.cone
    var lane = 0
    /// Tripped over: it tumbles away and trips no one else.
    var isKnocked = false
}

final class DashItemNode: DashWorldNode {
    var item = DashRules.Item(kind: .can, lane: 0, mark: 0, height: 0)
    /// Picked up: on its way to the score, no longer in the alley.
    var isTaken = false
}

/// The hero from behind: two running frames swapped in step with his
/// speed, a jump and a slide pose, and a shadow that stays on the road so
/// a jump reads as height.
final class DashRunnerNode: SKNode {
    private let sprite: SKSpriteNode
    private let shadow: SKSpriteNode

    /// `height` in points: the whole canvas, of which a running frame fills 85%.
    init(height: CGFloat) {
        let canvas = DashStyle.runA.size()
        sprite = SKSpriteNode(texture: DashStyle.runA,
                              size: CGSize(width: height * canvas.width / canvas.height, height: height))
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
        shadow = DashStyle.shadow(width: height * 0.5)
        super.init()
        addChild(shadow)
        addChild(sprite)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// `stride` counts steps taken; `lift` is his jump height in points.
    func show(_ runner: DashRules.Runner, stride: Double, lift: CGFloat, stumbling: Bool, clock: Double) {
        let step = stride.truncatingRemainder(dividingBy: 1)
        switch runner.pose {
        case .jumping:
            sprite.texture = DashStyle.jump
            sprite.position.y = lift
        case .sliding:
            sprite.texture = DashStyle.slide
            sprite.position.y = 0
        case .running:
            sprite.texture = Int(stride) % 2 == 0 ? DashStyle.runA : DashStyle.runB
            // Up off each footfall, down onto the next.
            sprite.position.y = 4 * CGFloat(sin(step * .pi))
        }
        shadow.setScale(max(0.5, 1 - lift / 200))
        sprite.zRotation = stumbling ? 0.12 * CGFloat(sin(clock * 30)) : 0
        sprite.alpha = stumbling && Int(clock * 12) % 2 == 0 ? 0.35 : 1
    }

    /// The point a tossed bag leaves from, in the node's parent.
    var hand: CGPoint {
        CGPoint(x: position.x + sprite.size.width * 0.3, y: position.y + sprite.size.height * 0.45)
    }
}

/// Score at the top left; under the pause button's corner, the gap to the
/// truck: the kid at the left, the truck riding away along the bar.
final class DashHUD: SKNode {
    private let score = ChromePlate(icon: .star, fill: GameID.dash.plateColor, height: 44, minWidth: 112,
                                   fontSize: 24)
    private let fill: SKSpriteNode
    private let truck = SKSpriteNode(texture: DashStyle.truck)
    private let barStart: CGFloat
    private let barWidth: CGFloat

    init(size: CGSize) {
        let top = size.height
        let kidX: CGFloat = 36
        barStart = kidX + 26
        barWidth = size.width - barStart - 40
        fill = SKSpriteNode(color: .white, size: CGSize(width: barWidth, height: 10))
        super.init()
        zPosition = 200
        score.position = CGPoint(x: 14, y: top - 90)
        addChild(score)

        // Below the pause button's corner, so the bar can run the full width.
        let barY = top - 146
        let plate = Chrome.plateNode(size: CGSize(width: size.width - 28, height: 38), fill: GameID.dash.plateColor)
        plate.position = CGPoint(x: size.width / 2, y: barY)
        addChild(plate)
        let track = Chrome.plateNode(size: CGSize(width: barWidth + 4, height: 12), fill: Chrome.ink, radius: 6)
        track.position = CGPoint(x: barStart + barWidth / 2, y: barY)
        track.zPosition = 1
        addChild(track)
        fill.anchorPoint = CGPoint(x: 0, y: 0.5)
        fill.position = CGPoint(x: barStart, y: barY)
        fill.zPosition = 2
        addChild(fill)
        let kid = SKSpriteNode(texture: DashStyle.runA)
        kid.size = CGSize(width: 26, height: 26 * DashStyle.runA.size().height / DashStyle.runA.size().width)
        kid.position = CGPoint(x: kidX, y: barY + 2)
        kid.zPosition = 3
        addChild(kid)
        truck.size = CGSize(width: 36, height: 36 * DashStyle.truck.size().height / DashStyle.truck.size().width)
        truck.position.y = barY + 2
        truck.zPosition = 3
        addChild(truck)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Where the score sits, for pickups to fly to.
    var scorePoint: CGPoint {
        CGPoint(x: score.position.x + score.size.width / 2, y: score.position.y)
    }

    func show(score points: Int, gap: Double) {
        score.text = "\(points)"
        let gap = CGFloat(min(1, max(0, gap)))
        fill.xScale = max(0.001, gap)
        // Amber while the truck is near, red as it gets away.
        let danger = min(1, max(0, (gap - 0.3) / 0.45))
        fill.color = UIColor(red: 1, green: 0.8 - 0.5 * danger, blue: 0.25, alpha: 1)
        truck.position.x = barStart + barWidth * gap
    }
}

/// Textures and node factories for the alley. The road, the arcade and its
/// pillars and signs are drawn in code: they have to line up with the
/// vanishing point, which a painted image can't be told about.
enum DashStyle {
    static let runA = SKTexture(imageNamed: "dash_run_a")
    static let runB = SKTexture(imageNamed: "dash_run_b")
    static let jump = SKTexture(imageNamed: "dash_jump")
    static let slide = SKTexture(imageNamed: "dash_slide")
    static let truck = SKTexture(imageNamed: "dash_truck")
    static let pole = SKTexture(imageNamed: "dash_pole")
    /// Rooftop Run's raised water tank, standing on the shophouses' roofs.
    static let tank = SKTexture(imageNamed: "rooftop_tank")
    private static let scooter = SKTexture(imageNamed: "dash_scooter")
    private static let cone = SKTexture(imageNamed: "dash_cone")
    private static let laundry = SKTexture(imageNamed: "dash_laundry")
    private static let bottle = SKTexture(imageNamed: "item_bottle")
    private static let can = SKTexture(imageNamed: "item_can")

    /// A world sprite `meters` tall (or wide, for the lane-wide laundry),
    /// its other side following the art, sized at the runner's distance.
    static func sized(_ node: DashWorldNode, meters: Double, wide: Bool = false, pointsPerMeter: CGFloat) {
        guard let texture = node.texture else { return }
        let aspect = texture.size().width / texture.size().height
        let length = CGFloat(meters) * pointsPerMeter
        node.size = wide ? CGSize(width: length, height: length / aspect)
            : CGSize(width: length * aspect, height: length)
    }

    static func makeObstacle(_ kind: DashRules.Obstacle, pointsPerMeter: CGFloat) -> DashObstacleNode {
        let node = DashObstacleNode(texture: texture(of: kind))
        node.kind = kind
        node.anchorPoint = CGPoint(x: 0.5, y: 0)
        switch kind {
        case .scooter: sized(node, meters: 1.3, pointsPerMeter: pointsPerMeter)
        case .cone: sized(node, meters: 0.75, pointsPerMeter: pointsPerMeter)
        case .laundry: sized(node, meters: 1.75, wide: true, pointsPerMeter: pointsPerMeter)
        }
        let shadow = shadow(width: node.size.width * 0.9)
        shadow.zPosition = -0.01
        node.addChild(shadow)
        return node
    }

    static func makeItem(_ item: DashRules.Item, pointsPerMeter: CGFloat) -> DashItemNode {
        let node = DashItemNode(texture: item.kind == .bottle ? bottle : can)
        node.item = item
        sized(node, meters: item.kind == .bottle ? 0.45 : 0.36, pointsPerMeter: pointsPerMeter)
        return node
    }

    private static func texture(of kind: DashRules.Obstacle) -> SKTexture {
        switch kind {
        case .scooter: scooter
        case .cone: cone
        case .laundry: laundry
        }
    }

    /// A soft dark oval on the road.
    static func shadow(width: CGFloat) -> SKSpriteNode {
        let node = SKSpriteNode(texture: shadowTexture, size: CGSize(width: width, height: width * 0.28))
        node.alpha = 0.45
        return node
    }

    private static let shadowTexture = render(CGSize(width: 64, height: 18)) { context in
        let colors = [UIColor.black, UIColor.black.withAlphaComponent(0)].map(\.cgColor)
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray,
                                        locations: [0.2, 1]) else { return }
        context.scaleBy(x: 1, y: 18.0 / 64)
        context.drawRadialGradient(gradient, startCenter: CGPoint(x: 32, y: 32), startRadius: 0,
                                   endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
    }

    /// An arcade pillar's front face: pale tile, shaded down one edge, in
    /// the sprites' dark outline. Drawn at 3x its 16 x 96 layout.
    static let pillar = render(CGSize(width: 48, height: 288)) { context in
        context.setFillColor(UIColor(red: 0.88, green: 0.8, blue: 0.72, alpha: 1).cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 48, height: 288))
        context.setFillColor(UIColor(red: 0.62, green: 0.52, blue: 0.5, alpha: 1).cgColor)
        context.fill(CGRect(x: 33, y: 0, width: 15, height: 288))
        context.setFillColor(UIColor(white: 0, alpha: 0.14).cgColor)
        for row in stride(from: 24, to: 288, by: 24) {
            context.fill(CGRect(x: 0, y: row, width: 48, height: 2))
        }
        context.setStrokeColor(Chrome.ink.cgColor)
        context.setLineWidth(6)
        context.stroke(CGRect(x: 3, y: 0, width: 42, height: 288))
    }

    /// Shop names for the signboards hanging off the arcade, lit for the evening.
    private static let shops = ["冰店", "麵館", "藥局", "茶行", "鐘錶", "旅社", "米店", "眼鏡"]
    private static let signColors: [(UIColor, UIColor)] = [
        (UIColor(red: 0.85, green: 0.2, blue: 0.2, alpha: 1), .white),
        (UIColor(red: 1, green: 0.85, blue: 0.3, alpha: 1), UIColor(red: 0.6, green: 0.1, blue: 0.1, alpha: 1)),
        (UIColor(red: 0.2, green: 0.4, blue: 0.85, alpha: 1), .white),
        (UIColor(red: 0.98, green: 0.96, blue: 0.9, alpha: 1), UIColor(red: 0.75, green: 0.15, blue: 0.15, alpha: 1)),
        (UIColor(red: 0.95, green: 0.5, blue: 0.2, alpha: 1), .white)
    ]

    /// Vertical signboards, one per shop name, so the alley can pick any.
    static let signs: [SKTexture] = shops.enumerated().map { index, name in
        let (fill, ink) = signColors[index % signColors.count]
        return render(CGSize(width: 28, height: 72)) { context in
            let rect = CGRect(x: 1.5, y: 1.5, width: 25, height: 69)
            let board = CGPath(roundedRect: rect, cornerWidth: 4, cornerHeight: 4, transform: nil)
            context.setFillColor(fill.cgColor)
            context.addPath(board)
            context.fillPath()
            context.saveGState()
            context.addPath(board)
            context.clip()
            context.setFillColor(UIColor(white: 0, alpha: 0.16).cgColor)
            context.fill(CGRect(x: 0, y: 60, width: 28, height: 12))
            context.restoreGState()
            context.setStrokeColor(UIColor(white: 1, alpha: 0.7).cgColor)
            context.setLineWidth(1.2)
            context.addPath(CGPath(roundedRect: rect.insetBy(dx: 2.5, dy: 2.5), cornerWidth: 3, cornerHeight: 3,
                                   transform: nil))
            context.strokePath()
            context.setStrokeColor(Chrome.ink.cgColor)
            context.setLineWidth(2)
            context.addPath(board)
            context.strokePath()
            for (row, character) in name.enumerated() {
                let glyph = NSAttributedString(string: String(character), attributes: [
                    .font: UIFont.systemFont(ofSize: 19, weight: .black),
                    .foregroundColor: ink
                ])
                let size = glyph.size()
                glyph.draw(at: CGPoint(x: 14 - size.width / 2, y: 8 + CGFloat(row) * 29))
            }
        }
    }

    /// The trash bag, tossed into the truck on a catch: white, knotted on top.
    static let bag = render(CGSize(width: 30, height: 34)) { context in
        context.setFillColor(UIColor(white: 0.97, alpha: 1).cgColor)
        context.setStrokeColor(UIColor(white: 0.25, alpha: 1).cgColor)
        context.setLineWidth(2)
        context.addEllipse(in: CGRect(x: 2, y: 8, width: 26, height: 24))
        context.drawPath(using: .fillStroke)
        context.move(to: CGPoint(x: 15, y: 9))
        context.addLine(to: CGPoint(x: 9, y: 1))
        context.addLine(to: CGPoint(x: 21, y: 1))
        context.closePath()
        context.drawPath(using: .fillStroke)
    }

    /// Centered announcement: the opening hint, a catch, the truck gone.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval) -> SKNode {
        let banner = Chrome.banner(text, fill: GameID.dash.plateColor, at: position, duration: duration)
        banner.zPosition = 210
        return banner
    }

    /// "+500" rising off whatever earned it.
    static func floatingText(_ text: String, at position: CGPoint) -> SKNode {
        let label = Chrome.label(text, font: Chrome.numberFont(size: 26),
                                 color: UIColor(red: 1, green: 0.84, blue: 0.25, alpha: 1))
        label.position = position
        label.zPosition = 205
        let rise = SKAction.group([.moveBy(x: 0, y: 44, duration: 0.9), .fadeOut(withDuration: 0.9)])
        let pop = SKAction.sequence([.scale(to: 1.2, duration: 0.08), .scale(to: 1, duration: 0.12)])
        label.run(.sequence([.group([rise, UIAccessibility.isReduceMotionEnabled ? .wait(forDuration: 0) : pop]),
                             .removeFromParent()]))
        return label
    }

    static func render(_ size: CGSize, draw: (CGContext) -> Void) -> SKTexture {
        SKTexture(image: UIGraphicsImageRenderer(size: size).image { draw($0.cgContext) })
    }
}
