import SpriteKit
import UIKit

/// The illustrated parts: each sprite trimmed to its opaque pixels once, then
/// stretched over the cells a part covers, with a soft drop shadow on the board.
enum MachineArt {
    private static var cache: [String: SKTexture] = [:]

    static func texture(_ name: String) -> SKTexture {
        if let cached = cache[name] { return cached }
        let made: SKTexture
        if let image = UIImage(named: name), let cg = image.cgImage, let box = opaqueBounds(cg) {
            let full = SKTexture(image: image)
            let width = CGFloat(cg.width)
            let height = CGFloat(cg.height)
            made = SKTexture(rect: CGRect(x: box.minX / width, y: 1 - box.maxY / height,
                                          width: box.width / width, height: box.height / height), in: full)
        } else {
            made = SKTexture(imageNamed: name)
        }
        cache[name] = made
        return made
    }

    private static func opaqueBounds(_ image: CGImage) -> CGRect? {
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height)
        guard let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        var minX = width, minY = height, maxX = -1, maxY = -1
        for row in 0..<height {
            for column in 0..<width where pixels[row * width + column] > 24 {
                minX = min(minX, column)
                maxX = max(maxX, column)
                minY = min(minY, row)
                maxY = max(maxY, row)
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// `name` stretched over `rect`; `ends` keeps that fraction of each end
    /// unstretched (planks, belts, trays), so screws stay round.
    static func sprite(_ name: String, in rect: CGRect, ends: CGFloat = 0, shadow: Bool = true) -> SKNode {
        let node = SKNode()
        node.position = CGPoint(x: rect.midX, y: rect.midY)
        let body = stretched(name, size: rect.size, ends: ends)
        if shadow {
            let drop = stretched(name, size: rect.size, ends: ends)
            drop.color = .black
            drop.colorBlendFactor = 1
            drop.alpha = 0.28
            drop.position = CGPoint(x: 1.5, y: -2.5)
            drop.zPosition = -0.5
            node.addChild(drop)
        }
        node.addChild(body)
        return node
    }

    static func stretched(_ name: String, size: CGSize, ends: CGFloat = 0) -> SKSpriteNode {
        let texture = texture(name)
        let node = SKSpriteNode(texture: texture)
        guard ends > 0 else {
            node.size = size
            return node
        }
        let natural = texture.size()
        let scale = size.height / max(1, natural.height)
        node.size = CGSize(width: natural.width * scale, height: size.height)
        node.centerRect = CGRect(x: ends, y: 0, width: 1 - ends * 2, height: 1)
        node.xScale = size.width / node.size.width
        return node
    }

    /// A long part from `from` to `to`, `thickness` across.
    static func bar(_ name: String, from: CGPoint, to: CGPoint, thickness: CGFloat, ends: CGFloat = 0.12,
                    shadow: Bool = true) -> SKNode {
        let length = hypot(to.x - from.x, to.y - from.y) + thickness * 0.4
        let node = sprite(name, in: CGRect(x: -length / 2, y: -thickness / 2, width: length, height: thickness),
                          ends: ends, shadow: false)
        node.position = CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2)
        node.zRotation = atan2(to.y - from.y, to.x - from.x)
        guard shadow else { return node }
        let holder = SKNode()
        let drop = sprite(name, in: CGRect(x: -length / 2, y: -thickness / 2, width: length, height: thickness),
                          ends: ends, shadow: false)
        drop.position = CGPoint(x: node.position.x + 1.5, y: node.position.y - 2.5)
        drop.zRotation = node.zRotation
        drop.zPosition = -0.5
        for case let piece as SKSpriteNode in drop.children {
            piece.color = .black
            piece.colorBlendFactor = 1
            piece.alpha = 0.28
        }
        holder.addChild(drop)
        holder.addChild(node)
        return holder
    }

    /// A chalk chevron with an ink edge, for the fan's and belt's direction.
    static func chevron(width: CGFloat, color: UIColor) -> SKNode {
        let path = CGMutablePath()
        path.addLines(between: [CGPoint(x: -width / 2, y: -width * 0.3), CGPoint(x: 0, y: width * 0.25),
                                CGPoint(x: width / 2, y: -width * 0.3)])
        let node = SKNode()
        node.addChild(MachineStyle.shape(path, stroke: Chrome.ink, width: max(4, width * 0.42)))
        node.addChild(MachineStyle.shape(path, stroke: color, width: max(2, width * 0.22)))
        return node
    }
}
