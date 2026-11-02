/// The pace of a dash and how hard each stretch of it deals, split from
/// DashRules.swift for its length.
extension DashRules {
    /// A run has no levels, so five seconds of running counts as one on the
    /// shared `DifficultyCurve`: the first 40 (3 min 20 s) stay easy, and the
    /// stepped climb starts about 17 minutes in.
    static let secondsPerLevel = 5.0

    static func level(at t: Double) -> Int {
        1 + Int(max(0, t) / secondsPerLevel)
    }

    /// Slower than the old 9 m/s start, so a first run has time to read rows.
    static let easiestSpeed = 7.0
    /// The old top speed, and the one `truckNearest` is sized for: faster and
    /// the truck would hide a row too close to react to.
    static let topSpeed = 18.0

    /// Held for the whole level, so meters and seconds convert exactly.
    static func speed(level: Int) -> Double {
        DifficultyCurve.value(at: level, from: easiestSpeed, to: topSpeed)
    }

    /// Meters per second `t` seconds into the run.
    static func speed(at t: Double) -> Double {
        speed(level: level(at: t))
    }

    /// Meters run by the start of each level, through the first one at top
    /// speed; past that the pace never changes.
    private static let levelStarts: [Double] = {
        var starts = [0.0]
        var level = 1
        while DifficultyCurve.progress(level: level) < 1 {
            starts.append(starts[level - 1] + speed(level: level) * secondsPerLevel)
            level += 1
        }
        return starts
    }()

    /// Meters covered `t` seconds into the run.
    static func distance(at t: Double) -> Double {
        let level = min(level(at: t), levelStarts.count)
        let into = max(0, t) - Double(level - 1) * secondsPerLevel
        return levelStarts[level - 1] + speed(level: level) * into
    }

    /// The level the run is in once it has covered `meters`, held at the
    /// first top-speed level beyond it (every knob is maxed by then). The row
    /// generator works in meters, so this is how it knows how hard to deal.
    static func level(atDistance meters: Double) -> Int {
        (levelStarts.lastIndex { $0 <= meters } ?? 0) + 1
    }

    /// The speed when the run has covered `meters`: how much time a gap
    /// between two rows gives the player.
    static func speed(atDistance meters: Double) -> Double {
        speed(level: level(atDistance: meters))
    }

    /// Meters between rows: roomy at first, the old 8–18 m at the top.
    static func rowGap(level: Int) -> ClosedRange<Double> {
        DifficultyCurve.value(at: level, from: 12, to: minRowGap)...DifficultyCurve.value(at: level, from: 24, to: 18)
    }

    /// Rows blocking two lanes: none through the easy levels (they used to
    /// start 30 s in), then up to the old 60%.
    static func doubleChance(level: Int) -> Double {
        level <= DifficultyCurve.easyUntil ? 0 : DifficultyCurve.value(at: level, from: 0, to: 0.6)
    }
}
