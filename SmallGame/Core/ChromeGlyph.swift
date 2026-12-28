import SpriteKit
import UIKit

extension Chrome {
    /// Line glyphs for buttons and badges, in the kit's look: one stroke
    /// weight, every part inside the same ink outline, so they sit beside
    /// `Chrome.icon` art instead of SF Symbols.
    enum Glyph: CaseIterable {
        case undo, restart, hint, swap, back, rotate, flip, picture, border, close, lock, check, play, stop
    }

    private static var glyphCache: [String: SKTexture] = [:]

    static func glyph(_ glyph: Glyph, size: CGFloat, color: UIColor = .white) -> SKTexture {
        let key = "\(glyph)-\(size)-\(color.hashValue)"
        if let cached = glyphCache[key] { return cached }
        let pad = outline * 2
        let canvas = CGSize(width: size + pad * 2, height: size + pad * 2)
        let image = UIGraphicsImageRenderer(size: canvas).image { context in
            let cg = context.cgContext
            cg.translateBy(x: pad, y: pad)
            let parts = glyph.parts(side: size)
            cg.setLineJoin(.round)
            cg.setLineCap(.round)
            for isInk in [true, false] {
                for part in parts {
                    let paint = isInk ? ink : (part.color ?? color)
                    cg.setStrokeColor(paint.cgColor)
                    cg.setFillColor(paint.cgColor)
                    cg.addPath(part.path)
                    if part.isStroke {
                        cg.setLineWidth(glyphLine(size) + (isInk ? outline * 2 : 0))
                        cg.strokePath()
                    } else if isInk {
                        cg.setLineWidth(outline * 2)
                        cg.drawPath(using: .fillStroke)
                    } else {
                        cg.fillPath()
                    }
                }
            }
        }
        let texture = SKTexture(image: image)
        glyphCache[key] = texture
        return texture
    }

    static func glyphNode(_ kind: Glyph, size: CGFloat, color: UIColor = .white) -> SKSpriteNode {
        let pad = outline * 2
        return SKSpriteNode(texture: glyph(kind, size: size, color: color),
                            size: CGSize(width: size + pad * 2, height: size + pad * 2))
    }

    static func glyphLine(_ size: CGFloat) -> CGFloat {
        max(2, size * 0.15)
    }

    /// A round sticker button: a plate disc in `fill` with `icon` on it.
    /// The disc is named "plate" so a game can swap its texture.
    static func roundButton(_ icon: SKNode, fill: UIColor, diameter: CGFloat = 52) -> SKNode {
        let node = SKNode()
        node.zPosition = 10
        let plate = plateNode(size: CGSize(width: diameter, height: diameter), fill: fill, radius: diameter / 2)
        plate.name = "plate"
        node.addChild(plate)
        icon.zPosition = 1
        node.addChild(icon)
        return node
    }

    static func roundButton(_ kind: Glyph, fill: UIColor, diameter: CGFloat = 52) -> SKNode {
        roundButton(glyphNode(kind, size: diameter * 0.46), fill: fill, diameter: diameter)
    }

    /// A pill with a glyph and a word.
    static func pill(_ kind: Glyph?, title: String, fill: UIColor, textColor: UIColor = .white,
                     height: CGFloat = 44, width: CGFloat? = nil) -> SKNode {
        let node = SKNode()
        let text = label(title, font: textFont(size: 16), color: textColor)
        let mark = kind.map { glyphNode($0, size: 18, color: textColor) }
        let content = text.frame.width + (mark.map { $0.size.width + 4 } ?? 0)
        node.addChild(plateNode(size: CGSize(width: width ?? (content + 32), height: height), fill: fill))
        var x = -content / 2
        if let mark {
            mark.position = CGPoint(x: x + mark.size.width / 2, y: 0)
            mark.zPosition = 1
            node.addChild(mark)
            x += mark.size.width + 4
        }
        text.position = CGPoint(x: x + text.frame.width / 2, y: 0)
        text.zPosition = 1
        node.addChild(text)
        return node
    }
}

private struct GlyphPart {
    let path: CGPath
    var isStroke = false
    /// Nil takes the glyph's tint.
    var color: UIColor?
}

