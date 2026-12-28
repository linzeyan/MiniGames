import SpriteKit

/// The ring that fans out of a tapped plot: four towers to build on an
/// empty one; upgrade and sell, with the range drawn, on a built one.
final class PaddyRingNode: SKNode {
    enum Action: Equatable {
        case build(PaddyRules.Tower)
        case upgrade
        case sell
    }

    private enum T {
        static let token: CGFloat = 29
        static let reach: CGFloat = 68
        static let margin: CGFloat = 10
    }

    let slot: Int
    private var tokens: [(center: CGPoint, action: Action, enabled: Bool)] = []

    /// Build ring on an empty plot.
    init(slot: Int, at plot: CGPoint, coins: Int, bounds: CGRect) {
        self.slot = slot
        super.init()
        let kinds = PaddyRules.Tower.allCases
        let angles: [CGFloat] = [135, 45, 225, 315].map { $0 * .pi / 180 }
        let center = clamp(plot, reach: T.reach, in: bounds)
        addChild(Self.dot(at: plot))
        for (kind, angle) in zip(kinds, angles) {
            let at = CGPoint(x: center.x + cos(angle) * T.reach, y: center.y + sin(angle) * T.reach)
            let cost = PaddyRules.stats(kind, level: 1).cost
            let token = Self.token(texture: PaddyStyle.texture(kind, level: 1), tag: "\(cost)",
                                   name: PaddyStyle.name(kind), enabled: coins >= cost)
            add(token, at: at, from: plot, action: .build(kind), enabled: coins >= cost)
        }
    }

