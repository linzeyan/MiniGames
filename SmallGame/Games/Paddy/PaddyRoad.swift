import UIKit

/// The paths' dirt track, painted once per map into one image: an uneven dark
/// shoulder, grained earth with pebbles, two faint ruts and grass tufts
/// leaning over the edges. All the randomness comes from the map's id.
nonisolated enum PaddyRoad {
    private enum T {
        static let shoulder: CGFloat = 0.84
        static let dirt: CGFloat = 0.72
        static let rut: CGFloat = 0.13
        static let pebblesPerCell: CGFloat = 10
        static let tuftsPerCell: CGFloat = 2.2
    }

    private typealias Segment = (CGPoint, CGPoint)

    static func image(lines: [[CGPoint]], size: CGSize, cell: CGFloat, seed: String) -> UIImage {
        var rng = Mix(seed)
        let road = CGMutablePath()
        for line in lines where !line.isEmpty { road.addLines(between: line) }
        let segments = lines.flatMap { line in zip(line, line.dropFirst()).map { ($0, $1) } }
        let edge = road.copy(strokingWithWidth: cell * T.dirt, lineCap: .round, lineJoin: .round, miterLimit: 1)
        let coarse = grain(size: size, step: cell * 0.45, rng: &rng)
        let fine = grain(size: size, step: cell * 0.12, rng: &rng)
        let earth = PaddyStyle.path
        let rim = PaddyStyle.pathEdge
        return UIGraphicsImageRenderer(size: size).image { context in
            let cg = context.cgContext
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: cell * 0.04), blur: cell * 0.2,
                         color: UIColor(white: 0, alpha: 0.4).cgColor)
            stroke(cg, road, width: cell * T.shoulder, color: rim.withAlphaComponent(0.4))
            cg.restoreGState()
            for spot in edgeSpots(segments, cell: cell, perCell: 16, rng: &rng) {
                let radius = cell * rng.in(0.035...0.085)
                cg.setFillColor(rim.withAlphaComponent(rng.in(0.3...0.55)).cgColor)
                let out = cell * rng.in(0...0.05)
                cg.fillEllipse(in: CGRect(x: spot.at.x - spot.inward.x * out - radius,
                                          y: spot.at.y - spot.inward.y * out - radius,
                                          width: radius * 2, height: radius * 2))
            }
            stroke(cg, road, width: cell * T.dirt, color: mix(earth, rim, 0.35))
            cg.saveGState()
            cg.setShadow(offset: .zero, blur: cell * 0.1, color: earth.cgColor)
            stroke(cg, road, width: cell * T.dirt * 0.78, color: earth)
            cg.restoreGState()
            cg.saveGState()
            cg.addPath(edge)
            cg.clip()
            cg.interpolationQuality = .high
            let bounds = CGRect(origin: .zero, size: size)
            if let coarse { cg.setAlpha(0.22); cg.draw(coarse.image, in: coarse.rect) }
            if let fine { cg.setAlpha(0.14); cg.draw(fine.image, in: fine.rect) }
            cg.setAlpha(1)
            ruts(cg, road, cell: cell, color: rim.withAlphaComponent(0.11), bounds: bounds)
            pebbles(cg, segments, cell: cell, rng: &rng)
            cg.restoreGState()
            for spot in edgeSpots(segments, cell: cell, perCell: T.tuftsPerCell, rng: &rng) {
                tuft(cg, at: spot.at, inward: spot.inward, cell: cell, rng: &rng)
            }
        }
    }

    private static func stroke(_ cg: CGContext, _ path: CGPath, width: CGFloat, color: UIColor) {
        cg.addPath(path)
        cg.setLineWidth(width)
        cg.setStrokeColor(color.cgColor)
        cg.strokePath()
    }

    private static func ruts(_ cg: CGContext, _ road: CGPath, cell: CGFloat, color: UIColor, bounds: CGRect) {
        let line = cell * 0.07
        cg.beginTransparencyLayer(in: bounds, auxiliaryInfo: nil)
        stroke(cg, road, width: cell * T.rut * 2 + line, color: color)
        cg.setBlendMode(.clear)
        stroke(cg, road, width: cell * T.rut * 2 - line, color: .black)
        cg.setBlendMode(.normal)
        cg.endTransparencyLayer()
    }

    private static func pebbles(_ cg: CGContext, _ segments: [Segment], cell: CGFloat, rng: inout Mix) {
        let dark = PaddyStyle.pathEdge
        let light = PaddyStyle.cream
        for (from, to) in segments {
            let length = hypot(to.x - from.x, to.y - from.y)
            guard length > 0 else { continue }
            let along = CGPoint(x: (to.x - from.x) / length, y: (to.y - from.y) / length)
            for _ in 0..<Int(length / cell * T.pebblesPerCell) {
                let t = rng.in(0...1) * length
                let side = rng.in(-1...1) * cell * T.dirt * 0.45
                let center = CGPoint(x: from.x + along.x * t - along.y * side, y: from.y + along.y * t + along.x * side)
                let radius = cell * rng.in(0.012...0.04)
                let isLight = rng.in(0...1) < 0.3
                cg.setFillColor((isLight ? light : dark).withAlphaComponent(rng.in(0.35...0.65)).cgColor)
                cg.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius * 0.75,
                                          width: radius * 2, height: radius * 1.5))
            }
        }
    }

    private static func tuft(_ cg: CGContext, at base: CGPoint, inward: CGPoint, cell: CGFloat, rng: inout Mix) {
        let blades = (0..<Int(rng.in(6...10))).map { _ -> (CGPoint, CGPoint) in
            let angle = atan2(inward.y, inward.x) + rng.in(-0.95...0.95)
            let length = cell * rng.in(0.09...0.19)
            let root = CGPoint(x: base.x - inward.x * cell * 0.05 + rng.in(-1...1) * cell * 0.06,
                               y: base.y - inward.y * cell * 0.05 + rng.in(-1...1) * cell * 0.06)
            let tip = CGPoint(x: root.x + cos(angle) * length, y: root.y + sin(angle) * length)
            return (root, tip)
        }
        let grass = UIColor(red: 0.42, green: 0.62, blue: 0.2, alpha: 1)
        for (width, color) in [(cell * 0.035, PaddyStyle.pathEdge), (cell * 0.022, grass)] {
            for (root, tip) in blades {
                cg.move(to: root)
                cg.addQuadCurve(to: tip, control: CGPoint(x: (root.x + tip.x) / 2 + (tip.y - root.y) * 0.2,
                                                          y: (root.y + tip.y) / 2 - (tip.x - root.x) * 0.2))
            }
            cg.setLineWidth(width)
            cg.setStrokeColor(color.cgColor)
            cg.strokePath()
        }
    }

    /// Points on the road's two edges that no other stretch of road covers,
    /// with the direction pointing back into the road.
    private static func edgeSpots(_ segments: [Segment], cell: CGFloat, perCell: CGFloat,
                                  rng: inout Mix) -> [(at: CGPoint, inward: CGPoint)] {
        let half = cell * T.dirt / 2
        var spots: [(at: CGPoint, inward: CGPoint)] = []
        for (from, to) in segments {
            let length = hypot(to.x - from.x, to.y - from.y)
            guard length > 0 else { continue }
            let along = CGPoint(x: (to.x - from.x) / length, y: (to.y - from.y) / length)
            for _ in 0..<Int(length / cell * perCell) {
                let t = rng.in(0...1) * length
                let side: CGFloat = rng.in(0...1) < 0.5 ? -1 : 1
                let normal = CGPoint(x: -along.y * side, y: along.x * side)
                let at = CGPoint(x: from.x + along.x * t + normal.x * half, y: from.y + along.y * t + normal.y * half)
                guard segments.allSatisfy({ distance(at, $0) >= half - 0.5 }) else { continue }
                spots.append((at, CGPoint(x: -normal.x, y: -normal.y)))
            }
        }
        return spots
    }

    private static func distance(_ point: CGPoint, _ segment: Segment) -> CGFloat {
        let (from, to) = segment
        let dx = to.x - from.x, dy = to.y - from.y
        let span = dx * dx + dy * dy
        let t = span == 0 ? 0 : max(0, min(1, ((point.x - from.x) * dx + (point.y - from.y) * dy) / span))
        return hypot(point.x - from.x - dx * t, point.y - from.y - dy * t)
    }

    /// Value noise: one random earth tone per `step`, drawn upscaled so the
    /// interpolation smooths it.
    private static func grain(size: CGSize, step: CGFloat, rng: inout Mix) -> (image: CGImage, rect: CGRect)? {
        let width = Int((size.width / step).rounded(.up)) + 1
        let height = Int((size.height / step).rounded(.up)) + 1
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for index in 0..<(width * height) {
            let t = rng.in(0...1)
            bytes[index * 4] = UInt8(255 * (0.45 + 0.43 * t))
            bytes[index * 4 + 1] = UInt8(255 * (0.33 + 0.43 * t))
            bytes[index * 4 + 2] = UInt8(255 * (0.19 + 0.37 * t))
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true,
                                  intent: .defaultIntent) else { return nil }
        return (image, CGRect(x: 0, y: 0, width: CGFloat(width) * step, height: CGFloat(height) * step))
    }

    private static func mix(_ from: UIColor, _ to: UIColor, _ t: CGFloat) -> UIColor {
        let start = rgb(from), end = rgb(to)
        return UIColor(red: start[0] + (end[0] - start[0]) * t, green: start[1] + (end[1] - start[1]) * t,
                       blue: start[2] + (end[2] - start[2]) * t, alpha: 1)
    }

    private static func rgb(_ color: UIColor) -> [CGFloat] {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue]
    }

    /// splitmix64 seeded with the FNV-1a hash of a string, so a map's road
    /// looks the same on every launch (Swift's `hashValue` is per-process).
    struct Mix {
        private var state: UInt64

        init(_ seed: String) {
            state = seed.utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
        }

        mutating func next() -> UInt64 {
            state &+= 0x9e37_79b9_7f4a_7c15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xbf58_476d_1ce4_e5b9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94d0_49bb_1331_11eb
            return mixed ^ (mixed >> 31)
        }

        mutating func `in`(_ range: ClosedRange<CGFloat>) -> CGFloat {
            range.lowerBound + CGFloat(Double(next() >> 11) / Double(1 << 53)) * (range.upperBound - range.lowerBound)
        }
    }
}