private let brass = UIColor(red: 1, green: 0.8, blue: 0.3, alpha: 1)
private let steel = UIColor(white: 0.78, alpha: 1)

/// Paths on a unit square scaled to `side`, in UIKit's y-down space.
private struct GlyphGrid {
    let side: CGFloat

    func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * side, y: y * side) }

    func line(_ points: [(CGFloat, CGFloat)]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points.map { at($0.0, $0.1) })
        return path
    }

    func poly(_ points: [(CGFloat, CGFloat)]) -> CGPath {
        let path = CGMutablePath()
        path.addLines(between: points.map { at($0.0, $0.1) })
        path.closeSubpath()
        return path
    }

    func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, corner: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x * side, y: y * side, width: width * side, height: height * side),
               cornerWidth: corner * side, cornerHeight: corner * side, transform: nil)
    }
}

private extension Chrome.Glyph {
    func parts(side: CGFloat) -> [GlyphPart] {
        let grid = GlyphGrid(side: side)
        switch self {
        case .undo, .restart, .swap, .back, .rotate: return arrow(grid)
        case .flip, .picture, .border, .close, .check: return mark(grid)
        case .hint, .lock, .play, .stop: return thing(grid)
        }
    }

    func arrow(_ grid: GlyphGrid) -> [GlyphPart] {
        let side = grid.side
        switch self {
        case .undo:
            let path = CGMutablePath()
            path.move(to: grid.at(0.22, 0.8))
            path.addLine(to: grid.at(0.56, 0.8))
            path.addArc(center: grid.at(0.56, 0.56), radius: side * 0.24, startAngle: .pi / 2, endAngle: -.pi / 2,
                        clockwise: true)
            path.addLine(to: grid.at(0.36, 0.32))
            return [GlyphPart(path: path, isStroke: true),
                    GlyphPart(path: grid.poly([(0.06, 0.32), (0.4, 0.08), (0.4, 0.56)]))]
        case .restart:
            return restart(side: side)
        case .swap:
            return [GlyphPart(path: grid.line([(0.12, 0.32), (0.66, 0.32)]), isStroke: true),
                    GlyphPart(path: grid.line([(0.34, 0.7), (0.88, 0.7)]), isStroke: true),
                    GlyphPart(path: grid.poly([(0.94, 0.32), (0.62, 0.1), (0.62, 0.54)])),
                    GlyphPart(path: grid.poly([(0.06, 0.7), (0.38, 0.48), (0.38, 0.92)]))]
        case .rotate:
            return [GlyphPart(path: rotate(side: side), isStroke: true)]
        default:
            return [GlyphPart(path: grid.line([(0.62, 0.16), (0.3, 0.5), (0.62, 0.84)]), isStroke: true)]
        }
    }

    func mark(_ grid: GlyphGrid) -> [GlyphPart] {
        switch self {
        case .flip:
            let halves = CGMutablePath()
            halves.addPath(grid.poly([(0.38, 0.2), (0.06, 0.8), (0.38, 0.8)]))
            halves.addPath(grid.poly([(0.62, 0.2), (0.94, 0.8), (0.62, 0.8)]))
            return [GlyphPart(path: grid.line([(0.5, 0.06), (0.5, 0.94)]), isStroke: true),
                    GlyphPart(path: halves)]
        case .picture:
            let path = CGMutablePath()
            path.addPath(grid.box(0.06, 0.14, 0.88, 0.72, corner: 0.1))
            path.addPath(grid.line([(0.16, 0.74), (0.4, 0.46), (0.58, 0.64), (0.7, 0.52), (0.84, 0.68)]))
            return [GlyphPart(path: path, isStroke: true)]
        case .border:
            let path = CGMutablePath()
            let edges: [((CGFloat, CGFloat), (CGFloat, CGFloat))] = [
                ((0.1, 0.1), (0.4, 0.1)), ((0.6, 0.1), (0.9, 0.1)), ((0.9, 0.1), (0.9, 0.4)),
                ((0.9, 0.6), (0.9, 0.9)), ((0.9, 0.9), (0.6, 0.9)), ((0.4, 0.9), (0.1, 0.9)),
                ((0.1, 0.9), (0.1, 0.6)), ((0.1, 0.4), (0.1, 0.1))
            ]
            for (from, to) in edges {
                path.addPath(grid.line([from, to]))
            }
            return [GlyphPart(path: path, isStroke: true)]
        case .close:
            let path = CGMutablePath()
            path.addPath(grid.line([(0.2, 0.2), (0.8, 0.8)]))
            path.addPath(grid.line([(0.8, 0.2), (0.2, 0.8)]))
            return [GlyphPart(path: path, isStroke: true)]
        default:
            return [GlyphPart(path: grid.line([(0.14, 0.52), (0.4, 0.78), (0.86, 0.24)]), isStroke: true)]
        }
    }

