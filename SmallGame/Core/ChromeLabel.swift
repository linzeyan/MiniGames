import SpriteKit
import UIKit

final class ChromeLabel: SKLabelNode {
    private var rims: [SKLabelNode] = []

    override var attributedText: NSAttributedString? {
        didSet { syncRims() }
    }

    override var horizontalAlignmentMode: SKLabelHorizontalAlignmentMode {
        didSet { syncRims() }
    }

    override var verticalAlignmentMode: SKLabelVerticalAlignmentMode {
        didSet { syncRims() }
    }

    override var numberOfLines: Int {
        didSet { syncRims() }
    }

    override var preferredMaxLayoutWidth: CGFloat {
        didSet { syncRims() }
    }

    override var lineBreakMode: NSLineBreakMode {
        didSet { syncRims() }
    }

    private func syncRims() {
        if rims.isEmpty {
            let reach = Chrome.outline * 0.6
            rims = (0..<8).map { index in
                let angle = CGFloat(index) * .pi / 4
                let rim = SKLabelNode()
                rim.position = CGPoint(x: cos(angle) * reach, y: sin(angle) * reach)
                rim.zPosition = -0.1
                addChild(rim)
                return rim
            }
        }
        let inked = attributedText.map { source -> NSAttributedString in
            let copy = NSMutableAttributedString(attributedString: source)
            copy.addAttribute(.foregroundColor, value: Chrome.ink, range: NSRange(location: 0, length: copy.length))
            return copy
        }
        for rim in rims {
            rim.attributedText = inked
            rim.horizontalAlignmentMode = horizontalAlignmentMode
            rim.verticalAlignmentMode = verticalAlignmentMode
            rim.numberOfLines = numberOfLines
            rim.preferredMaxLayoutWidth = preferredMaxLayoutWidth
            rim.lineBreakMode = lineBreakMode
        }
    }
}
