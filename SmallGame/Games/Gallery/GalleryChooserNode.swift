import SpriteKit

/// The card that opens over the wall when a painting is tapped: the
/// painting large, its label, and the four piece counts — each showing this
/// painting's own count, or how far a board left half done has got.
final class GalleryChooserNode: SKNode {
    private enum T {
        static let cardMargin: CGFloat = 20
        static let pictureHeight: CGFloat = 210
        static let buttonHeight: CGFloat = 60
        static let gap: CGFloat = 12
    }

    let painting: Painting
    private var buttons: [(tier: Int, node: SKShapeNode, size: CGSize)] = []
    private let card: SKShapeNode
    private let close = SKNode()

    init(painting: Painting, save: GallerySave, sceneSize: CGSize) {
        self.painting = painting
        let width = min(sceneSize.width - 2 * T.cardMargin, 380)
        let buttonWidth = (width - 3 * T.gap - 12) / 2
        let height = T.pictureHeight + 40 + 64 + 30 + 2 * T.buttonHeight + T.gap + 36
        card = SKShapeNode(rect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height), cornerRadius: 18)
        super.init()
        let scrim = SKSpriteNode(color: UIColor(white: 0, alpha: 0.6), size: sceneSize)
        scrim.position = CGPoint(x: sceneSize.width / 2, y: sceneSize.height / 2)
        addChild(scrim)
        card.fillColor = GalleryStyle.wall
        card.strokeColor = GalleryStyle.gilt.withAlphaComponent(0.7)
        card.lineWidth = 1.5
        card.position = scrim.position
        addChild(card)
        var y = height / 2 - 30 - T.pictureHeight / 2
        addPicture(save: save, at: y, width: width)
        y -= T.pictureHeight / 2 + 34
        addLabel(at: y, width: width)
        y -= 62
        let prompt = GalleryStyle.label(String(localized: "gallery.choose"), size: 13,
                                        color: GalleryStyle.giltLight, font: GalleryStyle.body)
        prompt.position = CGPoint(x: 0, y: y)
        card.addChild(prompt)
        y -= 26 + T.buttonHeight / 2
        for (index, tier) in GalleryRules.tiers.enumerated() {
            let center = CGPoint(x: (index % 2 == 0 ? -1 : 1) * (buttonWidth + T.gap) / 2,
                                 y: y - CGFloat(index / 2) * (T.buttonHeight + T.gap))
            addButton(tier: tier, save: save, at: center, width: buttonWidth)
        }
        addClose(at: CGPoint(x: width / 2 - 26, y: height / 2 - 26))
        alpha = 0
        run(.fadeIn(withDuration: 0.15))
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func addPicture(save: GallerySave, at y: CGFloat, width: CGFloat) {
        let scale = min((width - 72) / CGFloat(painting.width), T.pictureHeight / CGFloat(painting.height))
        let size = CGSize(width: CGFloat(painting.width) * scale, height: CGFloat(painting.height) * scale)
        let frame = GalleryStyle.frame(around: size, width: 9, gilt: save.collected.contains(painting.id))
        frame.position = CGPoint(x: 0, y: y)
        card.addChild(frame)
        let picture = SKSpriteNode(texture: SKTexture(imageNamed: painting.thumbName), size: size)
        picture.position = frame.position
        card.addChild(picture)
    }

    private func addLabel(at y: CGFloat, width: CGFloat) {
        let title = GalleryStyle.label(painting.title.current, size: 20, color: GalleryStyle.cream,
                                       font: GalleryStyle.body)
        title.position = CGPoint(x: 0, y: y)
        GalleryStyle.fit(title, width: width - 32)
        card.addChild(title)
        let byline = GalleryStyle.label("\(painting.artist.current) · \(painting.year.current)", size: 14,
                                        color: GalleryStyle.cream.withAlphaComponent(0.78), font: GalleryStyle.caption)
        byline.position = CGPoint(x: 0, y: y - 24)
        GalleryStyle.fit(byline, width: width - 32)
        card.addChild(byline)
    }

    private func addButton(tier: Int, save: GallerySave, at center: CGPoint, width: CGFloat) {
        let count = GalleryRules.grid(pieces: tier, aspect: painting.aspect).count
        let board = save.board(painting: painting.id, tier: tier)
        let isResume = board.map { !$0.placed.isEmpty } ?? false
        let size = CGSize(width: width, height: T.buttonHeight)
        let button = SKShapeNode(rect: CGRect(x: -width / 2, y: -size.height / 2, width: width, height: size.height),
                                 cornerRadius: 14)
        button.fillColor = isResume ? GalleryStyle.rope : UIColor(white: 0, alpha: 0.32)
        button.strokeColor = GalleryStyle.gilt.withAlphaComponent(isResume ? 0.9 : 0.5)
        button.lineWidth = 1
        button.position = center
        let title = GalleryStyle.label(String(localized: "gallery.pieces \(count)"), size: 18,
                                       color: GalleryStyle.cream, font: GalleryStyle.body)
        title.position = CGPoint(x: 0, y: 9)
        button.addChild(title)
        let note = isResume
            ? String(localized: "gallery.resume \(board?.placed.count ?? 0) \(count)")
            : String(localized: String.LocalizationValue("gallery.tier." + String(tier)))
        let detail = GalleryStyle.label(note, size: 12, color: GalleryStyle.cream.withAlphaComponent(0.8),
                                        font: GalleryStyle.caption)
        detail.position = CGPoint(x: 0, y: -13)
        button.addChild(detail)
        card.addChild(button)
        buttons.append((tier, button, size))
    }

    private func addClose(at point: CGPoint) {
        close.position = point
        let disc = SKShapeNode(circleOfRadius: 16)
        disc.fillColor = UIColor(white: 0, alpha: 0.35)
        disc.strokeColor = .clear
        close.addChild(disc)
        close.addChild(GalleryStyle.symbol("xmark", size: 13, color: GalleryStyle.cream))
        card.addChild(close)
    }

    enum Answer {
        case tier(Int)
        case dismiss
    }

    /// What a tap at `point` (scene coordinates) means; nil inside the card
    /// but on nothing.
    func answer(at point: CGPoint) -> Answer? {
        let local = convert(point, to: card)
        for button in buttons {
            let rect = CGRect(x: button.node.position.x - button.size.width / 2,
                              y: button.node.position.y - button.size.height / 2,
                              width: button.size.width, height: button.size.height)
            if rect.contains(local) {
                button.node.run(.sequence([.scale(to: 0.96, duration: 0.06), .scale(to: 1, duration: 0.1)]))
                return .tier(button.tier)
            }
        }
        if hypot(local.x - close.position.x, local.y - close.position.y) < 26 { return .dismiss }
        return card.contains(convert(point, from: scene ?? self)) ? nil : .dismiss
    }
}
