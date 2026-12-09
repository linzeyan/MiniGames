import SpriteKit
import UIKit

enum AlleyStyle {
    static let catFrames = [SKTexture(imageNamed: "alley_cat_a"), SKTexture(imageNamed: "alley_cat_b")]
    static let catCaught = SKTexture(imageNamed: "alley_cat_caught")
    static let fish = SKTexture(imageNamed: "alley_fish")
    static let flakes = SKTexture(imageNamed: "alley_flakes")
    static let kennel = SKTexture(imageNamed: "alley_kennel")
    static let snacks = (0..<AlleyRules.snackScores.count).map { SKTexture(imageNamed: "alley_snack_\($0)") }

    private static let dogNames = ["blackie", "yellow", "spots", "chubby"]
    static let dogs = dogNames.map { SKTexture(imageNamed: "alley_dog_" + $0) }
    static let scaredDogs = dogNames.map { SKTexture(imageNamed: "alley_dog_" + $0 + "_scared") }

    static let ink = UIColor(red: 0.12, green: 0.1, blue: 0.17, alpha: 1)
    static let lantern = UIColor(red: 0.95, green: 0.7, blue: 0.24, alpha: 1)
    static let paper = UIColor(red: 1, green: 0.93, blue: 0.78, alpha: 1)
    static let enamel = UIColor(red: 0.12, green: 0.31, blue: 0.55, alpha: 1)
    private static let brick = UIColor(red: 0.64, green: 0.29, blue: 0.19, alpha: 1)
    private static let brickShade = UIColor(red: 0.56, green: 0.24, blue: 0.16, alpha: 1)
    private static let mortar = UIColor(red: 0.42, green: 0.19, blue: 0.13, alpha: 1)
    private static let roof = UIColor(red: 0.27, green: 0.29, blue: 0.32, alpha: 1)
    private static let roofLight = UIColor(red: 0.4, green: 0.42, blue: 0.45, alpha: 1)
    private static let iron = UIColor(red: 0.2, green: 0.42, blue: 0.36, alpha: 1)
    private static let floor = UIColor(red: 0.8, green: 0.75, blue: 0.64, alpha: 1)
    private static let floorShade = UIColor(red: 0.74, green: 0.68, blue: 0.57, alpha: 1)
    private static let seam = UIColor(red: 0.66, green: 0.6, blue: 0.49, alpha: 1)

    static func sprite(_ texture: SKTexture, side: CGFloat, layer: CGFloat) -> SKSpriteNode {
        let node = SKSpriteNode(texture: texture, size: CGSize(width: side, height: side))
        node.zPosition = layer
        return node
    }

