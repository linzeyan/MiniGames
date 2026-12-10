import SpriteKit

/// One painting on the easel: the board up top, zoomable, the tray along
/// the bottom, the border filter and the faint-copy switch between them.
/// It owns the drag; the scene owns the session and the save.
final class GalleryPuzzleNode: SKNode {
    private enum T {
        static let toolbarHeight: CGFloat = 60
        static let hudHeight: CGFloat = 56
        static let frameRoom: CGFloat = 16
        static let lift: CGFloat = 40
        static let dragStart: CGFloat = 8
        /// Points: 15% of a 36 pt piece is under a fingertip's precision.
        static let snapMinimum: CGFloat = 12
        static let maxZoom: CGFloat = 3
    }

    let board: GalleryBoardNode
    let tray: GalleryTrayNode
    private let crop = SKCropNode()
    private let area: CGRect
    private(set) var zoom: CGFloat = 1
    private let back: GalleryButton
    private let borders: GalleryButton
    private let ghostSwitch: GalleryButton
    private let counter = GalleryStyle.label("", size: 15, color: GalleryStyle.cream, font: GalleryStyle.body)
    private let counterPill = SKShapeNode()

    private enum Grab {
        case tray(piece: Int, start: CGPoint)
        case dragging(piece: Int, node: SKSpriteNode)
        case scrollTray(last: CGPoint)
        case pan(last: CGPoint)
    }

    private var grab: Grab?
    /// A piece went home; the scene records it.
    var onPlaced: ((Int) -> Void)?
    var onBack: (() -> Void)?
    var onFilterChanged: (() -> Void)?

