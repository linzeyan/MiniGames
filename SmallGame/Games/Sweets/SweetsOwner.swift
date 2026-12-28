import SpriteKit

/// The shop's owner behind the tray, in the wall band between the HUD and
/// the board: the tray's top rim hides where her drawing ends at the waist.
/// She stays still (the specials on the board already breathe) and cheers
/// on a long chain or a combo; under Reduce Motion she only changes pose.
final class SweetsOwner: SKSpriteNode {
    static let maxHeight: CGFloat = 132
    private static let stand = "sweets_owner"
    private static let cheer = "sweets_owner_cheer"
    private let floorY: CGFloat

    /// Stands on `floor` (the tray's top edge) at the left, as tall as the
    /// band up to `ceiling` (the HUD's lower edge) allows.
    init?(floor: CGFloat, ceiling: CGFloat, left: CGFloat) {
        let height = min(Self.maxHeight, ceiling - floor)
        guard height >= 48 else { return nil }
        let texture = SKTexture(imageNamed: Self.stand)
        let size = texture.size()
        floorY = floor
        super.init(texture: texture, color: .clear,
                   size: CGSize(width: size.width * height / max(1, size.height), height: height))
        anchorPoint = CGPoint(x: 0.5, y: 0)
        position = CGPoint(x: left + self.size.width / 2, y: floor)
        zPosition = -1
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func cheer() {
        let calm = UIAccessibility.isReduceMotionEnabled
        let beam = SKAction.setTexture(SKTexture(imageNamed: Self.cheer))
        let back = SKAction.setTexture(SKTexture(imageNamed: Self.stand))
        let hop = SKAction.sequence([.moveBy(x: 0, y: 6, duration: 0.12), .moveBy(x: 0, y: -6, duration: 0.14)])
        hop.timingMode = .easeOut
        removeAction(forKey: "cheer")
        position.y = floorY
        run(calm ? .sequence([beam, .wait(forDuration: 1.2), back])
                 : .sequence([beam, hop, hop, .wait(forDuration: 0.6), back]), withKey: "cheer")
    }
}
