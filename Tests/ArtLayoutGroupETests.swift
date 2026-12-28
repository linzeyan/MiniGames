import SpriteKit
import Testing
import UIKit
@testable import SmallGame

/// The art overhaul's size promises for Five in a Row and the two crossword
/// games: boards that carry the screen and still fit it.
@MainActor
struct ArtLayoutGroupETests {
    /// The review found the board and its wooden rim 405.6 pt wide on a
    /// 402 pt screen, cut off at both edges. Every supported width keeps a
    /// margin of at least 12 pt either side, and the points stay ≥ 22 pt apart
    /// for the preview-and-lift finger.
    @Test(arguments: [375.0, 393.0, 402.0, 440.0])
    func gomokuBoardFitsWithMargins(width: CGFloat) {
        let spacing = GomokuScene.spacing(width: width)
        let board = spacing * (CGFloat(GomokuRules.size - 1) + 2 * GomokuBoard.frameMargin)
        #expect(board <= width - 24)
        #expect(spacing >= 22)
        #expect(GomokuBoard.frameMargin >= 0.46 + 0.1)
    }

    /// The first sixty levels are three short words or idioms; at the old
    /// 52 pt cap their board used 51% and 39% of a 402 pt screen. The bar is
    /// 70% of the safe width (or of the height, for a tall narrow board).
    @Test(arguments: [1, 2, 3, 40])
    func earlyCrosswordBoardsCarryTheScreen(level: Int) {
        let frame = CGRect(x: 0, y: 34, width: 402, height: 874 - 34 - 62 - 36 - 20)
        for (puzzle, style) in [(WordsRules.puzzle(level: level), WordsStyle.board),
                                (IdiomsRules.puzzle(level: level), IdiomsStyle.board)] {
            let board = CrossFillBoard(puzzle: puzzle, style: style, frame: frame)
            let grid = board.gridFrame
            let room = frame.maxY - board.bankFrame.maxY
            #expect(grid.width >= 402 * 0.7 || grid.height >= room * 0.7,
                    "level \(level): \(puzzle.columns)x\(puzzle.rows) grid is \(grid.width)x\(grid.height) pt")
            #expect(grid.minX >= 16 && grid.maxX <= 402 - 16)
            #expect(grid.minY >= board.bankFrame.maxY)
        }
    }
}
