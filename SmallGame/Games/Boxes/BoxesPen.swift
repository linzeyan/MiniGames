import SpriteKit
import UIKit

/// Pens and paper; the paper-label pieces are `versus`, in BoxesCards.
enum BoxesStyle {
    static let lineWidth: CGFloat = 5
    static let ink = UIColor(red: 0.2, green: 0.2, blue: 0.25, alpha: 1)
    static let paperColor = UIColor(red: 0.99, green: 0.97, blue: 0.91, alpha: 1)
    private static let red = UIColor(red: 0.86, green: 0.18, blue: 0.2, alpha: 1)
    private static let blue = UIColor(red: 0.13, green: 0.36, blue: 0.84, alpha: 1)

    static func pen(_ player: BoxesRules.Player) -> UIColor {
        player == .circle ? red : blue
    }

    /// The opponent's face, for the cards and the HUD; nil for two players.
    static func face(of opponent: BoxesRules.Opponent) -> SKTexture? {
        switch opponent {
        case .deskmate: SKTexture(imageNamed: "boxes_rival_deskmate")
        case .leader: SKTexture(imageNamed: "boxes_rival_leader")
        case .tutor: SKTexture(imageNamed: "boxes_rival_tutor")
        case .friend: nil
        }
    }

    /// One hand's wobble, fixed by `seed` so a line or mark redraws the same.
    struct Hand {
        let bow: CGFloat
        let phase: CGFloat
        let stretch: CGFloat
        let lean: CGFloat

        init(seed: Int) {
            var state = UInt64(bitPattern: Int64(seed)) &* 2_654_435_761 &+ 97
            func next() -> CGFloat {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return CGFloat(state >> 33) / CGFloat(UInt32.max >> 1) * 2 - 1
            }
            bow = next()
            phase = next() * .pi
            stretch = next()
            lean = next()
        }

        /// A tapered stroke `upTo` of the way from `start` to `end`, as a
        /// filled outline: full width where the pen lands, thinner where it
        /// lifts, bowing up to 1.6 pt off the straight line.
        func line(from start: CGPoint, to end: CGPoint, width: CGFloat, upTo progress: CGFloat) -> CGPath {
            let dx = end.x - start.x
            let dy = end.y - start.y
            let length = max(1, hypot(dx, dy))
            let normal = CGPoint(x: -dy / length, y: dx / length)
            let steps = 14
            var left: [CGPoint] = []
            var right: [CGPoint] = []
            for index in 0...steps {
                let t = CGFloat(index) / CGFloat(steps) * progress
                let offset = 1.6 * bow * sin(.pi * t) + 0.45 * sin(2 * .pi * t * 2 + phase)
                let taper = min(1, 0.55 + t * 6, 0.45 + (1 - t) * 5)
                let half = width / 2 * (1.08 - 0.3 * t) * taper
                let center = CGPoint(x: start.x + dx * t + normal.x * offset, y: start.y + dy * t + normal.y * offset)
                left.append(CGPoint(x: center.x + normal.x * half, y: center.y + normal.y * half))
                right.append(CGPoint(x: center.x - normal.x * half, y: center.y - normal.y * half))
            }
            let path = CGMutablePath()
            path.addLines(between: left + right.reversed())
            path.closeSubpath()
            return path
        }
    }

