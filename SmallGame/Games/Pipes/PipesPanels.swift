import SpriteKit
import UIKit

/// HUD pieces: pills, round buttons, banners, the panel over the roof.
extension PipesStyle {
    static func label(_ text: String, size: CGFloat, color: UIColor = paper, font: String = font) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: font)
        label.text = text
        label.fontSize = size
        label.fontColor = color
        label.verticalAlignmentMode = .center
        return label
    }

    static func pill(_ rect: CGRect, fill: UIColor = ink) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: rect.height / 2)
        pill.fillColor = fill
        pill.strokeColor = UIColor(white: 1, alpha: 0.12)
        pill.lineWidth = 1
        pill.zPosition = 10
        return pill
    }

    /// A round HUD button showing an SF Symbol, 56 points across.
    static func button(_ symbol: String) -> SKShapeNode {
        let disc = SKShapeNode(circleOfRadius: 28)
        disc.fillColor = ink
        disc.strokeColor = UIColor(white: 1, alpha: 0.22)
        disc.lineWidth = 1
        disc.zPosition = 10
        disc.addChild(self.symbol(symbol, size: 21))
        return disc
    }

    /// A text button; the main one brass with dark text.
    static func textButton(_ text: String, width: CGFloat, height: CGFloat = 48, primary: Bool) -> SKShapeNode {
        let rect = CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
        let button = pill(rect, fill: primary ? brass : UIColor(white: 1, alpha: 0.12))
        button.strokeColor = primary ? .clear : UIColor(white: 1, alpha: 0.3)
        button.addChild(label(text, size: 17, color: primary ? outline : paper))
        return button
    }

    static func press(_ node: SKNode) {
        node.run(.sequence([.scale(to: 0.96, duration: 0.06), .scale(to: 1, duration: 0.1)]))
    }

    /// A short line over the roof that fades on its own.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval, size: CGFloat = 19) -> SKNode {
        let text = label(text, size: size, color: brass)
        let width = text.frame.width + 44
        let banner = pill(CGRect(x: -width / 2, y: -24, width: width, height: 48))
        banner.strokeColor = brass.withAlphaComponent(0.45)
        banner.addChild(text)
        banner.position = position
        banner.zPosition = 40
        banner.alpha = 0
        banner.setScale(0.92)
        let appear = SKAction.group([.fadeIn(withDuration: 0.18), .scale(to: 1, duration: 0.18)])
        appear.timingMode = .easeOut
        banner.run(.sequence([appear, .wait(forDuration: duration), .fadeOut(withDuration: 0.25), .removeFromParent()]))
        return banner
    }

    /// A number floating up off a cell: points won or lost.
    static func float(_ text: String, at position: CGPoint, color: UIColor) -> SKNode {
        let node = label(text, size: 18, color: color, font: digits)
        node.position = position
        node.zPosition = 45
        let drift = PipesStyle.reduceMotion ? SKAction.wait(forDuration: 0.6) : .moveBy(x: 0, y: 34, duration: 0.6)
        node.run(.sequence([.group([drift, .sequence([.wait(forDuration: 0.3), .fadeOut(withDuration: 0.3)])]),
                            .removeFromParent()]))
        return node
    }
}

/// The two jobs offered on entering: the puzzle and the rush, each with its record.
final class PipesPicker: SKNode {
    private(set) var cards: [(mode: PipesRules.Mode, frame: CGRect, node: SKNode)] = []

