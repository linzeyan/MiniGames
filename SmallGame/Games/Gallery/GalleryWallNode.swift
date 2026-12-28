import SpriteKit

/// A finger-driven scroll offset that coasts after a flick and stops at its ends.
struct GalleryScroll {
    var offset: CGFloat = 0
    var range: ClosedRange<CGFloat> = 0...0
    private(set) var velocity: CGFloat = 0
    private var lastMove: TimeInterval = 0

    mutating func drag(by delta: CGFloat, at time: TimeInterval) {
        offset = min(max(offset + delta, range.lowerBound - 40), range.upperBound + 40)
        let elapsed = max(time - lastMove, 1.0 / 120)
        velocity = lastMove == 0 ? 0 : 0.7 * velocity + 0.3 * delta / CGFloat(elapsed)
        lastMove = time
    }

    mutating func release(at time: TimeInterval) {
        if time - lastMove > 0.08 { velocity = 0 }
        lastMove = 0
    }

    mutating func stop() {
        velocity = 0
        lastMove = 0
    }

    /// Coasts one frame; true while it's still moving.
    mutating func step(_ dt: TimeInterval) -> Bool {
        guard lastMove == 0 else { return false }
        let before = offset
        offset += velocity * CGFloat(dt)
        velocity *= pow(0.05, CGFloat(dt))
        if abs(velocity) < 8 { velocity = 0 }
        if offset < range.lowerBound || offset > range.upperBound {
            let edge = min(max(offset, range.lowerBound), range.upperBound)
            offset += (edge - offset) * min(1, CGFloat(dt) * 14)
            velocity *= 0.5
            if abs(edge - offset) < 0.5 { offset = edge }
        }
        return offset != before
    }
}

/// The museum wall: every painting in two columns, hung in gilt with its
/// lamp lit once it's been pieced together, still in plain walnut and a
/// little faded until then. Scrolls up and down; a tap picks a painting.
/// Only the rows on screen and one either side are built.
final class GalleryWallNode: SKNode {
    private enum T {
        static let margin: CGFloat = 20
        static let pictureHeight: CGFloat = 150
        static let frameWidth: CGFloat = 8
        static let rowHeight: CGFloat = 236
        static let headerHeight: CGFloat = 70
    }

    private let size: CGSize
    private let content = SKNode()
    private(set) var scroll = GalleryScroll()
    private let save: GallerySave
    private var cells: [(id: String, rect: CGRect)] = []
    private var rows: [Int: SKNode] = [:]
    private let top: CGFloat

