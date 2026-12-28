import CoreGraphics
import SpriteKit
import Testing
@testable import SmallGame

/// The art overhaul's promises for Number Place, Light the Lanterns and Pipe
/// Fixer: boards that carry the screen's width, and taps that take their pipe
/// at the inlet, never through the handle or the belly.
@MainActor
struct PuzzleBoardArtTests {
    private static let widths: [CGFloat] = [375, 393, 402, 440]

    /// The clipboard is one object that fits the screen with a gutter, and
    /// its grid still uses most of the width.
    @Test func theClipboardFitsTheScreenAndItsGridStaysLarge() {
        for width in Self.widths {
            let side = SudokuBoardNode.side(forWidth: width)
            let board = SudokuBoardNode.size(side: side)
            #expect(board.width <= width - 8, "clipboard \(board.width) on a \(width) pt screen")
            #expect(side * 9 >= width * 0.85, "grid \(side * 9) on a \(width) pt screen")
        }
    }

    /// A first-level roof fills over 90% of an iPhone 17's width.
    @Test func thePuzzleRoofFillsTheWidth() {
        let size = CGSize(width: 402, height: 874)
        let rect = CGRect(x: 0, y: PipesScene.T.puzzleBottom, width: size.width,
                          height: size.height - PipesScene.T.puzzleTop - PipesScene.T.puzzleBottom)
        let puzzle = PipesRules.puzzle(1)
        let board = PipesBoardNode(width: puzzle.board.width, height: puzzle.board.height, in: rect)
        #expect(board.frameRect.width >= size.width * 0.9)
        #expect(board.frameRect.maxY <= rect.maxY)
    }

    /// The first lantern alley fills over 90% of an iPhone 17's width.
    @Test func theLanternBoardFillsTheWidth() {
        let size = CGSize(width: 402, height: 874)
        let board = PrismRules.level(1).board
        let node = PrismBoardNode(board: board, size: size, floor: 120, ceiling: size.height - 116)
        #expect(node.cell * CGFloat(board.width) >= size.width * 0.9)
    }

    /// Whichever side a tap's pipe comes from, the stub starts at that
    /// side's edge and ends at the sprite's inlet: the review found pipes
    /// running into the handle or the belly when the opening was up or down.
    @Test func everyTapTakesItsPipeAtTheInlet() {
        let side: CGFloat = 80
        for opening in 0..<4 {
            let layout = PipeNode.faucetLayout(opening: opening, side: side)
            let inlet = CGPoint(x: layout.position.x + PipeNode.inlet.x * layout.width * layout.facing,
                                y: layout.position.y + PipeNode.inlet.y * layout.width)
            let end = layout.stub.currentPoint
            #expect(abs(end.x - inlet.x) < 0.5 && abs(end.y - inlet.y) < 0.5, "opening \(opening)")
            let edge = PipesStyle.edge(opening, half: side / 2)
            var start = CGPoint.zero
            layout.stub.applyWithBlock { element in
                if element.pointee.type == .moveToPoint { start = element.pointee.points[0] }
            }
            #expect(start == edge, "opening \(opening)")
            let reach = layout.width / 2
            #expect(abs(layout.position.x) + reach <= side * 0.6, "tap spills off its cell, opening \(opening)")
        }
    }

    @Test func everyGlyphDraws() {
        for glyph in Chrome.Glyph.allCases {
            let texture = Chrome.glyph(glyph, size: 24)
            #expect(texture.size().width > 24, "\(glyph)")
        }
    }
}