    static func maze(_ maze: AlleyRules.Maze, cell: CGFloat) -> SKSpriteNode {
        typealias Maze = AlleyRules.Maze
        let size = CGSize(width: CGFloat(Maze.width) * cell, height: CGFloat(Maze.height) * cell)
        let isWall = { (x: Int, y: Int) in
            let spot = AlleyRules.Cell(x: x, y: y)
            return Maze.contains(spot) && !maze.isOpen(spot)
        }
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let gc = context.cgContext
            for y in 0..<Maze.height {
                for x in 0..<Maze.width {
                    let rect = CGRect(x: CGFloat(x) * cell, y: CGFloat(Maze.height - 1 - y) * cell,
                                      width: cell, height: cell)
                    if isWall(x, y) {
                        drawWall(gc, rect, cell: cell, capped: !isWall(x, y + 1) || y == Maze.height - 1,
                                 grille: isWall(x - 1, y) && isWall(x + 1, y) && !isWall(x, y - 1)
                                    && y > 0 && (x * 7 + y * 3 + maze.level) % 4 == 0)
                    } else {
                        ((x + y) % 2 == 0 ? floor : floorShade).setFill()
                        gc.fill(rect)
                        seam.setStroke()
                        gc.setLineWidth(0.5)
                        gc.stroke(rect.insetBy(dx: 0.25, dy: 0.25))
                        if isWall(x, y + 1) {
                            UIColor(white: 0, alpha: 0.22).setFill()
                            gc.fill(CGRect(x: rect.minX, y: rect.minY, width: cell, height: cell * 0.14))
                        }
                    }
                }
            }
        }
        let node = SKSpriteNode(texture: SKTexture(image: image), size: size)
        node.anchorPoint = .zero
        node.zPosition = -5
        return node
    }

    private static func drawWall(_ gc: CGContext, _ rect: CGRect, cell: CGFloat, capped: Bool, grille: Bool) {
        brick.setFill()
        gc.fill(rect)
        let course = cell / 4
        mortar.setStroke()
        gc.setLineWidth(max(0.6, cell / 40))
        for row in 0..<4 {
            let top = rect.minY + CGFloat(row) * course
            if row > 0 {
                gc.move(to: CGPoint(x: rect.minX, y: top))
                gc.addLine(to: CGPoint(x: rect.maxX, y: top))
            }
            let shift = row % 2 == 0 ? cell / 4 : cell * 3 / 4
            gc.move(to: CGPoint(x: rect.minX + shift, y: top))
            gc.addLine(to: CGPoint(x: rect.minX + shift, y: top + course))
            if row % 2 == 0 {
                brickShade.setFill()
                gc.fill(CGRect(x: rect.minX + shift + 0.5, y: top + 0.5, width: cell / 2 - 1, height: course - 1))
            }
        }
        gc.strokePath()
        if grille {
            let frame = CGRect(x: rect.minX + cell * 0.2, y: rect.minY + cell * 0.42,
                               width: cell * 0.6, height: cell * 0.46)
            UIColor(red: 0.98, green: 0.82, blue: 0.5, alpha: 0.85).setFill()
            gc.fill(frame)
            iron.setStroke()
            gc.setLineWidth(max(1, cell / 22))
            gc.stroke(frame)
            for bar in 1...3 {
                let x = frame.minX + frame.width * CGFloat(bar) / 4
                gc.move(to: CGPoint(x: x, y: frame.minY))
                gc.addLine(to: CGPoint(x: x, y: frame.maxY))
            }
            gc.move(to: CGPoint(x: frame.minX, y: frame.midY))
            gc.addLine(to: CGPoint(x: frame.maxX, y: frame.midY))
            gc.strokePath()
        }
        guard capped else { return }
        let cap = CGRect(x: rect.minX, y: rect.minY, width: cell, height: cell * 0.32)
        roof.setFill()
        gc.fill(cap)
        roofLight.setStroke()
        gc.setLineWidth(max(0.8, cell / 30))
        let tiles = 3
        for index in 0..<tiles {
            let width = cell / CGFloat(tiles)
            let center = CGPoint(x: cap.minX + width * (CGFloat(index) + 0.5), y: cap.maxY - width * 0.15)
            gc.addArc(center: center, radius: width * 0.45, startAngle: .pi, endAngle: 0, clockwise: false)
            gc.strokePath()
        }
    }

    static func pill(_ rect: CGRect) -> SKShapeNode {
        let pill = SKShapeNode(rect: rect, cornerRadius: rect.height / 2)
        pill.fillColor = ink.withAlphaComponent(0.72)
        pill.strokeColor = lantern.withAlphaComponent(0.35)
        pill.lineWidth = 1
        pill.zPosition = 10
        return pill
    }

    static func plate(width: CGFloat) -> (SKShapeNode, SKLabelNode) {
        let plate = SKShapeNode(rect: CGRect(x: -width / 2, y: -17, width: width, height: 34), cornerRadius: 6)
        plate.fillColor = enamel
        plate.strokeColor = UIColor(white: 1, alpha: 0.9)
        plate.lineWidth = 1.5
        plate.zPosition = 10
        let label = SKLabelNode(fontNamed: "PingFangTC-Semibold")
        label.fontSize = 16
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        plate.addChild(label)
        return (plate, label)
    }

    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval?) -> SKNode {
        let label = SKLabelNode(fontNamed: "PingFangTC-Semibold")
        label.text = text
        label.fontSize = 19
        label.fontColor = paper
        label.verticalAlignmentMode = .center
        let width = label.frame.width + 40
        let banner = SKShapeNode(rect: CGRect(x: -width / 2, y: -22, width: width, height: 44), cornerRadius: 22)
        banner.fillColor = ink.withAlphaComponent(0.85)
        banner.strokeColor = lantern
        banner.lineWidth = 1.5
        banner.addChild(label)
        banner.position = position
        banner.zPosition = 20
        banner.alpha = 0
        banner.setScale(0.92)
        let enter = SKAction.group([.fadeIn(withDuration: 0.16), .scale(to: 1, duration: 0.16)])
        enter.timingMode = .easeOut
        guard let duration else {
            banner.run(enter)
            return banner
        }
        banner.run(.sequence([enter, .wait(forDuration: duration), dismiss(), .removeFromParent()]))
        return banner
    }

    static func dismiss() -> SKAction {
        let exit = SKAction.group([.fadeOut(withDuration: 0.18), .moveBy(x: 0, y: -6, duration: 0.18)])
        exit.timingMode = .easeOut
        return exit
    }

    static func floatingText(_ text: String, at position: CGPoint, calm: Bool) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: "Menlo-Bold")
        label.text = text
        label.fontSize = 16
        label.fontColor = lantern
        label.position = position
        label.zPosition = 25
        let shadow = SKLabelNode(fontNamed: "Menlo-Bold")
        shadow.text = text
        shadow.fontSize = 16
        shadow.fontColor = ink
        shadow.position = CGPoint(x: 1, y: -1)
        shadow.zPosition = -1
        label.addChild(shadow)
        let rise = SKAction.moveBy(x: 0, y: calm ? 0 : 30, duration: 0.8)
        rise.timingMode = .easeOut
        label.run(.sequence([.group([rise, .sequence([.wait(forDuration: 0.45), .fadeOut(withDuration: 0.35)])]),
                             .removeFromParent()]))
        return label
    }
}
