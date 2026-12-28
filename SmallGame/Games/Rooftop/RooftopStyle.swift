import SpriteKit
import UIKit

enum RooftopStyle {
    static let runA = SKTexture(imageNamed: "rooftop_run_a")
    static let runB = SKTexture(imageNamed: "rooftop_run_b")
    static let runPass = SKTexture(imageNamed: "rooftop_run_pass")
    static let jump = SKTexture(imageNamed: "rooftop_jump")
    static let slide = SKTexture(imageNamed: "rooftop_slide")
    static let cling = SKTexture(imageNamed: "rooftop_cling")
    static let fall = SKTexture(imageNamed: "rooftop_fall")
    static let kite = SKTexture(imageNamed: "toy_kite")
    static let pigeon = SKTexture(imageNamed: "rooftop_pigeon")

    static let ink = UIColor(red: 0.12, green: 0.16, blue: 0.27, alpha: 1)
    static let kiteRed = UIColor(red: 0.91, green: 0.27, blue: 0.23, alpha: 1)
    static let kiteYellow = UIColor(red: 0.96, green: 0.79, blue: 0.27, alpha: 1)

    static let facades: [UIColor] = [
        UIColor(red: 0.85, green: 0.8, blue: 0.71, alpha: 1),
        UIColor(red: 0.85, green: 0.71, blue: 0.66, alpha: 1),
        UIColor(red: 0.72, green: 0.71, blue: 0.68, alpha: 1),
        UIColor(red: 0.66, green: 0.76, blue: 0.71, alpha: 1),
        UIColor(red: 0.89, green: 0.84, blue: 0.75, alpha: 1)
    ]
    static let sheets: [UIColor] = [
        UIColor(red: 0.31, green: 0.53, blue: 0.66, alpha: 1),
        UIColor(red: 0.65, green: 0.36, blue: 0.23, alpha: 1),
        UIColor(red: 0.36, green: 0.58, blue: 0.55, alpha: 1)
    ]

    static func render(_ size: CGSize, draw: (CGContext) -> Void) -> SKTexture {
        SKTexture(image: UIGraphicsImageRenderer(size: size).image { draw($0.cgContext) })
    }

    static let awning = render(CGSize(width: 56, height: 16)) { context in
        for stripe in 0..<7 {
            context.setFillColor((stripe % 2 == 0 ? kiteRed : UIColor(white: 0.97, alpha: 1)).cgColor)
            context.fill(CGRect(x: stripe * 8, y: 0, width: 8, height: 12))
        }
        context.setFillColor(UIColor(white: 0, alpha: 0.25).cgColor)
        context.fill(CGRect(x: 0, y: 12, width: 56, height: 4))
    }

    static let grille = render(CGSize(width: 28, height: 32)) { context in
        context.setFillColor(UIColor(red: 0.27, green: 0.33, blue: 0.4, alpha: 0.55).cgColor)
        context.fill(CGRect(x: 0, y: 3, width: 28, height: 29))
        context.setFillColor(UIColor(red: 0.2, green: 0.24, blue: 0.22, alpha: 1).cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 28, height: 3))
        for bar in stride(from: CGFloat(1), to: 28, by: 5) {
            context.fill(CGRect(x: bar, y: 0, width: 1.6, height: 32))
        }
        context.fill(CGRect(x: 0, y: 30, width: 28, height: 2))
    }

    static let ribbon = render(CGSize(width: 40, height: 60)) { context in
        context.setFillColor(UIColor(white: 0.25, alpha: 1).cgColor)
        context.fill(CGRect(x: 2, y: 0, width: 3, height: 60))
        context.setFillColor(kiteRed.cgColor)
        context.move(to: CGPoint(x: 5, y: 4))
        context.addCurve(to: CGPoint(x: 38, y: 14), control1: CGPoint(x: 18, y: 0), control2: CGPoint(x: 26, y: 18))
        context.addLine(to: CGPoint(x: 32, y: 22))
        context.addCurve(to: CGPoint(x: 5, y: 20), control1: CGPoint(x: 22, y: 26), control2: CGPoint(x: 14, y: 16))
        context.closePath()
        context.fillPath()
    }

    /// A dust cloud in the sprites' outline: three bumps, a shaded belly.
    static let puff = render(CGSize(width: 48, height: 36)) { context in
        let bumps = [CGRect(x: 3, y: 12, width: 20, height: 20), CGRect(x: 14, y: 3, width: 22, height: 22),
                     CGRect(x: 26, y: 12, width: 19, height: 19)]
        context.setFillColor(Chrome.ink.cgColor)
        bumps.forEach { context.fillEllipse(in: $0.insetBy(dx: -2, dy: -2)) }
        context.setFillColor(UIColor(white: 0.98, alpha: 1).cgColor)
        bumps.forEach { context.fillEllipse(in: $0) }
        context.setFillColor(UIColor(red: 0.82, green: 0.82, blue: 0.9, alpha: 1).cgColor)
        context.fill(CGRect(x: 6, y: 24, width: 36, height: 6))
    }

    static func numberFont(size: CGFloat) -> UIFont {
        let base = UIFont(name: "AvenirNextCondensed-HeavyItalic", size: size)
            ?? .systemFont(ofSize: size, weight: .heavy)
        let tabular = base.fontDescriptor.addingAttributes([.featureSettings: [[
            UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
            UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector
        ]]])
        return UIFont(descriptor: tabular, size: size)
    }

    static func pill(_ rect: CGRect, alpha: CGFloat = 0.72) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: min(rect.height / 2, 22))
        pill.fillColor = ink.withAlphaComponent(alpha)
        pill.strokeColor = UIColor(white: 1, alpha: 0.14)
        pill.lineWidth = 1
        return pill
    }

    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval, accent: Bool = false) -> SKNode {
        let label = SKLabelNode(fontNamed: "AvenirNext-Bold")
        label.text = text
        label.fontSize = 18
        label.fontColor = accent ? kiteYellow : .white
        label.verticalAlignmentMode = .center
        let width = label.frame.width + 36
        let banner = pill(CGRect(x: -width / 2, y: -22, width: width, height: 44), alpha: 0.82)
        banner.addChild(label)
        banner.position = CGPoint(x: position.x, y: position.y - 6)
        banner.zPosition = 210
        banner.alpha = 0
        banner.setScale(0.96)
        let enter = SKAction.group([.fadeIn(withDuration: 0.18), .scale(to: 1, duration: 0.18),
                                    .moveBy(x: 0, y: 6, duration: 0.18)])
        enter.timingMode = .easeOut
        let exit = SKAction.group([.fadeOut(withDuration: 0.25), .moveBy(x: 0, y: 4, duration: 0.25)])
        exit.timingMode = .easeOut
        banner.run(.sequence([enter, .wait(forDuration: duration), exit, .removeFromParent()]))
        return banner
    }
}
