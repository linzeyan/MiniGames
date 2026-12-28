import SpriteKit
import UIKit

extension IslandStyle {
    /// What the table calls each seat: "you" alone, or "Player 1/2" when two
    /// share the phone; a computer goes by its character, numbered when two
    /// play the same one.
    static func names(for game: IslandRules.Game) -> [String] {
        let people = game.players.filter(\.isHuman).count
        var seen: [IslandContent.Character: Int] = [:]
        let repeated = Dictionary(grouping: game.players.filter { !$0.isHuman }, by: \.character)
            .filter { $0.value.count > 1 }
        return game.players.enumerated().map { seat, player in
            if player.isHuman {
                return people == 1 ? String(localized: "island.you") : String(localized: "island.player \(seat + 1)")
            }
            seen[player.character, default: 0] += 1
            let name = name(of: player.character)
            return repeated[player.character] == nil ? name : "\(name) \(seen[player.character] ?? 1)"
        }
    }
}

/// Three dice drawn in code, tumbling before they settle.
final class IslandDice: SKNode {
    private var faces: [SKSpriteNode] = []
    private let side: CGFloat
    private static var textures: [CGFloat: [SKTexture]] = [:]

    init(side: CGFloat) {
        self.side = side
        super.init()
        for index in 0..<IslandRules.diceCount {
            let die = SKSpriteNode(texture: Self.texture(1, side: side))
            die.size = CGSize(width: side, height: side)
            die.position = CGPoint(x: (CGFloat(index) - 1) * (side + 10), y: 0)
            addChild(die)
            faces.append(die)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ values: [Int]) {
        for (die, value) in zip(faces, values) {
            die.removeAllActions()
            die.zRotation = 0
            die.texture = Self.texture(value, side: side)
        }
    }

    /// A short flurry of random faces, then the real ones.
    func roll(to values: [Int], duration: TimeInterval) -> SKAction {
        let flips = max(2, Int(duration / 0.06))
        var steps: [SKAction] = []
        for _ in 0..<flips {
            steps.append(.run { [weak self] in
                guard let self else { return }
                for die in faces {
                    die.texture = Self.texture(Int.random(in: 1...6), side: side)
                    die.zRotation = CGFloat.random(in: -0.35...0.35)
                }
            })
            steps.append(.wait(forDuration: duration / Double(flips)))
        }
        steps.append(.run { [weak self] in self?.show(values) })
        return .sequence(steps)
    }

    /// Pip centers as fractions of the face.
    private static func pips(_ face: Int) -> [(CGFloat, CGFloat)] {
        switch face {
        case 1: [(0.5, 0.5)]
        case 2: [(0.28, 0.28), (0.72, 0.72)]
        case 3: [(0.26, 0.26), (0.5, 0.5), (0.74, 0.74)]
        case 4: [(0.28, 0.28), (0.72, 0.28), (0.28, 0.72), (0.72, 0.72)]
        case 5: [(0.26, 0.26), (0.74, 0.26), (0.5, 0.5), (0.26, 0.74), (0.74, 0.74)]
        default: [(0.28, 0.24), (0.72, 0.24), (0.28, 0.5), (0.72, 0.5), (0.28, 0.76), (0.72, 0.76)]
        }
    }

    private static func texture(_ value: Int, side: CGFloat) -> SKTexture {
        if let cached = textures[side] { return cached[value - 1] }
        let set = (1...6).map { face in
            SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
                let bounds = CGRect(x: 1.5, y: 1.5, width: side - 3, height: side - 6)
                Chrome.ink.setFill()
                UIBezierPath(roundedRect: bounds.offsetBy(dx: 0, dy: 3), cornerRadius: side * 0.2).fill()
                UIColor.white.setFill()
                let body = UIBezierPath(roundedRect: bounds, cornerRadius: side * 0.2)
                body.fill()
                UIColor(white: 0.86, alpha: 1).setFill()
                UIBezierPath(roundedRect: CGRect(x: bounds.minX, y: bounds.maxY - side * 0.18, width: bounds.width,
                                                 height: side * 0.18), cornerRadius: side * 0.12).fill()
                Chrome.ink.setStroke()
                body.lineWidth = 2
                body.stroke()
                let pip = side * 0.1
                // One and four in red, as on the dice sold in Taiwan.
                (face == 1 || face == 4 ? IslandStyle.accent : IslandStyle.ink).setFill()
                let scale = face == 1 ? 1.5 : 1
                for (x, y) in pips(face) {
                    context.cgContext.fillEllipse(in: CGRect(x: x * side - pip * scale, y: y * side - pip * scale,
                                                             width: 2 * pip * scale, height: 2 * pip * scale))
                }
            })
        }
        textures[side] = set
        return set[value - 1]
    }
}

