import SpriteKit
import UIKit

extension DashTrack {
    // MARK: - The painted street

    /// A triangle from the vanishing point out to two far edges, shaded from
    /// `near` (the screen's edge) toward the horizon. Nonisolated, so the
    /// image renderer's drawing closure can read it.
    nonisolated private struct Wedge {
        let from: CGPoint
        let to: CGPoint
        let near: CGPoint
        let colors: [UIColor]
    }

    /// Everything below the horizon that never moves, in one image: the road,
    /// the red curb lines, the arcade floors and the shop fronts above them,
    /// each a wedge out of the vanishing point.
    static func paintStreet(size: CGSize, projection: DashRules.Projection) -> SKTexture {
        // UIKit draws with y down; the projection works in SpriteKit's y up.
        let vanishing = CGPoint(x: projection.vanishingPoint.x, y: size.height - projection.vanishingPoint.y)
        // Far enough behind the runner to lie past every edge of the screen.
        func edge(_ side: Double, _ height: Double = 0) -> CGPoint {
            let point = projection.point(x: side, height: height, ahead: -9.9)
            return CGPoint(x: point.x, y: size.height - point.y)
        }
        func tone(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> UIColor {
            UIColor(red: red, green: green, blue: blue, alpha: 1)
        }
        var wedges = [Wedge(from: edge(-T.curb), to: edge(T.curb), near: CGPoint(x: vanishing.x, y: size.height),
                            colors: [tone(0.24, 0.23, 0.3), tone(0.47, 0.38, 0.45)])]
        for sign in [-1.0, 1.0] {
            let near = CGPoint(x: sign < 0 ? 0 : size.width, y: vanishing.y)
            let pillars = sign * T.pillarLine
            wedges += [
                // Under the arcade: shop light spilling onto the floor.
                Wedge(from: edge(sign * T.curb), to: edge(pillars, T.arcadeHeight), near: near,
                      colors: [tone(0.66, 0.44, 0.3), tone(0.42, 0.3, 0.33)]),
                // The shophouse fronts above it, up to the roofline.
                Wedge(from: edge(pillars, T.arcadeHeight), to: edge(pillars, T.roof), near: near,
                      colors: [tone(0.78, 0.55, 0.5), tone(0.5, 0.37, 0.45)]),
                // A darker parapet along the roof.
                Wedge(from: edge(pillars, T.roof - 0.45), to: edge(pillars, T.roof), near: near,
                      colors: [tone(0.4, 0.27, 0.33), tone(0.36, 0.26, 0.32)]),
                // The arcade's ceiling edge.
                Wedge(from: edge(pillars, T.arcadeHeight), to: edge(pillars, T.arcadeHeight + 0.35), near: near,
                      colors: [tone(0.36, 0.26, 0.3), tone(0.36, 0.26, 0.3)]),
                // No parking: Taiwan's red curb line.
                Wedge(from: edge(sign * (T.curb - 0.07)), to: edge(sign * (T.curb + 0.07)), near: near,
                      colors: [tone(0.85, 0.22, 0.22), tone(0.6, 0.3, 0.35)])
            ]
        }
        // The sprites' dark outline along every edge that runs to the horizon.
        let lines = [-1.0, 1.0].flatMap { sign in
            [edge(sign * T.pillarLine, T.roof), edge(sign * T.pillarLine, T.arcadeHeight),
             edge(sign * T.pillarLine, T.arcadeHeight + 0.35), edge(sign * T.pillarLine, T.roof - 0.45)]
        }
        return DashStyle.render(size) { cg in
            for wedge in wedges {
                let path = CGMutablePath()
                path.addLines(between: [vanishing, wedge.from, wedge.to])
                path.closeSubpath()
                shade(cg, path, colors: wedge.colors, from: wedge.near, to: vanishing)
            }
            cg.setStrokeColor(Chrome.ink.cgColor)
            cg.setLineWidth(2.5)
            for point in lines {
                cg.move(to: vanishing)
                cg.addLine(to: point)
            }
            cg.strokePath()
        }
    }

    /// The dusk glow around the vanishing point, laid over everything far off.
    static func paintHaze(size: CGSize) -> SKTexture {
        DashStyle.render(size) { cg in
            let haze = UIColor(red: 1, green: 0.62, blue: 0.45, alpha: 1)
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                            colors: [haze.withAlphaComponent(0.5).cgColor,
                                                     haze.withAlphaComponent(0).cgColor] as CFArray,
                                            locations: nil) else { return }
            let radius = size.height / 2
            cg.scaleBy(x: size.width / size.height, y: 1)
            let center = CGPoint(x: radius, y: radius)
            cg.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center,
                                  endRadius: radius, options: [])
        }
    }

    /// Fills `path` with a gradient running from `from` to `to`.
    nonisolated private static func shade(_ cg: CGContext, _ path: CGPath, colors: [UIColor],
                                          from: CGPoint, to: CGPoint) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: colors.map(\.cgColor) as CFArray, locations: nil) else { return }
        cg.saveGState()
        cg.addPath(path)
        cg.clip()
        cg.drawLinearGradient(gradient, start: from, end: to, options: [])
        cg.restoreGState()
    }
}
