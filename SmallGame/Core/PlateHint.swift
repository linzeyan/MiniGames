import SpriteKit
import UIKit

/// A sentence on a sticker plate that wraps inside the screen: the opening
/// hints are longer than `Chrome.banner`'s single line fits on a phone.
enum PlateHint {
    static func make(_ text: String, fill: UIColor, width: CGFloat, at position: CGPoint,
                     duration: TimeInterval) -> SKNode {
        let label = ChromeLabel()
        let words = Chrome.text(text, font: Chrome.textFont(size: 19))
        label.attributedText = words
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        let room = width - 40
        let oneLine = ceil(words.size().width)
        let lines = max(1, (oneLine / room).rounded(.up))
        let balanced = min(room, oneLine / lines + 24)
        label.numberOfLines = 0
        label.preferredMaxLayoutWidth = balanced
        label.lineBreakMode = .byWordWrapping
        label.zPosition = 1
        let size = CGSize(width: min(width, ceil(label.frame.width) + 40), height: ceil(label.frame.height) + 26)
        let plate = Chrome.plateNode(size: size, fill: fill, radius: 18)
        plate.addChild(label)
        plate.position = position
        plate.zPosition = 500
        plate.alpha = 0
        let reduce = UIAccessibility.isReduceMotionEnabled
        if !reduce { plate.setScale(0.96) }
        let enter = SKAction.group([.fadeIn(withDuration: 0.18), .scale(to: 1, duration: 0.18)])
        enter.timingMode = .easeOut
        let exit = SKAction.group([.fadeOut(withDuration: 0.25), .moveBy(x: 0, y: reduce ? 0 : 6, duration: 0.25)])
        plate.run(.sequence([enter, .wait(forDuration: duration), exit, .removeFromParent()]))
        return plate
    }
}

/// Short-lived bits of snow, water or paper thrown out by a hit, a catch or a
/// blast. Reduce Motion keeps one still flash instead of the flying bits.
enum BitBurst {
    static func make(at position: CGPoint, colors: [UIColor], count: Int, size: CGFloat,
                     reach: CGFloat, duration: TimeInterval = 0.45) -> SKNode {
        let node = SKNode()
        node.position = position
        node.zPosition = 60
        if UIAccessibility.isReduceMotionEnabled {
            let flash = SKSpriteNode(texture: dot, size: CGSize(width: reach, height: reach))
            flash.color = colors.first ?? .white
            flash.colorBlendFactor = 1
            flash.alpha = 0.7
            node.addChild(flash)
            node.run(.sequence([.wait(forDuration: 0.2), .fadeOut(withDuration: 0.15), .removeFromParent()]))
            return node
        }
        for index in 0..<count {
            let bit = SKSpriteNode(texture: dot, size: CGSize(width: size, height: size))
            bit.color = colors[index % colors.count]
            bit.colorBlendFactor = 1
            let angle = CGFloat(index) / CGFloat(count) * 2 * .pi + CGFloat.random(in: -0.3...0.3)
            let distance = reach * CGFloat.random(in: 0.6...1)
            let move = SKAction.moveBy(x: cos(angle) * distance, y: sin(angle) * distance, duration: duration)
            move.timingMode = .easeOut
            bit.run(.group([move, .sequence([.wait(forDuration: duration * 0.5),
                                             .group([.fadeOut(withDuration: duration * 0.5),
                                                     .scale(to: 0.4, duration: duration * 0.5)])])]))
            node.addChild(bit)
        }
        node.run(.sequence([.wait(forDuration: duration + 0.05), .removeFromParent()]))
        return node
    }

    /// A round bit with the kit's dark outline, tinted per use.
    private static let dot: SKTexture = {
        let side: CGFloat = 24
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let cg = context.cgContext
            let rect = CGRect(x: 2, y: 2, width: side - 4, height: side - 4)
            cg.setFillColor(UIColor.white.cgColor)
            cg.fillEllipse(in: rect)
            cg.setStrokeColor(UIColor(white: 0.35, alpha: 1).cgColor)
            cg.setLineWidth(2)
            cg.strokeEllipse(in: rect)
        }
        return SKTexture(image: image)
    }()
}

extension MiniGameScene {
    /// Center y of the first HUD row: level with the pause sticker, under the
    /// status bar on any phone.
    var pauseRowY: CGFloat {
        size.height - (view?.safeAreaInsets.top ?? 59) - 28
    }
}
