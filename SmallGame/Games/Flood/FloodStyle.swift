import SpriteKit
import UIKit

/// Textures and effect nodes for the typhoon-night match-3.
enum FloodStyle {
    static let plate = UIColor(red: 0.12, green: 0.24, blue: 0.46, alpha: 1)
    static let alarm = UIColor(red: 0.82, green: 0.24, blue: 0.24, alpha: 1)
    static let danger = UIColor(red: 1, green: 0.5, blue: 0.45, alpha: 1)
    static let waterColor = UIColor(red: 0.2, green: 0.5, blue: 0.85, alpha: 1)
    static let deep = UIColor(red: 0.06, green: 0.16, blue: 0.36, alpha: 1)
    static let waveLength: CGFloat = 72
    static let waveHeight: CGFloat = 24
    static let waveCrest: CGFloat = 10
    private static let surface = UIColor(red: 0.36, green: 0.66, blue: 0.95, alpha: 0.5)

    /// The flood's body: clear near the surface, darker and denser below.
    static let waterBody: SKTexture = {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 512)).image { context in
            let colors = [surface, UIColor(red: 0.18, green: 0.42, blue: 0.78, alpha: 0.58),
                          deep.withAlphaComponent(0.7)]
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                            colors: colors.map(\.cgColor) as CFArray, locations: [0, 0.22, 1])
            else { return }
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 512), options: [])
        }
        return SKTexture(image: image)
    }()

    /// Light netting under the surface, seamless both ways.
    static let caustics: SKTexture = {
        let side: CGFloat = 256
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let cg = context.cgContext
            cg.setStrokeColor(UIColor(white: 1, alpha: 0.28).cgColor)
            cg.setLineCap(.round)
            var seed: UInt64 = 7
            func next() -> CGFloat {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return CGFloat(seed >> 33) / CGFloat(1 << 31)
            }
            for _ in 0..<26 {
                let center = CGPoint(x: next() * side, y: next() * side)
                let radius = 10 + next() * 18
                let start = next() * .pi * 2
                cg.setLineWidth(1.5 + next() * 2.5)
                for dx in [-side, 0, side] {
                    for dy in [-side, 0, side] {
                        cg.addArc(center: CGPoint(x: center.x + dx, y: center.y + dy), radius: radius,
                                  startAngle: start, endAngle: start + 1.6 + next() * 0.01, clockwise: false)
                        cg.strokePath()
                    }
                }
            }
        }
        return SKTexture(image: image)
    }()

    /// One strip of surface, whole wavelengths long so it can slide one
    /// wavelength and jump back unseen. The front wave carries the crest line
    /// and foam; the back one is darker, peeking out behind it.
    static func wave(front: Bool, width: CGFloat) -> SKTexture {
        let size = CGSize(width: width, height: waveHeight)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let cg = context.cgContext
            let amplitude: CGFloat = front ? 3.5 : 4.5
            let crest = UIBezierPath()
            var x: CGFloat = 0
            while x <= width {
                let y = waveCrest + amplitude * sin(x / waveLength * .pi * 2 + (front ? 0 : 1.7))
                if x == 0 { crest.move(to: CGPoint(x: x, y: y)) } else { crest.addLine(to: CGPoint(x: x, y: y)) }
                x += 2
            }
            let body = crest.copy() as? UIBezierPath ?? crest
            body.addLine(to: CGPoint(x: width, y: waveHeight))
            body.addLine(to: CGPoint(x: 0, y: waveHeight))
            body.close()
            cg.setFillColor((front ? surface : deep.withAlphaComponent(0.45)).cgColor)
            cg.addPath(body.cgPath)
            cg.fillPath()
            guard front else { return }
            cg.setLineJoin(.round)
            cg.setStrokeColor(deep.withAlphaComponent(0.85).cgColor)
            cg.setLineWidth(4.5)
            cg.addPath(crest.cgPath)
            cg.strokePath()
            cg.setStrokeColor(UIColor(red: 0.88, green: 0.96, blue: 1, alpha: 1).cgColor)
            cg.setLineWidth(2.2)
            cg.addPath(crest.cgPath)
            cg.strokePath()
            cg.setFillColor(UIColor(white: 1, alpha: 0.9).cgColor)
            var foam = waveLength * 0.2
            while foam < width {
                let y = waveCrest + amplitude * sin(foam / waveLength * .pi * 2) + 5
                cg.fillEllipse(in: CGRect(x: foam, y: y, width: 5, height: 2.5))
                cg.fillEllipse(in: CGRect(x: foam + 9, y: y + 2, width: 3, height: 2))
                foam += waveLength
            }
        }
        return SKTexture(image: image)
    }

    static func color(of tile: FloodRules.Tile) -> UIColor {
        guard let kind = tile.kind else { return pumpColor }
        return colors[kind]
    }

    /// Slipper blue, umbrella red, candle yellow, noodle-cup purple, radio
    /// green: five hues far apart, so the kinds read before the icons do.
    private static let colors: [UIColor] = [
        UIColor(red: 0.3, green: 0.56, blue: 0.93, alpha: 1),
        UIColor(red: 0.9, green: 0.33, blue: 0.35, alpha: 1),
        UIColor(red: 0.97, green: 0.77, blue: 0.24, alpha: 1),
        UIColor(red: 0.63, green: 0.43, blue: 0.87, alpha: 1),
        UIColor(red: 0.33, green: 0.71, blue: 0.46, alpha: 1)
    ]
    private static let pumpColor = UIColor(red: 0.13, green: 0.21, blue: 0.38, alpha: 1)
    private static let bases = colors.map { square($0, ring: false) }
    private static let specialBases = colors.map { square($0, ring: true) }
    private static let pumpBase = square(pumpColor, ring: true)
    private static let icons = ["flood_slipper", "flood_umbrella", "flood_candle", "flood_noodles", "flood_radio"]
        .map { SKTexture(imageNamed: $0) }
    private static let flashlight = SKTexture(imageNamed: "flood_flashlight")
    private static let sandbag = SKTexture(imageNamed: "flood_sandbag")
    private static let pump = SKTexture(imageNamed: "flood_pump")
    static let stairs = SKTexture(imageNamed: "flood_stairs")
    static let bucket = SKTexture(imageNamed: "flood_bucket")

    /// A water drop in the kit's ink and highlight, for the water plate.
    static let drop = render(CGSize(width: 30, height: 30)) { context in
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 15, y: 3))
        path.addCurve(to: CGPoint(x: 15, y: 27), controlPoint1: CGPoint(x: 6, y: 13),
                      controlPoint2: CGPoint(x: 1, y: 27))
        path.addCurve(to: CGPoint(x: 15, y: 3), controlPoint1: CGPoint(x: 29, y: 27),
                      controlPoint2: CGPoint(x: 24, y: 13))
        context.setFillColor(UIColor(red: 0.36, green: 0.7, blue: 1, alpha: 1).cgColor)
        context.addPath(path.cgPath)
        context.fillPath()
        context.setFillColor(UIColor(white: 1, alpha: 0.6).cgColor)
        context.fillEllipse(in: CGRect(x: 9.5, y: 15, width: 5, height: 6))
        context.setStrokeColor(Chrome.ink.cgColor)
        context.setLineWidth(Chrome.outline)
        context.setLineJoin(.round)
        context.addPath(path.cgPath)
        context.strokePath()
    }

    static func base(for tile: FloodRules.Tile) -> SKTexture {
        guard let kind = tile.kind else { return pumpBase }
        return tile.special == nil ? bases[kind] : specialBases[kind]
    }

    static func icon(for tile: FloodRules.Tile) -> SKTexture {
        switch tile.special {
        case .flashlight?: flashlight
        case .sandbag?: sandbag
        case .pump?: pump
        case nil: icons[tile.kind ?? 0]
        }
    }

    /// A mark stuck on a tile's corner: its picture on a white disc.
    static func badge(_ mark: FloodRules.Mark, side: CGFloat) -> SKNode {
        let disc = SKSpriteNode(texture: mark == .stairs ? stairsDisc : bucketDisc,
                                size: CGSize(width: side, height: side))
        let picture = SKSpriteNode(texture: mark == .stairs ? stairs : bucket,
                                   size: CGSize(width: side * 0.62, height: side * 0.62))
        picture.zPosition = 1
        disc.addChild(picture)
        disc.zPosition = 2
        return disc
    }

    /// A mark's sticker: white disc, a thick ring in the mark's color (gold
    /// stairs, blue bucket) and the kit's ink edge.
    private static func disc(ring: UIColor) -> SKTexture {
        render(CGSize(width: 72, height: 72)) { context in
            context.setFillColor(Chrome.ink.cgColor)
            context.fillEllipse(in: CGRect(x: 3, y: 6, width: 64, height: 64))
            context.fillEllipse(in: CGRect(x: 3, y: 2, width: 64, height: 64))
            context.setFillColor(ring.cgColor)
            context.fillEllipse(in: CGRect(x: 5.5, y: 4.5, width: 59, height: 59))
            context.setFillColor(UIColor.white.cgColor)
            context.fillEllipse(in: CGRect(x: 13, y: 12, width: 44, height: 44))
        }
    }

    private static let stairsDisc = disc(ring: UIColor(red: 0.98, green: 0.72, blue: 0.15, alpha: 1))
    private static let bucketDisc = disc(ring: UIColor(red: 0.25, green: 0.6, blue: 0.98, alpha: 1))

    static let flash = render(CGSize(width: 64, height: 64)) { context in
        let colors = [UIColor(white: 1, alpha: 0.95), UIColor(white: 1, alpha: 0)].map(\.cgColor)
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray,
                                        locations: [0.2, 1]) else { return }
        context.drawRadialGradient(gradient, startCenter: CGPoint(x: 32, y: 32), startRadius: 0,
                                   endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
    }

    /// A tile's square: its color lighter at the top, a dark rim; a special's
    /// gets a bright inner ring so it stands out from its plain neighbors.
    private static func square(_ color: UIColor, ring: Bool) -> SKTexture {
        render(CGSize(width: 64, height: 64)) { context in
            let rect = CGRect(x: 2, y: 2, width: 60, height: 60)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 14)
            var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
            color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
            let light = UIColor(hue: hue, saturation: saturation * 0.7, brightness: min(1, brightness * 1.15), alpha: 1)
            let dark = UIColor(hue: hue, saturation: saturation, brightness: brightness * 0.78, alpha: 1)
            context.saveGState()
            path.addClip()
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: [light.cgColor, dark.cgColor] as CFArray, locations: [0, 1]) {
                context.drawLinearGradient(gradient, start: CGPoint(x: 32, y: 2), end: CGPoint(x: 32, y: 62),
                                           options: [])
            }
            context.restoreGState()
            context.setStrokeColor(UIColor(hue: hue, saturation: saturation, brightness: brightness * 0.5,
                                           alpha: 0.9).cgColor)
            context.setLineWidth(2.5)
            context.addPath(path.cgPath)
            context.strokePath()
            if ring {
                context.setStrokeColor(UIColor(white: 1, alpha: 0.85).cgColor)
                context.setLineWidth(3)
                context.addPath(UIBezierPath(roundedRect: rect.insetBy(dx: 4, dy: 4), cornerRadius: 10).cgPath)
                context.strokePath()
            }
        }
    }

    /// The panel the tiles sit on: a dark, wet-looking floor with a faint
    /// checker so empty cells and columns read mid-cascade.
    static func board(_ rect: CGRect, cell: CGFloat) -> SKNode {
        let panel = SKShapeNode(rect: rect.insetBy(dx: -5, dy: -5), cornerRadius: 12)
        panel.fillColor = UIColor(red: 0.07, green: 0.1, blue: 0.18, alpha: 0.62)
        panel.strokeColor = Chrome.ink
        panel.lineWidth = Chrome.outline
        panel.zPosition = 1
        let columns = Int((rect.width / cell).rounded())
        let rows = Int((rect.height / cell).rounded())
        let light = UIColor(white: 1, alpha: 0.06)
        for row in 0..<rows {
            for column in 0..<columns where (row + column) % 2 == 0 {
                let square = SKSpriteNode(color: light, size: CGSize(width: cell, height: cell))
                square.position = CGPoint(x: rect.minX + (CGFloat(column) + 0.5) * cell,
                                          y: rect.minY + (CGFloat(row) + 0.5) * cell)
                panel.addChild(square)
            }
        }
        return panel
    }

    // MARK: - Effects

    private static let glow = render(CGSize(width: 64, height: 64)) { context in
        let colors = [UIColor(red: 1, green: 0.98, blue: 0.85, alpha: 1),
                      UIColor(red: 1, green: 0.9, blue: 0.5, alpha: 0.7),
                      UIColor(red: 1, green: 0.8, blue: 0.3, alpha: 0)].map(\.cgColor)
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray,
                                        locations: [0, 0.45, 1]) else { return }
        let center = CGPoint(x: 32, y: 32)
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                   endCenter: center, endRadius: 32, options: [])
    }

    /// A flashlight's beam: warm light along `rect` that flares and thins.
    static func beam(_ rect: CGRect, vertical: Bool) -> SKNode {
        let node = SKSpriteNode(color: UIColor(red: 1, green: 0.95, blue: 0.7, alpha: 1), size: rect.size)
        node.position = CGPoint(x: rect.midX, y: rect.midY)
        node.zPosition = 30
        node.alpha = 0.9
        node.blendMode = .add
        let thin = vertical ? SKAction.scaleX(to: 0.1, duration: 0.3) : SKAction.scaleY(to: 0.1, duration: 0.3)
        node.run(.sequence([.group([thin, .fadeOut(withDuration: 0.3)]), .removeFromParent()]))
        return node
    }

    /// A sandbag bursting: a puff of sand-colored dust over the 3×3.
    static func burst(at point: CGPoint, side: CGFloat) -> SKNode {
        let node = SKSpriteNode(texture: glow, size: CGSize(width: side, height: side))
        node.color = UIColor(red: 0.85, green: 0.7, blue: 0.45, alpha: 1)
        node.colorBlendFactor = 0.6
        node.position = point
        node.zPosition = 30
        node.setScale(0.3)
        node.run(.sequence([.group([.scale(to: 1.15, duration: 0.25), .fadeOut(withDuration: 0.32)]),
                            .removeFromParent()]))
        return node
    }

    /// A pump sucking up every tile of a kind: a jet of water to each.
    static func jets(from origin: CGPoint, to targets: [CGPoint]) -> SKNode {
        let path = CGMutablePath()
        for target in targets {
            path.move(to: origin)
            path.addLine(to: target)
        }
        let node = SKShapeNode(path: path)
        node.strokeColor = UIColor(red: 0.6, green: 0.85, blue: 1, alpha: 1)
        node.lineWidth = 4
        node.glowWidth = 3
        node.zPosition = 29
        node.run(.sequence([.wait(forDuration: 0.14), .fadeOut(withDuration: 0.2), .removeFromParent()]))
        return node
    }

    /// A collected mark flying off the board: stairs to the HUD, a bucket
    /// to the water it bails.
    static func flyingMark(_ mark: FloodRules.Mark, from start: CGPoint, to end: CGPoint, side: CGFloat) -> SKNode {
        let node = badge(mark, side: side)
        node.position = start
        node.zPosition = 45
        let fly = SKAction.move(to: end, duration: 0.42)
        fly.timingMode = .easeIn
        node.run(.sequence([.scale(to: 1.4, duration: 0.1), .group([fly, .scale(to: 0.8, duration: 0.42)]),
                            .removeFromParent()]))
        return node
    }

    /// Centered announcement on a plate: a floor climbed, a shuffle, the end.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval,
                       fill: UIColor = plate, fontSize: CGFloat = 22) -> SKNode {
        let label = Chrome.label(text, font: Chrome.numberFont(size: fontSize))
        let size = CGSize(width: label.frame.width + 48, height: fontSize + 28)
        let banner = Chrome.plateNode(size: size, fill: fill)
        label.zPosition = 1
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 40
        if UIAccessibility.isReduceMotionEnabled {
            banner.run(.sequence([.wait(forDuration: duration + 0.2), .fadeOut(withDuration: 0.3),
                                  .removeFromParent()]))
            return banner
        }
        banner.setScale(0.6)
        banner.run(.sequence([.scale(to: 1.08, duration: 0.12), .scale(to: 1, duration: 0.08),
                              .wait(forDuration: duration), .fadeOut(withDuration: 0.3), .removeFromParent()]))
        return banner
    }

    static func render(_ size: CGSize, draw: (CGContext) -> Void) -> SKTexture {
        SKTexture(image: UIGraphicsImageRenderer(size: size).image { draw($0.cgContext) })
    }
}
