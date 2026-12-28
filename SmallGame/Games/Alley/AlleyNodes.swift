import SpriteKit
import UIKit

enum AlleyStyle {
    static let catFrames = (0..<4).map { SKTexture(imageNamed: "alley_cat_run_\($0)") }
    static let catLife = SKTexture(imageNamed: "alley_cat_a")
    static let lantern = SKTexture(imageNamed: "alley_lantern")
    static let catCaught = SKTexture(imageNamed: "alley_cat_caught")
    static let fish = SKTexture(imageNamed: "alley_fish")
    static let flakes = SKTexture(imageNamed: "alley_flakes")
    static let kennel = SKTexture(imageNamed: "alley_kennel")
    static let snacks = (0..<AlleyRules.snackScores.count).map { SKTexture(imageNamed: "alley_snack_\($0)") }

    private static let dogNames = ["blackie", "yellow", "spots", "chubby"]
    static let dogs = dogNames.map { name in (0..<4).map { SKTexture(imageNamed: "alley_dog_\(name)_run_\($0)") } }
    static let scaredDogs = dogNames.map { SKTexture(imageNamed: "alley_dog_" + $0 + "_scared") }

    static let ink = UIColor(red: 0.12, green: 0.1, blue: 0.17, alpha: 1)
    static let glow = UIColor(red: 0.95, green: 0.7, blue: 0.24, alpha: 1)
    static let paper = UIColor(red: 1, green: 0.93, blue: 0.78, alpha: 1)
    static let wood = UIColor(red: 0.42, green: 0.26, blue: 0.16, alpha: 1)
    static let enamel = UIColor(red: 0.12, green: 0.31, blue: 0.55, alpha: 1)
    private static let floor = UIColor(red: 0.8, green: 0.75, blue: 0.64, alpha: 1)

    static func sprite(_ texture: SKTexture, side: CGFloat, layer: CGFloat) -> SKSpriteNode {
        let node = SKSpriteNode(texture: texture, size: CGSize(width: side, height: side))
        node.zPosition = layer
        return node
    }

    /// A walker: the sprite over a soft shadow on the lane.
    static func walker(_ texture: SKTexture, side: CGFloat, layer: CGFloat) -> SKSpriteNode {
        let node = sprite(texture, side: side, layer: layer)
        node.addContactShadow(width: side * 0.62, below: side * 0.36, alpha: 0.34)
        return node
    }

    /// A painted texture as a pattern laid 1:1 on the screen's pixels.
    private static func pattern(_ name: String) -> UIColor {
        guard let image = UIImage(named: name + ".jpg")?.cgImage else { return floor }
        return UIColor(patternImage: UIImage(cgImage: image, scale: UIScreen.main.scale, orientation: .up))
    }

