import SpriteKit
import UIKit

/// A painted platform over its hit box: the art encodes behaviour (grass =
/// safe, spikes = hurt, snow = crumbles, sand belt = conveyor).
final class PlatformNode: SKNode {
    let kind: PlatformKind
    let index: Int
    let size: CGSize
    let art: SKSpriteNode
    private(set) var spring: SKSpriteNode?
    /// Conveyor push direction: -1 or 1 (0 for other kinds).
    let beltDirection: CGFloat

    private enum Tex {
        static let grass = SKTexture(imageNamed: "climb_grass")
        static let spikes = SKTexture(imageNamed: "shaft_spikes")
        static let belt = SKTexture(imageNamed: "shaft_belt")
        static let snow = SKTexture(imageNamed: "climb_snow")
        static let teeth = paint(CGSize(width: 72, height: 20)) { cg, size in
            let count = 4
            let tooth = (size.width - 4) / CGFloat(count)
            for index in 0..<count {
                let left = 2 + CGFloat(index) * tooth
                let tip = CGPoint(x: left + tooth / 2, y: 2)
                let path = CGMutablePath()
                path.addLines(between: [CGPoint(x: left, y: size.height - 1), tip,
                                        CGPoint(x: left + tooth, y: size.height - 1)])
                path.closeSubpath()
                cg.addPath(path)
                cg.setFillColor(UIColor(red: 0.93, green: 0.95, blue: 0.98, alpha: 1).cgColor)
                cg.fillPath()
                let shade = CGMutablePath()
                shade.addLines(between: [tip, CGPoint(x: left + tooth, y: size.height - 1),
                                         CGPoint(x: left + tooth / 2, y: size.height - 1)])
                shade.closeSubpath()
                cg.addPath(shade)
                cg.setFillColor(UIColor(red: 0.66, green: 0.7, blue: 0.78, alpha: 1).cgColor)
                cg.fillPath()
                cg.addPath(path)
                cg.setStrokeColor(Chrome.ink.cgColor)
                cg.setLineWidth(2)
                cg.setLineJoin(.round)
                cg.strokePath()
            }
        }
        static let spring = paint(CGSize(width: 30, height: 23)) { cg, size in
            let coil = CGMutablePath()
            coil.move(to: CGPoint(x: 7, y: 6))
            for turn in 1...3 {
                coil.addLine(to: CGPoint(x: turn.isMultiple(of: 2) ? 7 : 23, y: 6 + CGFloat(turn) * 4))
            }
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.addPath(coil)
            cg.setStrokeColor(Chrome.ink.cgColor)
            cg.setLineWidth(4.5)
            cg.strokePath()
            cg.addPath(coil)
            cg.setStrokeColor(UIColor(red: 0.9, green: 0.22, blue: 0.24, alpha: 1).cgColor)
            cg.setLineWidth(2.5)
            cg.strokePath()
            cg.setStrokeColor(Chrome.ink.cgColor)
            cg.setLineWidth(1.5)
            let base = CGRect(x: 5, y: size.height - 5, width: size.width - 10, height: 4)
            cg.setFillColor(UIColor(red: 0.3, green: 0.32, blue: 0.38, alpha: 1).cgColor)
            cg.addPath(CGPath(roundedRect: base, cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
            cg.drawPath(using: .fillStroke)
            let pad = CGRect(x: 1, y: 1, width: size.width - 2, height: 5.5)
            cg.setFillColor(UIColor(red: 1, green: 0.8, blue: 0.2, alpha: 1).cgColor)
            cg.addPath(CGPath(roundedRect: pad, cornerWidth: 2.5, cornerHeight: 2.5, transform: nil))
            cg.drawPath(using: .fillStroke)
        }

        private static func paint(_ size: CGSize, draw: (CGContext, CGSize) -> Void) -> SKTexture {
            SKTexture(image: UIGraphicsImageRenderer(size: size).image { draw($0.cgContext, size) })
        }
    }

    /// How far the spring stands above its ledge; its pad is the walkable top.
    static let springHeight: CGFloat = 22

    /// Where the walkable top sits in each kind's art, from its top edge.
    private static func top(_ kind: PlatformKind) -> CGFloat {
        switch kind {
        case .spike: 0.45
        case .conveyor: 0.12
        default: 0.2
        }
    }

    init(kind: PlatformKind, index: Int, size: CGSize, beltDirection: CGFloat = 0) {
        self.kind = kind
        self.index = index
        self.size = size
        self.beltDirection = beltDirection
        let texture = switch kind {
        case .normal, .spring: Tex.grass
        case .spike: Tex.spikes
        case .conveyor: Tex.belt
        case .fragile: Tex.snow
        }
        art = ClimbArt.ledge(texture, width: size.width, hitHeight: size.height, top: Self.top(kind))
        super.init()
        addChild(art)
        if kind == .conveyor, beltDirection < 0 {
            art.xScale = -1
        }
        if kind == .spike {
            let teeth = SKSpriteNode(texture: Tex.teeth)
            teeth.anchorPoint = CGPoint(x: 0.5, y: 0)
            teeth.position = CGPoint(x: 0, y: size.height / 2 - 2)
            teeth.zPosition = 1
            addChild(teeth)
        }
        if kind == .spring {
            art.position.y -= Self.springHeight
            let spring = SKSpriteNode(texture: Tex.spring)
            spring.anchorPoint = CGPoint(x: 0.5, y: 0)
            spring.position = CGPoint(x: 0, y: size.height / 2 - Self.springHeight - 1)
            spring.zPosition = 1
            addChild(spring)
            self.spring = spring
        }
    }

    /// The spring squashes flat and throws itself back up.
    func bounce() {
        guard let spring, !ClimbArt.calm else { return }
        spring.removeAllActions()
        spring.run(.sequence([.scaleY(to: 0.45, duration: 0.05), .scaleY(to: 1.25, duration: 0.08),
                              .scaleY(to: 1, duration: 0.1)]))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