    func thing(_ grid: GlyphGrid) -> [GlyphPart] {
        let side = grid.side
        switch self {
        case .hint:
            let glass = CGPath(ellipseIn: CGRect(origin: grid.at(0.2, 0.04),
                                                 size: CGSize(width: side * 0.6, height: side * 0.6)), transform: nil)
            return [GlyphPart(path: grid.box(0.36, 0.7, 0.28, 0.24, corner: 0.06), color: steel),
                    GlyphPart(path: grid.poly([(0.34, 0.56), (0.66, 0.56), (0.62, 0.7), (0.38, 0.7)]), color: brass),
                    GlyphPart(path: glass, color: brass)]
        case .lock:
            let shackle = CGMutablePath()
            shackle.move(to: grid.at(0.3, 0.5))
            shackle.addLine(to: grid.at(0.3, 0.32))
            shackle.addArc(center: grid.at(0.5, 0.32), radius: side * 0.2, startAngle: .pi, endAngle: 0,
                           clockwise: false)
            shackle.addLine(to: grid.at(0.7, 0.5))
            return [GlyphPart(path: shackle, isStroke: true, color: UIColor(white: 0.85, alpha: 1)),
                    GlyphPart(path: grid.box(0.16, 0.44, 0.68, 0.5, corner: 0.1), color: brass)]
        case .play:
            return [GlyphPart(path: grid.poly([(0.22, 0.1), (0.9, 0.5), (0.22, 0.9)]))]
        default:
            return [GlyphPart(path: grid.box(0.16, 0.16, 0.68, 0.68, corner: 0.1))]
        }
    }

    /// Round once more: a ring open at the top right, its head chasing the gap.
    func restart(side: CGFloat) -> [GlyphPart] {
        let center = CGPoint(x: side * 0.5, y: side * 0.54)
        let radius = side * 0.36
        let end = -CGFloat.pi * 0.62
        let ring = CGMutablePath()
        ring.addArc(center: center, radius: radius, startAngle: -.pi * 0.14, endAngle: end, clockwise: false)
        let tip = CGPoint(x: center.x + radius * cos(end), y: center.y + radius * sin(end))
        let along = CGPoint(x: -sin(end), y: cos(end)), out = CGPoint(x: cos(end), y: sin(end))
        let head = CGMutablePath()
        head.addLines(between: [CGPoint(x: tip.x + along.x * side * 0.26, y: tip.y + along.y * side * 0.26),
                                CGPoint(x: tip.x + out.x * side * 0.2, y: tip.y + out.y * side * 0.2),
                                CGPoint(x: tip.x - out.x * side * 0.2, y: tip.y - out.y * side * 0.2)])
        head.closeSubpath()
        return [GlyphPart(path: ring, isStroke: true), GlyphPart(path: head)]
    }

    /// A turning arrow: most of a ring, its barbed end at the left.
    func rotate(side: CGFloat) -> CGPath {
        let center = CGPoint(x: side * 0.5, y: side * 0.54)
        let radius = side * 0.34
        let path = CGMutablePath()
        path.addArc(center: center, radius: radius, startAngle: -.pi * 0.95, endAngle: .pi * 0.55, clockwise: false)
        let tip = CGPoint(x: center.x - radius * 0.99, y: center.y - radius * 0.16)
        path.move(to: CGPoint(x: tip.x - side * 0.02, y: tip.y - side * 0.22))
        path.addLine(to: tip)
        path.addLine(to: CGPoint(x: tip.x + side * 0.22, y: tip.y + side * 0.02))
        var mirror = CGAffineTransform(translationX: side, y: 0).scaledBy(x: -1, y: 1)
        return path.copy(using: &mirror) ?? path
    }
}