    init(board: GalleryBoardNode, tray: GalleryTrayNode, size: CGSize, insets: UIEdgeInsets) {
        self.board = board
        self.tray = tray
        let trayY = max(insets.bottom, 10) + GalleryTrayNode.height / 2
        let toolbarY = trayY + GalleryTrayNode.height / 2 + T.toolbarHeight / 2
        let ceiling = size.height - max(insets.top, 20) - T.hudHeight
        let floor = toolbarY + T.toolbarHeight / 2
        area = CGRect(x: 0, y: floor, width: size.width, height: ceiling - floor)
        back = GalleryButton(symbol: "chevron.left", title: String(localized: "gallery.back"))
        borders = GalleryButton(symbol: "square.dashed", title: String(localized: "gallery.borders"))
        ghostSwitch = GalleryButton(symbol: "photo", title: String(localized: "gallery.ghost"))
        super.init()
        tray.position = CGPoint(x: 0, y: trayY)
        tray.zPosition = 10
        addChild(tray)
        let mask = SKSpriteNode(color: .white, size: area.size)
        mask.position = CGPoint(x: area.midX, y: area.midY)
        crop.maskNode = mask
        crop.addChild(board)
        addChild(crop)
        board.position = CGPoint(x: area.midX, y: area.midY)
        layOutControls(size: size, toolbarY: toolbarY, hudY: ceiling + T.hudHeight / 2)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The board's width for a picture `aspect` wide in this layout.
    static func boardWidth(aspect: CGFloat, size: CGSize, insets: UIEdgeInsets) -> CGFloat {
        let floor = max(insets.bottom, 10) + GalleryTrayNode.height + T.toolbarHeight
        let ceiling = size.height - max(insets.top, 20) - T.hudHeight
        let room = CGSize(width: size.width - 2 * T.frameRoom - 16, height: ceiling - floor - 2 * T.frameRoom)
        return min(room.width, room.height * aspect)
    }

    private func layOutControls(size: CGSize, toolbarY: CGFloat, hudY: CGFloat) {
        back.position = CGPoint(x: 16 + back.size.width / 2, y: hudY)
        borders.position = CGPoint(x: 16 + borders.size.width / 2, y: toolbarY)
        ghostSwitch.position = CGPoint(x: borders.position.x + borders.size.width / 2 + 10 + ghostSwitch.size.width / 2,
                                       y: toolbarY)
        ghostSwitch.isOn = board.showsGhost
        for button in [back, borders, ghostSwitch] {
            button.zPosition = 20
            addChild(button)
        }
        counterPill.zPosition = 20
        counterPill.position = CGPoint(x: size.width - 16, y: toolbarY)
        addChild(counterPill)
        counter.zPosition = 21
        addChild(counter)
    }

    var bordersOnly: Bool { borders.isOn }

    func setCount(placed: Int, of total: Int) {
        counter.attributedText = GalleryStyle.tabular("\(placed) / \(total)", size: 16, color: GalleryStyle.cream)
        let width = counter.frame.width + 28
        counterPill.path = CGPath(roundedRect: CGRect(x: -width, y: -18, width: width, height: 36),
                                  cornerWidth: 18, cornerHeight: 18, transform: nil)
        counterPill.fillColor = UIColor(white: 0, alpha: 0.45)
        counterPill.strokeColor = GalleryStyle.gilt.withAlphaComponent(0.4)
        counter.position = CGPoint(x: counterPill.position.x - width / 2, y: counterPill.position.y)
    }

    func setBordersOnly(_ isOn: Bool) {
        borders.isOn = isOn
    }

    // MARK: - Touch

    func touchBegan(_ point: CGPoint) {
        guard grab == nil else { return }
        if back.hit(point, in: self) {
            back.press()
            onBack?()
        } else if borders.hit(point, in: self) {
            borders.press()
            borders.isOn.toggle()
            onFilterChanged?()
        } else if ghostSwitch.hit(point, in: self) {
            ghostSwitch.press()
            ghostSwitch.isOn.toggle()
            board.showsGhost = ghostSwitch.isOn
        } else if abs(point.y - tray.position.y) <= GalleryTrayNode.height / 2 {
            let local = convert(point, to: tray)
            grab = tray.piece(at: local).map { .tray(piece: $0, start: point) } ?? .scrollTray(last: point)
        } else if area.contains(point) {
            grab = .pan(last: point)
        }
    }

    func touchMoved(_ point: CGPoint, at time: TimeInterval) {
        switch grab {
        case let .tray(piece, start):
            let dx = point.x - start.x, dy = point.y - start.y
            guard hypot(dx, dy) > T.dragStart else { return }
            if dy > abs(dx) * 0.7 {
                grab = .dragging(piece: piece, node: lift(piece, to: point))
            } else {
                grab = .scrollTray(last: start)
                touchMoved(point, at: time)
            }
        case let .dragging(_, node):
            node.position = CGPoint(x: point.x, y: point.y + T.lift)
        case let .scrollTray(last):
            tray.drag(by: point.x - last.x, at: time)
            grab = .scrollTray(last: point)
        case let .pan(last):
            pan(by: CGVector(dx: point.x - last.x, dy: point.y - last.y))
            grab = .pan(last: point)
        case nil:
            break
        }
    }

    func touchEnded(at time: TimeInterval) {
        defer { grab = nil }
        switch grab {
        case let .dragging(piece, node):
            drop(piece, node: node)
        case .scrollTray:
            tray.release(at: time)
        default:
            break
        }
    }

    func touchCancelled() {
        if case let .dragging(piece, node) = grab {
            sendBack(piece, node: node)
        }
        grab = nil
    }

    /// A piece picked out of the tray, at the size it'll be on the board.
    private func lift(_ piece: Int, to point: CGPoint) -> SKSpriteNode {
        let node = board.sprite(for: piece)
        node.size = CGSize(width: board.pieceSize.width * zoom, height: board.pieceSize.height * zoom)
        node.position = CGPoint(x: point.x, y: point.y + T.lift)
        node.zPosition = 40
        let shadow = SKSpriteNode(texture: node.texture, size: node.size)
        shadow.color = .black
        shadow.colorBlendFactor = 1
        shadow.alpha = 0.35
        shadow.position = CGPoint(x: 3, y: -5)
        shadow.zPosition = -1
        node.addChild(shadow)
        addChild(node)
        tray.setLifted(piece, true)
        AudioManager.shared.play("sfx_gallery_pick")
        Haptics.impact(.light)
        return node
    }

    private func drop(_ piece: Int, node: SKSpriteNode) {
        let home = convert(board.home(of: piece), from: board)
        let offset = CGVector(dx: node.position.x - home.x, dy: node.position.y - home.y)
        guard GalleryRules.snaps(offset, cellWidth: board.cellWidth * zoom, minimum: T.snapMinimum) else {
            sendBack(piece, node: node)
            return
        }
        node.children.forEach { $0.removeFromParent() }
        node.run(.sequence([.move(to: home, duration: 0.07), .run { [weak self] in
            node.removeFromParent()
            self?.seat(piece)
        }]))
    }

    private func sendBack(_ piece: Int, node: SKSpriteNode) {
        guard let slot = tray.position(of: piece) else {
            node.removeFromParent()
            return
        }
        let target = convert(slot, from: tray)
        node.run(.sequence([.group([.move(to: target, duration: 0.18), .scale(to: 0.3, duration: 0.18)]),
                            .removeFromParent()]))
        tray.run(.wait(forDuration: 0.18)) { [weak tray] in tray?.setLifted(piece, false) }
    }

    /// The piece clicks into place: the board shows it, the tray lets go of it.
    private func seat(_ piece: Int) {
        board.seat(piece)
        tray.remove(piece)
        AudioManager.shared.play("sfx_gallery_snap")
        Haptics.impact(.light)
        onPlaced?(piece)
    }

    /// The demo's hand: a piece flies from its tray slot straight home.
    func fly(_ piece: Int, duration: TimeInterval) {
        guard let slot = tray.position(of: piece) else { return }
        let node = board.sprite(for: piece)
        node.size = CGSize(width: board.pieceSize.width * zoom, height: board.pieceSize.height * zoom)
        node.position = convert(slot, from: tray)
        node.setScale(0.4)
        node.zPosition = 40
        addChild(node)
        tray.setLifted(piece, true)
        let home = convert(board.home(of: piece), from: board)
        node.run(.sequence([.group([.move(to: home, duration: duration), .scale(to: 1, duration: duration)]),
                            .run { [weak self] in
                                node.removeFromParent()
                                self?.seat(piece)
                            }]))
    }

    // MARK: - Zoom

    func pinch(scale: CGFloat, from start: CGFloat, around center: CGPoint) {
        let local = CGPoint(x: (center.x - board.position.x) / zoom, y: (center.y - board.position.y) / zoom)
        zoom = min(max(start * scale, 1), T.maxZoom)
        board.setScale(zoom)
        board.position = CGPoint(x: center.x - local.x * zoom, y: center.y - local.y * zoom)
        pan(by: .zero)
    }

    private func pan(by delta: CGVector) {
        let slackX = max(0, (board.pictureSize.width * zoom - area.width) / 2 + 24)
        let slackY = max(0, (board.pictureSize.height * zoom - area.height) / 2 + 24)
        board.position = CGPoint(x: min(max(board.position.x + delta.dx, area.midX - slackX), area.midX + slackX),
                                 y: min(max(board.position.y + delta.dy, area.midY - slackY), area.midY + slackY))
    }

    var isBusy: Bool { grab != nil }

    func step(_ dt: TimeInterval) {
        tray.step(dt)
    }
}
