import CoreGraphics
import Testing
@testable import SmallGame

/// The user's complaint: characters slid about in one still pose. The walk
/// must step with the ground covered (no skating, no stepping on the spot)
/// and settle back to the plain pose when the character stops.
struct GaitTests {
    private let frame = 1.0 / 60

    /// Walks `stride` points a frame along x from `start`.
    private func walk(_ gait: inout Gait, from start: CGFloat, by stride: CGFloat, frames: Int) -> CGFloat {
        var x = start
        gait.move(to: CGPoint(x: x, y: 0), dt: frame)
        for _ in 0..<frames {
            x += stride
            gait.move(to: CGPoint(x: x, y: 0), dt: frame)
        }
        return x
    }

    @Test func standingStillNeverMoves() {
        var gait = Gait(.walk(step: 20, bounce: 4), calm: false)
        for _ in 0..<120 {
            gait.move(to: CGPoint(x: 50, y: 50), dt: frame)
        }
        #expect(gait.pose == .rest)
        #expect(!gait.isWalking)
        #expect(gait.distance == 0)
    }

    @Test func stoppingSettlesBackToRest() {
        var gait = Gait(.walk(step: 20, bounce: 4), calm: false)
        let x = walk(&gait, from: 0, by: 1.3, frames: 60)
        #expect(gait.pose != .rest)
        // Within the fade (and a frame or two), standing still is the plain pose again.
        for _ in 0..<Int(Gait.fade / frame) + 3 {
            gait.move(to: CGPoint(x: x, y: 0), dt: frame)
        }
        #expect(gait.pose == .rest)
        #expect(!gait.isWalking)
        #expect(gait.isSettled)
    }

    @Test func restPoseIsWornOnceBeforeLettingGo() {
        // The frame the walk fades out still asks for the rest pose to be
        // worn; only after that are idle actions left alone.
        var gait = Gait(.walk(step: 20, bounce: 4), calm: false)
        var x = walk(&gait, from: 0, by: 1.3, frames: 30)
        #expect(!gait.isSettled)
        var frames = 0
        while gait.isWalking {
            gait.move(to: CGPoint(x: x, y: 0), dt: frame)
            frames += 1
        }
        #expect(!gait.isSettled)
        gait.move(to: CGPoint(x: x, y: 0), dt: frame)
        #expect(gait.isSettled)
        // Moving again wakes it at once.
        x += 1.3
        gait.move(to: CGPoint(x: x, y: 0), dt: frame)
        #expect(!gait.isSettled && gait.isWalking)
        #expect(frames <= Int(Gait.fade / frame) + 2)
    }

    @Test func stepsFollowDistanceNotTime() {
        // The same 100 points slowly and quickly land on the same step and pose.
        var slow = Gait(.walk(step: 20, bounce: 4), calm: false)
        var fast = Gait(.walk(step: 20, bounce: 4), calm: false)
        _ = walk(&slow, from: 0, by: 0.5, frames: 200)
        _ = walk(&fast, from: 0, by: 2, frames: 50)
        #expect(slow.stepIndex == 5)
        #expect(fast.stepIndex == 5)
        #expect(abs(slow.distance - fast.distance) < 1e-6)
        #expect(slow.pose == fast.pose)
    }

    @Test func swayAlternatesAndBounceLandsEachStep() {
        let style = Gait.Style.walk(step: 20, bounce: 4)
        let left = Gait.pose(style, distance: 10, amount: 1)
        let right = Gait.pose(style, distance: 30, amount: 1)
        // Mid-step: up in the air and leaning, the other way on the next step.
        #expect(left.lift == 4)
        #expect(left.rotation > 0 && right.rotation < 0)
        #expect(abs(left.rotation + right.rotation) < 1e-9)
        // A footfall: feet on the ground and squashed, not stretched.
        let footfall = Gait.pose(style, distance: 40, amount: 1)
        #expect(abs(footfall.lift) < 1e-9)
        #expect(footfall.scaleY < 1 && footfall.scaleX > 1)
        #expect(left.scaleY > 1)
    }

    @Test func crawlWigglesWithoutHopping() {
        let style = Gait.Style.crawl(step: 6)
        for distance in stride(from: CGFloat(0), to: 30, by: 1.5) {
            let pose = Gait.pose(style, distance: distance, amount: 1)
            #expect(pose.lift == 0)
            #expect(pose.scaleX == 1 && pose.scaleY == 1)
        }
        #expect(Gait.pose(style, distance: 3, amount: 1).rotation > 0.1)
    }

    @Test func reduceMotionKeepsTheStepsButNotTheSway() {
        // Reduce Motion: no lean, hop or squash ever reaches the body, but
        // the steps still count, so the scout's stride drawings still swap
        // and his feet still match the ground covered.
        var gait = Gait(.walk(step: 20, bounce: 4), calm: true)
        var x: CGFloat = 0
        gait.move(to: CGPoint(x: x, y: 0), dt: frame)
        for _ in 0..<60 {
            x += 1.3
            gait.move(to: CGPoint(x: x, y: 0), dt: frame)
            #expect(gait.pose == .rest)
        }
        #expect(gait.isWalking)
        #expect(gait.stepIndex == Int(x / 20))
    }
}
