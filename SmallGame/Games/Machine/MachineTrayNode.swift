import SpriteKit
import UIKit

final class MachineTrayNode: SKNode {
    typealias Rules = MachineRules
    typealias Style = MachineStyle

    static let slot = CGSize(width: 72, height: 72)
    static let gap: CGFloat = 8

    let rect: CGRect
    private let crop = SKCropNode()
    private let content = SKNode()
    private(set) var slots: [(kind: Rules.Kind, frame: CGRect)] = []
    private(set) var offset: CGFloat = 0
    private var contentWidth: CGFloat = 0

    init(rect: CGRect) {
        self.rect = rect
        super.init()
        zPosition = 8
        addChild(MachineArt.sprite("machine_tray", in: rect.insetBy(dx: -6, dy: -8), ends: 0.1))
        let mask = SKSpriteNode(color: .white, size: CGSize(width: rect.width - 8, height: rect.height))
        mask.position = CGPoint(x: rect.midX, y: rect.midY)
        crop.maskNode = mask
        crop.addChild(content)
        addChild(crop)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// One slot per kind left, with a count when there's more than one.
    func show(_ left: [Rules.Kind], selected: Rules.Kind?) {
        content.removeAllChildren()
        slots = []
        var kinds: [Rules.Kind] = []
        for kind in left where !kinds.contains(kind) { kinds.append(kind) }
        guard !kinds.isEmpty else {
            let label = Chrome.label(String(localized: "machine.trayEmpty"), font: Chrome.numberFont(size: 15))
            label.position = CGPoint(x: rect.midX, y: rect.midY)
            content.addChild(label)
            contentWidth = 0
            scroll(to: 0)
            return
        }
        let size = Self.slot
        contentWidth = CGFloat(kinds.count) * (size.width + Self.gap) - Self.gap + 16
        let start = contentWidth < rect.width ? rect.midX - contentWidth / 2 + 8 : rect.minX + 8
        for (order, kind) in kinds.enumerated() {
            let frame = CGRect(x: start + CGFloat(order) * (size.width + Self.gap), y: rect.midY - size.height / 2,
                               width: size.width, height: size.height)
            content.addChild(slotNode(kind, count: left.filter { $0 == kind }.count, frame: frame,
                                      selected: kind == selected))
            slots.append((kind, frame))
        }
        scroll(to: offset)
    }

    private func slotNode(_ kind: Rules.Kind, count: Int, frame: CGRect, selected: Bool) -> SKNode {
        let node = SKNode()
        node.addChild(Style.box(frame, radius: 12, fill: UIColor(white: 0, alpha: selected ? 0.3 : 0.18),
                                stroke: selected ? Style.yellow : Chrome.ink.withAlphaComponent(0.35),
                                width: selected ? 3.5 : 1.5))
        let icon = MachinePartNode(piece: Rules.Piece(kind: kind, cell: Rules.Cell(x: 0, y: 0)), fixed: false,
                                   cell: 28)
        let bounds = icon.calculateAccumulatedFrame()
        let scale = min((frame.width - 16) / bounds.width, 36 / bounds.height)
        icon.setScale(scale)
        icon.position = CGPoint(x: frame.midX - bounds.midX * scale, y: frame.midY + 9 - bounds.midY * scale)
        node.addChild(icon)
        let name = Chrome.label(Style.name(kind), font: Chrome.numberFont(size: 13))
        if name.frame.width > frame.width - 6 { name.setScale((frame.width - 6) / name.frame.width) }
        name.position = CGPoint(x: frame.midX, y: frame.minY + 12)
        name.zPosition = 2
        node.addChild(name)
        if count > 1 {
            let badge = Chrome.plateNode(size: CGSize(width: 22, height: 22), fill: Style.red, radius: 11)
            badge.position = CGPoint(x: frame.maxX - 8, y: frame.maxY - 8)
            badge.zPosition = 2
            let number = Chrome.label("\(count)", font: Chrome.numberFont(size: 13))
            number.zPosition = 1
            badge.addChild(number)
            node.addChild(badge)
        }
        return node
    }

    var maxOffset: CGFloat { max(0, contentWidth - rect.width) }

    func scroll(to value: CGFloat) {
        offset = min(maxOffset, max(0, value))
        content.position.x = -offset
        showMore()
    }

    /// A shaded right edge while more slots wait past it.
    private func showMore() {
        childNode(withName: "more")?.removeFromParent()
        guard offset < maxOffset - 1 else { return }
        let fade = SKSpriteNode(texture: Self.fadeTexture, size: CGSize(width: 36, height: rect.height - 10))
        fade.anchorPoint = CGPoint(x: 1, y: 0.5)
        fade.position = CGPoint(x: rect.maxX - 4, y: rect.midY)
        fade.zPosition = 3
        fade.name = "more"
        addChild(fade)
    }

    private static let fadeTexture: SKTexture = {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 36, height: 4)).image { context in
            let colors = [UIColor(white: 0, alpha: 0), UIColor(white: 0, alpha: 0.45)].map(\.cgColor)
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray,
                                            locations: [0, 1]) else { return }
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 36, y: 0), options: [])
        }
        return SKTexture(image: image)
    }()

    func kind(at point: CGPoint) -> Rules.Kind? {
        let local = CGPoint(x: point.x + offset, y: point.y)
        return slots.first { $0.frame.insetBy(dx: -Self.gap / 2, dy: -6).contains(local) }?.kind
    }

    func center(of kind: Rules.Kind) -> CGPoint? {
        guard let frame = slots.first(where: { $0.kind == kind })?.frame else { return nil }
        return CGPoint(x: frame.midX - offset, y: frame.midY)
    }

    /// Scrolls so `kind`'s slot is in view.
    func reveal(_ kind: Rules.Kind) {
        guard let frame = slots.first(where: { $0.kind == kind })?.frame else { return }
        if frame.minX - offset < rect.minX + 8 { scroll(to: frame.minX - rect.minX - 8) }
        if frame.maxX - offset > rect.maxX - 8 { scroll(to: frame.maxX - rect.maxX + 8) }
    }

    func pulse(_ kind: Rules.Kind) {
        guard let center = center(of: kind) else { return }
        let ring = Style.box(CGRect(x: -Self.slot.width / 2, y: -Self.slot.height / 2, width: Self.slot.width,
                                    height: Self.slot.height), radius: 12, fill: .clear, stroke: Style.yellow,
                             width: 3)
        ring.position = center
        ring.zPosition = 2
        addChild(ring)
        ring.run(.sequence([.repeat(.sequence([.fadeAlpha(to: 0.2, duration: 0.25), .fadeAlpha(to: 1, duration: 0.25)]),
                                    count: 3), .fadeOut(withDuration: 0.2), .removeFromParent()]))
    }
}
