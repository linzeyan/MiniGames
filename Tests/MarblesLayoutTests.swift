import SpriteKit
import Testing
@testable import SmallGame

/// Marble sizes on real phones. Players found level 1's marbles too big
/// (64 pt on the old 6×5 tray), so level 1 stays small on a 402-pt-wide
/// phone, the pyramid's middle marbles included, while every board stays
/// tappable on the 375-pt iPhone SE; and a tray slot holds every turn of its
/// piece without spilling into the next slot, however many pieces are loose.
/// The tray is one sliding row so the board gets the rest of the screen
/// (player, 2026-12-24: 「要拼的碎片可以再下方一點，多個時可以左右滑動」).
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

    /// The board takes what the one-row tray frees: on the 402-pt phone
    /// over 480 pt of height, where the two-row tray left about 300.
    @Test func theBoardGetsTheRoomTheTrayGaveUp() {
        #expect(MarblesScene.boardRect(in: Self.phone).height >= 480)
        #expect(MarblesScene.boardRect(in: Self.small).height >= 280)
        let buttonsTop = MarblesScene.T.buttonY + 28
        #expect(MarblesScene.trayRect(in: Self.small).minY >= buttonsTop)
    }

    /// Triangles waste half their frame, so their marbles run smaller than
    /// the rectangles' and grow with the room: these sizes on the 402-pt
    /// phone, still over 24 pt on the SE.
    @Test func triangleMarblesKeepTheirSizes() {
        let measured: [(Rules.Board, CGFloat)] = [
            (Rules.squareTriangleBoards[0], 46.8), (Rules.squareTriangleBoards[1], 37.4),
            (Rules.triangleBoards[0], 41.6), (Rules.triangleBoards[1], 37.4)
        ]
        for (board, size) in measured {
            let shown = MarblesFlatBoard(room: MarblesScene.boardRect(in: Self.phone).size, board: board)
            #expect(abs(shown.diameter - size) < 0.2, "\(board.lattice) \(board.count): \(shown.diameter)")
            let tight = MarblesFlatBoard(room: MarblesScene.boardRect(in: Self.small).size, board: board)
            #expect(tight.diameter >= 24, "\(board.lattice) \(board.count): \(tight.diameter)")
        }
        let stack = Rules.squareTriangleStackBoards[0]
        for (size, least) in [(Self.phone, CGFloat(35.5)), (Self.small, 33)] {
            let room = MarblesScene.boardRect(in: size, stackTags: true).size
            let shown = MarblesPyramidNode(size: room, board: stack).board
            let ball = shown.project(shown.center).scale * 0.84
            #expect(ball >= least, "stack \(size): \(ball)")
        }
    }

    private func stacks(_ lattice: Rules.Lattice) -> [Rules.Board] {
        Rules.Line.lines(lattice).flatMap { Rules.boards($0, lattice: lattice) }.filter { $0.mode == .pyramid }
    }

    /// Never smaller than the plain fit (players asked for bigger boards,
    /// 2026-12-23: 「題目放大的範圍可以再大一點」), capped at 36 pt; the view
    /// centers on the wooden base, and whenever the marbles grow past the
    /// plain fit the whole base stays on screen.
    @Test func pyramidMarblesAreCappedOnBigPhonesAndKeepTheirSizeOnSmallOnes() {
        for lattice in Rules.Lattice.allCases {
            for board in stacks(lattice) {
                let cells = board.cells.map { MarblesLayout.position($0, in: lattice) }
                for size in [Self.phone, Self.small] {
                    for tags in [false, true] {
                        let room = MarblesScene.boardRect(in: size, stackTags: tags).size
                        let node = MarblesPyramidNode(size: room, board: board)
                        let shown = node.board
                        let fitted = Board3D(size: room, cells: cells, cellRadius: 0.5)
                        let ball = shown.project(shown.center).scale * 0.84
                        let fittedBall = min(36, fitted.project(fitted.center).scale * 0.84)
                        let label = "\(lattice) \(board.count) \(size) tags \(tags): \(ball)"
                        #expect(ball >= fittedBall - 0.01 && ball <= 36.01, "\(label)")
                        let outside = node.footprint.map { shown.project($0).point }
                            .filter { abs($0.x) > room.width / 2 || abs($0.y) > room.height / 2 }
                        #expect(outside.isEmpty || ball < fittedBall + 0.01, "\(label): base off at \(outside)")
                    }
                }
            }
        }
    }

    /// Ten loose pieces on a big phone still show marbles big enough to make
    /// out, and the pyramid keeps its marbles' size.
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

    /// Every slot sits in the row; a row too long for the screen slides, and
    /// sliding to any piece shows its whole slot.
    private func check(_ tray: MarblesTray, loose: [Int], in rect: CGRect) {
        tray.sync(loose, hiding: nil, shapes: [:], selected: nil)
        let slots = loose.compactMap { tray.slots[$0] }
        #expect(slots.count == loose.count)
        #expect(slots.allSatisfy { $0.minY >= rect.minY - 0.01 && $0.maxY <= rect.maxY + 0.01 }, "\(loose)")
        #expect(tray.canScroll == (tray.contentWidth > rect.width), "\(loose)")
        if !tray.canScroll {
            #expect(slots.allSatisfy { rect.insetBy(dx: -0.01, dy: -0.01).contains($0) }, "\(loose)")
        }
        for piece in loose {
            tray.reveal(piece)
            if let slot = tray.slots[piece] {
                #expect(rect.insetBy(dx: -0.01, dy: -0.01).contains(slot), "\(loose) \(piece)")
            }
        }
        tray.scroll(by: .greatestFiniteMagnitude)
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
