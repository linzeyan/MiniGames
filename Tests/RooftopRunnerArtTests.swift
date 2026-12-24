import CoreGraphics
import SpriteKit
import Testing
import UIKit
@testable import SmallGame

/// How the runner is drawn: which sprite, at what size, and where its
/// opaque pixels land in metres.
@MainActor
struct RooftopRunnerArtTests {
    private typealias Rules = RooftopRules

    private struct Drawn {
        let name: String
        let size: CGSize
        let pixels: CGSize
        let figure: CGRect
        let legs: CGRect
        let lift: CGFloat
        var perPixel: CGSize { CGSize(width: size.width / pixels.width, height: size.height / pixels.height) }
        var height: CGFloat { figure.height * perPixel.height }
        var length: CGFloat { figure.width * perPixel.width }
        var legSpread: CGFloat { legs.width * perPixel.width }
    }

    private static let names: [(SKTexture, String)] = [
        (RooftopStyle.runA, "rooftop_run_a"), (RooftopStyle.runB, "rooftop_run_b"),
        (RooftopStyle.runPass, "rooftop_run_pass"),
        (RooftopStyle.jump, "rooftop_jump"), (RooftopStyle.slide, "rooftop_slide"),
        (RooftopStyle.cling, "rooftop_cling"), (RooftopStyle.fall, "rooftop_fall")
    ]

    /// Opaque bounds of a sprite PNG in the source tree, top row 0, plus the
    /// bounds of its lowest 30%: the legs.
    private static func bounds(_ name: String, file: String = #filePath) -> (CGSize, CGRect, CGRect) {
        let url = URL(fileURLWithPath: file).deletingLastPathComponent()
            .appendingPathComponent("../SmallGame/Resources/Sprites/\(name).png")
        guard let image = UIImage(contentsOfFile: url.path)?.cgImage else { return (.zero, .zero, .zero) }
        let width = image.width, height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        data.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        func box(rows: Range<Int>) -> CGRect {
            var left = width, right = -1, top = height, bottom = -1
            for row in rows {
                for column in 0..<width where data[(row * width + column) * 4 + 3] > 25 {
                    left = min(left, column)
                    right = max(right, column)
                    top = min(top, row)
                    bottom = max(bottom, row)
                }
            }
            guard right >= 0 else { return .zero }
            return CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
        }
        let figure = box(rows: 0..<height)
        let legs = box(rows: Int(figure.maxY - figure.height * 0.3)..<Int(figure.maxY))
        return (CGSize(width: width, height: height), figure, legs)
    }

    private static func drawn(_ node: RooftopRunnerNode, _ runner: Rules.Runner) -> Drawn? {
        guard let name = names.first(where: { $0.0 === node.texture })?.1 else { return nil }
        let (pixels, figure, legs) = bounds(name)
        return Drawn(name: name, size: node.size, pixels: pixels, figure: figure, legs: legs,
                     lift: node.position.y - CGFloat(runner.y))
    }

    // fb20261224a: 「腳沒有奔跑的感覺」. Two run frames swapped back and forth
    // and the body never rose or fell, so she read as a kid gliding along,
    // not running: a stride needs both legs reaching and passing, and a bounce.
    @Test("regression fb20261224a: the legs run")
    func regression_fb20261224a_legsRun() throws {
        let node = RooftopRunnerNode()
        let runner = Rules.Runner(x: 10, y: 0, speed: 8)
        var frames: [Drawn] = []
        for step in 0..<60 {
            var moved = runner
            moved.x += Double(step) * 0.05
            node.show(moved, clock: 0)
            frames.append(try #require(Self.drawn(node, moved)))
        }
        let poses = Set(frames.map(\.name))
        #expect(poses.count >= 3, "a stride shows only \(poses.sorted())")
        let spreads = frames.map(\.legSpread), lifts = frames.map(\.lift)
        let swing = (spreads.max() ?? 0) - (spreads.min() ?? 0)
        #expect(swing >= 0.25, "the legs only swing \(swing) m between frames")
        let bob = (lifts.max() ?? 0) - (lifts.min() ?? 0)
        #expect(bob >= 0.04, "the body bobs \(bob) m in a stride")
    }

    // fb20261224b: 「滑剷整個人變小很奇怪」. The slide sprite drew the kid at
    // two thirds of her running size and the node then squashed it to 0.8 of
    // the height, so she shrank every time she slid.
    @Test("regression fb20261224b: sliding keeps the kid's size")
    func regression_fb20261224b_slideKeepsTheKidsSize() throws {
        let node = RooftopRunnerNode()
        var runner = Rules.Runner(x: 10, y: 0, speed: 8)
        node.show(runner, clock: 0)
        let stand = try #require(Self.drawn(node, runner))
        var events: [Rules.Event] = []
        runner.swipeDown(&events)
        node.show(runner, clock: 0)
        let slide = try #require(Self.drawn(node, runner))
        #expect(node.texture === RooftopStyle.slide)
        #expect(abs(slide.perPixel.width - slide.perPixel.height) < 0.0001, "the slide sprite is squashed")
        #expect(abs(slide.perPixel.height - stand.perPixel.height) < 0.0001,
                "slide \(slide.perPixel.height) m a pixel, running \(stand.perPixel.height)")
        #expect(abs(stand.height - Rules.figureHeight) < 0.05, "running figure \(stand.height) m")
        #expect(slide.length >= 0.75 * Rules.figureHeight, "lying down she is \(slide.length) m long")
        #expect(slide.height <= 0.85, "sliding she is \(slide.height) m tall, the poles hang from 0.85 m")
    }
}