    /// The sheet the dots sit on: cream graph paper whose faint blue grid
    /// runs at half the dot spacing through every dot,
    /// faint paper fibers, the sprites' dark outline, two strips of tape
    /// holding it to the desk and a soft shadow under it. Drawn here, not
    /// painted into the backdrop, because the grid has to line up with the dots.
    static func paper(_ rect: CGRect, spacing: CGFloat, origin: CGPoint) -> SKNode {
        let pad: CGFloat = 18
        let canvas = rect.insetBy(dx: -pad, dy: -pad)
        let step = spacing / 2
        let image = UIGraphicsImageRenderer(size: canvas.size).image { context in
            let cg = context.cgContext
            let page = CGRect(x: pad, y: pad, width: rect.width, height: rect.height)
            let outline = UIBezierPath(roundedRect: page, cornerRadius: 6)
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: 6), blur: 12, color: UIColor(white: 0, alpha: 0.35).cgColor)
            paperColor.setFill()
            outline.fill()
            cg.restoreGState()
            cg.saveGState()
            outline.addClip()
            drawFibers(in: page, on: cg)
            cg.setStrokeColor(UIColor(red: 0.5, green: 0.68, blue: 0.9, alpha: 0.45).cgColor)
            cg.setLineWidth(1)
            // The margin is the same on every side, so the grid lines up
            // with the dots from either edge (UIKit counts y downward).
            var offset = (origin.x - rect.minX).truncatingRemainder(dividingBy: step)
            while offset < rect.width {
                cg.move(to: CGPoint(x: page.minX + offset, y: page.minY))
                cg.addLine(to: CGPoint(x: page.minX + offset, y: page.maxY))
                cg.move(to: CGPoint(x: page.minX, y: page.minY + offset))
                cg.addLine(to: CGPoint(x: page.maxX, y: page.minY + offset))
                offset += step
            }
            cg.strokePath()
            let shade = [UIColor(white: 0, alpha: 0).cgColor,
                         UIColor(red: 0.55, green: 0.42, blue: 0.25, alpha: 0.16).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: shade as CFArray,
                                         locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: CGPoint(x: page.midX, y: page.midY),
                                      end: CGPoint(x: page.maxX, y: page.maxY), options: [])
            }
            cg.restoreGState()
            cg.setStrokeColor(Chrome.ink.cgColor)
            cg.setLineWidth(Chrome.outline)
            outline.stroke()
            drawTape(on: page, in: cg)
        }
        let sprite = SKSpriteNode(texture: SKTexture(image: image), size: canvas.size)
        sprite.position = CGPoint(x: rect.midX, y: rect.midY)
        return sprite
    }

    /// Faint fibers scattered over the page, the same on every page.
    private static func drawFibers(in page: CGRect, on cg: CGContext) {
        var fibers = SeededRandom(seed: 7)
        func unit() -> CGFloat { CGFloat(Double.random(in: 0..<1, using: &fibers)) }
        for _ in 0..<260 {
            let x = page.minX + unit() * page.width
            let y = page.minY + unit() * page.height
            let fiber = UIColor(red: 0.8, green: 0.74, blue: 0.62, alpha: 0.18 + 0.12 * unit())
            cg.setStrokeColor(fiber.cgColor)
            cg.setLineWidth(0.8)
            cg.move(to: CGPoint(x: x, y: y))
            cg.addLine(to: CGPoint(x: x + 3 + unit() * 5, y: y + 1 - unit() * 2))
            cg.strokePath()
        }
    }

    /// Two strips of tape holding the page's top corners to the desk.
    private static func drawTape(on page: CGRect, in cg: CGContext) {
        for (x, angle) in [(page.minX + 14, -0.5), (page.maxX - 14, 0.5)] as [(CGFloat, CGFloat)] {
            cg.saveGState()
            cg.translateBy(x: x, y: page.minY + 4)
            cg.rotate(by: angle)
            let tape = UIBezierPath(rect: CGRect(x: -26, y: -9, width: 52, height: 18))
            UIColor(red: 1, green: 0.86, blue: 0.55, alpha: 0.82).setFill()
            tape.fill()
            cg.setStrokeColor(Chrome.ink.withAlphaComponent(0.35).cgColor)
            cg.setLineWidth(1.2)
            tape.stroke()
            cg.restoreGState()
        }
    }

    /// ○ or ✕ by hand, `progress` of the way through writing it: the circle
    /// runs a little past a full turn from just left of the top and doesn't
    /// quite close, wobbling round; the cross is two slightly curved strokes
    /// of different lengths, one after the other. `seed` fixes the wobble.
    static func markPath(_ player: BoxesRules.Player, size: CGFloat, progress: CGFloat, seed: Int = 0) -> CGPath {
        let hand = Hand(seed: seed + 1000)
        let path = CGMutablePath()
        switch player {
        case .circle:
            let start = CGFloat.pi / 2 + 0.3 + hand.phase * 0.15
            let sweep = 2 * .pi * (1.04 + 0.03 * hand.stretch) * progress
            let steps = max(2, Int(36 * progress))
            for index in 0...steps {
                let angle = start + sweep * CGFloat(index) / CGFloat(steps)
                let radius = size * (1 + 0.06 * sin(2 * angle + hand.phase) + 0.05 * hand.lean * CGFloat(index) / 36)
                let point = CGPoint(x: radius * cos(angle), y: radius * sin(angle) * (0.94 + 0.04 * hand.bow))
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        case .cross:
            let first = min(1, progress * 2)
            let second = max(0, progress * 2 - 1)
            let reach = [size * (1 + 0.06 * hand.stretch), size * (1 - 0.06 * hand.stretch)]
            let strokes = [(CGPoint(x: -reach[0], y: reach[0]), CGPoint(x: reach[0], y: -reach[0] * 0.95), first),
                           (CGPoint(x: reach[1], y: reach[1]), CGPoint(x: -reach[1] * 0.95, y: -reach[1]), second)]
            for (index, (from, to, step)) in strokes.enumerated() where step > 0 {
                let bend = size * 0.12 * (index == 0 ? hand.bow : hand.lean)
                let control = CGPoint(x: (from.x + to.x) / 2 + bend, y: (from.y + to.y) / 2 + bend)
                path.move(to: from)
                let steps = max(2, Int(12 * step))
                for part in 1...steps {
                    let t = step * CGFloat(part) / CGFloat(steps)
                    let head = (1 - t) * (1 - t)
                    let middle = 2 * (1 - t) * t
                    let tail = t * t
                    path.addLine(to: CGPoint(x: head * from.x + middle * control.x + tail * to.x,
                                             y: head * from.y + middle * control.y + tail * to.y))
                }
            }
        }
        return path
    }

    static func mark(_ player: BoxesRules.Player, size: CGFloat, progress: CGFloat, seed: Int = 0) -> SKShapeNode {
        let node = SKShapeNode(path: markPath(player, size: size, progress: progress, seed: seed))
        node.strokeColor = pen(player)
        node.lineWidth = max(2.5, size / 4.2)
        node.lineCap = .round
        node.lineJoin = .round
        return node
    }

    /// Writes a mark node out stroke by stroke.
    static func write(_ player: BoxesRules.Player, size: CGFloat, seed: Int) -> SKAction {
        let duration = 0.22
        return .customAction(withDuration: duration) { node, elapsed in
            (node as? SKShapeNode)?.path = markPath(player, size: size, progress: min(1, elapsed / duration),
                                                     seed: seed)
        }
    }
}
