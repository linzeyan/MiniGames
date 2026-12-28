import SpriteKit
import UIKit

/// The rush score as a water meter: a row of white number wheels, the last one red.
final class PipesMeter: SKNode {
    private var wheels: [SKLabelNode] = []
    private(set) var value = 0
    let width: CGFloat

    init(digits: Int) {
        let box = CGSize(width: 19, height: 28)
        let gap: CGFloat = 3
        width = CGFloat(digits) * box.width + CGFloat(digits - 1) * gap + 16
        super.init()
        let housing = PipesStyle.pill(CGRect(x: -width, y: -22, width: width, height: 44), fill: PipesStyle.brass)
        housing.zPosition = 0
        addChild(housing)
        for index in 0..<digits {
            let x = -width + 8 + CGFloat(index) * (box.width + gap)
            let wheel = SKShapeNode(rect: CGRect(x: x, y: -box.height / 2, width: box.width, height: box.height),
                                    cornerRadius: 4)
            wheel.fillColor = index == digits - 1 ? UIColor(red: 0.82, green: 0.22, blue: 0.18, alpha: 1)
                : PipesStyle.paper
            wheel.strokeColor = Chrome.ink
            wheel.lineWidth = 1.5
            wheel.zPosition = 1
            addChild(wheel)
            let ink = index == digits - 1 ? PipesStyle.paper : PipesStyle.outline
            let digit = PipesStyle.label("0", size: 22, color: ink, font: PipesStyle.digits)
            digit.position = CGPoint(x: x + box.width / 2, y: 0)
            digit.zPosition = 2
            addChild(digit)
            wheels.append(digit)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func set(_ value: Int) {
        guard value != self.value || wheels.first?.text == "0" else { return }
        self.value = value
        let text = String(min(value, Int(pow(10, Double(wheels.count))) - 1))
        let padded = String(repeating: "0", count: max(0, wheels.count - text.count)) + text
        for (wheel, char) in zip(wheels, padded) where wheel.text != String(char) {
            wheel.text = String(char)
            if !PipesStyle.reduceMotion {
                wheel.position.y = -6
                wheel.alpha = 0.3
                wheel.run(.group([.moveTo(y: 0, duration: 0.15), .fadeIn(withDuration: 0.15)]))
            }
        }
    }
}

/// The rush's next pieces: the first one big in a brass frame, then four
/// waiting. Each is a whole roof tile with its pipe, shrunk as one, so the
/// small ones read as the same piece as on the board.
final class PipesQueueNode: SKNode {
    private var slots: [SKNode] = []
    private var shown: [PipesRules.Pipe] = []
    private let big: CGFloat = 62
    private let small: CGFloat = 44

    init(width: CGFloat) {
        super.init()
        let back = PipesStyle.pill(CGRect(x: -width / 2, y: -44, width: width, height: 88))
        back.zPosition = 0
        addChild(back)
        let title = PipesStyle.outlined(String(localized: "pipes.next"), size: 13, color: PipesStyle.brass)
        title.position = CGPoint(x: -width / 2 + 24 + big / 2, y: big / 2 + 2)
        title.verticalAlignmentMode = .bottom
        title.zPosition = 3
        addChild(title)
        let frame = SKShapeNode(rectOf: CGSize(width: big + 8, height: big + 8), cornerRadius: 10)
        frame.strokeColor = PipesStyle.brass
        frame.lineWidth = 3
        frame.fillColor = Chrome.ink
        frame.position = CGPoint(x: -width / 2 + 24 + big / 2, y: -6)
        frame.zPosition = 1
        addChild(frame)
        for index in 0..<PipesRush.visible {
            let slot = SKNode()
            slot.zPosition = 2
            if index == 0 {
                slot.position = frame.position
            } else {
                let start = frame.position.x + big / 2 + 22 + small / 2
                slot.position = CGPoint(x: start + CGFloat(index - 1) * (small + 12), y: -6)
                let well = SKShapeNode(rectOf: CGSize(width: small + 4, height: small + 4), cornerRadius: 7)
                well.fillColor = Chrome.ink.withAlphaComponent(0.5)
                well.strokeColor = .clear
                well.position = slot.position
                well.zPosition = 1
                addChild(well)
            }
            addChild(slot)
            slots.append(slot)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Redraws the pieces; after a placement they slide one slot forward.
    func sync(_ queue: [PipesRules.Pipe], advanced: Bool) {
        guard queue != shown else { return }
        shown = queue
        for (index, slot) in slots.enumerated() {
            slot.removeAllChildren()
            guard index < queue.count else { continue }
            let side = index == 0 ? big : small
            let piece = SKNode()
            let tile = SKShapeNode(rectOf: CGSize(width: side, height: side), cornerRadius: 4)
            tile.fillColor = PipesStyle.tileLight
            tile.strokeColor = PipesStyle.grout
            tile.lineWidth = 1.5
            piece.addChild(tile)
            let pipe = PipeNode(pipe: queue[index], side: side)
            pipe.setScale(0.86)
            pipe.zPosition = 1
            piece.addChild(pipe)
            piece.alpha = index == 0 ? 1 : 0.85
            slot.addChild(piece)
            if advanced, !PipesStyle.reduceMotion, index < slots.count - 1 {
                let from = slots[index + 1].position
                piece.position = CGPoint(x: from.x - slot.position.x, y: 0)
                let slide = SKAction.move(to: .zero, duration: 0.14)
                slide.timingMode = .easeOut
                piece.run(slide)
            }
        }
    }
}

/// The rush's line under the HUD: the countdown, then how far the water has
/// run against the target; a button on its right opens the gate or hurries it.
final class PipesRushStatus: SKNode {
    private let text = ChromeLabel()
    private let track: SKShapeNode
    private let fill = SKShapeNode()
    private let tick = SKShapeNode()
    private let barWidth: CGFloat
    private(set) var valve: SKNode?
    private var valveTitle = ""
    let width: CGFloat

    init(width: CGFloat) {
        self.width = width
        barWidth = width - 150
        track = SKShapeNode(rect: CGRect(x: 0, y: -3, width: barWidth, height: 6), cornerRadius: 3)
        super.init()
        let back = PipesStyle.pill(CGRect(x: -width / 2, y: -28, width: width, height: 56))
        back.zPosition = 0
        addChild(back)
        text.horizontalAlignmentMode = .left
        text.verticalAlignmentMode = .center
        text.position = CGPoint(x: -width / 2 + 20, y: 8)
        text.zPosition = 1
        addChild(text)
        track.fillColor = Chrome.ink.withAlphaComponent(0.6)
        track.strokeColor = .clear
        track.position = CGPoint(x: -width / 2 + 20, y: -12)
        track.zPosition = 1
        addChild(track)
        fill.position = track.position
        fill.zPosition = 2
        fill.strokeColor = .clear
        addChild(fill)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var valveFrame: CGRect? {
        guard valve != nil else { return nil }
        return CGRect(x: position.x + width / 2 - 114, y: position.y - 26, width: 108, height: 52)
    }

    func show(_ run: PipesRush.Run) {
        let target = run.round.target
        switch run.phase {
        case .building:
            say(String(localized: "pipes.countdown \(Int(ceil(run.clock))) \(target)"),
                run.clock <= 3 ? PipesStyle.brass : PipesStyle.paper)
            setValve(String(localized: "pipes.open"))
        case .flowing:
            say(String(localized: "pipes.flowed \(run.filled) \(target)"),
                run.filled >= target ? PipesStyle.brass : PipesStyle.paper)
            setValve(run.isFast ? nil : String(localized: "pipes.hurry"))
        case .leaked:
            say(String(localized: "pipes.flowed \(run.filled) \(target)"), PipesStyle.paper)
            setValve(nil)
        }
        let share = min(1, CGFloat(run.filled) / CGFloat(max(1, target)))
        fill.path = CGPath(roundedRect: CGRect(x: 0, y: -3, width: max(6, barWidth * share), height: 6),
                           cornerWidth: 3, cornerHeight: 3, transform: nil)
        fill.fillColor = run.filled >= target ? PipesStyle.brass : PipesStyle.water(1)
        fill.isHidden = run.filled == 0
    }

    private var said = ""

    private func say(_ line: String, _ color: UIColor) {
        let key = line + color.description
        guard key != said else { return }
        said = key
        text.attributedText = Chrome.text(line, font: Chrome.numberFont(size: 16), color: color)
    }

    private func setValve(_ title: String?) {
        guard title ?? "" != valveTitle || valve == nil else { return }
        valveTitle = title ?? ""
        valve?.removeFromParent()
        valve = nil
        guard let title else { return }
        let button = PipesStyle.textButton(title, width: 104, height: 40, primary: true)
        button.position = CGPoint(x: width / 2 - 60, y: 0)
        button.zPosition = 3
        addChild(button)
        valve = button
    }
}
