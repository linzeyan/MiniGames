import SpriteKit
import UIKit

/// The rack, the buttons and the sparkles of the science-class puzzle.
extension LabStyle {
    private static let wood = UIColor(red: 0.84, green: 0.6, blue: 0.35, alpha: 1)
    private static let woodLight = UIColor(red: 0.96, green: 0.78, blue: 0.52, alpha: 1)
    private static let woodDark = UIColor(red: 0.6, green: 0.38, blue: 0.2, alpha: 1)

    /// The wooden rack a row of tubes stands in, drawn like the sprites:
    /// dark outline, honey wood with a lit top and a shaded front. A base
    /// plank the tubes stand on, a post at each end and a rail behind the
    /// tubes; a soft shadow where each tube stands stays when it's lifted.
    /// `xs` are the tube centers relative to the rack's middle; the node's
    /// origin is the line the tube bottoms stand on.
    static func rack(xs: [CGFloat], scale: CGFloat, tubeHeight: CGFloat) -> SKNode {
        let unit = scale
        let tubeWidth = LabTubeNode.width * scale
        let half = (xs.map(abs).max() ?? 0) + tubeWidth / 2 + 16 * unit
        let base = 18 * unit
        let postTop = tubeHeight * 0.66
        let pad: CGFloat = 6
        let size = CGSize(width: half * 2 + pad * 2, height: postTop + base + 6 * unit + pad * 2)
        let bottom = base + 6 * unit
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let cg = context.cgContext
            cg.translateBy(x: size.width / 2, y: size.height - pad - bottom)
            cg.scaleBy(x: 1, y: -1)
            cg.setLineWidth(Chrome.outline)
            cg.setLineJoin(.round)
            cg.setStrokeColor(Chrome.ink.cgColor)
            let rail = CGRect(x: -half + 6 * unit, y: postTop - 26 * unit,
                              width: half * 2 - 12 * unit, height: 12 * unit)
            fill(cg, rail, woodDark, radius: 3 * unit)
            for side in [-1.0, 1.0] as [CGFloat] {
                let post = CGRect(x: side < 0 ? -half + 2 * unit : half - 12 * unit, y: -2 * unit,
                                  width: 10 * unit, height: postTop + 2 * unit)
                fill(cg, post, wood, radius: 4 * unit)
                cg.setFillColor(woodLight.cgColor)
                cg.fill(CGRect(x: post.minX + 2.5 * unit, y: post.minY + 4 * unit, width: 2.5 * unit,
                               height: post.height - 10 * unit))
                let foot = CGRect(x: side < 0 ? -half + 4 * unit : half - 26 * unit, y: -bottom, width: 22 * unit,
                                  height: 8 * unit)
                fill(cg, foot, woodDark, radius: 2 * unit)
            }
            let plank = CGRect(x: -half, y: -base, width: half * 2, height: base + 4 * unit)
            fill(cg, plank, wood, radius: 5 * unit)
            cg.setFillColor(woodLight.cgColor)
            cg.fill(CGRect(x: plank.minX + 4 * unit, y: -1 * unit, width: plank.width - 8 * unit, height: 3.5 * unit))
            cg.setStrokeColor(woodDark.withAlphaComponent(0.55).cgColor)
            cg.setLineWidth(1.2 * unit)
            for grain in [0.3, 0.62] as [CGFloat] {
                cg.move(to: CGPoint(x: plank.minX + 18 * unit, y: -base * grain))
                cg.addLine(to: CGPoint(x: plank.maxX - 30 * unit, y: -base * grain))
            }
            cg.strokePath()
        }
        let rack = SKSpriteNode(texture: SKTexture(image: image), size: size)
        rack.anchorPoint = CGPoint(x: 0.5, y: (pad + bottom) / size.height)
        for x in xs {
            let shadow = Chrome.shadow(width: tubeWidth * 1.35, height: 9 * unit, alpha: 0.4)
            shadow.position = CGPoint(x: x, y: 1 * unit)
            shadow.zPosition = 0.5
            rack.addChild(shadow)
        }
        return rack
    }

    private static func fill(_ cg: CGContext, _ rect: CGRect, _ color: UIColor, radius: CGFloat) {
        cg.setFillColor(color.cgColor)
        cg.setStrokeColor(Chrome.ink.cgColor)
        cg.setLineWidth(Chrome.outline)
        cg.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        cg.drawPath(using: .fillStroke)
    }

    /// A round sticker plate with a white mark, its name underneath.
    static func button(_ mark: SKNode, caption: String) -> SKNode {
        let node = SKNode()
        let plateNode = Chrome.plateNode(size: CGSize(width: 58, height: 58), fill: plate, radius: 29)
        node.addChild(plateNode)
        mark.zPosition = 1
        node.addChild(mark)
        let label = Chrome.label(caption, font: Chrome.textFont(size: 13))
        label.position = CGPoint(x: 0, y: -44)
        node.addChild(label)
        node.zPosition = 10
        return node
    }

    static func arrow(restart: Bool) -> SKSpriteNode {
        SKSpriteNode(texture: arrowTexture(restart: restart), size: CGSize(width: 34, height: 34))
    }

    /// Dashes round a tube standing at `home`.
    static func aim(scale: CGFloat, at home: CGPoint) -> SKNode {
        let path = LabTubeNode.outline(inset: -7, closed: true).copy(dashingWithPhase: 0, lengths: [9, 7])
        let ring = SKShapeNode(path: path)
        ring.strokeColor = UIColor(red: 1, green: 0.86, blue: 0.35, alpha: 1)
        ring.lineWidth = 3
        ring.lineCap = .round
        ring.setScale(scale)
        ring.position = home
        ring.zPosition = 4
        if !UIAccessibility.isReduceMotionEnabled {
            let pulse = SKAction.sequence([.fadeAlpha(to: 0.4, duration: 0.6), .fadeAlpha(to: 1, duration: 0.6)])
            pulse.timingMode = .easeInEaseOut
            ring.run(.repeatForever(pulse))
        }
        return ring
    }

    /// A thick arrow, white with the shared outline: a hook back to the
    /// left for undo, a near-full turn for restart.
    private static func arrowTexture(restart: Bool) -> SKTexture {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 34, height: 34)).image { context in
            let cg = context.cgContext
            let path = CGMutablePath()
            if restart {
                path.addArc(center: CGPoint(x: 17, y: 18), radius: 10, startAngle: -0.55 * .pi, endAngle: 0.95 * .pi,
                            clockwise: false)
            } else {
                path.move(to: CGPoint(x: 9, y: 13))
                path.addLine(to: CGPoint(x: 19, y: 13))
                path.addArc(center: CGPoint(x: 19, y: 19.5), radius: 6.5, startAngle: -.pi / 2, endAngle: .pi / 2,
                            clockwise: false)
                path.addLine(to: CGPoint(x: 11, y: 26))
            }
            let head = CGMutablePath()
            if restart {
                head.addLines(between: [CGPoint(x: 9, y: 3), CGPoint(x: 21, y: 8), CGPoint(x: 11, y: 15)])
            } else {
                head.addLines(between: [CGPoint(x: 12, y: 6), CGPoint(x: 4, y: 13), CGPoint(x: 12, y: 20)])
            }
            head.closeSubpath()
            for (color, widen) in [(Chrome.ink, Chrome.outline * 2), (UIColor.white, 0)] {
                cg.setStrokeColor(color.cgColor)
                cg.setFillColor(color.cgColor)
                cg.setLineCap(.round)
                cg.setLineJoin(.round)
                cg.setLineWidth(5 + widen)
                cg.addPath(path)
                cg.strokePath()
                cg.addPath(head)
                cg.setLineWidth(1 + widen)
                cg.drawPath(using: .fillStroke)
            }
        }
        return SKTexture(image: image)
    }

    /// A burst of little stars off a tube's mouth: a cork going in, a cheer.
    static func sparkle(at point: CGPoint, count: Int, reach: CGFloat) -> SKNode {
        let node = SKNode()
        node.position = point
        node.zPosition = 30
        guard !UIAccessibility.isReduceMotionEnabled else { return node }
        for index in 0..<count {
            let star = Chrome.iconNode(.star, size: CGFloat(Int.random(in: 20...26)))
            let angle = CGFloat(index) / CGFloat(count) * .pi + CGFloat.random(in: -0.2...0.2)
            let distance = reach * CGFloat.random(in: 0.7...1.2)
            let fly = SKAction.moveBy(x: cos(angle) * distance, y: sin(angle) * distance, duration: 0.45)
            fly.timingMode = .easeOut
            star.run(.sequence([.group([fly, .rotate(byAngle: .pi, duration: 0.45),
                                        .sequence([.wait(forDuration: 0.25), .fadeOut(withDuration: 0.2)])]),
                                .removeFromParent()]))
            node.addChild(star)
        }
        node.run(.sequence([.wait(forDuration: 0.5), .removeFromParent()]))
        return node
    }
}