    /// The maze seen from above at a slant: clay roof tiles on every wall top,
    /// a red brick face where a wall looks down onto the lane, worn stone
    /// slabs on the lane, an ink edge round every wall and a soft shadow at
    /// the wall's foot, light from the upper left.
    static func maze(_ maze: AlleyRules.Maze, cell: CGFloat) -> SKSpriteNode {
        typealias Maze = AlleyRules.Maze
        let size = CGSize(width: CGFloat(Maze.width) * cell, height: CGFloat(Maze.height) * cell)
        let paths = wallPaths(maze, cell: cell)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            paint(paths, size: size, on: context.cgContext)
        }
        let node = SKSpriteNode(texture: SKTexture(image: image), size: size)
        node.anchorPoint = .zero
        node.zPosition = -5
        return node
    }

    private struct WallPaths {
        let tops = CGMutablePath()
        let fronts = CGMutablePath()
        let shadows = CGMutablePath()
        let edges = CGMutablePath()
        let lights = CGMutablePath()
    }

    private static func wallPaths(_ maze: AlleyRules.Maze, cell: CGFloat) -> WallPaths {
        typealias Maze = AlleyRules.Maze
        let isWall = { (x: Int, y: Int) in
            let spot = AlleyRules.Cell(x: x, y: y)
            return Maze.contains(spot) && !maze.isOpen(spot)
        }
        let face = (cell * 0.36).rounded()
        let rect = { (x: Int, y: Int) in
            CGRect(x: CGFloat(x) * cell, y: CGFloat(Maze.height - 1 - y) * cell, width: cell, height: cell)
        }
        let paths = WallPaths()
        for y in 0..<Maze.height {
            for x in 0..<Maze.width where isWall(x, y) {
                let box = rect(x, y)
                let showsFace = y > 0 && !isWall(x, y - 1)
                let top = showsFace ? CGRect(x: box.minX, y: box.minY, width: cell, height: cell - face) : box
                paths.tops.addRect(top)
                if showsFace {
                    let front = CGRect(x: box.minX, y: top.maxY, width: cell, height: face)
                    paths.fronts.addRect(front)
                    paths.shadows.addRect(CGRect(x: box.minX, y: box.maxY, width: cell, height: cell * 0.2))
                    paths.edges.move(to: CGPoint(x: box.minX, y: top.maxY))
                    paths.edges.addLine(to: CGPoint(x: box.maxX, y: top.maxY))
                    paths.edges.move(to: CGPoint(x: box.minX, y: box.maxY))
                    paths.edges.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
                }
                if !isWall(x + 1, y), x < Maze.width - 1 {
                    let side = CGRect(x: box.maxX, y: box.minY + cell * 0.2, width: cell * 0.14, height: cell)
                    paths.shadows.addRect(side)
                    paths.edges.move(to: CGPoint(x: box.maxX, y: box.minY))
                    paths.edges.addLine(to: CGPoint(x: box.maxX, y: box.maxY))
                }
                if !isWall(x - 1, y), x > 0 {
                    paths.edges.move(to: CGPoint(x: box.minX, y: box.minY))
                    paths.edges.addLine(to: CGPoint(x: box.minX, y: box.maxY))
                }
                if y < Maze.height - 1, !isWall(x, y + 1) {
                    paths.edges.move(to: CGPoint(x: box.minX, y: box.minY))
                    paths.edges.addLine(to: CGPoint(x: box.maxX, y: box.minY))
                    paths.lights.move(to: CGPoint(x: box.minX + 1, y: box.minY + 2.5))
                    paths.lights.addLine(to: CGPoint(x: box.maxX - 1, y: box.minY + 2.5))
                }
            }
        }
        return paths
    }

    private static func paint(_ paths: WallPaths, size: CGSize, on gc: CGContext) {
        pattern("bg_alley_floor").setFill()
        gc.fill(CGRect(origin: .zero, size: size))
        UIColor(white: 0, alpha: 0.12).setFill()
        gc.fill(CGRect(origin: .zero, size: size))
        UIColor(white: 0, alpha: 0.3).setFill()
        gc.addPath(paths.shadows)
        gc.fillPath()
        pattern("bg_alley_brick").setFill()
        gc.addPath(paths.fronts)
        gc.fillPath()
        UIColor(white: 0, alpha: 0.22).setFill()
        gc.addPath(paths.fronts)
        gc.fillPath()
        pattern("bg_alley_roof").setFill()
        gc.addPath(paths.tops)
        gc.fillPath()
        UIColor(red: 0.2, green: 0.22, blue: 0.34, alpha: 0.18).setFill()
        gc.addPath(paths.tops)
        gc.fillPath()
        gc.setLineCap(.round)
        gc.setStrokeColor(UIColor(white: 1, alpha: 0.35).cgColor)
        gc.setLineWidth(1.5)
        gc.addPath(paths.lights)
        gc.strokePath()
        gc.setStrokeColor(ink.cgColor)
        gc.setLineWidth(2)
        gc.addPath(paths.edges)
        gc.strokePath()
    }

    /// Brick faces that can carry a lantern: wide stretches of wall that look
    /// down onto the lane, every few cells.
    static func lanternSpots(_ maze: AlleyRules.Maze) -> [AlleyRules.Cell] {
        typealias Maze = AlleyRules.Maze
        let isWall = { (x: Int, y: Int) in
            let spot = AlleyRules.Cell(x: x, y: y)
            return Maze.contains(spot) && !maze.isOpen(spot)
        }
        var spots: [AlleyRules.Cell] = []
        for y in 1..<Maze.height {
            for x in 0..<Maze.width where isWall(x, y) && !isWall(x, y - 1) && isWall(x - 1, y) && isWall(x + 1, y)
                && (x * 7 + y * 3 + maze.level) % 4 == 0 {
                spots.append(AlleyRules.Cell(x: x, y: y))
            }
        }
        return spots
    }

    /// The lane number as an enamel house-number plate, the Taiwanese kind.
    static func plate(width: CGFloat) -> (SKSpriteNode, SKLabelNode) {
        let plate = Chrome.plateNode(size: CGSize(width: width, height: 38), fill: enamel, radius: 7)
        plate.zPosition = 10
        let rim = SKShapeNode(rect: CGRect(x: -width / 2 + 4, y: -15, width: width - 8, height: 30), cornerRadius: 5)
        rim.strokeColor = UIColor(white: 1, alpha: 0.9)
        rim.lineWidth = 1.5
        rim.zPosition = 1
        plate.addChild(rim)
        let label = ChromeLabel()
        label.verticalAlignmentMode = .center
        label.zPosition = 2
        plate.addChild(label)
        return (plate, label)
    }

    static func banner(_ text: String, at position: CGPoint, duration: TimeInterval?) -> SKNode {
        let label = Chrome.label(text, font: Chrome.numberFont(size: 20), color: paper)
        let banner = Chrome.plateNode(size: CGSize(width: label.frame.width + 44, height: 46), fill: ink)
        label.zPosition = 1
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
        let label = Chrome.label(text, font: Chrome.numberFont(size: 18), color: glow)
        label.position = position
        label.zPosition = 25
        let rise = SKAction.moveBy(x: 0, y: calm ? 0 : 30, duration: 0.8)
        rise.timingMode = .easeOut
        label.run(.sequence([.group([rise, .sequence([.wait(forDuration: 0.45), .fadeOut(withDuration: 0.35)])]),
                             .removeFromParent()]))
        return label
    }
}
