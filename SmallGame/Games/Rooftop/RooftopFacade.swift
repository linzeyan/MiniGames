import SpriteKit
import UIKit

enum RooftopFacade {
    static let floors = 7
    static let floorHeight = 3.0
    static let bay = 2.4

    static func add(to parent: SKNode, span: ClosedRange<Double>, top: Double, color: UIColor,
                    rng: inout SeededRandom) {
        let x0 = span.lowerBound, x1 = span.upperBound
        let width = x1 - x0
        sprite(parent, color: color, CGRect(x: x0, y: top - 40, width: width, height: 40), depth: 0)
        let parapet = CGRect(x: x0, y: top - 0.25, width: width, height: 0.25)
        sprite(parent, color: color.mixed(with: .white, by: 0.35), parapet, depth: 0.2)
        sprite(parent, color: UIColor(white: 0, alpha: 0.14), CGRect(x: x0, y: top - 0.55, width: width, height: 0.1),
               depth: 0.2)
        // The sprites' dark outline: the coping on top and both side edges.
        let line = 0.07
        sprite(parent, color: Chrome.ink, CGRect(x: x0, y: top - line, width: width, height: line), depth: 0.25)
        sprite(parent, color: Chrome.ink, CGRect(x: x0, y: top - 40, width: line, height: 40), depth: 0.25)
        sprite(parent, color: Chrome.ink, CGRect(x: x1 - line, y: top - 40, width: line, height: 40), depth: 0.25)
        guard width > 2 else { return }
        let sign = width > 7 && rng.unit() < 0.55
        let signLeft = rng.unit() < 0.5
        let first = x0 + (sign && signLeft ? 1.2 : 0.7)
        let last = x1 - (sign && !signLeft ? 1.2 : 0.5)
        for floor in 0..<floors {
            let sill = top - 2.6 - Double(floor) * floorHeight
            sprite(parent, color: UIColor(white: 0, alpha: 0.07),
                   CGRect(x: x0, y: sill + 2.05, width: width, height: 0.12), depth: 0.05)
            var spots: [Double] = []
            var spot = first
            while spot + 1.3 <= last {
                spots.append(spot)
                spot += bay
            }
            let aircon = spots.isEmpty ? -1 : Int(rng.next() % UInt64(spots.count))
            for (index, left) in spots.enumerated() {
                window(parent, at: left, sill: sill, aircon: index == aircon, rng: &rng)
            }
        }
        if sign {
            let texture = RooftopArt.signs[Int(rng.next() % UInt64(RooftopArt.signs.count))]
            let node = SKSpriteNode(texture: texture, size: CGSize(width: 0.8, height: 3.2))
            node.anchorPoint = CGPoint(x: 0, y: 1)
            node.position = CGPoint(x: signLeft ? x0 + 0.2 : x1 - 1.0, y: top - 1.0)
            node.zPosition = 0.3
            parent.addChild(node)
        }
    }

    private static func window(_ parent: SKNode, at left: Double, sill: Double, aircon: Bool,
                               rng: inout SeededRandom) {
        let caged = rng.unit() < 0.7
        let frame = caged ? CGSize(width: 1.3, height: 1.5) : CGSize(width: 1.1, height: 1.32)
        let node = SKSpriteNode(texture: caged ? RooftopArt.cageWindow : RooftopArt.plainWindow, size: frame)
        node.anchorPoint = .zero
        node.position = CGPoint(x: left + (1.3 - frame.width) / 2, y: sill)
        node.zPosition = 0.1
        parent.addChild(node)
        if aircon || rng.unit() < 0.2 {
            let unit = SKSpriteNode(texture: RooftopArt.aircon, size: CGSize(width: 0.8, height: 0.66))
            unit.anchorPoint = .zero
            unit.position = CGPoint(x: left + 1.38, y: sill + 0.05)
            unit.zPosition = 0.15
            parent.addChild(unit)
        } else if rng.unit() < 0.25 {
            let line = SKSpriteNode(texture: RooftopArt.clothesline, size: CGSize(width: 1.5, height: 0.75))
            line.anchorPoint = CGPoint(x: 0, y: 1)
            line.position = CGPoint(x: left - 0.1, y: sill + 1.0)
            line.zPosition = 0.15
            parent.addChild(line)
        }
    }

    static func sprite(_ parent: SKNode, color: UIColor, _ rect: CGRect, depth: CGFloat) {
        let node = SKSpriteNode(color: color, size: rect.size)
        node.anchorPoint = .zero
        node.position = rect.origin
        node.zPosition = depth
        parent.addChild(node)
    }
}

extension UIColor {
    func mixed(with other: UIColor, by amount: CGFloat) -> UIColor {
        var (r1, g1, b1, a1) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        var (r2, g2, b2, a2) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * amount, green: g1 + (g2 - g1) * amount,
                       blue: b1 + (b2 - b1) * amount, alpha: a1)
    }
}
