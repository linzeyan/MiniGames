import SpriteKit
import Testing
@testable import SmallGame

/// Marble sizes on real phones. Players found level 1's marbles too big
/// (64 pt on the old 6×5 tray), so level 1 stays small on a 402-pt-wide
/// phone, the pyramid's middle marbles included, while every board stays
/// tappable on the 375-pt iPhone SE; and a tray slot holds every turn of its
/// piece without spilling into the next slot, however many pieces are loose.
struct MarblesLayoutTests {
    private typealias Rules = MarblesRules
    private static let phone = CGSize(width: 402, height: 874)
    private static let small = CGSize(width: 375, height: 667)

    @Test func levelOneMarblesAreSmallAndEveryBoardStaysTappable() {
        for lattice in Rules.Lattice.allCases {
            let boards = Rules.boards(.flat, lattice: lattice)
            let first = MarblesFlatBoard(room: MarblesScene.boardRect(in: Self.phone).size, board: boards[0])
            #expect(first.diameter <= 36, "\(lattice): \(first.diameter)")
            for board in boards {
                let tight = MarblesFlatBoard(room: MarblesScene.boardRect(in: Self.small).size, board: board)
                #expect(tight.diameter >= 28, "\(lattice) \(board.count): \(tight.diameter)")
            }
        }
    }

    /// Triangles waste half their frame, so their marbles run smaller: the
    /// sizes the player agreed to on the 402-pt phone, still over 17 pt on the SE.
    @Test func triangleMarblesKeepTheAgreedSizes() {
        let agreed: [(Rules.Board, CGFloat)] = [
            (Rules.squareTriangleBoards[0], 35), (Rules.squareTriangleBoards[2], 28),
            (Rules.triangleBoards[0], 35.3), (Rules.triangleBoards[1], 31.8)
        ]
        for (board, size) in agreed {
            let shown = MarblesFlatBoard(room: MarblesScene.boardRect(in: Self.phone).size, board: board)
            #expect(abs(shown.diameter - size) < 0.2, "\(board.lattice) \(board.count): \(shown.diameter)")
            let tight = MarblesFlatBoard(room: MarblesScene.boardRect(in: Self.small).size, board: board)
            #expect(tight.diameter >= 17, "\(board.lattice) \(board.count): \(tight.diameter)")
        }
        let stack = Rules.squareTriangleBoards[1]
        for (size, least) in [(Self.phone, CGFloat(25)), (Self.small, 16)] {
            let shown = MarblesPyramidNode(size: MarblesScene.boardRect(in: size).size, board: stack).board
            let ball = shown.project(shown.center).scale * 0.84
            #expect(ball >= least, "stack \(size): \(ball)")
        }
    }

    private func stacks(_ lattice: Rules.Lattice) -> [Rules.Board] {
        Rules.Line.allCases.flatMap { Rules.boards($0, lattice: lattice) }.filter { $0.mode == .pyramid }
    }

    @Test func pyramidMarblesAreCappedOnBigPhonesAndKeepTheirSizeOnSmallOnes() {
        for lattice in Rules.Lattice.allCases {
            for board in stacks(lattice) {
                let cells = board.cells.map { MarblesLayout.position($0, in: lattice) }
                for size in [Self.phone, Self.small] {
                    let room = MarblesScene.boardRect(in: size).size
                    let shown = MarblesPyramidNode(size: room, board: board).board
                    let fitted = Board3D(size: room, cells: cells, cellRadius: 0.5)
                    let ball = shown.project(shown.center).scale * 0.84
                    let fittedBall = fitted.project(fitted.center).scale * 0.84
                    #expect(abs(ball - min(36, fittedBall)) < 0.01, "\(lattice) \(board.count) \(size): \(ball)")
                }
            }
        }
    }

    /// Ten loose pieces on a big phone still show marbles big enough to make
    /// out; the tray grows only into room the board can spare, so the
    /// pyramid keeps its marbles' size.
    @Test func aFullTrayStaysReadableOnBigPhones() {
        let rect = MarblesScene.trayRect(in: Self.phone)
        let room = MarblesScene.boardRect(in: Self.phone).size
        for lattice in Rules.Lattice.allCases {
            let pieces = Array(Rules.shapes(lattice).indices)
            for loose in [Array(pieces.prefix(10)), Array(pieces.suffix(10))] {
                let tray = MarblesTray(rect: rect, loose: loose, lattice: lattice)
                #expect(tray.diameter >= 15, "\(lattice): \(tray.diameter)")
            }
            for board in Rules.boards(.pyramid, lattice: lattice) {
                let shown = MarblesPyramidNode(size: room, board: board).board
                #expect(shown.project(shown.center).scale * 0.84 > 35, "\(lattice) \(board.count)")
            }
        }
    }

    @Test func everyTurnOfEveryLoosePieceStaysInItsSlot() {
        for size in [Self.phone, Self.small] {
            let rect = MarblesScene.trayRect(in: size)
            for lattice in Rules.Lattice.allCases {
                let pieces = Array(Rules.shapes(lattice).indices)
                for count in 1...10 {
                    for loose in [Array(pieces.prefix(count)), Array(pieces.suffix(count))] {
                        check(MarblesTray(rect: rect, loose: loose, lattice: lattice), loose: loose, in: rect)
                    }
                }
            }
        }
    }

    private func check(_ tray: MarblesTray, loose: [Int], in rect: CGRect) {
        let slots = loose.compactMap { tray.slots[$0] }
        #expect(slots.count == loose.count)
        #expect(slots.allSatisfy { rect.insetBy(dx: -0.01, dy: -0.01).contains($0) }, "\(loose)")
        for (index, slot) in slots.enumerated() {
            for other in slots[(index + 1)...] {
                let overlap = slot.intersection(other)
                #expect(overlap.isNull || overlap.width * overlap.height < 0.01, "\(loose)")
            }
        }
        var spills: [Int] = []
        for piece in loose {
            guard let card = tray.slots[piece]?.insetBy(dx: 5, dy: 5) else { continue }
            let shape = Rules.shapes(tray.lattice)[piece]
            for turn in Rules.orientations(of: shape, in: .flat, lattice: tray.lattice) {
                let balls = tray.spots(of: piece, shape: turn).map {
                    CGRect(x: $0.x - tray.diameter / 2, y: $0.y - tray.diameter / 2,
                           width: tray.diameter, height: tray.diameter)
                }
                if !balls.allSatisfy(card.contains) { spills.append(piece) }
            }
        }
        #expect(spills.isEmpty, "\(tray.lattice) \(loose): \(spills) spill out of their cards")
    }
}
