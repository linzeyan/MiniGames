import SpriteKit
import SwiftUI
import UIKit

enum Chrome {
    static let ink = UIColor(red: 0.11, green: 0.12, blue: 0.17, alpha: 1)
    static let outline: CGFloat = 2.5
    static let drop: CGFloat = 3

    enum Icon: CaseIterable {
        case heart, heartEmpty, clock, coin, star, flag, bolt, layers
    }

    static func numberFont(size: CGFloat) -> UIFont {
        rounded(size: size, weight: .heavy, tabular: true)
    }

    static func textFont(size: CGFloat) -> UIFont {
        rounded(size: size, weight: .bold, tabular: false)
    }

    private static func rounded(size: CGFloat, weight: UIFont.Weight, tabular: Bool) -> UIFont {
        var descriptor = UIFont.systemFont(ofSize: size, weight: weight).fontDescriptor
        descriptor = descriptor.withDesign(.rounded) ?? descriptor
        if tabular {
            descriptor = descriptor.addingAttributes([.featureSettings: [[
                UIFontDescriptor.FeatureKey.type: kNumberSpacingType,
                UIFontDescriptor.FeatureKey.selector: kMonospacedNumbersSelector
            ]]])
        }
        return UIFont(descriptor: descriptor, size: size)
    }

    static func text(_ string: String, font: UIFont, color: UIColor = .white) -> NSAttributedString {
        NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
    }

    static func label(_ string: String, font: UIFont, color: UIColor = .white) -> ChromeLabel {
        let label = ChromeLabel()
        label.attributedText = text(string, font: font, color: color)
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        return label
    }

    private struct PlateKey: Hashable {
        let width, height: CGFloat
        let radius: CGFloat?
        let fill: UIColor
    }

    private static var plates: [PlateKey: SKTexture] = [:]
    private static let plateLimit = 48

    static func plate(size: CGSize, fill: UIColor, radius: CGFloat? = nil) -> SKTexture {
        let key = PlateKey(width: size.width, height: size.height, radius: radius, fill: fill)
        if let cached = plates[key] { return cached }
        if plates.count >= plateLimit { plates.removeAll() }
        let made = drawPlate(size: size, fill: fill, radius: radius)
        plates[key] = made
        return made
    }

