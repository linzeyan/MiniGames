import CoreGraphics

/// Pure rules for "Trash Truck Dash", a three-lane runner seen from behind:
/// the pace and how hard each level deals (DashPace.swift), the runner's
/// moves with their one-swipe buffer (`Runner`, in DashRunner.swift), the
/// obstacle rows and their reachability guarantee,
/// tripping, the gap to the garbage truck that stands in for lives, scoring,
/// and the pseudo-3D projection.
///
/// World: lanes -1, 0, 1 left to right; a `mark` is meters along the alley
/// from the start of the run, and "ahead" is meters in front of the runner.
/// Every number here is a paper estimate, to be tuned on a device.
enum DashRules {
    static let lanes = -1...1

    // MARK: - Moves

    static let laneChangeTime = 0.16
    static let jumpTime = 0.62
    /// Meters, at the top of the jump.
    static let jumpHeight = 1.2
    static let slideTime = 0.65
    /// Seeing a row and starting to move: the slack every gap must leave.
    static let reactionTime = 0.35

    // MARK: - Obstacles

    enum Obstacle: CaseIterable {
        /// A parked scooter fills its lane: the only way past is another lane.
        case scooter
        /// Low: jump it.
        case cone
        /// A bamboo pole of laundry at chest height: slide under it.
        case laundry

        /// Meters it takes up along the alley.
        var depth: Double {
            switch self {
            case .scooter: 1.4
            case .cone: 0.4
            case .laundry: 0.3
            }
        }

        /// Whether the runner's pose takes him past it in its own lane.
        func isCleared(by runner: Runner) -> Bool {
            switch self {
            case .scooter: false
            case .cone: runner.isAirborne
            case .laundry: runner.isSliding
            }
        }
    }

    /// Meters the runner takes up along the alley.
    static let runnerDepth = 0.5

    /// Whether an obstacle `ahead` meters away (negative once passed) in
    /// `lane` trips the runner. Front or side makes no difference.
    static func trips(_ obstacle: Obstacle, lane: Int, ahead: Double, runner: Runner) -> Bool {
        lane == runner.currentLane
            && abs(ahead) < (obstacle.depth + runnerDepth) / 2
            && !obstacle.isCleared(by: runner)
    }

    // MARK: - Recyclables

    enum Recyclable: CaseIterable {
        case bottle, can
    }

    struct Item: Equatable {
        let kind: Recyclable
        let lane: Int
        let mark: Double
        /// Meters above the road.
        let height: Double
    }

    static let itemsPerRun = 5
    /// Height of a pickup lying in the road, about the runner's waist.
    static let itemFloat = 0.35
    static let itemReach = 0.8
    /// The runner's reach up from his feet, standing and sliding.
    static let bodyHeight = 1.3
    static let slideHeight = 0.6

    static func picksUp(_ item: Item, ahead: Double, runner: Runner) -> Bool {
        let reach = runner.isSliding ? slideHeight : bodyHeight
        return item.lane == runner.currentLane
            && abs(ahead) < itemReach
            && item.height >= runner.height - 0.2
            && item.height <= runner.height + reach
    }

    // MARK: - Rows

    /// One row of obstacles across the alley, with any recyclables placed
    /// along with it.
    struct Row: Equatable {
        let mark: Double
        /// Indexed by lane + 1.
        let obstacles: [Obstacle?]
        var items: [Item] = []

        func obstacle(in lane: Int) -> Obstacle? {
            obstacles[lane + 1]
        }

        /// Lanes there's a way through, by stepping aside or by jumping or sliding.
        var openLanes: [Int] {
            DashRules.lanes.filter { obstacle(in: $0) != .scooter }
        }
    }

    /// The tightest spacing any level deals: the old 8–18 m, at the top.
    static let minRowGap = 8.0
    static let firstRow = 30.0

    /// Lane switches a runner needs, at worst, from wherever he got through
    /// `row` to the nearest way through `next`.
    static func switchesNeeded(from row: Row, to next: Row) -> Int {
        row.openLanes.map { from in
            next.openLanes.map { abs($0 - from) }.min() ?? lanes.count
        }.max() ?? 0
    }

    /// Whether the gap between two rows leaves time to react and make every
    /// lane switch needed, at the speed the runner will be doing by then.
    static func isReachable(from row: Row, to next: Row) -> Bool {
        let time = (next.mark - row.mark) / speed(atDistance: next.mark)
        return Double(switchesNeeded(from: row, to: next)) * laneChangeTime + reactionTime <= time
    }

