import SpriteKit
import UIKit

/// "● You vs (face) Grandpa ○" on two plates; whoever's turn it is gets
/// their plate in temple red, the other waits in dark wood.
final class GomokuHUD: SKNode {
    typealias Stone = GomokuRules.Stone

    private let plates = [SKSpriteNode(), SKSpriteNode()]
    private let names = [ChromeLabel(), ChromeLabel()]
    private let stones: [SKSpriteNode]
    private let face = SKSpriteNode()
    private let textures: [Stone: SKTexture]
    private let fills: (on: SKTexture, off: SKTexture)
    private let plateSize: CGSize
    private let centerY: CGFloat
    private let middle: CGFloat

    init(width: CGFloat, centerY: CGFloat) {
        let total = min(width - 28, 374)
        middle = width / 2
        self.centerY = centerY
        let plate = CGSize(width: (total - 36) / 2, height: 50)
        plateSize = plate
        fills = (Chrome.plate(size: plate, fill: GomokuStyle.accent), Chrome.plate(size: plate, fill: GomokuStyle.wait))
        textures = [.black: GomokuStyle.stoneTexture(.black, radius: 11),
                    .white: GomokuStyle.stoneTexture(.white, radius: 11)]
        stones = [SKSpriteNode(texture: textures[.black]), SKSpriteNode(texture: textures[.white])]
        super.init()
        let pad = Chrome.outline + Chrome.drop
        for side in 0..<2 {
            let x = side == 0 ? middle - 18 - plate.width / 2 : middle + 18 + plate.width / 2
            plates[side].size = CGSize(width: plate.width + 2 * pad, height: plate.height + 2 * pad)
            plates[side].position = CGPoint(x: x, y: centerY)
            plates[side].zPosition = 20
            addChild(plates[side])
            stones[side].size = GomokuStyle.stoneCanvas(radius: 11)
            stones[side].zPosition = 22
            addChild(stones[side])
            names[side].verticalAlignmentMode = .center
            names[side].zPosition = 22
            addChild(names[side])
        }
        face.size = CGSize(width: 46, height: 46)
        face.zPosition = 23
        addChild(face)
        let versus = Chrome.label("vs", font: Chrome.textFont(size: 15))
        versus.position = CGPoint(x: middle, y: centerY)
        versus.zPosition = 22
        addChild(versus)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The left plate is the player (black, for two players), the right the
    /// opponent, with their face when it's the computer; `turn` nil once the
    /// game is over.
    func show(left: (stone: Stone, name: String), right: (stone: Stone, name: String), face: String?,
              turn: Stone?) {
        self.face.isHidden = face == nil
        if let face { self.face.texture = SKTexture(imageNamed: face) }
        for (side, entry) in [left, right].enumerated() {
            let isTurn = turn == entry.stone
            plates[side].texture = isTurn ? fills.on : fills.off
            stones[side].texture = textures[entry.stone]
            let font = Chrome.textFont(size: 17)
            names[side].attributedText = Chrome.text(entry.name, font: font)
            let hasFace = side == 1 && face != nil
            let edge = side == 0 ? middle - 18 - plateSize.width : middle + 18 + plateSize.width
            let inward: CGFloat = side == 0 ? 1 : -1
            // The face rides on the outer end of the opponent's plate and
            // overhangs it a little, like a portrait pinned to a name card.
            let lead = hasFace ? 50 : 24
            stones[side].position = CGPoint(x: edge + inward * CGFloat(lead), y: centerY)
            if hasFace {
                self.face.position = CGPoint(x: edge + inward * 22, y: centerY + 3)
            }
            let room = plateSize.width - CGFloat(lead) - 24
            names[side].horizontalAlignmentMode = side == 0 ? .left : .right
            names[side].position = CGPoint(x: edge + inward * CGFloat(lead + 16), y: centerY)
            names[side].setScale(1)
            names[side].setScale(min(1, room / max(1, names[side].frame.width)))
            for node in [names[side], stones[side]] as [SKNode] {
                node.alpha = isTurn || turn == nil ? 1 : 0.6
            }
        }
    }
}
