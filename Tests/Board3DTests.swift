import SpriteKit
import Testing
@testable import SmallGame

/// Board3D picks cells by projecting them with its own camera math, so a
/// tap lands on the ball the player sees in front.
struct Board3DTests {
    private func board(_ cells: [SIMD3<Float>]) -> Board3D {
        Board3D(size: CGSize(width: 400, height: 400), cells: cells)
    }

    @Test func theBoardsMiddleIsTheViewsMiddle() {
        let board = board([SIMD3(-1, 0, 0), SIMD3(1, 0, 0), SIMD3(0, 2, 0)])
        #expect(board.center == SIMD3(0, 2.0 / 3, 0), "the camera aims at the balls' average")
        let middle = board.project(board.center)
        #expect(abs(middle.point.x) < 0.001 && abs(middle.point.y) < 0.001)
        board.setView(.init(yaw: 1.2, pitch: 0.3, distance: board.view.distance))
        #expect(abs(board.project(board.center).point.x) < 0.001)
    }

    /// Two balls one behind the other: the front one answers the tap, and
    /// turning the view around makes the other one the front.
    @Test func aTapPicksTheFrontBall() {
        let board = board([SIMD3(0, 0, 1), SIMD3(0, 0, -1)])
        board.setView(.init(yaw: 0, pitch: 0, distance: board.view.distance))
        #expect(board.cell(at: .zero) == 0)
        board.setView(.init(yaw: .pi, pitch: 0, distance: board.view.distance))
        #expect(board.cell(at: .zero) == 1)
        #expect(board.cell(at: .zero, among: [0]) == 0)
        #expect(board.cell(at: CGPoint(x: 190, y: 0)) == nil)
    }

    /// Right on screen is right in the world, up is up.
    @Test func screenDirectionsFollowTheCamera() {
        let board = board([SIMD3(-1, 0, 0), SIMD3(1, 0, 0)])
        board.setView(.init(yaw: 0, pitch: 0, distance: board.view.distance))
        #expect(board.project(SIMD3(1, 0, 0)).point.x > 0)
        #expect(board.project(SIMD3(0, 1, 0)).point.y > 0)
    }

    @Test func viewStaysInRange() {
        let board = board([SIMD3(0, 0, 0), SIMD3(1, 0, 0)])
        board.setView(.init(yaw: 0, pitch: 3, distance: 1000))
        #expect(board.view.pitch < .pi / 2)
        #expect(board.zoomRange.contains(board.view.distance))
    }

    /// The fitted distance is the closest camera that still shows every
    /// point inside the margin: a lawn corner never runs off the screen,
    /// and the board isn't shrunk more than it has to be.
    @Test func fittingKeepsEveryPointInside() {
        let corners: [SIMD3<Float>] = [SIMD3(-3, -1, -3), SIMD3(3, -1, -3), SIMD3(-3, -1, 3), SIMD3(3, -1, 3),
                                       SIMD3(0, 2, 0)]
        let board = board(corners)
        board.setView(.init(yaw: 0.7, pitch: 0.5, distance: board.view.distance))
        let fitted = board.distance(fitting: corners, margin: 10)
        board.setView(.init(yaw: 0.7, pitch: 0.5, distance: fitted))
        let worst = corners.map { board.project($0).point }.map { max(abs($0.x), abs($0.y)) }.max() ?? 0
        #expect(worst <= 190.01, "every corner inside 200 - 10")
        #expect(worst > 185, "and not much further away than needed")
    }
}
