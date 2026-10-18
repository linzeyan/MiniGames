import Foundation

extension DashRules {
    /// The runner's moves: a lane change on one channel, a jump or slide on
    /// the other, so he can switch lanes mid-air. A swipe for a channel
    /// that's busy waits in a one-move buffer and fires when it frees. Down
    /// in the air lands at once into a slide, and up mid-slide jumps at once:
    /// waiting out the slide would leave no time to clear a cone right after
    /// a laundry pole.
    struct Runner: Equatable {
        enum Move: Equatable {
            case left, right, jump, slide
        }

        enum Pose: Equatable {
            case running
            case jumping(elapsed: Double)
            case sliding(elapsed: Double)
        }

        /// The lane he's in, or moving into.
        private(set) var lane = 0
        private(set) var fromLane = 0
        private(set) var laneElapsed = DashRules.laneChangeTime
        private(set) var pose = Pose.running
        private(set) var buffered: Move?

        var isChangingLanes: Bool {
            laneElapsed < DashRules.laneChangeTime
        }

        /// Continuous lane, for drawing him between lanes.
        var lanePosition: Double {
            let step = min(1, laneElapsed / DashRules.laneChangeTime)
            return Double(fromLane) + Double(lane - fromLane) * step
        }

        /// The lane obstacles and pickups see: whichever he's nearer.
        var currentLane: Int {
            Int(lanePosition.rounded())
        }

        var isAirborne: Bool {
            if case .jumping = pose { return true }
            return false
        }

        var isSliding: Bool {
            if case .sliding = pose { return true }
            return false
        }

        /// Meters off the ground: a parabola over the jump.
        var height: Double {
            guard case let .jumping(elapsed) = pose else { return 0 }
            let along = min(1, elapsed / DashRules.jumpTime)
            return 4 * DashRules.jumpHeight * along * (1 - along)
        }

        mutating func perform(_ move: Move) {
            switch move {
            case .left, .right:
                if isChangingLanes {
                    buffer(move)
                } else {
                    let target = lane + (move == .left ? -1 : 1)
                    // Into the wall: nothing happens, and nothing is kept for later.
                    guard DashRules.lanes.contains(target) else { return }
                    fromLane = lane
                    lane = target
                    laneElapsed = 0
                }
            case .jump:
                if isAirborne {
                    buffer(move)
                } else {
                    pose = .jumping(elapsed: 0)
                }
            case .slide:
                if isSliding {
                    buffer(move)
                } else {
                    pose = .sliding(elapsed: 0)
                }
            }
        }

        mutating func advance(by dt: Double) {
            if isChangingLanes {
                laneElapsed = min(DashRules.laneChangeTime, laneElapsed + dt)
            }
            switch pose {
            case .running:
                break
            case let .jumping(elapsed):
                pose = elapsed + dt >= DashRules.jumpTime ? .running : .jumping(elapsed: elapsed + dt)
            case let .sliding(elapsed):
                pose = elapsed + dt >= DashRules.slideTime ? .running : .sliding(elapsed: elapsed + dt)
            }
            if let move = buffered, !isBusy(for: move) {
                buffered = nil
                perform(move)
            }
        }

        /// One move waits; a third swipe while one is waiting is dropped.
        private mutating func buffer(_ move: Move) {
            if buffered == nil {
                buffered = move
            }
        }

        private func isBusy(for move: Move) -> Bool {
            switch move {
            case .left, .right: isChangingLanes
            case .jump: isAirborne
            case .slide: isSliding
            }
        }
    }
}