/// The table's standings inside the ring: seat color, name, cash, assets
/// and laps, richest first; whoever is moving is lit.
final class IslandStandings: SKNode {
    private let width: CGFloat
    private let rowHeight: CGFloat

    init(width: CGFloat, rowHeight: CGFloat) {
        self.width = width
        self.rowHeight = rowHeight
        super.init()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Rows hang down from the node's origin, the header first.
    func show(_ game: IslandRules.Game, names: [String], lit: Int?) {
        removeAllChildren()
        let columns = (name: -width / 2 + 30, cash: width * 0.13, assets: width * 0.34, laps: width / 2 - 6)
        let header = [(String(localized: "island.cash"), columns.cash),
                      (String(localized: "island.assets"), columns.assets),
                      (String(localized: "island.laps"), columns.laps)]
        for (text, x) in header {
            let label = IslandStyle.label(text, size: 10, color: IslandStyle.ink.withAlphaComponent(0.55))
            label.horizontalAlignmentMode = .right
            label.position = CGPoint(x: x, y: -rowHeight * 0.35)
            addChild(label)
        }
        for (rank, seat) in game.standings.enumerated() {
            let player = game.players[seat]
            let y = -rowHeight * (CGFloat(rank) + 1.1)
            if seat == lit { addGlow(y: y) }
            let color = IslandStyle.seatColors[seat]
            let dot = SKShapeNode(circleOfRadius: rowHeight * 0.28)
            dot.fillColor = color
            dot.strokeColor = .white
            dot.lineWidth = 1.5
            dot.position = CGPoint(x: -width / 2 + 14, y: y)
            addChild(dot)
            let ink = player.isOut ? IslandStyle.ink.withAlphaComponent(0.35) : IslandStyle.ink
            let name = IslandStyle.label(names[seat], size: 13, color: ink)
            name.horizontalAlignmentMode = .left
            name.position = CGPoint(x: columns.name, y: y)
            IslandStyle.fit(name, width: columns.cash - 56 - columns.name)
            addChild(name)
            if player.isOut {
                let out = IslandStyle.label(String(localized: "island.bankrupt"), size: 12, color: IslandStyle.accent)
                out.horizontalAlignmentMode = .right
                out.position = CGPoint(x: columns.assets, y: y)
                addChild(out)
                continue
            }
            for (text, x, size) in [(IslandStyle.money(player.cash), columns.cash, CGFloat(12)),
                                    (IslandStyle.money(game.assets(of: seat)), columns.assets, CGFloat(13)),
                                    ("\(player.laps)", columns.laps, CGFloat(12))] {
                let label = IslandStyle.label(text, size: size, color: ink)
                label.horizontalAlignmentMode = .right
                label.position = CGPoint(x: x, y: y)
                addChild(label)
            }
        }
    }

    private func addGlow(y: CGFloat) {
        let glow = SKShapeNode(rect: CGRect(x: -width / 2, y: y - rowHeight / 2 + 1, width: width,
                                            height: rowHeight - 2), cornerRadius: (rowHeight - 2) / 2)
        glow.fillColor = IslandStyle.accent.withAlphaComponent(0.16)
        glow.strokeColor = IslandStyle.accent.withAlphaComponent(0.7)
        glow.lineWidth = 1.5
        addChild(glow)
    }
}

/// The bottom panel: a line about what's up, and one or two pill buttons.
final class IslandPrompt: SKNode {
    enum Choice {
        case yes
        case no
    }