    private static func drawPlate(size: CGSize, fill: UIColor, radius: CGFloat?) -> SKTexture {
        let pad = outline + drop
        let canvas = CGSize(width: size.width + pad * 2, height: size.height + pad * 2)
        let image = UIGraphicsImageRenderer(size: canvas).image { context in
            let cg = context.cgContext
            let rect = CGRect(x: pad, y: pad, width: size.width, height: size.height)
            let corner = radius ?? min(size.height / 2, 22)
            cg.setFillColor(ink.cgColor)
            cg.addPath(UIBezierPath(roundedRect: rect.offsetBy(dx: 0, dy: drop), cornerRadius: corner).cgPath)
            cg.fillPath()
            let body = UIBezierPath(roundedRect: rect, cornerRadius: corner)
            cg.setFillColor(fill.cgColor)
            cg.addPath(body.cgPath)
            cg.fillPath()
            cg.saveGState()
            cg.addPath(body.cgPath)
            cg.clip()
            cg.setFillColor(UIColor(white: 1, alpha: 0.14).cgColor)
            cg.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * 0.42))
            cg.restoreGState()
            cg.setStrokeColor(ink.cgColor)
            cg.setLineWidth(outline)
            cg.addPath(body.cgPath)
            cg.strokePath()
        }
        return SKTexture(image: image)
    }

    static func plateNode(size: CGSize, fill: UIColor, radius: CGFloat? = nil) -> SKSpriteNode {
        let pad = outline + drop
        return SKSpriteNode(texture: plate(size: size, fill: fill, radius: radius),
                            size: CGSize(width: size.width + pad * 2, height: size.height + pad * 2))
    }

    private static var iconCache: [String: SKTexture] = [:]

    static func icon(_ kind: Icon, size: CGFloat) -> SKTexture {
        let key = "\(kind)-\(size)"
        if let cached = iconCache[key] { return cached }
        let pad = outline
        let canvas = CGSize(width: size + pad * 2, height: size + pad * 2)
        let image = UIGraphicsImageRenderer(size: canvas).image { context in
            let box = CGRect(x: pad, y: pad, width: size, height: size)
            let (path, fill) = shape(kind, in: box)
            let cg = context.cgContext
            cg.setFillColor(fill.cgColor)
            cg.addPath(path.cgPath)
            cg.fillPath()
            cg.saveGState()
            cg.addPath(path.cgPath)
            cg.clip()
            cg.setFillColor(UIColor(white: 1, alpha: kind == .heartEmpty ? 0 : 0.28).cgColor)
            cg.fillEllipse(in: CGRect(x: box.minX + size * 0.18, y: box.minY + size * 0.12,
                                      width: size * 0.34, height: size * 0.24))
            cg.restoreGState()
            detail(kind, in: box, context: cg)
            cg.setStrokeColor(ink.cgColor)
            cg.setLineWidth(outline)
            cg.setLineJoin(.round)
            cg.addPath(path.cgPath)
            cg.strokePath()
        }
        let texture = SKTexture(image: image)
        iconCache[key] = texture
        return texture
    }

    private static var pictures: [SKTexture: UIImage] = [:]

    /// A kit texture as an image for SwiftUI, read back from SpriteKit once.
    static func picture(_ texture: SKTexture) -> UIImage {
        if let made = pictures[texture] { return made }
        let made = UIImage(cgImage: texture.cgImage())
        pictures[texture] = made
        return made
    }

    static func iconNode(_ kind: Icon, size: CGFloat) -> SKSpriteNode {
        SKSpriteNode(texture: icon(kind, size: size),
                     size: CGSize(width: size + outline * 2, height: size + outline * 2))
    }

    private static func shape(_ kind: Icon, in box: CGRect) -> (UIBezierPath, UIColor) {
        switch kind {
        case .heart, .heartEmpty:
            let fill = kind == .heart ? UIColor(red: 0.95, green: 0.27, blue: 0.33, alpha: 1)
                                      : UIColor(white: 1, alpha: 0.28)
            return (heart(in: box), fill)
        case .clock:
            return (UIBezierPath(ovalIn: box.insetBy(dx: box.width * 0.04, dy: box.width * 0.04)),
                    UIColor(white: 0.98, alpha: 1))
        case .coin:
            return (UIBezierPath(ovalIn: box.insetBy(dx: box.width * 0.04, dy: box.width * 0.04)),
                    UIColor(red: 1, green: 0.78, blue: 0.2, alpha: 1))
        case .star:
            return (star(in: box), UIColor(red: 1, green: 0.82, blue: 0.25, alpha: 1))
        case .flag:
            return (polygon([(0.18, 0.96), (0.18, 0.06), (0.9, 0.26), (0.3, 0.5), (0.3, 0.96)], in: box),
                    UIColor(red: 0.98, green: 0.4, blue: 0.3, alpha: 1))
        case .bolt:
            return (polygon([(0.58, 0), (0.16, 0.56), (0.46, 0.56), (0.38, 1), (0.84, 0.4), (0.54, 0.4)], in: box),
                    UIColor(red: 1, green: 0.84, blue: 0.24, alpha: 1))
        case .layers:
            return (UIBezierPath(roundedRect: box.insetBy(dx: box.width * 0.1, dy: box.width * 0.1),
                                 cornerRadius: box.width * 0.16),
                    UIColor(red: 0.45, green: 0.78, blue: 0.98, alpha: 1))
        }
    }

    private static func point(_ fx: CGFloat, _ fy: CGFloat, in box: CGRect) -> CGPoint {
        CGPoint(x: box.minX + box.width * fx, y: box.minY + box.height * fy)
    }

    private static func polygon(_ points: [(CGFloat, CGFloat)], in box: CGRect) -> UIBezierPath {
        let path = UIBezierPath()
        for (index, corner) in points.enumerated() {
            let spot = point(corner.0, corner.1, in: box)
            if index == 0 { path.move(to: spot) } else { path.addLine(to: spot) }
        }
        path.close()
        return path
    }

    private static func heart(in box: CGRect) -> UIBezierPath {
        let side = box.width
        let path = UIBezierPath()
        path.move(to: point(0.5, 0.92, in: box))
        path.addCurve(to: point(0.04, 0.34, in: box),
                      controlPoint1: point(0.22, 0.74, in: box), controlPoint2: point(0.04, 0.56, in: box))
        path.addArc(withCenter: point(0.27, 0.3, in: box), radius: side * 0.23,
                    startAngle: .pi, endAngle: -0.25, clockwise: true)
        path.addArc(withCenter: point(0.73, 0.3, in: box), radius: side * 0.23,
                    startAngle: .pi + 0.25, endAngle: 0, clockwise: true)
        path.addCurve(to: point(0.5, 0.92, in: box),
                      controlPoint1: point(0.96, 0.56, in: box), controlPoint2: point(0.78, 0.74, in: box))
        path.close()
        return path
    }

    private static func star(in box: CGRect) -> UIBezierPath {
        let center = CGPoint(x: box.midX, y: box.midY + box.width * 0.04)
        let spikes = (0..<10).map { index -> CGPoint in
            let radius = index.isMultiple(of: 2) ? box.width * 0.5 : box.width * 0.22
            let angle = -CGFloat.pi / 2 + CGFloat(index) * .pi / 5
            return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
        }
        let path = UIBezierPath()
        path.move(to: spikes[0])
        spikes.dropFirst().forEach { path.addLine(to: $0) }
        path.close()
        return path
    }

    private static func detail(_ kind: Icon, in box: CGRect, context cg: CGContext) {
        let side = box.width
        cg.setStrokeColor(ink.cgColor)
        cg.setLineCap(.round)
        switch kind {
        case .clock:
            cg.setLineWidth(outline)
            cg.move(to: CGPoint(x: box.midX, y: box.midY))
            cg.addLine(to: CGPoint(x: box.midX, y: box.minY + side * 0.24))
            cg.move(to: CGPoint(x: box.midX, y: box.midY))
            cg.addLine(to: CGPoint(x: box.midX + side * 0.2, y: box.midY))
            cg.strokePath()
        case .coin:
            cg.setLineWidth(outline * 0.8)
            cg.strokeEllipse(in: box.insetBy(dx: side * 0.22, dy: side * 0.22))
        case .layers:
            cg.setLineWidth(outline * 0.8)
            for fraction in [0.37, 0.63] {
                cg.move(to: point(0.1, fraction, in: box))
                cg.addLine(to: point(0.9, fraction, in: box))
            }
            cg.strokePath()
        default:
            break
        }
    }

    static func shadow(width: CGFloat, height: CGFloat? = nil, alpha: CGFloat = 0.24) -> SKSpriteNode {
        let tall = height ?? width * 0.26
        let key = "shadow"
        let texture = iconCache[key] ?? {
            let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { context in
                let colors = [ink.withAlphaComponent(1).cgColor, ink.withAlphaComponent(0).cgColor] as CFArray
                let space = CGColorSpaceCreateDeviceRGB()
                guard let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0.55, 1]) else {
                    return
                }
                context.cgContext.drawRadialGradient(gradient, startCenter: CGPoint(x: 32, y: 32), startRadius: 0,
                                                     endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
            }
            let made = SKTexture(image: image)
            iconCache[key] = made
            return made
        }()
        let node = SKSpriteNode(texture: texture, size: CGSize(width: width, height: tall))
        node.alpha = alpha
        node.name = "contactShadow"
        return node
    }

    static func banner(_ string: String, fill: UIColor, at position: CGPoint, duration: TimeInterval) -> SKNode {
        let font = textFont(size: 22)
        let label = Chrome.label(string, font: font)
        let size = CGSize(width: max(140, label.frame.width + 44), height: 48)
        let banner = plateNode(size: size, fill: fill)
        label.position = CGPoint(x: 0, y: 0)
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 500
        if UIAccessibility.isReduceMotionEnabled {
            banner.alpha = 0
            banner.run(.sequence([.fadeIn(withDuration: 0.15), .wait(forDuration: duration),
                                  .fadeOut(withDuration: 0.2), .removeFromParent()]))
        } else {
            banner.alpha = 0
            banner.setScale(0.96)
            let enter = SKAction.group([.fadeIn(withDuration: 0.18), .scale(to: 1, duration: 0.18)])
            enter.timingMode = .easeOut
            let exit = SKAction.group([.fadeOut(withDuration: 0.22), .moveBy(x: 0, y: 6, duration: 0.22)])
            exit.timingMode = .easeOut
            banner.run(.sequence([enter, .wait(forDuration: duration), exit, .removeFromParent()]))
        }
        return banner
    }
}

