import SpriteKit
import UIKit

/// Number Place's look: a printed worksheet in ink, blue pencil, red pen.
enum SudokuStyle {
    static let paper = UIColor(red: 0.99, green: 0.98, blue: 0.94, alpha: 1)
    static let ink = UIColor(red: 0.14, green: 0.15, blue: 0.2, alpha: 1)
    static let rule = UIColor(red: 0.62, green: 0.66, blue: 0.74, alpha: 1)
    static let pencil = UIColor(red: 0.12, green: 0.34, blue: 0.74, alpha: 1)
    static let noteInk = UIColor(red: 0.34, green: 0.44, blue: 0.62, alpha: 1)
    static let red = UIColor(red: 0.84, green: 0.12, blue: 0.12, alpha: 1)
    static let redPen = UIColor(red: 0.86, green: 0.1, blue: 0.14, alpha: 0.9)
    static let peerTint = UIColor(red: 0.86, green: 0.91, blue: 0.98, alpha: 1)
    static let sameDigitTint = UIColor(red: 0.7, green: 0.81, blue: 0.97, alpha: 1)
    static let selectedTint = UIColor(red: 1, green: 0.88, blue: 0.52, alpha: 1)
    static let conflictTint = UIColor(red: 1, green: 0.76, blue: 0.74, alpha: 1)
    static let hardboard = UIColor(red: 0.6, green: 0.4, blue: 0.24, alpha: 1)
    static let printFont = "AvenirNext-DemiBold"
    static let pencilFont = "Noteworthy-Bold"
    static let noteFont = "AvenirNext-Medium"
    /// PingFang carries both 甲上 and A+.
    static let gradeFont = "PingFangTC-Semibold"

    /// A round toolbar button: a stationery sticker on a paper plate, its
    /// name underneath.
    static func button(_ sprite: String, caption: String, radius: CGFloat) -> SKNode {
        let icon = SKSpriteNode(imageNamed: sprite)
        icon.size = CGSize(width: radius * 1.5, height: radius * 1.5)
        let button = Chrome.roundButton(icon, fill: paper, diameter: radius * 2)
        let label = Chrome.label(caption, font: Chrome.textFont(size: 13))
        label.verticalAlignmentMode = .top
        label.position = CGPoint(x: 0, y: -radius - 6)
        label.zPosition = 2
        button.addChild(label)
        return button
    }

    private static var plates: [Bool: SKTexture] = [:]

    /// A toggled button's plate fills pencil blue.
    static func setOn(_ button: SKNode, _ isOn: Bool, radius: CGFloat) {
        let texture = plates[isOn] ?? Chrome.plate(size: CGSize(width: radius * 2, height: radius * 2),
                                                   fill: isOn ? pencil : paper, radius: radius)
        plates[isOn] = texture
        (button.childNode(withName: "plate") as? SKSpriteNode)?.texture = texture
    }
}
