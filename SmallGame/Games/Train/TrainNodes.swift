import SpriteKit
import UIKit

/// Textures and node factories for the cane train.
enum TrainStyle {
    private static let engine = trimmed(SKTexture(imageNamed: "train_engine"))
    private static let car = SKTexture(imageNamed: "train_car")
    private static let cane = SKTexture(imageNamed: "item_cane")
    private static let popsicle = SKTexture(imageNamed: "item_popsicle")

    /// Nearly as wide as a car and 1.4 cells long, its nose half a cell
    /// ahead of the head cell's center, so it ends where the head cell
    /// ends and its tail couples over the first car.
    static func makeEngine(cell: CGFloat) -> SKSpriteNode {
        let size = CGSize(width: cell * 0.74, height: cell * 1.4)
        let node = SKSpriteNode(texture: engine, size: size)
        node.anchorPoint = CGPoint(x: 0.5, y: 1 - cell * 0.5 / size.height)
        node.zPosition = 3
        let shadow = dropShadow(engine, side: 0)
        shadow.size = size
        shadow.anchorPoint = node.anchorPoint
        node.addChild(shadow)
        return node
    }

    /// The texture cut to its opaque pixels: the generator centers a long
    /// engine in a square canvas.
    private static func trimmed(_ texture: SKTexture) -> SKTexture {
        let image = texture.cgImage()
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return texture }
        var low = width, high = -1
        for row in 0..<height {
            for column in 0..<width where pixels[(row * width + column) * 4 + 3] > 24 {
                low = min(low, column)
                high = max(high, column)
            }
        }
        guard high >= low else { return texture }
        let rect = CGRect(x: CGFloat(low) / CGFloat(width), y: 0, width: CGFloat(high - low + 1) / CGFloat(width),
                          height: 1)
        return SKTexture(rect: rect, in: texture)
    }

    /// A touch shorter than a cell, leaving a coupling gap between cars.
    static func makeCar(cell: CGFloat) -> SKSpriteNode {
        let node = SKSpriteNode(texture: car, size: CGSize(width: cell * 0.94, height: cell * 0.94))
        node.zPosition = 2
        node.addChild(dropShadow(car, side: cell * 0.94))
        return node
    }

    /// The piece's own outline, dark and a little down-right: it stands on
    /// the yard instead of lying painted on it.
    private static func dropShadow(_ texture: SKTexture, side: CGFloat) -> SKSpriteNode {
        let shadow = SKSpriteNode(texture: texture, size: CGSize(width: side, height: side))
        shadow.color = Chrome.ink
        shadow.colorBlendFactor = 1
        shadow.alpha = 0.3
        shadow.position = CGPoint(x: 1.5, y: -2.5)
        shadow.zPosition = -1.5
        return shadow
    }

    /// A bundle of cane, swelling gently so it's found at a glance.
    static func makeCane(cell: CGFloat, at position: CGPoint) -> SKSpriteNode {
        let node = SKSpriteNode(texture: cane, size: CGSize(width: cell * 0.9, height: cell * 0.9))
        node.position = position
        node.zPosition = 1
        node.addContactShadow(width: cell * 0.8, below: cell * 0.3, alpha: 0.3)
        node.setScale(0)
        node.run(.sequence([.scale(to: 1.15, duration: 0.14), .scale(to: 1, duration: 0.08),
                            .repeatForever(.sequence([.scale(to: 1.1, duration: 0.45),
                                                      .scale(to: 1, duration: 0.45)]))]))
        return node
    }

    static func makePopsicle(cell: CGFloat, at position: CGPoint) -> SKSpriteNode {
        let node = SKSpriteNode(texture: popsicle, size: CGSize(width: cell, height: cell))
        node.position = position
        node.zPosition = 1
        node.addContactShadow(width: cell * 0.6, below: cell * 0.42, alpha: 0.3)
        node.setScale(0)
        node.run(.sequence([.scale(to: 1.25, duration: 0.16), .scale(to: 1, duration: 0.1)]))
        return node
    }

    /// The yard the train runs in, `columns` by `rows` cells from `origin`:
    /// the painted dirt shows through, every other cell a shade darker so a
    /// cell still reads at a glance, inside a raised earth bank with the
    /// sprites' dark outline — the edge that derails it.
    static func field(columns: Int, rows: Int, cell: CGFloat, origin: CGPoint) -> SKNode {
        let size = CGSize(width: CGFloat(columns) * cell, height: CGFloat(rows) * cell)
        let shade = UIColor(red: 0.3, green: 0.18, blue: 0.08, alpha: 0.1)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            shade.setFill()
            for row in 0..<rows {
                for column in 0..<columns where (row + column) % 2 == 1 {
                    context.fill(CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell))
                }
            }
        }
        let yard = SKNode()
        let plots = SKSpriteNode(texture: SKTexture(image: image), size: size)
        plots.anchorPoint = .zero
        plots.position = origin
        plots.zPosition = -5
        yard.addChild(plots)
        let edge = CGRect(origin: origin, size: size).insetBy(dx: -5, dy: -5)
        for (width, color) in [(11.0, Chrome.ink), (6.0, UIColor(red: 0.6, green: 0.42, blue: 0.24, alpha: 1)),
                               (1.5, UIColor(red: 0.8, green: 0.64, blue: 0.42, alpha: 1))] {
            let bank = SKShapeNode(rect: edge, cornerRadius: 8)
            bank.fillColor = .clear
            bank.strokeColor = color
            bank.lineWidth = width
            bank.zPosition = -4
            yard.addChild(bank)
        }
        return yard
    }

    /// Center-screen announcement (opening hint, derailed, full field).
    /// Scaled down to `maxWidth` when the words run long.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval,
                       maxWidth: CGFloat = 370) -> SKNode {
        let banner = Chrome.banner(text, fill: GameID.train.plateColor, at: .zero, duration: duration)
        let holder = SKNode()
        holder.addChild(banner)
        holder.position = position
        holder.zPosition = banner.zPosition
        holder.setScale(min(1, maxWidth / max(1, banner.frame.width)))
        holder.run(.sequence([.wait(forDuration: duration + 0.5), .removeFromParent()]))
        return holder
    }

    /// "+50" rising off the popsicle.
    static func floatingText(_ text: String, at position: CGPoint) -> SKNode {
        let label = Chrome.label(text, font: Chrome.numberFont(size: 20),
                                 color: UIColor(red: 1, green: 0.86, blue: 0.3, alpha: 1))
        label.position = position
        label.zPosition = 25
        label.run(.sequence([.group([.moveBy(x: 0, y: 36, duration: 0.8),
                                    .sequence([.wait(forDuration: 0.4), .fadeOut(withDuration: 0.4)])]),
                             .removeFromParent()]))
        return label
    }

    /// A puff of steam from the chimney, or of dust off a wreck: it swells,
    /// drifts and thins out.
    static func puff(at position: CGPoint, size side: CGFloat, dust: Bool = false) -> SKSpriteNode {
        let node = SKSpriteNode(texture: dust ? dustTexture : steamTexture, size: CGSize(width: side, height: side))
        node.position = position
        node.zPosition = dust ? 6 : 5
        node.alpha = dust ? 0.85 : 0.75
        node.setScale(0.5)
        let rise = SKAction.group([.scale(to: dust ? 1.6 : 1.4, duration: 0.6),
                                   .moveBy(x: CGFloat.random(in: -4...4), y: dust ? 4 : 10, duration: 0.6),
                                   .fadeOut(withDuration: 0.6)])
        rise.timingMode = .easeOut
        node.run(.sequence([rise, .removeFromParent()]))
        return node
    }

    private static let steamTexture = cloud(UIColor(white: 1, alpha: 1))
    private static let dustTexture = cloud(UIColor(red: 0.82, green: 0.68, blue: 0.48, alpha: 1))

    private static func cloud(_ color: UIColor) -> SKTexture {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { context in
            let cg = context.cgContext
            cg.setFillColor(color.cgColor)
            for (x, y, radius) in [(16.0, 18.0, 9.0), (10.0, 14.0, 7.0), (22.0, 13.0, 7.0), (16.0, 10.0, 7.0)] {
                cg.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
            }
        }
        return SKTexture(image: image)
    }

    // MARK: - Track

    /// Which sides of a cell a piece of track joins.
    struct Joins: OptionSet, Hashable {
        let rawValue: Int
        static let up = Joins(rawValue: 1)
        static let down = Joins(rawValue: 2)
        static let left = Joins(rawValue: 4)
        static let right = Joins(rawValue: 8)
    }

    private static var trackCache: [String: SKTexture] = [:]

    /// A straight or curved length of narrow-gauge track for a cell joining
    /// `joins`, and the turn to give it. A single join is a straight end.
    static func track(_ joins: Joins, cell: CGFloat) -> (SKTexture, CGFloat) {
        let turns: [(Joins, Bool, CGFloat)] = [
            ([.down, .right], true, 0), ([.right, .up], true, .pi / 2),
            ([.up, .left], true, .pi), ([.left, .down], true, 3 * .pi / 2),
            ([.left, .right], false, .pi / 2), ([.left], false, .pi / 2), ([.right], false, .pi / 2)
        ]
        let match = turns.first { $0.0 == joins } ?? (joins, false, 0)
        let key = "\(match.1)-\(cell)"
        let texture = trackCache[key] ?? {
            let made = drawTrack(curved: match.1, cell: cell)
            trackCache[key] = made
            return made
        }()
        return (texture, match.2)
    }

    /// Up-down when straight; down-right when curved (in UIKit's y-down space).
    private static func drawTrack(curved: Bool, cell: CGFloat) -> SKTexture {
        let gauge = cell * 0.22
        let image = UIGraphicsImageRenderer(size: CGSize(width: cell, height: cell)).image { context in
            let cg = context.cgContext
            if curved {
                let corner = CGPoint(x: cell, y: cell)
                for angle in [CGFloat.pi * 1.08, .pi * 1.25, .pi * 1.42] {
                    sleeper(cg, CGPoint(x: corner.x + cos(angle) * cell / 2, y: corner.y + sin(angle) * cell / 2),
                            angle: angle, gauge: gauge, cell: cell)
                }
                rails(cg, gauge: gauge) { offset in
                    let path = CGMutablePath()
                    path.addArc(center: corner, radius: cell / 2 + offset, startAngle: .pi, endAngle: .pi * 1.5,
                                clockwise: false)
                    return path
                }
            } else {
                for fraction in [0.18, 0.5, 0.82] {
                    sleeper(cg, CGPoint(x: cell / 2, y: cell * fraction), angle: 0, gauge: gauge, cell: cell)
                }
                rails(cg, gauge: gauge) { offset in
                    let path = CGMutablePath()
                    path.move(to: CGPoint(x: cell / 2 + offset, y: 0))
                    path.addLine(to: CGPoint(x: cell / 2 + offset, y: cell))
                    return path
                }
            }
        }
        return SKTexture(image: image)
    }

    private static func sleeper(_ cg: CGContext, _ center: CGPoint, angle: CGFloat, gauge: CGFloat, cell: CGFloat) {
        cg.saveGState()
        cg.translateBy(x: center.x, y: center.y)
        cg.rotate(by: angle)
        let rect = CGRect(x: -gauge * 1.7, y: -cell * 0.07, width: gauge * 3.4, height: cell * 0.14)
        cg.setFillColor(UIColor(red: 0.46, green: 0.3, blue: 0.17, alpha: 1).cgColor)
        cg.fill(rect)
        cg.setStrokeColor(UIColor(red: 0.11, green: 0.12, blue: 0.17, alpha: 1).cgColor)
        cg.setLineWidth(1)
        cg.stroke(rect)
        cg.restoreGState()
    }

    /// Both rails, each a dark outline under a steel line.
    private static func rails(_ cg: CGContext, gauge: CGFloat, path: (CGFloat) -> CGPath) {
        for offset in [-gauge, gauge] {
            for (width, color) in [(3.2, UIColor(red: 0.11, green: 0.12, blue: 0.17, alpha: 1)),
                                   (1.4, UIColor(red: 0.78, green: 0.8, blue: 0.84, alpha: 1))] {
                cg.addPath(path(offset))
                cg.setStrokeColor(color.cgColor)
                cg.setLineWidth(width)
                cg.setLineCap(.butt)
                cg.strokePath()
            }
        }
    }
}