    /// Upgrade and sell ring on a built plot, its reach drawn around it.
    init(slot: Int, at plot: CGPoint, tower: PaddyRules.Placed, upgradeCost: Int?, coins: Int,
         cell: CGFloat, bounds: CGRect) {
        self.slot = slot
        super.init()
        let range = SKShapeNode(circleOfRadius: CGFloat(tower.stats.range) * cell)
        range.path = range.path?.copy(dashingWithPhase: 0, lengths: [8, 6])
        range.strokeColor = PaddyStyle.straw
        range.lineWidth = 2
        range.position = plot
        let fill = SKShapeNode(circleOfRadius: CGFloat(tower.stats.range) * cell)
        fill.fillColor = PaddyStyle.straw.withAlphaComponent(0.14)
        fill.strokeColor = .clear
        fill.position = plot
        for node in [fill, range] {
            node.setScale(0.85)
            node.alpha = 0
            node.zPosition = -15
            node.run(.group([.scale(to: 1, duration: 0.16), .fadeIn(withDuration: 0.12)]))
            addChild(node)
        }
        let center = clamp(plot, reach: T.reach, in: bounds)
        let title = PaddyStyle.name(tower.kind) + " Lv\(tower.level)"
        addChild(Self.caption(title, at: CGPoint(x: center.x, y: center.y + T.reach * 0.95)))
        let left = CGPoint(x: center.x - T.reach, y: center.y - 8)
        let right = CGPoint(x: center.x + T.reach, y: center.y - 8)
        if let upgradeCost {
            let next = PaddyStyle.texture(tower.kind, level: tower.level + 1)
            let token = Self.token(texture: next, tag: "\(upgradeCost)", name: PaddyStyle.localized("paddy.upgrade"),
                                   enabled: coins >= upgradeCost)
            add(token, at: left, from: plot, action: .upgrade, enabled: coins >= upgradeCost)
        } else {
            let token = Self.token(texture: PaddyStyle.texture(tower.kind, level: tower.level), tag: "MAX",
                                   name: PaddyStyle.localized("paddy.maxed"), enabled: false)
            add(token, at: left, from: plot, action: .upgrade, enabled: false)
        }
        let refund = PaddyRules.refund(spent: tower.spent)
        let sell = Self.token(texture: PaddyStyle.coin, tag: "+\(refund)", name: PaddyStyle.localized("paddy.sell"),
                              enabled: true, fill: PaddyStyle.barnRed)
        add(sell, at: right, from: plot, action: .sell, enabled: true)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Moves the ring's center so every token stays on screen.
    private func clamp(_ point: CGPoint, reach: CGFloat, in bounds: CGRect) -> CGPoint {
        let room = reach + T.token + T.margin
        return CGPoint(x: min(max(point.x, bounds.minX + room), bounds.maxX - room),
                       y: min(max(point.y, bounds.minY + room), bounds.maxY - room))
    }

    /// Tokens fly out of the plot together: the ring opens often, so no stagger.
    private func add(_ token: SKNode, at target: CGPoint, from plot: CGPoint, action: Action, enabled: Bool) {
        let alpha: CGFloat = enabled ? 1 : 0.7
        if UIAccessibility.isReduceMotionEnabled {
            token.position = target
            token.alpha = 0
            token.run(.fadeAlpha(to: alpha, duration: 0.12))
        } else {
            token.position = plot
            token.setScale(0.4)
            token.alpha = 0
            let out = SKAction.group([.move(to: target, duration: 0.14), .scale(to: 1, duration: 0.14),
                                      .fadeAlpha(to: alpha, duration: 0.1)])
            out.timingMode = .easeOut
            token.run(out)
        }
        addChild(token)
        tokens.append((target, action, enabled))
    }

    /// The token under a touch: `nil` means the touch missed the ring.
    func token(at point: CGPoint) -> (action: Action, enabled: Bool)? {
        tokens.first { hypot($0.center.x - point.x, $0.center.y - point.y) <= T.token + 8 }
            .map { ($0.action, $0.enabled) }
    }

    private static func dot(at point: CGPoint) -> SKShapeNode {
        let ring = SKShapeNode(circleOfRadius: 24)
        ring.strokeColor = PaddyStyle.straw
        ring.lineWidth = 2.5
        ring.position = point
        return ring
    }

    private static func token(texture: SKTexture, tag: String, name: String, enabled: Bool,
                              fill: UIColor = PaddyStyle.cream) -> SKNode {
        let node = SKNode()
        node.zPosition = 50
        let disc = Chrome.plateNode(size: CGSize(width: T.token * 2, height: T.token * 2), fill: fill,
                                    radius: T.token)
        node.addChild(disc)
        let icon = SKSpriteNode(texture: texture, size: CGSize(width: T.token * 1.45, height: T.token * 1.45))
        icon.position = CGPoint(x: 0, y: 3)
        icon.zPosition = 1
        node.addChild(icon)
        let price = PaddyStyle.number(tag, size: 14, color: enabled ? .white : PaddyStyle.alarm)
        let width = max(38, price.frame.width + 16)
        let chip = Chrome.plateNode(size: CGSize(width: width, height: 22),
                                    fill: enabled ? PaddyStyle.straw : PaddyStyle.plate)
        chip.position = CGPoint(x: 0, y: -T.token + 2)
        chip.zPosition = 2
        price.zPosition = 1
        chip.addChild(price)
        node.addChild(chip)
        node.addChild(caption(name, at: CGPoint(x: 0, y: T.token + 13)))
        return node
    }

    private static func caption(_ text: String, at point: CGPoint) -> SKNode {
        let label = PaddyStyle.text(text, size: 13)
        let plate = Chrome.plateNode(size: CGSize(width: label.frame.width + 18, height: 24), fill: PaddyStyle.plate)
        label.zPosition = 1
        plate.addChild(label)
        plate.position = point
        plate.zPosition = 51
        return plate
    }
}

/// The three fields to defend, the locked ones saying what opens them.
final class PaddyMapPicker: SKNode {
    private var cards: [(frame: CGRect, map: String, open: Bool)] = []