    private var yesFrame = CGRect.null
    private var noFrame = CGRect.null

    /// `rect` is the panel; buttons sit along its bottom.
    init(rect: CGRect, title: String, detail: String?, yes: String, no: String?) {
        super.init()
        let panel = IslandStyle.card(rect, radius: 18)
        panel.zPosition = 18
        addChild(panel)
        let titleLabel = IslandStyle.label(title, size: 18)
        titleLabel.position = CGPoint(x: rect.midX, y: rect.maxY - (detail == nil ? 30 : 24))
        titleLabel.zPosition = 21
        IslandStyle.fit(titleLabel, width: rect.width - 28)
        addChild(titleLabel)
        if let detail {
            let detailLabel = IslandStyle.label(detail, size: 13, color: IslandStyle.ink.withAlphaComponent(0.7))
            detailLabel.position = CGPoint(x: rect.midX, y: rect.maxY - 48)
            detailLabel.zPosition = 21
            IslandStyle.fit(detailLabel, width: rect.width - 28)
            addChild(detailLabel)
        }
        let buttonY = rect.minY + 14
        if let no {
            let width = (rect.width - 3 * 14) / 2
            yesFrame = CGRect(x: rect.minX + 14, y: buttonY, width: width, height: 50)
            noFrame = CGRect(x: rect.midX + 7, y: buttonY, width: width, height: 50)
            addChild(IslandStyle.versus.button(no, in: noFrame, isPrimary: false))
        } else {
            yesFrame = CGRect(x: rect.midX - 110, y: buttonY, width: 220, height: 50)
        }
        addChild(IslandStyle.versus.button(yes, in: yesFrame, isPrimary: true))
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func choice(at point: CGPoint) -> Choice? {
        if yesFrame.insetBy(dx: -6, dy: -8).contains(point) { return .yes }
        if noFrame.insetBy(dx: -6, dy: -8).contains(point) { return .no }
        return nil
    }
}

/// The two buttons under a computer's turn: fast-forward (a toggle) and
/// skip to the next person.
final class IslandSpeedBar: SKNode {
    private let fastFrame: CGRect
    private let skipFrame: CGRect
    private var fastButton: SKShapeNode

    enum Choice {
        case fast
        case skip
    }

    init(centerX: CGFloat, y: CGFloat, isFast: Bool) {
        fastFrame = CGRect(x: centerX - 150, y: y - 25, width: 140, height: 50)
        skipFrame = CGRect(x: centerX + 10, y: y - 25, width: 140, height: 50)
        fastButton = IslandStyle.versus.button(String(localized: "island.fast"), in: fastFrame, isPrimary: isFast)
        super.init()
        addChild(fastButton)
        addChild(IslandStyle.versus.button(String(localized: "island.skip"), in: skipFrame, isPrimary: false))
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setFast(_ isFast: Bool) {
        fastButton.removeFromParent()
        fastButton = IslandStyle.versus.button(String(localized: "island.fast"), in: fastFrame, isPrimary: isFast)
        addChild(fastButton)
    }

    func choice(at point: CGPoint) -> Choice? {
        if fastFrame.insetBy(dx: -6, dy: -8).contains(point) { return .fast }
        if skipFrame.insetBy(dx: -6, dy: -8).contains(point) { return .skip }
        return nil
    }
}

/// Floating notes over the board: a chance card, a cash change over a
/// tile, the hand-over card between two people.
enum IslandNotes {
    /// The chance card face up over the middle of the board.
    static func card(_ card: IslandContent.Card, in middle: CGRect) -> SKNode {
        let width = middle.width - 36
        let rect = CGRect(x: middle.midX - width / 2, y: middle.midY - 62, width: width, height: 124)
        let node = IslandStyle.card(rect, radius: 16, fill: .white)
        node.lineWidth = 3
        node.strokeColor = IslandStyle.accent
        let header = IslandStyle.label(String(localized: "island.chance"), size: 15, color: IslandStyle.accent)
        header.position = CGPoint(x: rect.midX, y: rect.maxY - 22)
        node.addChild(header)
        let body = IslandStyle.label(IslandStyle.text(of: card), size: 16)
        body.numberOfLines = 3
        body.preferredMaxLayoutWidth = width - 28
        body.lineBreakMode = .byWordWrapping
        body.position = CGPoint(x: rect.midX, y: rect.midY - 12)
        node.addChild(body)
        node.zPosition = 40
        return node
    }

