import SpriteKit
import UIKit

final class RooftopHUD: SKNode {
    private let pill: SKShapeNode
    private let number = SKLabelNode()
    private let unit = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
    private let top: CGFloat
    private var shown = -1

    init(size: CGSize) {
        top = size.height - 112
        pill = RooftopStyle.pill(CGRect(x: 0, y: 0, width: 120, height: 52))
        super.init()
        zPosition = 200
        pill.position = CGPoint(x: 12, y: top)
        addChild(pill)
        number.horizontalAlignmentMode = .left
        number.verticalAlignmentMode = .baseline
        number.position = CGPoint(x: 28, y: top + 13)
        number.zPosition = 1
        addChild(number)
        unit.text = String(localized: "rooftop.unit")
        unit.fontSize = 14
        unit.fontColor = UIColor(white: 1, alpha: 0.82)
        unit.horizontalAlignmentMode = .left
        unit.verticalAlignmentMode = .baseline
        unit.zPosition = 1
        addChild(unit)
        show(meters: 0)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(meters: Int) {
        guard meters != shown else { return }
        shown = meters
        number.attributedText = NSAttributedString(string: "\(meters)", attributes: [
            .font: RooftopStyle.numberFont(size: 34),
            .foregroundColor: UIColor.white
        ])
        let right = number.position.x + number.frame.width
        unit.position = CGPoint(x: right + 5, y: number.position.y + 1)
        let width = right + 5 + unit.frame.width + 16 - 12
        if abs(pill.frame.width - width) > 0.5 {
            pill.path = CGPath(roundedRect: CGRect(x: 0, y: 0, width: width, height: 52),
                               cornerWidth: 22, cornerHeight: 22, transform: nil)
        }
    }
}

final class RooftopKite: SKNode {
    private let sprite = SKSpriteNode(texture: RooftopStyle.kite, size: CGSize(width: 64, height: 64))
    private let calm: Bool

    init(calm: Bool) {
        self.calm = calm
        super.init()
        let string = SKShapeNode(path: {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: -30))
            path.addCurve(to: CGPoint(x: -34, y: -96), control1: CGPoint(x: 10, y: -56),
                          control2: CGPoint(x: -28, y: -64))
            return path
        }())
        string.strokeColor = UIColor(white: 1, alpha: 0.8)
        string.lineWidth = 1.2
        addChild(string)
        addChild(sprite)
        zPosition = -4
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func sway(clock: Double) {
        let reach = calm ? 0.3 : 1.0
        sprite.position.y = CGFloat(sin(clock * 1.3) * 8 * reach)
        zRotation = CGFloat(sin(clock * 0.9) * 0.12 * reach)
    }

    func flyAway() {
        run(.group([.moveBy(x: 140, y: 260, duration: 2.4), .fadeOut(withDuration: 2.4)]))
    }
}

final class RooftopRunnerNode: SKSpriteNode {
    private static let perPoint = RooftopRules.figureHeight / 0.85 / RooftopStyle.runA.size().height
    private static let stride: [(SKTexture, CGFloat)] = [
        (RooftopStyle.runA, 0.02), (RooftopStyle.runPass, 0), (RooftopStyle.runB, 0.06)
    ]
    private static let frameLength = 0.6
    private let calm = UIAccessibility.isReduceMotionEnabled

    init() {
        super.init(texture: RooftopStyle.runA, color: .clear, size: Self.size(of: RooftopStyle.runA))
        anchorPoint = CGPoint(x: 0.5, y: 0)
        zPosition = 10
        addContactShadow(width: 0.8, below: -0.03, alpha: 0.3)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ runner: RooftopRules.Runner, clock: Double) {
        position = CGPoint(x: runner.x, y: runner.y)
        if runner.isClinging {
            texture = RooftopStyle.cling
            position.x -= 0.2
        } else if runner.isSliding, runner.isGrounded {
            texture = RooftopStyle.slide
            position.x -= 0.4
        } else if !runner.isGrounded {
            texture = runner.vy < -9 || runner.isFallen ? RooftopStyle.fall : RooftopStyle.jump
        } else {
            let (frame, lift) = Self.stride[Int(max(0, runner.x) / Self.frameLength) % Self.stride.count]
            texture = frame
            if !calm { position.y += lift }
        }
        if let texture { size = Self.size(of: texture) }
        childNode(withName: "contactShadow")?.isHidden = !runner.isGrounded
        zRotation = runner.isStumbling ? CGFloat(-0.25 * runner.stumbleLeft / RooftopRules.stumbleTime) : 0
        alpha = runner.isStumbling && Int(clock * 14) % 2 == 0 ? 0.55 : 1
    }

    private static func size(of texture: SKTexture) -> CGSize {
        CGSize(width: texture.size().width * perPoint, height: texture.size().height * perPoint)
    }
}
