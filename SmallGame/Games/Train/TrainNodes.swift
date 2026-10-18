import SpriteKit
import UIKit

/// Textures and node factories for the cane train.
enum TrainStyle {
    private static let engine = SKTexture(imageNamed: "train_engine")
    private static let car = SKTexture(imageNamed: "train_car")
    private static let cane = SKTexture(imageNamed: "item_cane")
    private static let popsicle = SKTexture(imageNamed: "item_popsicle")

    /// A quarter longer than a cell, so the slim engine reads as the one
    /// pulling; it rides over the first car's end.
    static func makeEngine(cell: CGFloat) -> SKSpriteNode {
        let node = SKSpriteNode(texture: engine, size: CGSize(width: cell * 1.25, height: cell * 1.25))
        node.zPosition = 3
        return node
    }

    /// A touch shorter than a cell, leaving a coupling gap between cars.
    static func makeCar(cell: CGFloat) -> SKSpriteNode {
        let node = SKSpriteNode(texture: car, size: CGSize(width: cell * 0.94, height: cell * 0.94))
        node.zPosition = 2
        return node
    }

    /// A bundle of cane, swelling gently so it's found at a glance.
    static func makeCane(cell: CGFloat, at position: CGPoint) -> SKSpriteNode {
        let node = SKSpriteNode(texture: cane, size: CGSize(width: cell * 0.9, height: cell * 0.9))
        node.position = position
        node.zPosition = 1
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
        node.setScale(0)
        node.run(.sequence([.scale(to: 1.25, duration: 0.16), .scale(to: 1, duration: 0.1)]))
        return node
    }

    /// The dirt yard the train runs in, `columns` by `rows` cells from
    /// `origin`: faintly checkered plots so a cell reads at a glance, inside
    /// a raised bank — the edge that derails it.
    static func field(columns: Int, rows: Int, cell: CGFloat, origin: CGPoint) -> SKNode {
        let size = CGSize(width: CGFloat(columns) * cell, height: CGFloat(rows) * cell)
        // Near opaque: the backdrop's cane leaves reach in from the sides and
        // would clutter the track; a trace of them keeps it from looking flat.
        let light = UIColor(red: 0.76, green: 0.6, blue: 0.42, alpha: 0.9)
        let dark = UIColor(red: 0.7, green: 0.54, blue: 0.37, alpha: 0.9)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            for row in 0..<rows {
                for column in 0..<columns {
                    ((row + column) % 2 == 0 ? light : dark).setFill()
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
        let bank = SKShapeNode(rect: CGRect(origin: origin, size: size).insetBy(dx: -4, dy: -4), cornerRadius: 6)
        bank.fillColor = .clear
        bank.strokeColor = UIColor(red: 0.42, green: 0.29, blue: 0.17, alpha: 1)
        bank.lineWidth = 6
        bank.zPosition = -4
        yard.addChild(bank)
        return yard
    }

    static func pill(_ rect: CGRect) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: rect.height / 2)
        pill.fillColor = UIColor(white: 0, alpha: 0.35)
        pill.strokeColor = .clear
        pill.zPosition = 10
        return pill
    }

    /// Center-screen announcement (opening hint, derailed, full field) on a pill.
    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval) -> SKNode {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = text
        label.fontSize = 17
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        let width = label.frame.width + 32
        let banner = pill(CGRect(x: -width / 2, y: -20, width: width, height: 40))
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 20
        banner.run(.sequence([.wait(forDuration: duration), .fadeOut(withDuration: 0.3), .removeFromParent()]))
        return banner
    }

    /// "+50" rising off the popsicle.
    static func floatingText(_ text: String, at position: CGPoint) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = text
        label.fontSize = 18
        label.fontColor = .systemYellow
        label.position = position
        label.zPosition = 25
        label.run(.sequence([.group([.moveBy(x: 0, y: 36, duration: 0.8), .fadeOut(withDuration: 0.8)]),
                             .removeFromParent()]))
        return label
    }
}