    /// Deals the rows of one run from a seed. Every row it deals leaves a way
    /// through and is reachable from the one before: a layout that isn't is
    /// redrawn, and as a last resort its scooters become cones, which every
    /// lane can get past without switching.
    struct RowGenerator {
        private var rng: SeededRandom
        private var previous: Row?
        private(set) var nextMark: Double

        /// `start` is where the run begins, in meters: past 0 only for a
        /// debug run started at a later level.
        init(seed: UInt64, from start: Double = 0) {
            rng = SeededRandom(seed: seed)
            nextMark = start + DashRules.firstRow
        }

        mutating func next() -> Row {
            let mark = nextMark
            var row = Row(mark: mark, obstacles: layout(at: mark))
            for _ in 0..<8 {
                guard let previous, !DashRules.isReachable(from: previous, to: row) else { break }
                row = Row(mark: mark, obstacles: layout(at: mark))
            }
            if let previous, !DashRules.isReachable(from: previous, to: row) {
                row = Row(mark: mark, obstacles: row.obstacles.map { $0 == .scooter ? .cone : $0 })
            }
            row.items = items(for: row, after: previous?.mark ?? mark - DashRules.minRowGap)
            previous = row
            let gap = DashRules.rowGap(level: DashRules.level(atDistance: mark))
            nextMark = mark + gap.lowerBound + rng.unit() * (gap.upperBound - gap.lowerBound)
            return row
        }

        private mutating func layout(at mark: Double) -> [Obstacle?] {
            let doubleChance = DashRules.doubleChance(level: DashRules.level(atDistance: mark))
            let count = rng.unit() < doubleChance ? 2 : 1
            var open = Array(DashRules.lanes)
            var obstacles = [Obstacle?](repeating: nil, count: DashRules.lanes.count)
            for _ in 0..<count {
                let lane = open.remove(at: Int(rng.unit() * Double(open.count)))
                let roll = rng.unit()
                obstacles[lane + 1] = roll < 0.45 ? .scooter : roll < 0.75 ? .cone : .laundry
            }
            return obstacles
        }

        /// Sometimes a run of five: arcing over a cone along the jump, or
        /// lying in the road leading into a lane that's clear.
        private mutating func items(for row: Row, after previousMark: Double) -> [Item] {
            guard rng.unit() < 0.5 else { return [] }
            let kind: Recyclable = rng.unit() < 0.5 ? .bottle : .can
            let cones = DashRules.lanes.filter { row.obstacle(in: $0) == .cone }
            if let lane = cones.first, rng.unit() < 0.5 {
                let span = DashRules.jumpTime * DashRules.speed(atDistance: row.mark)
                return (0..<DashRules.itemsPerRun).map { index in
                    let along = 0.1 + 0.8 * Double(index) / Double(DashRules.itemsPerRun - 1)
                    return Item(kind: kind, lane: lane, mark: row.mark + (along - 0.5) * span,
                                height: DashRules.itemFloat + 4 * DashRules.jumpHeight * along * (1 - along))
                }
            }
            let clear = DashRules.lanes.filter { row.obstacle(in: $0) == nil }
            let lane = clear[Int(rng.unit() * Double(clear.count))]
            let spacing = min(1.5, (row.mark - previousMark - 2) / Double(DashRules.itemsPerRun - 1))
            return (0..<DashRules.itemsPerRun).map { index in
                let fromRow = 1 + spacing * Double(DashRules.itemsPerRun - 1 - index)
                return Item(kind: kind, lane: lane, mark: row.mark - fromRow, height: DashRules.itemFloat)
            }
        }
    }

    // MARK: - The gap to the truck

    /// Stands in for lives: how far the truck has pulled ahead, 0 to 1. A
    /// stumble lets it pull away; clean running and picking up recyclables
    /// close in. Catch it at 0 and the bag goes in; let it reach 1 and it's gone.
    struct Gap: Equatable {
        static let start = 0.3
        /// Closed per second of running without tripping.
        static let recovery = 0.025
        /// Closed per recyclable: a run of five is four seconds of clean
        /// running, so scoring is a way to chase the truck, not just not tripping.
        static let perItem = 0.02

        /// What a trip costs at `level`: forgiving at first, the old 0.25 at the top.
        static func penalty(level: Int) -> Double {
            DifficultyCurve.value(at: level, from: 0.15, to: 0.25)
        }
        /// Where the truck is after a catch: it drives on to the next stop.
        static let afterCatch = 0.5
        /// Seconds a stumble lasts: no further trips, and no closing in.
        static let stumbleTime = 1.0

