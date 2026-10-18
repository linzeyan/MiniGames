import CoreGraphics

/// Reads a drag as discrete swipes, for the games steered by flicks rather
/// than held: the snake turns, the runner switches lanes, sweets swap.
///
/// A swipe fires the moment the finger has traveled `threshold` along its
/// dominant axis — not on lift — so a flick feels instant. The anchor then
/// jumps to the finger, which lets one unbroken stroke carry several swipes:
/// "right, then down" is a U-turn without lifting the thumb. A game that
/// wants one swipe per touch simply stops reading after the first.
struct SwipeReader {
    enum Direction: Equatable {
        case up, down, left, right
    }

    /// Travel along the dominant axis that counts as a swipe. Each game picks
    /// its own: a grid cell's fraction for sweets, a fixed flick elsewhere.
    let threshold: CGFloat
    private(set) var anchor: CGPoint

    init(anchor: CGPoint, threshold: CGFloat) {
        self.anchor = anchor
        self.threshold = threshold
    }

    /// The swipe this finger position completes, if any. Directions are in
    /// the caller's coordinates: in a SpriteKit scene y grows upward, so
    /// `.up` is toward the top of the screen.
    mutating func update(to point: CGPoint) -> Direction? {
        let dx = point.x - anchor.x
        let dy = point.y - anchor.y
        guard max(abs(dx), abs(dy)) >= threshold else { return nil }
        anchor = point
        if abs(dx) >= abs(dy) {
            return dx > 0 ? .right : .left
        }
        return dy > 0 ? .up : .down
    }
}