    init(size: CGSize, cleared: Int, best: Int) {
        super.init()
        let title = PipesStyle.label(String(localized: "game.pipes.name"), size: 34)
        title.position = CGPoint(x: size.width / 2, y: size.height / 2 + 170)
        let ask = PipesStyle.label(String(localized: "pipes.pick"), size: 17,
                                   color: PipesStyle.paper.withAlphaComponent(0.85))
        ask.position = CGPoint(x: size.width / 2, y: title.position.y - 40)
        let plateWidth = max(title.frame.width, ask.frame.width) + 56
        let plate = SKShapeNode(rect: CGRect(x: (size.width - plateWidth) / 2, y: ask.position.y - 24,
                                             width: plateWidth, height: 92), cornerRadius: 22)
        plate.fillColor = PipesStyle.ink
        plate.strokeColor = UIColor(white: 1, alpha: 0.12)
        plate.lineWidth = 1
        addChild(plate)
        addChild(title)
        addChild(ask)
        let width = min(size.width - 40, 360)
        let height: CGFloat = 148
        let top = ask.position.y - 44
        let rows = [
            Job(mode: .puzzle, title: String(localized: "pipes.mode.puzzle"),
                note: String(localized: "pipes.mode.puzzle.note"),
                record: String(localized: "menu.cleared \(cleared)")),
            Job(mode: .rush, title: String(localized: "pipes.mode.rush"),
                note: String(localized: "pipes.mode.rush.note"), record: String(localized: "pipes.best \(best)"))
        ]
        for (index, row) in rows.enumerated() {
            let frame = CGRect(x: (size.width - width) / 2, y: top - height - CGFloat(index) * (height + 20),
                               width: width, height: height)
            let card = Self.card(row, frame: frame)
            addChild(card)
            cards.append((row.mode, frame, card))
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func mode(at point: CGPoint) -> PipesRules.Mode? {
        cards.first { $0.frame.contains(point) }?.mode
    }

    func node(for mode: PipesRules.Mode) -> SKNode? {
        cards.first { $0.mode == mode }?.node
    }

    private struct Job {
        let mode: PipesRules.Mode
        let title: String
        let note: String
        let record: String
    }

    private static func card(_ row: Job, frame: CGRect) -> SKNode {
        let node = SKNode()
        node.position = CGPoint(x: frame.midX, y: frame.midY)
        let local = CGRect(x: -frame.width / 2, y: -frame.height / 2, width: frame.width, height: frame.height)
        let shadow = SKShapeNode(rect: local.offsetBy(dx: 0, dy: -4), cornerRadius: 22)
        shadow.fillColor = UIColor(white: 0, alpha: 0.3)
        shadow.strokeColor = .clear
        node.addChild(shadow)
        let face = SKShapeNode(rect: local, cornerRadius: 22)
        face.fillColor = PipesStyle.ink
        face.strokeColor = PipesStyle.brass.withAlphaComponent(0.5)
        face.lineWidth = 1.5
        node.addChild(face)
        let icon = row.mode == .puzzle ? puzzleIcon() : rushIcon()
        icon.position = CGPoint(x: local.minX + 62, y: 0)
        node.addChild(icon)
        let textX = local.minX + 124
        let textWidth = local.maxX - 20 - textX
        let title = PipesStyle.label(row.title, size: 24)
        title.horizontalAlignmentMode = .left
        title.position = CGPoint(x: textX, y: 38)
        node.addChild(title)
        let note = PipesStyle.label(row.note, size: 15, color: PipesStyle.paper.withAlphaComponent(0.82))
        note.horizontalAlignmentMode = .left
        note.verticalAlignmentMode = .top
        note.numberOfLines = 2
        note.preferredMaxLayoutWidth = textWidth
        note.position = CGPoint(x: textX, y: 20)
        node.addChild(note)
        let record = PipesStyle.label(row.record, size: 16, color: PipesStyle.brass)
        record.horizontalAlignmentMode = .left
        record.position = CGPoint(x: textX, y: -46)
        node.addChild(record)
        return node
    }

    /// A tank's water round a U of pipes to a tap: the puzzle in small.
    private static func puzzleIcon() -> SKNode {
        let node = SKNode()
        let side: CGFloat = 40
        let cells: [(PipesRules.Pipe, CGPoint)] = [
            (PipesRules.Pipe(shape: .end, turn: 1, role: .tank(0)), CGPoint(x: -side / 2, y: side / 2)),
            (PipesRules.Pipe(shape: .elbow, turn: 2), CGPoint(x: side / 2, y: side / 2)),
            (PipesRules.Pipe(shape: .elbow, turn: 3), CGPoint(x: side / 2, y: -side / 2)),
            (PipesRules.Pipe(shape: .end, turn: 1, role: .faucet(0)), CGPoint(x: -side / 2, y: -side / 2))
        ]
        for (pipe, at) in cells {
            let cell = SKShapeNode(rectOf: CGSize(width: side - 3, height: side - 3), cornerRadius: 3)
            cell.fillColor = PipesStyle.tile
            cell.strokeColor = .clear
            cell.position = at
            node.addChild(cell)
            let piece = PipeNode(pipe: pipe, side: side)
            piece.position = at
            piece.setWater([1, 0], delay: 0, animated: false)
            node.addChild(piece)
        }
        return node
    }

    /// A tank and a stopwatch: the rush.
    private static func rushIcon() -> SKNode {
        let node = SKNode()
        let tank = PipesStyle.sprite("pipes_tank_a", side: 76)
        node.addChild(tank)
        let badge = SKShapeNode(circleOfRadius: 19)
        badge.fillColor = PipesStyle.brass
        badge.strokeColor = PipesStyle.outline
        badge.lineWidth = 2
        badge.position = CGPoint(x: 26, y: -24)
        badge.addChild(PipesStyle.symbol("stopwatch.fill", size: 18, color: PipesStyle.outline))
        node.addChild(badge)
        return node
    }
}

/// A card over the dimmed roof: a title, a few lines, and buttons by name.
final class PipesPanel: SKNode {
    private(set) var buttons: [(name: String, frame: CGRect, node: SKNode)] = []

    init(size: CGSize, title: String, lines: [(String, UIColor)], actions: [(name: String, title: String)]) {
        super.init()
        zPosition = 60
        let scrim = SKSpriteNode(color: UIColor(white: 0, alpha: 0.45), size: size)
        scrim.position = CGPoint(x: size.width / 2, y: size.height / 2)
        addChild(scrim)
        let width = min(size.width - 56, 320)
        let height = 120 + CGFloat(lines.count) * 30 + CGFloat(actions.count) * 60
        let card = SKShapeNode(rect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height),
                               cornerRadius: 24)
        card.fillColor = UIColor(red: 0.11, green: 0.15, blue: 0.2, alpha: 0.97)
        card.strokeColor = PipesStyle.brass.withAlphaComponent(0.5)
        card.lineWidth = 1.5
        card.position = CGPoint(x: size.width / 2, y: size.height / 2)
        addChild(card)
        var y = height / 2 - 44
        let heading = PipesStyle.label(title, size: 26)
        heading.position = CGPoint(x: 0, y: y)
        card.addChild(heading)
        y -= 46
        for (line, color) in lines {
            let label = PipesStyle.label(line, size: 17, color: color)
            label.position = CGPoint(x: 0, y: y)
            card.addChild(label)
            y -= 30
        }
        y -= 14
        for (index, action) in actions.enumerated() {
            let button = PipesStyle.textButton(action.title, width: width - 64, primary: index == 0)
            button.position = CGPoint(x: 0, y: y)
            card.addChild(button)
            let frame = CGRect(x: card.position.x - (width - 64) / 2, y: card.position.y + y - 24,
                               width: width - 64, height: 48)
            buttons.append((action.name, frame, button))
            y -= 60
        }
        if !PipesStyle.reduceMotion {
            card.setScale(0.9)
            card.alpha = 0
            let appear = SKAction.group([.scale(to: 1, duration: 0.2), .fadeIn(withDuration: 0.2)])
            appear.timingMode = .easeOut
            card.run(appear)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func action(at point: CGPoint) -> (name: String, node: SKNode)? {
        buttons.first { $0.frame.insetBy(dx: 0, dy: -6).contains(point) }.map { ($0.name, $0.node) }
    }
}