        private(set) var value = Gap.start
        private(set) var stumbleLeft = 0.0
        /// Wait for Me: the truck never pulls further ahead than this.
        static let waitsAt = 0.6
        var truckWaits = false

        var isStumbling: Bool {
            stumbleLeft > 0
        }

        /// The truck got away: the run is over.
        var isLost: Bool {
            value >= 1
        }

        /// A trip at `level`. Returns false while still stumbling from the
        /// last one, which it doesn't count.
        mutating func trip(at level: Int) -> Bool {
            guard !isStumbling, !isLost else { return false }
            value = min(value + Gap.penalty(level: level), truckWaits ? max(value, Gap.waitsAt) : .infinity)
            stumbleLeft = Gap.stumbleTime
            return true
        }

        /// A recyclable picked up. Reaching 0 this way catches the truck on
        /// the next `advance`, like running it down.
        mutating func pickUp() {
            guard !isLost else { return }
            value = max(0, value - Gap.perItem)
        }

        /// Returns true on the step that catches the truck.
        mutating func advance(by dt: Double) -> Bool {
            guard !isLost else { return false }
            if isStumbling {
                stumbleLeft = max(0, stumbleLeft - dt)
                return false
            }
            value -= Gap.recovery * dt
            guard value <= 0 else { return false }
            value = Gap.afterCatch
            return true
        }
    }

    /// Meters ahead the truck is drawn for a gap. It never comes closer
    /// than this, because it hides the middle lane behind it: at top speed
    /// the road it leaves in view must still fit two lane switches plus a
    /// reaction. At a gap of 1 it's over the horizon.
    static let truckNearest = 12.5

    static func truckAhead(gap: Double) -> Double {
        truckNearest + (viewDistance - truckNearest) * min(1, max(0, gap))
    }

    // MARK: - Scoring

    static let pointsPerMeter = 1
    static let itemPoints = 10
    static let catchPoints = 500

    static func score(meters: Double, items: Int, catches: Int) -> Int {
        Int(meters) * pointsPerMeter + items * itemPoints + catches * catchPoints
    }

    // MARK: - Projection

    /// Meters of alley in view, out to the horizon.
    static let viewDistance = 45.0
    /// Meters between lane centers.
    static let laneMeters = 1.7

    /// World to screen for a camera behind and above the runner. Perspective
    /// is renormalized so the road meets the vanishing point exactly
    /// `viewDistance` ahead, not at infinity: everything spawns from that
    /// point and grows as it comes in.
    struct Projection: Equatable {
        /// How far behind the runner the perspective is taken from: smaller
        /// is a stronger rush as things come near.
        static let cameraBack = 20.0

        let vanishingPoint: CGPoint
        /// Screen y of the road under the runner's feet.
        let groundY: CGFloat
        /// Points per meter at the runner.
        let pointsPerMeter: CGFloat

        /// The horizon sits 62% up the screen, the runner's feet 17% up, and
        /// a lane is 27% of the screen wide at the runner.
        init(size: CGSize) {
            vanishingPoint = CGPoint(x: size.width / 2, y: size.height * 0.62)
            groundY = size.height * 0.17
            pointsPerMeter = size.width * 0.27 / CGFloat(DashRules.laneMeters)
        }

        /// Size relative to the runner's distance: 1 there, 0 at the
        /// horizon, more than 1 behind him.
        func scale(ahead: Double) -> CGFloat {
            let back = Self.cameraBack
            let far = back / (DashRules.viewDistance + back)
            return CGFloat((back / (max(ahead, -back / 2) + back) - far) / (1 - far))
        }

        /// Where a point `x` meters right of the alley's middle, `height`
        /// meters up and `ahead` meters away lands on screen.
        func point(x: Double, height: Double = 0, ahead: Double) -> CGPoint {
            let scale = scale(ahead: ahead)
            return CGPoint(x: vanishingPoint.x + CGFloat(x) * pointsPerMeter * scale,
                           y: vanishingPoint.y - (vanishingPoint.y - groundY) * scale
                               + CGFloat(height) * pointsPerMeter * scale)
        }

        func point(lane: Double, height: Double = 0, ahead: Double) -> CGPoint {
            point(x: lane * DashRules.laneMeters, height: height, ahead: ahead)
        }

        /// The camera's height in meters, where every horizontal line in the
        /// world meets the horizon.
        var eyeHeight: Double {
            Double((vanishingPoint.y - groundY) / pointsPerMeter)
        }
    }
}
