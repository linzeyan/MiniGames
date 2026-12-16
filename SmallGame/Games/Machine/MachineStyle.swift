import SpriteKit
import UIKit

enum MachineStyle {
    static let font = "ChalkboardSE-Bold"
    static let pegboard = color(0xC9A27A)
    static let pegHole = color(0x6E4E33)
    static let frame = color(0x8A6440)
    static let iron = color(0x3B4148)
    static let bolt = color(0x9AA3AD)
    static let glass = color(0xD8EEF2)
    static let pink = color(0xE2457A)
    static let chalk = color(0xF3F1E7)
    static let desk = color(0x23262A)
    static let slate = color(0x2E4B3C)
    static let wood = color(0xE7C38A)
    static let woodEdge = color(0x9C6B35)
    static let red = color(0xD9534F)
    static let blue = color(0x4F8FBF)
    static let rubber = color(0x2F3237)
    static let yellow = color(0xF2C14E)
    static let water = color(0xBFE3EA)
    static let steel = color(0xC9CED6)
    static let miss = color(0xE25C4A)

    static func color(_ hex: Int, alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    static func name(_ kind: MachineRules.Kind) -> String {
        switch kind {
        case .ramp: String(localized: "machine.part.ramp")
        case .longRamp: String(localized: "machine.part.longRamp")
        case .spring: String(localized: "machine.part.spring")
        case .belt: String(localized: "machine.part.belt")
        case .fan: String(localized: "machine.part.fan")
        case .funnel: String(localized: "machine.part.funnel")
        case .dominoes: String(localized: "machine.part.dominoes")
        case .seesaw: String(localized: "machine.part.seesaw")
        case .tube: String(localized: "machine.part.tube")
        case .gate: String(localized: "machine.part.gate")
        case .block, .beaker, .hopper: ""
        }
    }

    static func intro(_ kind: MachineRules.Kind) -> String {
        switch kind {
        case .ramp: String(localized: "machine.intro.ramp")
        case .longRamp: String(localized: "machine.intro.longRamp")
        case .spring: String(localized: "machine.intro.spring")
        case .belt: String(localized: "machine.intro.belt")
        case .fan: String(localized: "machine.intro.fan")
        case .funnel: String(localized: "machine.intro.funnel")
        case .dominoes: String(localized: "machine.intro.dominoes")
        case .seesaw: String(localized: "machine.intro.seesaw")
        case .tube: String(localized: "machine.intro.tube")
        case .gate: String(localized: "machine.intro.gate")
        case .block, .beaker, .hopper: ""
        }
    }

    static func label(_ text: String, size: CGFloat, color: UIColor = chalk) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: font)
        label.text = text
        label.fontSize = size
        label.fontColor = color
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        return label
    }

    static func shape(_ path: CGPath, fill: UIColor = .clear, stroke: UIColor = .clear,
                      width: CGFloat = 0) -> SKShapeNode {
        let node = SKShapeNode(path: path)
        node.fillColor = fill
        node.strokeColor = stroke
        node.lineWidth = width
        node.lineCap = .round
        node.lineJoin = .round
        node.isAntialiased = true
        return node
    }

    static func line(_ from: CGPoint, _ to: CGPoint, color: UIColor, width: CGFloat) -> SKShapeNode {
        let path = CGMutablePath()
        path.move(to: from)
        path.addLine(to: to)
        return shape(path, stroke: color, width: width)
    }

    static func box(_ rect: CGRect, radius: CGFloat, fill: UIColor, stroke: UIColor = .clear,
                    width: CGFloat = 0) -> SKShapeNode {
        shape(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil), fill: fill,
              stroke: stroke, width: width)
    }

    static func disc(_ center: CGPoint, _ radius: CGFloat, fill: UIColor, stroke: UIColor = .clear,
                     width: CGFloat = 0) -> SKShapeNode {
        shape(CGPath(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2,
                                       height: radius * 2), transform: nil), fill: fill, stroke: stroke, width: width)
    }

    static func ball(cell: CGFloat) -> SKNode {
        let radius = CGFloat(MachineRules.ballRadius) * cell
        let node = SKNode()
        node.addChild(disc(.zero, radius, fill: steel, stroke: color(0x5A6069), width: 1.5))
        node.addChild(disc(CGPoint(x: radius * 0.2, y: -radius * 0.25), radius * 0.55, fill: color(0xAEB4BD)))
        node.addChild(disc(CGPoint(x: -radius * 0.32, y: radius * 0.34), radius * 0.26, fill: .white))
        node.zPosition = 6
        return node
    }

    static func symbol(_ name: String, size: CGFloat, color: UIColor) -> SKSpriteNode {
        let config = UIImage.SymbolConfiguration(pointSize: size, weight: .bold)
        guard let symbol = UIImage(systemName: name, withConfiguration: config)?
            .withTintColor(color, renderingMode: .alwaysOriginal) else { return SKSpriteNode() }
        let image = UIGraphicsImageRenderer(size: symbol.size).image { _ in symbol.draw(at: .zero) }
        return SKSpriteNode(texture: SKTexture(image: image), size: symbol.size)
    }
}
