import CoreGraphics
import Foundation
import Testing
@testable import SmallGame

/// Masterpiece Jigsaw's cutting and placing: every tier gives about the
/// promised count of nearly square pieces on any painting, neighbors always
/// interlock, a piece only snaps in near its home, and the picture is done
/// exactly when every piece is.
struct GalleryRulesTests {
    private static let aspects: [Double] = [0.5, 0.53, 0.75, 1, 4.0 / 3, 1.5, 1.71, 2]

    @Test(arguments: GalleryRules.tiers)
    func everyTierCutsNearlySquarePiecesNearItsCount(tier: Int) {
        for aspect in Self.aspects + GalleryCatalog.paintings.map(\.aspect) {
            let grid = GalleryRules.grid(pieces: tier, aspect: aspect)
            let cell = aspect * Double(grid.rows) / Double(grid.cols)
            #expect(abs(grid.count - tier) <= max(2, tier / 8), "\(tier) pieces at \(aspect): \(grid)")
            #expect((0.66...1.5).contains(cell), "\(tier) pieces at \(aspect): cells \(cell) wide")
            let cut = GalleryRules.Cut(grid: grid, seed: 7)
            #expect(cut.count == grid.cols * grid.rows)
        }
    }

    /// A tier the picture already suits is cut exactly.
    @Test func aSquareishPictureGetsTheExactCount() {
        #expect(GalleryRules.grid(pieces: 12, aspect: 4.0 / 3) == .init(cols: 4, rows: 3))
        #expect(GalleryRules.grid(pieces: 99, aspect: 1.2).count == 99)
        #expect(GalleryRules.grid(pieces: 30, aspect: 5.0 / 6).count == 30)
    }

    @Test func everyPaintingAtEveryTierIsCutTheSameWayTwice() {
        for painting in GalleryCatalog.paintings {
            for tier in GalleryRules.tiers {
                let first = GalleryRules.Session(painting: painting, tier: tier)
                let again = GalleryRules.Session(painting: painting, tier: tier)
                #expect(first.cut == again.cut)
                #expect(first.dealOrder == again.dealOrder)
                #expect(Set(first.dealOrder) == Set(0..<first.cut.count))
            }
        }
    }

    /// Two neighbors share one edge: a knob on one side is a socket on the
    /// other, the curves are the same curves walked the other way, and the
    /// knob bulges into the piece with the socket. The picture's own edge is
    /// straight.
    @Test(arguments: [GalleryRules.Grid(cols: 4, rows: 3), .init(cols: 9, rows: 11), .init(cols: 2, rows: 6)])
    func neighborsInterlock(grid: GalleryRules.Grid) {
        let cut = GalleryRules.Cut(grid: grid, seed: 2024)
        let cell = CGSize(width: 50, height: 40)
        for piece in 0..<cut.count {
            let sides = cut.sides(of: piece)
            let row = cut.row(piece), col = cut.col(piece)
            #expect((sides[0] == .flat) == (row == 0))
            #expect((sides[3] == .flat) == (col == 0))
            #expect((sides[1] == .flat) == (col == cut.cols - 1))
            #expect((sides[2] == .flat) == (row == cut.rows - 1))
            #expect(cut.isBorder(piece) == sides.contains(.flat))
            let outline = cut.outline(of: piece, cell: cell)
            #expect(outline.first?.start == outline.last?.end, "piece \(piece)'s outline is closed")
            if col < cut.cols - 1 {
                let right = piece + 1
                #expect(Set([sides[1], cut.sides(of: right)[3]]) == [.tab, .blank])
                let top = row > 0 ? 3 : 1
                let mine = Array(outline[top..<top + 3])
                let theirs = cut.outline(of: right, cell: cell)
                let theirLeft = Array(theirs[theirs.count - 3..<theirs.count])
                #expect(mine == theirLeft.reversed().map(\.reversed))
                let edgeX = Double(col + 1) * cell.width
                let apex = mine[1].control1.x
                #expect(sides[1] == .tab ? apex > edgeX : apex < edgeX)
            }
            if row < cut.rows - 1 {
                #expect(Set([sides[2], cut.sides(of: piece + cut.cols)[0]]) == [.tab, .blank])
            }
        }
    }

    @Test func aSavedCutRebuildsOnlyWhenItFits() throws {
        let cut = GalleryRules.Cut(grid: .init(cols: 5, rows: 6), seed: 99)
        let rebuilt = try #require(GalleryRules.Cut(cols: 5, rows: 6, knobs: cut.knobText, seed: 99))
        #expect(rebuilt == cut)
        #expect(GalleryRules.Cut(cols: 5, rows: 7, knobs: cut.knobText, seed: 99) == nil)
        #expect(GalleryRules.Cut(cols: 5, rows: 6, knobs: String(cut.knobText.dropLast()) + "x", seed: 99) == nil)
        #expect(GalleryRules.Cut(cols: 5, rows: 6, knobs: cut.knobText, seed: -1) == nil)
    }

    /// Within 15% of a piece's width it snaps; past that it doesn't, unless
    /// the piece is so small the fingertip floor takes over.
    @Test func snappingIsFifteenPercentOfAPiece() {
        #expect(GalleryRules.snaps(CGVector(dx: 9, dy: 0), cellWidth: 60))
        #expect(GalleryRules.snaps(CGVector(dx: 6, dy: -6), cellWidth: 60))
        #expect(!GalleryRules.snaps(CGVector(dx: 9.5, dy: 0), cellWidth: 60))
        #expect(!GalleryRules.snaps(CGVector(dx: 0, dy: 20), cellWidth: 60))
        #expect(!GalleryRules.snaps(CGVector(dx: 10, dy: 0), cellWidth: 36))
        #expect(GalleryRules.snaps(CGVector(dx: 10, dy: 0), cellWidth: 36, minimum: 12))
        #expect(!GalleryRules.snaps(CGVector(dx: 13, dy: 0), cellWidth: 36, minimum: 12))
    }

    @Test func thePictureIsDoneWhenEveryPieceIsHome() throws {
        let painting = try #require(GalleryCatalog.paintings.first)
        var session = GalleryRules.Session(painting: painting, tier: 12)
        let pieces = session.dealOrder
        for piece in pieces.dropLast() {
            let placed = session.place(piece)
            #expect(placed && !session.isComplete)
        }
        let twice = session.place(pieces[0])
        #expect(!twice, "a piece already home can't be placed twice")
        let missing = session.place(session.cut.count)
        #expect(!missing, "no such piece")
        #expect(session.tray(bordersOnly: false) == [pieces.last])
        let last = session.place(pieces[pieces.count - 1])
        #expect(last)
        #expect(session.isComplete)
        #expect(session.tray(bordersOnly: false).isEmpty)
    }

    /// "Edges only" deals exactly the border, in the same order as the tray.
    @Test func theBorderFilterKeepsOnlyBorderPieces() throws {
        let painting = try #require(GalleryCatalog.painting("night_watch"))
        var session = GalleryRules.Session(painting: painting, tier: 99)
        let cut = session.cut
        let border = session.tray(bordersOnly: true)
        #expect(border.count == 2 * (cut.cols + cut.rows) - 4)
        #expect(border.allSatisfy(cut.isBorder))
        #expect(border == session.tray(bordersOnly: false).filter(cut.isBorder))
        session.place(border[0])
        #expect(session.tray(bordersOnly: true) == Array(border.dropFirst()))
    }
}
