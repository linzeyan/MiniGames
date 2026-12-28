import SpriteKit
import UIKit

enum RooftopArt {
    static let steel = UIColor(red: 0.27, green: 0.31, blue: 0.36, alpha: 1)
    static let haze = UIColor(red: 0.66, green: 0.77, blue: 0.88, alpha: 1)

    private static func draw(_ size: CGSize, hazed: Bool = false, _ body: (CGContext) -> Void) -> SKTexture {
        RooftopStyle.render(size) { context in
            body(context)
            guard hazed else { return }
            context.setBlendMode(.sourceAtop)
            context.setFillColor(haze.withAlphaComponent(0.4).cgColor)
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    private static func fill(_ context: CGContext, _ color: UIColor, _ rect: CGRect) {
        context.setFillColor(color.cgColor)
        context.fill(rect)
    }

    /// The sprites' dark outline around a texture's drawn shape.
    private static func outline(_ context: CGContext, _ rect: CGRect, width: CGFloat = 2) {
        context.setStrokeColor(Chrome.ink.cgColor)
        context.setLineWidth(width)
        context.stroke(rect.insetBy(dx: width / 2, dy: width / 2))
    }

    private static func cropped(_ name: String, _ rect: CGRect) -> SKTexture {
        let source = SKTexture(imageNamed: name)
        let side = source.size()
        let unit = CGRect(x: rect.minX / side.width, y: 1 - rect.maxY / side.height,
                          width: rect.width / side.width, height: rect.height / side.height)
        return SKTexture(rect: unit, in: source)
    }

    static let obstacles: [RooftopRules.ObstacleKind: SKTexture] = [
        .tank: cropped("rooftop_tank", CGRect(x: 0, y: 42, width: 256, height: 171)),
        .aircon: cropped("rooftop_ac", CGRect(x: 0, y: 7, width: 192, height: 177)),
        .plants: cropped("rooftop_plants", CGRect(x: 0, y: 4, width: 192, height: 183)),
        .laundry: cropped("dash_laundry", CGRect(x: 20, y: 3, width: 152, height: 69)),
        .quilt: cropped("rooftop_quilt", CGRect(x: 30, y: 40, width: 228, height: 155))
    ]

    static let cageWindow = draw(CGSize(width: 48, height: 56)) { context in
        fill(context, UIColor(red: 0.2, green: 0.25, blue: 0.31, alpha: 1), CGRect(x: 4, y: 6, width: 40, height: 42))
        fill(context, UIColor(red: 0.47, green: 0.6, blue: 0.69, alpha: 1), CGRect(x: 7, y: 9, width: 16, height: 36))
        fill(context, UIColor(red: 0.42, green: 0.55, blue: 0.64, alpha: 1), CGRect(x: 25, y: 9, width: 16, height: 36))
        fill(context, UIColor(red: 0.86, green: 0.62, blue: 0.55, alpha: 1), CGRect(x: 25, y: 9, width: 9, height: 30))
        let iron = UIColor(red: 0.33, green: 0.4, blue: 0.42, alpha: 1)
        fill(context, iron, CGRect(x: 0, y: 2, width: 48, height: 3))
        for bar in stride(from: CGFloat(1), to: 48, by: 5.2) {
            fill(context, iron, CGRect(x: bar, y: 2, width: 1.8, height: 48))
        }
        fill(context, iron, CGRect(x: 0, y: 18, width: 48, height: 1.6))
        fill(context, iron, CGRect(x: 0, y: 34, width: 48, height: 1.6))
        fill(context, iron, CGRect(x: 0, y: 48, width: 48, height: 4))
        context.setFillColor(UIColor(red: 0.36, green: 0.6, blue: 0.36, alpha: 1).cgColor)
        context.fillEllipse(in: CGRect(x: 6, y: 41, width: 9, height: 8))
        context.fillEllipse(in: CGRect(x: 30, y: 42, width: 8, height: 7))
        fill(context, UIColor(white: 0, alpha: 0.18), CGRect(x: 2, y: 52, width: 44, height: 4))
        outline(context, CGRect(x: 0, y: 2, width: 48, height: 50))
    }

    static let plainWindow = draw(CGSize(width: 40, height: 48)) { context in
        fill(context, UIColor(white: 0.93, alpha: 1), CGRect(x: 0, y: 0, width: 40, height: 48))
        fill(context, UIColor(red: 0.42, green: 0.55, blue: 0.64, alpha: 1), CGRect(x: 3, y: 3, width: 34, height: 40))
        fill(context, UIColor(red: 0.95, green: 0.88, blue: 0.62, alpha: 1), CGRect(x: 3, y: 3, width: 12, height: 40))
        fill(context, UIColor(white: 0.93, alpha: 1), CGRect(x: 19, y: 3, width: 2, height: 40))
        fill(context, UIColor(white: 0, alpha: 0.2), CGRect(x: 0, y: 43, width: 40, height: 5))
        outline(context, CGRect(x: 0, y: 0, width: 40, height: 48))
    }

    static let aircon = draw(CGSize(width: 34, height: 28)) { context in
        fill(context, steel, CGRect(x: 4, y: 22, width: 3, height: 6))
        fill(context, steel, CGRect(x: 27, y: 22, width: 3, height: 6))
        fill(context, UIColor(white: 0.9, alpha: 1), CGRect(x: 0, y: 0, width: 34, height: 23))
        fill(context, UIColor(white: 0.7, alpha: 1), CGRect(x: 0, y: 20, width: 34, height: 3))
        context.setFillColor(UIColor(white: 0.45, alpha: 1).cgColor)
        context.fillEllipse(in: CGRect(x: 4, y: 3, width: 16, height: 16))
        context.setFillColor(UIColor(white: 0.75, alpha: 1).cgColor)
        context.fillEllipse(in: CGRect(x: 9, y: 8, width: 6, height: 6))
        fill(context, UIColor(white: 0.6, alpha: 1), CGRect(x: 24, y: 5, width: 6, height: 2))
        fill(context, UIColor(white: 0.6, alpha: 1), CGRect(x: 24, y: 10, width: 6, height: 2))
        outline(context, CGRect(x: 0, y: 0, width: 34, height: 23), width: 1.6)
    }

    /// Vertical shop signs with real names, lit boxes in the sprites' outline.
    static let signs: [SKTexture] = [
        ("西藥房", UIColor(red: 0.86, green: 0.2, blue: 0.18, alpha: 1), UIColor(white: 0.98, alpha: 1)),
        ("補習班", UIColor(red: 0.98, green: 0.82, blue: 0.2, alpha: 1),
         UIColor(red: 0.75, green: 0.14, blue: 0.12, alpha: 1)),
        ("診所", UIColor(red: 0.16, green: 0.38, blue: 0.7, alpha: 1), UIColor(white: 0.98, alpha: 1)),
        ("當舖", UIColor(white: 0.97, alpha: 1), UIColor(red: 0.12, green: 0.45, blue: 0.3, alpha: 1))
    ].map { name, panel, mark in
        draw(CGSize(width: 30, height: 120)) { context in
            fill(context, steel, CGRect(x: 0, y: 0, width: 30, height: 120))
            fill(context, panel, CGRect(x: 2, y: 2, width: 26, height: 116))
            fill(context, UIColor(white: 0, alpha: 0.14), CGRect(x: 2, y: 104, width: 26, height: 14))
            let font = UIFont.systemFont(ofSize: 21, weight: .black)
            let pitch = min(30, 104 / CGFloat(name.count))
            let start = 6 + (104 - pitch * CGFloat(name.count)) / 2
            for (row, character) in name.enumerated() {
                let glyph = NSAttributedString(string: String(character),
                                               attributes: [.font: font, .foregroundColor: mark])
                let size = glyph.size()
                let top = start + CGFloat(row) * pitch + (pitch - size.height) / 2
                glyph.draw(at: CGPoint(x: 15 - size.width / 2, y: top))
            }
            outline(context, CGRect(x: 0, y: 0, width: 30, height: 120))
        }
    }

    static let clothesline = draw(CGSize(width: 60, height: 30)) { context in
        fill(context, steel, CGRect(x: 0, y: 2, width: 60, height: 2))
        let shirts = [UIColor(red: 0.95, green: 0.55, blue: 0.3, alpha: 1),
                      UIColor(red: 0.45, green: 0.68, blue: 0.9, alpha: 1),
                      UIColor(white: 0.97, alpha: 1)]
        for (index, color) in shirts.enumerated() {
            let left = 14 + CGFloat(index) * 15
            fill(context, color, CGRect(x: left, y: 4, width: 11, height: 18 - CGFloat(index % 2) * 6))
            fill(context, color, CGRect(x: left - 2, y: 4, width: 15, height: 5))
        }
    }

    static let raisedTank = draw(CGSize(width: 56, height: 104), hazed: true) { context in
        let frame = UIColor(red: 0.55, green: 0.42, blue: 0.38, alpha: 1)
        fill(context, frame, CGRect(x: 6, y: 50, width: 4, height: 54))
        fill(context, frame, CGRect(x: 46, y: 50, width: 4, height: 54))
        fill(context, frame, CGRect(x: 4, y: 48, width: 48, height: 4))
        fill(context, frame, CGRect(x: 6, y: 76, width: 44, height: 3))
        context.setStrokeColor(frame.cgColor)
        context.setLineWidth(2)
        context.strokeLineSegments(between: [CGPoint(x: 8, y: 52), CGPoint(x: 48, y: 102),
                                             CGPoint(x: 48, y: 52), CGPoint(x: 8, y: 102)])
        fill(context, UIColor(red: 0.8, green: 0.84, blue: 0.87, alpha: 1), CGRect(x: 8, y: 10, width: 40, height: 38))
        fill(context, UIColor(red: 0.92, green: 0.94, blue: 0.96, alpha: 1), CGRect(x: 14, y: 10, width: 8, height: 38))
        fill(context, UIColor(red: 0.64, green: 0.69, blue: 0.73, alpha: 1),
             CGRect(x: 38, y: 10, width: 10, height: 38))
        for band in [20, 32] {
            fill(context, UIColor(red: 0.6, green: 0.65, blue: 0.69, alpha: 1),
                 CGRect(x: 8, y: CGFloat(band), width: 40, height: 2))
        }
        context.setFillColor(UIColor(red: 0.72, green: 0.76, blue: 0.8, alpha: 1).cgColor)
        context.fillEllipse(in: CGRect(x: 8, y: 2, width: 40, height: 16))
        fill(context, UIColor(red: 0.55, green: 0.6, blue: 0.64, alpha: 1), CGRect(x: 24, y: 0, width: 8, height: 5))
    }

    static let antenna = draw(CGSize(width: 44, height: 90), hazed: true) { context in
        fill(context, steel, CGRect(x: 21, y: 10, width: 2.4, height: 80))
        for (top, half) in [(12.0, 18.0), (26.0, 14.0), (40.0, 10.0)] {
            fill(context, steel, CGRect(x: 22 - half, y: top, width: half * 2, height: 1.8))
            for tooth in stride(from: 22 - half, through: 22 + half, by: 6) {
                fill(context, steel, CGRect(x: tooth, y: top - 4, width: 1.4, height: 4))
            }
        }
        context.setStrokeColor(steel.withAlphaComponent(0.7).cgColor)
        context.setLineWidth(1)
        context.strokeLineSegments(between: [CGPoint(x: 22, y: 30), CGPoint(x: 2, y: 90),
                                             CGPoint(x: 22, y: 30), CGPoint(x: 42, y: 90)])
    }

    static let backCoop = draw(CGSize(width: 96, height: 96), hazed: true) { _ in
        UIImage(named: "rooftop_coop")?.draw(in: CGRect(x: 0, y: 0, width: 96, height: 96))
    }

    static let ribs = draw(CGSize(width: 36, height: 8)) { context in
        for rib in 0..<6 {
            fill(context, UIColor(white: rib % 2 == 0 ? 1 : 0, alpha: rib % 2 == 0 ? 0.16 : 0.14),
                 CGRect(x: CGFloat(rib) * 6, y: 0, width: 6, height: 8))
        }
    }

    static let shadow = draw(CGSize(width: 32, height: 8)) { context in
        context.setFillColor(UIColor(white: 0, alpha: 0.22).cgColor)
        context.fillEllipse(in: CGRect(x: 0, y: 0, width: 32, height: 8))
    }
}
