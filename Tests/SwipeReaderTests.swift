import CoreGraphics
import Testing
@testable import SmallGame

// Swipes are read into locals before asserting: `update` is mutating, and
// calling it inside `#expect` hides whether the anchor carried over.
struct SwipeReaderTests {
    private static let threshold: CGFloat = 18

    /// A thumb resting or wobbling on the glass must not turn the train or
    /// switch lanes; only a deliberate flick counts.
    @Test func travelShortOfTheThresholdIsNotASwipe() {
        var reader = SwipeReader(anchor: .zero, threshold: Self.threshold)
        let wobble = reader.update(to: CGPoint(x: 10, y: -6))
        let diagonal = reader.update(to: CGPoint(x: 15, y: 15))
        #expect(wobble == nil)
        #expect(diagonal == nil)
    }

    /// The swipe fires mid-drag, as soon as the finger is far enough, and
    /// follows the dominant axis — a sloppy rightward flick is still "right".
    /// Scene coordinates: y grows upward, so +y is up.
    @Test func swipeFollowsTheDominantAxis() {
        var right = SwipeReader(anchor: .zero, threshold: Self.threshold)
        var left = SwipeReader(anchor: .zero, threshold: Self.threshold)
        var up = SwipeReader(anchor: .zero, threshold: Self.threshold)
        var down = SwipeReader(anchor: .zero, threshold: Self.threshold)
        let readRight = right.update(to: CGPoint(x: 20, y: 9))
        let readLeft = left.update(to: CGPoint(x: -20, y: -9))
        let readUp = up.update(to: CGPoint(x: 9, y: 20))
        let readDown = down.update(to: CGPoint(x: -9, y: -20))
        #expect(readRight == .right)
        #expect(readLeft == .left)
        #expect(readUp == .up)
        #expect(readDown == .down)
    }

    /// One stroke carries several swipes: after "right" the anchor sits under
    /// the finger, so turning the stroke downward reads as "down" without
    /// lifting — the snake's U-turn in a single gesture.
    @Test func oneStrokeCarriesATurn() {
        var reader = SwipeReader(anchor: .zero, threshold: Self.threshold)
        let first = reader.update(to: CGPoint(x: 20, y: 0))
        let second = reader.update(to: CGPoint(x: 22, y: -20))
        #expect(first == .right)
        #expect(second == .down)
    }

    /// Re-anchoring means a long drag counts once per threshold of travel,
    /// not once per frame past the first threshold.
    @Test func eachSwipeNeedsAFreshThresholdOfTravel() {
        var reader = SwipeReader(anchor: .zero, threshold: Self.threshold)
        let first = reader.update(to: CGPoint(x: 20, y: 0))
        let tooSoon = reader.update(to: CGPoint(x: 30, y: 0))
        let again = reader.update(to: CGPoint(x: 38, y: 0))
        #expect(first == .right)
        #expect(tooSoon == nil)
        #expect(again == .right)
    }
}