    /// "+$200" in green or "−$48" in red, rising off a tile.
    static func cash(_ amount: Int, at point: CGPoint, duration: TimeInterval) -> SKNode {
        let text = (amount >= 0 ? "+" : "−") + IslandStyle.money(abs(amount))
        let color = amount >= 0 ? UIColor(red: 0.1, green: 0.55, blue: 0.25, alpha: 1) : IslandStyle.accent
        return word(text, color: color, at: point, duration: duration)
    }

    static func word(_ text: String, color: UIColor, at point: CGPoint, duration: TimeInterval) -> SKNode {
        let label = IslandStyle.label(text, size: 15, color: color)
        let width = label.frame.width + 14
        let pill = IslandStyle.card(CGRect(x: -width / 2, y: -12, width: width, height: 24), radius: 12, fill: .white)
        pill.addChild(label)
        pill.position = point
        pill.zPosition = 45
        pill.run(.sequence([.group([.moveBy(x: 0, y: 26, duration: duration),
                                    .sequence([.wait(forDuration: duration * 0.7),
                                               .fadeOut(withDuration: duration * 0.3)])]),
                            .removeFromParent()]))
        return pill
    }
}

/// Between two people on one phone: a full-screen card saying whose turn
/// it is, so nobody rolls for the other.
final class IslandHandover: SKNode {
    private let buttonFrame: CGRect

    init(size: CGSize, name: String, color: UIColor) {
        buttonFrame = CGRect(x: size.width / 2 - 100, y: size.height / 2 - 78, width: 200, height: 52)
        super.init()
        let scrim = SKShapeNode(rect: CGRect(origin: .zero, size: size))
        scrim.fillColor = UIColor(white: 0, alpha: 0.45)
        scrim.strokeColor = .clear
        addChild(scrim)
        let rect = CGRect(x: size.width / 2 - 140, y: size.height / 2 - 100, width: 280, height: 200)
        let card = IslandStyle.card(rect, radius: 22)
        card.lineWidth = 4
        card.strokeColor = color
        addChild(card)
        let title = IslandStyle.label(String(localized: "island.handover \(name)"), size: 34, color: color.darkened)
        title.position = CGPoint(x: rect.midX, y: rect.maxY - 58)
        IslandStyle.fit(title, width: rect.width - 32)
        addChild(title)
        let note = IslandStyle.label(String(localized: "island.handover.note"), size: 14,
                                     color: IslandStyle.ink.withAlphaComponent(0.65))
        note.position = CGPoint(x: rect.midX, y: rect.maxY - 100)
        IslandStyle.fit(note, width: rect.width - 32)
        addChild(note)
        addChild(IslandStyle.versus.button(String(localized: "island.ready"), in: buttonFrame, isPrimary: true))
        zPosition = 60
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func isReady(_ point: CGPoint) -> Bool { buttonFrame.insetBy(dx: -8, dy: -8).contains(point) }
}

extension UIColor {
    /// The same hue a shade darker, for text in a seat color.
    var darkened: UIColor {
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 0
        getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return UIColor(hue: hue, saturation: saturation, brightness: brightness * 0.72, alpha: alpha)
    }
}
