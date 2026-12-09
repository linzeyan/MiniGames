import SpriteKit

/// A walk drawn from how far a character has gone, not from the clock: the
/// sway, the bounce and the stride frames advance with distance, so a fast
/// walker steps fast, a stopped one stops, and the feet never skate. Time
/// only fades the motion in and out over `fade`, so a stop settles back to
/// the plain pose instead of freezing mid-sway or snapping to it.
nonisolated struct Gait {
    /// How a body moves over one step (one foot down to the other).
    struct Style {
        /// Points travelled per step.
        var step: CGFloat
        /// Lean either way at mid-step, in radians; alternates every step.
        var sway: CGFloat
        /// Rise at mid-step, in points; back on the ground at each footfall.
        var bounce: CGFloat
        /// Share of the height squashed at a footfall and stretched at mid-step.
        var squash: CGFloat

        /// Two-legged and bouncy: pets, spirits and the monsters.
        static func walk(step: CGFloat, bounce: CGFloat) -> Style {
            Style(step: step, sway: 0.08, bounce: bounce, squash: 0.05)
        }

        /// Six legs on a trunk: a quick small wiggle, no hop.
        static func crawl(step: CGFloat) -> Style {
            Style(step: step, sway: 0.12, bounce: 0, squash: 0)
        }
    }

    struct Pose: Equatable {
        var rotation: CGFloat
        var lift: CGFloat
        var scaleX: CGFloat
        var scaleY: CGFloat

        static let rest = Pose(rotation: 0, lift: 0, scaleX: 1, scaleY: 1)
    }

    /// Time to fade the walk fully in or out.
    static let fade: TimeInterval = 0.15
    /// Less than this a frame counts as standing still: eased positions
    /// leave float dust behind.
    static let still: CGFloat = 0.01

    let style: Style
    /// Reduce Motion is on: steps still count, so stride frames swap, but
    /// the body never sways, hops or squashes.
    let calm: Bool
    /// Distance walked so far; the walk's only clock.
    private(set) var distance: CGFloat = 0
    /// 0 standing ... 1 in full stride.
    private(set) var amount: CGFloat = 0
    /// Faded out a frame ago or more, so the rest pose has been worn once:
    /// from here the node is left to its idle actions, which a pose written
    /// every frame would trample.
    private(set) var isSettled = true
    private var last: CGPoint?

    init(_ style: Style, calm: Bool) {
        self.style = style
        self.calm = calm
    }

    /// Feeds where the body is this frame, `dt` seconds after the last.
    mutating func move(to point: CGPoint, dt: TimeInterval) {
        defer { last = point }
        guard let last else { return }
        let moved = hypot(point.x - last.x, point.y - last.y)
        distance += moved
        let change = CGFloat(dt / Self.fade)
        let before = amount
        amount = moved > Self.still ? min(1, amount + change) : max(0, amount - change)
        isSettled = before == 0 && amount == 0
    }

    var isWalking: Bool { amount > 0 }

    /// Which step the walk is on, for swapping stride frames at each footfall.
    var stepIndex: Int { Int((distance / style.step).rounded(.down)) }

    var pose: Pose { calm ? .rest : Self.pose(style, distance: distance, amount: amount) }

    static func pose(_ style: Style, distance: CGFloat, amount: CGFloat) -> Pose {
        guard amount > 0 else { return .rest }
        let swing = sin(distance / style.step * .pi)
        let rise = abs(swing)
        // +1 at a footfall (squashed), -1 at mid-step (stretched).
        let squash = style.squash * amount * (1 - 2 * rise)
        return Pose(rotation: style.sway * amount * swing, lift: style.bounce * amount * rise,
                     scaleX: 1 + squash / 2, scaleY: 1 - squash)
    }
}

extension SKNode {
    /// Puts the node in `pose` at `base`: `facing` is its left/right flip and
    /// `angle` the turn it rests at (a beetle climbing head-up).
    func wear(_ pose: Gait.Pose, at base: CGPoint, facing: CGFloat = 1, angle: CGFloat = 0) {
        position = CGPoint(x: base.x, y: base.y + pose.lift)
        zRotation = angle + pose.rotation
        xScale = facing * pose.scaleX
        yScale = pose.scaleY
    }
}