final class ChromePlate: SKNode {
    private let fill: UIColor
    private let font: UIFont
    private let height: CGFloat
    private let minWidth: CGFloat
    private let icon: SKSpriteNode?
    private let label = ChromeLabel()
    private var plate: SKSpriteNode?
    private var plateWidth: CGFloat = 0
    private(set) var align: SKLabelHorizontalAlignmentMode

    init(icon kind: Chrome.Icon? = nil, fill: UIColor, height: CGFloat = 40, minWidth: CGFloat = 0,
         fontSize: CGFloat = 22, align: SKLabelHorizontalAlignmentMode = .left) {
        self.fill = fill
        self.height = height
        self.minWidth = minWidth
        self.align = align
        font = Chrome.numberFont(size: fontSize)
        icon = kind.map { Chrome.iconNode($0, size: height * 0.56) }
        super.init()
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .left
        label.zPosition = 2
        addChild(label)
        if let icon {
            icon.zPosition = 2
            addChild(icon)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var text: String = "" {
        didSet { if text != oldValue { layout() } }
    }

    var textColor: UIColor = .white {
        didSet { layout() }
    }

    var size: CGSize { CGSize(width: plateWidth, height: height) }

    private func layout() {
        label.attributedText = Chrome.text(text, font: font, color: textColor)
        let gap: CGFloat = 8
        let side: CGFloat = 14
        let iconWidth = icon.map { $0.size.width + gap } ?? 0
        let width = max(minWidth, ceil((side * 2 + iconWidth + label.frame.width) / 8) * 8)
        if width != plateWidth {
            plate?.removeFromParent()
            let node = Chrome.plateNode(size: CGSize(width: width, height: height), fill: fill)
            node.zPosition = 0
            addChild(node)
            plate = node
            plateWidth = width
        }
        let originX: CGFloat = switch align {
        case .left: 0
        case .right: -width
        default: -width / 2
        }
        plate?.position = CGPoint(x: originX + width / 2, y: 0)
        let contentWidth = iconWidth + label.frame.width
        var x = originX + (width - contentWidth) / 2
        if let icon {
            icon.position = CGPoint(x: x + icon.size.width / 2, y: 0)
            x += icon.size.width + gap
        }
        label.position = CGPoint(x: x, y: 0)
    }
}

extension SKNode {
    @discardableResult
    func addContactShadow(width: CGFloat, below offset: CGFloat, alpha: CGFloat = 0.24) -> SKSpriteNode {
        childNode(withName: "contactShadow")?.removeFromParent()
        let shadow = Chrome.shadow(width: width, alpha: alpha)
        shadow.position = CGPoint(x: 0, y: -offset)
        shadow.zPosition = -1
        addChild(shadow)
        return shadow
    }
}

extension GameID {
    var plateColor: UIColor { UIColor(accentColors[1]) }
    var plateAccent: UIColor { UIColor(accentColors[0]) }
}
