import SpriteKit
import Testing
import UIKit
@testable import SmallGame

@MainActor
struct ChromeTests {
    private func luminance(_ color: UIColor) -> CGFloat {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func linear(_ channel: CGFloat) -> CGFloat {
            channel <= 0.039_28 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    @Test("white HUD numbers stay readable on every game's plate")
    func plateContrast() {
        for game in GameID.allCases {
            let ratio = 1.05 / (luminance(game.plateColor) + 0.05)
            #expect(ratio >= 4.5, "\(game): white on its plate is \(ratio):1")
        }
    }

    @Test("ink type on the host cards' paper reads like print")
    func cardPaperContrast() {
        let ratio = (luminance(UIColor(CardPaper.paper)) + 0.05) / (luminance(Chrome.ink) + 0.05)
        #expect(ratio >= 7, "ink on card paper is \(ratio):1")
    }

    @Test("a tutorial term like 彈簧＝彈跳 never wraps at its ＝, and the text reads the same")
    func tutorialTermsStayWhole() {
        let line = "草地＝安全、尖刺＝受傷、彈簧＝彈跳"
        let glued = InstructionsCard.keepingTermsWhole(line)
        #expect(glued.replacingOccurrences(of: "\u{2060}", with: "") == line)
        for term in glued.split(separator: "、") {
            let characters = term.split(separator: "\u{2060}", omittingEmptySubsequences: false)
            #expect(characters.allSatisfy { $0.count == 1 }, "\(term) can still break inside")
        }
        let plain = "按住畫面任一處，以觸點為中心左右滑動移動"
        #expect(InstructionsCard.keepingTermsWhole(plain) == plain)
    }

    @Test("a plate grows with its number and keeps its icon inside")
    func plateGrows() {
        let plate = ChromePlate(icon: .coin, fill: GameID.defense.plateColor)
        plate.text = "9"
        let narrow = plate.size.width
        plate.text = "99999"
        #expect(plate.size.width > narrow)
        #expect(plate.size.height == 40)
    }

    @Test("kit text carries no stroke: SpriteKit draws stroked Chinese as sheared noise")
    func kitTextHasNoStroke() {
        let text = Chrome.text("第 3 關 0/3", font: Chrome.numberFont(size: 22))
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attributes, _, _ in
            #expect(attributes[.strokeWidth] == nil)
        }
    }

    @Test("a kit label's ink rim follows its text, so the outline survives every update")
    func labelRimFollowsText() {
        let label = Chrome.label("第 1 關", font: Chrome.textFont(size: 20))
        label.attributedText = Chrome.text("第 2 關", font: Chrome.textFont(size: 20))
        let rims = label.children.compactMap { $0 as? SKLabelNode }
        #expect(rims.count == 8)
        #expect(rims.allSatisfy { $0.attributedText?.string == "第 2 關" })
    }

    @Test("a wrapped kit label wraps its ink rim the same way, or the outline drifts off the second line")
    func labelRimWrapsWithText() {
        let label = Chrome.label("按住任一處，左右滑動即可移動", font: Chrome.textFont(size: 19))
        label.numberOfLines = 0
        label.preferredMaxLayoutWidth = 120
        label.lineBreakMode = .byWordWrapping
        let rims = label.children.compactMap { $0 as? SKLabelNode }
        #expect(rims.allSatisfy {
            $0.numberOfLines == 0 && $0.preferredMaxLayoutWidth == 120 && $0.lineBreakMode == .byWordWrapping
        })
    }
}
