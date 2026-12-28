import SpriteKit
import UIKit

/// The New Year effects: banners, the firecracker strings, big-merge glints.
extension EnvelopesStyle {
    /// Centered announcement on a lacquer plate: the gold envelope's blessing, the end.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval) -> SKNode {
        let banner = Chrome.banner(text, fill: lacquer, at: position, duration: duration)
        banner.zPosition = 40
        return banner
    }

    /// A string of firecrackers hanging down from `top`, going off from the
    /// bottom up: each cracker flashes, throws sparks and red paper, and is
    /// gone. About 1.4 s for the whole string.
    static func firecrackers(hangingFrom top: CGPoint, length: CGFloat) -> SKNode {
        let string = SKNode()
        string.position = top
        string.zPosition = 45
        let count = 10
        let spacing = length / CGFloat(count)
        let cord = SKSpriteNode(color: Chrome.ink, size: CGSize(width: 3, height: length))
        cord.anchorPoint = CGPoint(x: 0.5, y: 1)
        string.addChild(cord)
        let knot = SKSpriteNode(texture: dot, size: CGSize(width: 14, height: 14))
        knot.color = UIColor(red: 0.78, green: 0.06, blue: 0.08, alpha: 1)
        knot.colorBlendFactor = 1
        string.addChild(knot)
        let crackerSize = CGSize(width: 36, height: 36)
        for index in 0..<count {
            let cracker = SKSpriteNode(texture: crackerTexture, size: crackerSize)
            // Two crackers to a knot, splayed out either side of the cord, the
            // way a braided string hangs.
            cracker.anchorPoint = CGPoint(x: 0.5, y: 0.95)
            cracker.zRotation = index % 2 == 0 ? 1.1 : -1.1
            cracker.position = CGPoint(x: 0, y: -spacing * (CGFloat(index) + 0.6))
            string.addChild(cracker)
            let delay = Double(count - 1 - index) * 0.12
            cracker.run(.sequence([.wait(forDuration: delay), .run { [weak string, weak cracker] in
                guard let string, let cracker else { return }
                string.addChild(bang(at: cracker.position))
            }, .removeFromParent()]))
        }
        cord.run(.sequence([.wait(forDuration: Double(count) * 0.12), .fadeOut(withDuration: 0.2)]))
        knot.run(.sequence([.wait(forDuration: Double(count) * 0.12), .fadeOut(withDuration: 0.2)]))
        string.run(.sequence([.wait(forDuration: Double(count) * 0.12 + 1.1), .removeFromParent()]))
        return string
    }

    fileprivate static let crackerTexture = SKTexture(imageNamed: "envelopes_firecracker")

    /// One cracker going off: a flash, sparks flying out, and shreds of red
    /// paper fluttering down.
    fileprivate static func bang(at point: CGPoint) -> SKNode {
        let node = SKNode()
        node.position = point
        let flash = SKSpriteNode(texture: burst, size: CGSize(width: 56, height: 56))
        flash.blendMode = .add
        flash.zRotation = CGFloat.random(in: 0...(.pi))
        flash.setScale(0.3)
        flash.run(.sequence([.group([.scale(to: 1.25, duration: 0.1), .fadeOut(withDuration: 0.2)]),
                             .removeFromParent()]))
        node.addChild(flash)
        for index in 0..<10 {
            let angle = CGFloat(index) / 10 * 2 * .pi + CGFloat.random(in: -0.3...0.3)
            let reach = CGFloat.random(in: 22...44)
            let spark = SKSpriteNode(texture: dot, size: CGSize(width: 4, height: 4))
            spark.color = index % 3 == 0 ? .white : goldText
            spark.colorBlendFactor = 1
            spark.blendMode = .add
            let fly = SKAction.moveBy(x: cos(angle) * reach, y: sin(angle) * reach, duration: 0.25)
            fly.timingMode = .easeOut
            spark.run(.sequence([.group([fly, .fadeOut(withDuration: 0.25)]), .removeFromParent()]))
            node.addChild(spark)
        }
        for _ in 0..<4 {
            let shred = SKSpriteNode(color: UIColor(red: 0.9, green: 0.12, blue: 0.12, alpha: 1),
                                     size: CGSize(width: 7, height: 5))
            let fall = SKAction.moveBy(x: CGFloat.random(in: -30...30), y: -CGFloat.random(in: 50...90), duration: 0.9)
            fall.timingMode = .easeIn
            shred.run(.sequence([.group([fall, .rotate(byAngle: .pi * 4, duration: 0.9),
                                         .sequence([.wait(forDuration: 0.5), .fadeOut(withDuration: 0.4)])]),
                                 .removeFromParent()]))
            node.addChild(shred)
        }
        node.run(.sequence([.wait(forDuration: 1), .removeFromParent()]))
        return node
    }

    /// A big merge: a ring of gold glints flung out from the envelope.
    static func glint(at point: CGPoint) -> SKNode {
        let node = SKNode()
        node.position = point
        node.zPosition = 30
        for index in 0..<12 {
            let angle = CGFloat(index) / 12 * 2 * .pi
            let spark = SKSpriteNode(texture: dot, size: CGSize(width: 5, height: 5))
            spark.color = index % 2 == 0 ? .white : goldText
            spark.colorBlendFactor = 1
            spark.blendMode = .add
            spark.position = CGPoint(x: cos(angle) * 20, y: sin(angle) * 20)
            let fly = SKAction.moveBy(x: cos(angle) * 34, y: sin(angle) * 34, duration: 0.3)
            fly.timingMode = .easeOut
            spark.run(.group([fly, .sequence([.wait(forDuration: 0.12), .fadeOut(withDuration: 0.18)])]))
            node.addChild(spark)
        }
        node.run(.sequence([.wait(forDuration: 0.32), .removeFromParent()]))
        return node
    }

    /// A four-point white-gold star of light, added over the scene.
    fileprivate static let burst = SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image {
        let cg = $0.cgContext
        let center = CGPoint(x: 32, y: 32)
        let colors = [UIColor(red: 1, green: 0.95, blue: 0.75, alpha: 1).cgColor,
                      UIColor(red: 1, green: 0.6, blue: 0.15, alpha: 0).cgColor] as CFArray
        if let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
            cg.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: 20,
                                  options: [])
        }
        cg.setFillColor(UIColor(red: 1, green: 0.92, blue: 0.7, alpha: 1).cgColor)
        for angle in stride(from: CGFloat(0), to: .pi * 2, by: .pi / 2) {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: center.x + cos(angle) * 31, y: center.y + sin(angle) * 31))
            path.addLine(to: CGPoint(x: center.x + cos(angle + 0.25) * 6, y: center.y + sin(angle + 0.25) * 6))
            path.addLine(to: CGPoint(x: center.x + cos(angle - 0.25) * 6, y: center.y + sin(angle - 0.25) * 6))
            path.closeSubpath()
            cg.addPath(path)
        }
        cg.fillPath()
    })

    fileprivate static let dot = SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image {
        $0.cgContext.setFillColor(UIColor.white.cgColor)
        $0.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: 20, height: 20))
    })
}