    init(size: CGSize, topInset: CGFloat, bottomInset: CGFloat, save: GallerySave) {
        self.size = size
        self.save = save
        top = size.height - max(topInset, 20) - T.headerHeight
        super.init()
        addChild(content)
        let height = CGFloat(rowCount) * T.rowHeight + 24
        scroll.range = 0...max(0, height - (top - max(bottomInset, 12)))
        cells = GalleryCatalog.paintings.enumerated().map { index, painting in
            let center = center(at: index)
            return (painting.id, CGRect(x: center.x - columnWidth / 2, y: center.y - T.pictureHeight / 2 - 60,
                                        width: columnWidth, height: T.pictureHeight + 80))
        }
        addHeader(topInset: topInset, collected: save.collected.count)
        place()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func addHeader(topInset: CGFloat, collected: Int) {
        let band = SKSpriteNode(color: GalleryStyle.wallDeep.withAlphaComponent(0.94),
                                size: CGSize(width: size.width, height: size.height - top))
        band.anchorPoint = CGPoint(x: 0, y: 0)
        band.position = CGPoint(x: 0, y: top)
        band.zPosition = 20
        addChild(band)
        let rail = SKSpriteNode(color: GalleryStyle.gilt.withAlphaComponent(0.7),
                                size: CGSize(width: size.width, height: 2))
        rail.anchorPoint = .zero
        rail.position = CGPoint(x: 0, y: top)
        rail.zPosition = 21
        addChild(rail)
        let title = GalleryStyle.label(String(localized: "gallery.title"), size: 26, color: GalleryStyle.giltLight,
                                       font: GalleryStyle.display)
        title.horizontalAlignmentMode = .left
        title.position = CGPoint(x: T.margin, y: top + 44)
        title.zPosition = 22
        addChild(title)
        let text = String(localized: "gallery.collected \(collected) \(GalleryCatalog.paintings.count)")
        let count = GalleryStyle.label(text, size: 14, color: GalleryStyle.cream.withAlphaComponent(0.85),
                                       font: GalleryStyle.caption)
        count.horizontalAlignmentMode = .left
        count.position = CGPoint(x: T.margin, y: top + 18)
        count.zPosition = 22
        addChild(count)
    }

    private var rowCount: Int { (GalleryCatalog.paintings.count + 1) / 2 }
    private var columnWidth: CGFloat { (size.width - 3 * T.margin) / 2 }

    private func center(at index: Int) -> CGPoint {
        CGPoint(x: T.margin + columnWidth / 2 + CGFloat(index % 2) * (columnWidth + T.margin),
                y: -CGFloat(index / 2) * T.rowHeight - 24 - T.frameWidth - 16 - T.pictureHeight / 2)
    }

    private func hangRows() {
        let first = Int((scroll.offset / T.rowHeight).rounded(.down)) - 1
        let last = Int(((scroll.offset + top) / T.rowHeight).rounded(.down)) + 1
        for (row, node) in rows where row < first || row > last {
            node.removeFromParent()
            rows[row] = nil
        }
        for row in max(first, 0)..<max(min(last + 1, rowCount), max(first, 0)) where rows[row] == nil {
            let node = SKNode()
            for index in row * 2..<min(row * 2 + 2, GalleryCatalog.paintings.count) {
                node.addChild(cell(for: GalleryCatalog.paintings[index], at: index))
            }
            content.addChild(node)
            rows[row] = node
        }
    }

    private func cell(for painting: Painting, at index: Int) -> SKNode {
        let maxWidth = columnWidth - 2 * T.frameWidth - 12
        let scale = min(maxWidth / CGFloat(painting.width), T.pictureHeight / CGFloat(painting.height))
        let picture = CGSize(width: CGFloat(painting.width) * scale, height: CGFloat(painting.height) * scale)
        let isHung = save.collected.contains(painting.id)
        let cell = SKNode()
        cell.position = center(at: index)
        if isHung {
            let light = GalleryStyle.pictureLight(width: picture.width)
            light.position = CGPoint(x: 0, y: picture.height / 2 + T.frameWidth + 10)
            cell.addChild(light)
        }
        cell.addChild(GalleryStyle.frame(around: picture, width: T.frameWidth, gilt: isHung))
        let thumb = SKSpriteNode(texture: SKTexture(imageNamed: painting.thumbName), size: picture)
        if !isHung {
            thumb.color = UIColor(white: 0.55, alpha: 1)
            thumb.colorBlendFactor = 0.45
        }
        cell.addChild(thumb)
        if let progress = progress(of: painting, in: save) {
            cell.addChild(badge(progress, at: CGPoint(x: picture.width / 2 - 4, y: picture.height / 2 - 4)))
        }
        let framed = picture.width + 2 * T.frameWidth
        let plaque = GalleryStyle.plaque(title: painting.title.current,
                                         subtitle: "\(painting.artist.current) · \(painting.year.current)",
                                         width: min(max(framed * 0.8, 124), columnWidth - 8))
        plaque.position = CGPoint(x: 0, y: -picture.height / 2 - T.frameWidth - 10 - 21)
        cell.addChild(plaque)
        return cell
    }

    /// The furthest board still on the easel, as "23/56".
    private func progress(of painting: Painting, in save: GallerySave) -> String? {
        let boards = GalleryRules.tiers.compactMap { save.board(painting: painting.id, tier: $0) }
            .filter { !$0.placed.isEmpty }
        guard let board = boards.max(by: { Double($0.placed.count) / Double($0.cols * $0.rows)
            < Double($1.placed.count) / Double($1.cols * $1.rows) }) else { return nil }
        return "\(board.placed.count)/\(board.cols * board.rows)"
    }

    private func badge(_ text: String, at corner: CGPoint) -> SKNode {
        let label = GalleryStyle.label(text, size: 12, color: GalleryStyle.cream, font: GalleryStyle.body)
        let width = label.frame.width + 16
        let tag = SKShapeNode(rect: CGRect(x: -width, y: -22, width: width, height: 22), cornerRadius: 11)
        tag.fillColor = GalleryStyle.rope
        tag.strokeColor = GalleryStyle.giltLight.withAlphaComponent(0.6)
        tag.lineWidth = 1
        tag.position = corner
        label.position = CGPoint(x: -width / 2, y: -11)
        tag.addChild(label)
        return tag
    }

    private func place() {
        content.position = CGPoint(x: 0, y: top + scroll.offset)
        hangRows()
    }

    func painting(at point: CGPoint) -> String? {
        guard point.y < top else { return nil }
        let local = convert(point, to: content)
        return cells.first { $0.rect.contains(local) }?.id
    }

    func drag(by delta: CGFloat, at time: TimeInterval) {
        scroll.drag(by: delta, at: time)
        place()
    }

    func release(at time: TimeInterval) {
        scroll.release(at: time)
    }

    func stop() {
        scroll.stop()
    }

    func step(_ dt: TimeInterval) {
        if scroll.step(dt) { place() }
    }

    /// Debug/demo: brings a painting's row into view.
    func reveal(_ id: String) {
        guard let cell = cells.first(where: { $0.id == id }) else { return }
        scroll.offset = min(max(-cell.rect.maxY - 20, scroll.range.lowerBound), scroll.range.upperBound)
        place()
    }
}