    init(size: CGSize, save: PaddySave) {
        super.init()
        zPosition = 80
        let scrim = SKSpriteNode(color: UIColor(white: 0, alpha: 0.55), size: size)
        scrim.anchorPoint = .zero
        addChild(scrim)
        let cardHeight: CGFloat = 96
        let gap: CGFloat = 14
        let width = min(size.width - 40, 360)
        let total = cardHeight * 3 + gap * 2
        var top = size.height / 2 + total / 2 - 10
        let title = PaddyStyle.text(PaddyStyle.localized("paddy.pick_map"), size: 26)
        title.position = CGPoint(x: size.width / 2, y: top + 36)
        addChild(title)
        for (index, map) in PaddyRules.maps.enumerated() {
            let frame = CGRect(x: (size.width - width) / 2, y: top - cardHeight, width: width, height: cardHeight)
            let open = save.isUnlocked(map.id)
            addChild(card(map.id, previous: index > 0 ? PaddyRules.maps[index - 1].id : nil, frame: frame,
                          open: open, best: save.bestWave[map.id] ?? 0))
            cards.append((frame, map.id, open))
            top -= cardHeight + gap
        }
        alpha = 0
        run(.fadeIn(withDuration: 0.2))
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func card(at point: CGPoint) -> (map: String, open: Bool)? {
        cards.first { $0.frame.contains(point) }.map { ($0.map, $0.open) }
    }

    private func card(_ map: String, previous: String?, frame: CGRect, open: Bool, best: Int) -> SKNode {
        let card = SKNode()
        let shade = UIColor(red: 0.15, green: 0.2, blue: 0.11, alpha: 1)
        let plate = Chrome.plateNode(size: frame.size, fill: open ? PaddyStyle.plate : shade, radius: 18)
        plate.position = CGPoint(x: frame.midX, y: frame.midY)
        card.addChild(plate)
        let thumbSide = frame.height - 16
        let full = SKTexture(imageNamed: PaddyStyle.backdrop(map))
        let aspect = full.size().width / max(1, full.size().height)
        let square = SKTexture(rect: CGRect(x: 0, y: 0.5 - aspect / 2, width: 1, height: aspect), in: full)
        let thumb = SKSpriteNode(texture: square, size: CGSize(width: thumbSide, height: thumbSide))
        let crop = SKCropNode()
        let mask = SKShapeNode(rectOf: thumb.size, cornerRadius: 12)
        mask.fillColor = .white
        crop.maskNode = mask
        crop.addChild(thumb)
        crop.position = CGPoint(x: frame.minX + 8 + thumbSide / 2, y: frame.midY)
        crop.zPosition = 1
        card.addChild(crop)
        let rim = SKShapeNode(rectOf: thumb.size, cornerRadius: 12)
        rim.strokeColor = Chrome.ink
        rim.lineWidth = 2
        rim.position = crop.position
        rim.zPosition = 2
        card.addChild(rim)
        let textX = frame.minX + thumbSide + 24
        let room = frame.maxX - textX - (open ? 14 : 48)
        let name = PaddyStyle.text(PaddyStyle.name(map: map), size: 21,
                                   color: open ? .white : UIColor(white: 0.82, alpha: 1))
        let noteText: String
        if open {
            noteText = best > 0 ? String(localized: "paddy.best_wave \(best)") : PaddyStyle.localized("paddy.new_map")
        } else {
            let before = previous.map(PaddyStyle.name(map:)) ?? ""
            noteText = String(localized: "paddy.unlock_at \(before) \(PaddyRules.unlockWave)")
            let lock = PaddyStyle.lock(height: 26)
            lock.position = CGPoint(x: frame.maxX - 26, y: frame.midY)
            lock.zPosition = 2
            card.addChild(lock)
            thumb.alpha = 0.5
        }
        let note = PaddyStyle.text(noteText, size: 15, color: open ? PaddyStyle.straw : .white)
        for (label, y) in [(name, frame.midY + 14), (note, frame.midY - 14)] {
            label.setScale(min(1, room / max(1, label.frame.width)))
            label.position = CGPoint(x: textX + label.frame.width / 2, y: y)
            label.zPosition = 2
            card.addChild(label)
        }
        return card
    }
}
