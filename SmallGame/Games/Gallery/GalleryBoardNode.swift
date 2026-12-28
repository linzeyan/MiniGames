import SpriteKit

/// The easel's picture: a walnut frame around a linen backing, an optional
/// faint copy of the painting to work from, and the pieces already home,
/// shown as one seamless picture. Local coordinates put the picture's center
/// at the origin, y up.
final class GalleryBoardNode: SKNode {
    private enum T {
        static let frameWidth: CGFloat = 14
        static let settle: TimeInterval = 0.35
        static let sparkles = 16
    }

    let cut: GalleryRules.Cut
    let textures: [SKTexture]
    /// Points per picture pixel.
    let scaleFactor: CGFloat
    let pictureSize: CGSize
    /// A piece sprite's size: its cell plus room for the knobs.
    let pieceSize: CGSize
    private let cell: CGSize
    private let placedMask = SKNode()
    private let placedLayer = SKCropNode()
    private let ghost: SKSpriteNode
    private let walnut: SKNode

    init(pieces: GalleryCutter.Pieces, easel: GalleryCutter.Easel, cut: GalleryRules.Cut, width: CGFloat,
         placed: Set<Int>) {
        self.cut = cut
        textures = easel.textures
        scaleFactor = width / pieces.picture.width
        pictureSize = CGSize(width: width, height: pieces.picture.height * scaleFactor)
        cell = CGSize(width: pieces.cell.width * scaleFactor, height: pieces.cell.height * scaleFactor)
        pieceSize = CGSize(width: cell.width + 2 * pieces.pad * scaleFactor,
                           height: cell.height + 2 * pieces.pad * scaleFactor)
        ghost = SKSpriteNode(texture: easel.ghost, size: pictureSize)
        walnut = GalleryStyle.frame(around: pictureSize, width: T.frameWidth, gilt: false)
        super.init()
        walnut.zPosition = -3
        addChild(walnut)
        let backing = SKSpriteNode(color: GalleryStyle.linen, size: pictureSize)
        backing.zPosition = -2
        addChild(backing)
        ghost.alpha = 0.2
        ghost.zPosition = -1
        addChild(ghost)
        placedLayer.maskNode = placedMask
        placedLayer.addChild(SKSpriteNode(texture: easel.picture, size: pictureSize))
        addChild(placedLayer)
        for piece in placed {
            seat(piece, settling: false)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var cellWidth: CGFloat { cell.width }

    var showsGhost: Bool {
        get { !ghost.isHidden }
        set { ghost.isHidden = !newValue }
    }

    /// Where a piece's sprite sits once it's home.
    func home(of piece: Int) -> CGPoint {
        CGPoint(x: (CGFloat(cut.col(piece)) + 0.5) * cell.width - pictureSize.width / 2,
                y: pictureSize.height / 2 - (CGFloat(cut.row(piece)) + 0.5) * cell.height)
    }

    func sprite(for piece: Int) -> SKSpriteNode {
        SKSpriteNode(texture: textures[piece], size: pieceSize)
    }

    /// A piece home: its outline joins the mask, so the picture shows
    /// through without a seam. Settling, its cut edge fades into the rest.
    func seat(_ piece: Int, settling: Bool = true) {
        let mask = sprite(for: piece)
        mask.position = home(of: piece)
        placedMask.addChild(mask)
        guard settling, !UIAccessibility.isReduceMotionEnabled else { return }
        let edge = sprite(for: piece)
        edge.position = mask.position
        edge.zPosition = 1
        addChild(edge)
        edge.run(.sequence([.fadeOut(withDuration: T.settle), .removeFromParent()]))
    }

    /// The picture is whole: the walnut gives way to gilt, the lamp above it
    /// lights, and gold sparks run round the frame. With Reduce Motion the
    /// gilt and the lamp are simply there.
    func finish(reduceMotion: Bool) {
        ghost.isHidden = true
        let gilt = GalleryStyle.frame(around: pictureSize, width: T.frameWidth, gilt: true)
        gilt.zPosition = -3
        addChild(gilt)
        let light = GalleryStyle.pictureLight(width: pictureSize.width)
        light.position = CGPoint(x: 0, y: pictureSize.height / 2 + T.frameWidth + 14)
        light.zPosition = -4
        addChild(light)
        if reduceMotion {
            walnut.removeFromParent()
            return
        }
        gilt.alpha = 0
        light.alpha = 0
        gilt.run(.fadeIn(withDuration: 0.6))
        walnut.run(.sequence([.wait(forDuration: 0.6), .removeFromParent()]))
        light.run(.sequence([.wait(forDuration: 0.4), .fadeIn(withDuration: 0.35)]))
        let shine = SKSpriteNode(color: GalleryStyle.giltLight, size: pictureSize)
        shine.alpha = 0
        shine.blendMode = .add
        shine.zPosition = 5
        addChild(shine)
        shine.run(.sequence([.fadeAlpha(to: 0.3, duration: 0.25), .fadeOut(withDuration: 0.9), .removeFromParent()]))
        sparkle()
    }

    private func sparkle() {
        let half = CGSize(width: pictureSize.width / 2 + T.frameWidth / 2,
                          height: pictureSize.height / 2 + T.frameWidth / 2)
        let perimeter = 4 * (half.width + half.height)
        for index in 0..<T.sparkles {
            var along = CGFloat(index) / CGFloat(T.sparkles) * perimeter
            let point: CGPoint
            if along < 2 * half.width {
                point = CGPoint(x: -half.width + along, y: half.height)
            } else if (along - 2 * half.width) < 2 * half.height {
                along -= 2 * half.width
                point = CGPoint(x: half.width, y: half.height - along)
            } else if (along - 2 * half.width - 2 * half.height) < 2 * half.width {
                along -= 2 * half.width + 2 * half.height
                point = CGPoint(x: half.width - along, y: -half.height)
            } else {
                along -= 4 * half.width + 2 * half.height
                point = CGPoint(x: -half.width, y: -half.height + along)
            }
            let spark = SKSpriteNode(texture: GalleryStyle.spark, size: CGSize(width: 22, height: 22))
            spark.position = point
            spark.zPosition = 6
            spark.setScale(0.2)
            spark.alpha = 0
            addChild(spark)
            let delay = 0.3 + Double(index) * 0.04
            spark.run(.sequence([.wait(forDuration: delay),
                                 .group([.fadeIn(withDuration: 0.15), .scale(to: 1, duration: 0.2),
                                         .rotate(byAngle: .pi / 2, duration: 0.6)]),
                                 .group([.fadeOut(withDuration: 0.4), .scale(to: 0.3, duration: 0.4)]),
                                 .removeFromParent()]))
        }
    }
}

/// The strip of loose pieces under the easel, two rows deep, scrolled
/// sideways. Pieces keep the order they were dealt in.
final class GalleryTrayNode: SKNode {
    static let slot: CGFloat = 62
    static let height: CGFloat = 2 * slot + 16

    private let width: CGFloat
    private let textures: [SKTexture]
    private let spriteSize: CGSize
    private let content = SKNode()
    private var sprites: [Int: SKSpriteNode] = [:]
    private(set) var order: [Int] = []
    private(set) var scroll = GalleryScroll()
    private let empty: SKLabelNode

    /// Below this a painting's pieces go on pale linen instead of green velvet.
    static let darkPainting: CGFloat = 0.36

    init(width: CGFloat, textures: [SKTexture], pieceBox: CGSize, brightness: CGFloat) {
        self.width = width
        self.textures = textures
        let fit = (Self.slot - 6) / max(pieceBox.width, pieceBox.height)
        spriteSize = CGSize(width: pieceBox.width * fit, height: pieceBox.height * fit)
        let isPale = brightness < Self.darkPainting
        empty = GalleryStyle.label("", size: 14, color: isPale ? GalleryStyle.ink : GalleryStyle.cream,
                                   font: GalleryStyle.caption)
        super.init()
        let band = SKSpriteNode(color: isPale ? GalleryStyle.paleLinen : GalleryStyle.velvet,
                                size: CGSize(width: width, height: Self.height + 400))
        band.anchorPoint = CGPoint(x: 0, y: 1)
        band.position = CGPoint(x: 0, y: Self.height / 2)
        band.zPosition = -1
        addChild(band)
        for (color, height, y) in [(GalleryStyle.giltDark, CGFloat(8), CGFloat(0)), (GalleryStyle.gilt, 5, 1),
                                   (GalleryStyle.giltLight, 1.5, 2.5)] {
            let rail = SKSpriteNode(color: color, size: CGSize(width: width, height: height))
            rail.anchorPoint = CGPoint(x: 0, y: 0.5)
            rail.position = CGPoint(x: 0, y: Self.height / 2 + y)
            addChild(rail)
        }
        addChild(content)
        empty.position = CGPoint(x: width / 2, y: 0)
        addChild(empty)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Deals `pieces` into the tray; `note` shows when there are none.
    func show(_ pieces: [Int], note: String) {
        content.removeAllChildren()
        sprites = [:]
        order = pieces
        for piece in pieces {
            let sprite = SKSpriteNode(texture: textures[piece], size: spriteSize)
            let shadow = SKSpriteNode(texture: textures[piece], size: spriteSize)
            shadow.color = .black
            shadow.colorBlendFactor = 1
            shadow.alpha = 0.35
            shadow.position = CGPoint(x: 1.5, y: -2.5)
            shadow.zPosition = -0.5
            sprite.addChild(shadow)
            sprites[piece] = sprite
            content.addChild(sprite)
        }
        let columns = CGFloat((pieces.count + 1) / 2)
        scroll.range = 0...max(0, columns * Self.slot + 24 - width)
        scroll.offset = min(scroll.offset, scroll.range.upperBound)
        empty.text = pieces.isEmpty ? note : ""
        layOut(animated: false)
    }

    func slotCenter(at index: Int) -> CGPoint {
        CGPoint(x: 12 + Self.slot / 2 + CGFloat(index / 2) * Self.slot,
                y: index % 2 == 0 ? Self.slot / 2 + 2 : -Self.slot / 2 - 2)
    }

    /// Where `piece` sits, in the tray's own coordinates.
    func position(of piece: Int) -> CGPoint? {
        guard let index = order.firstIndex(of: piece) else { return nil }
        let slot = slotCenter(at: index)
        return CGPoint(x: slot.x - scroll.offset, y: slot.y)
    }

    func piece(at point: CGPoint) -> Int? {
        let x = point.x + scroll.offset - 12
        guard x >= 0, abs(point.y) <= Self.slot + 6 else { return nil }
        let index = Int(x / Self.slot) * 2 + (point.y >= 0 ? 0 : 1)
        return index < order.count ? order[index] : nil
    }

    func setLifted(_ piece: Int, _ lifted: Bool) {
        sprites[piece]?.alpha = lifted ? 0.15 : 1
    }

    /// Takes a piece out for good; the rest close up.
    func remove(_ piece: Int) {
        guard let index = order.firstIndex(of: piece) else { return }
        order.remove(at: index)
        sprites.removeValue(forKey: piece)?.removeFromParent()
        let columns = CGFloat((order.count + 1) / 2)
        scroll.range = 0...max(0, columns * Self.slot + 24 - width)
        layOut(animated: true)
    }

    private func layOut(animated: Bool) {
        content.position = CGPoint(x: -scroll.offset, y: 0)
        for (index, piece) in order.enumerated() {
            guard let sprite = sprites[piece] else { continue }
            let target = slotCenter(at: index)
            if animated {
                sprite.run(.move(to: target, duration: 0.18))
            } else {
                sprite.position = target
            }
        }
    }

    func drag(by delta: CGFloat, at time: TimeInterval) {
        scroll.drag(by: -delta, at: time)
        content.position = CGPoint(x: -scroll.offset, y: 0)
    }

    func release(at time: TimeInterval) {
        scroll.release(at: time)
    }

    func step(_ dt: TimeInterval) {
        if scroll.step(dt) { content.position = CGPoint(x: -scroll.offset, y: 0) }
    }
}
