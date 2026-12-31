import Foundation

/// One run of numbered levels. Most puzzles have a single line; Marble
/// Pyramid has one per board and lattice.
struct LevelLine: Hashable {
    let game: GameID
    var part: String?

    var key: String { (["levels", game.rawValue] + (part.map { [$0] } ?? [])).joined(separator: ".") }

    /// Every line there is, for Settings → reset.
    static var all: [LevelLine] {
        GameID.allCases.filter(\.hasLevels).flatMap { game in
            game == .marbles ? MarblesSave.lines.map { MarblesSave.levelLine($0.line, lattice: $0.lattice) }
                             : [LevelLine(game: game)]
        }
    }

    /// Levels cleared before the log existed, when they could only be cleared
    /// in order. nil `cloud` reads this device alone.
    func clearedInOrder(defaults: UserDefaults, cloud: KeyValueSyncStore?) -> Int {
        let saves = SaveStore(defaults: defaults, cloud: cloud)
        let record = ScoreStore(defaults: defaults, cloud: cloud).highScore(for: game)
        switch game {
        case .marbles:
            let save = saves.load(MarblesSave.self, for: .marbles)
            let own = MarblesSave.lines.first { MarblesSave.levelLine($0.line, lattice: $0.lattice) == self }
            return own.map { save.cleared($0.line, lattice: $0.lattice) } ?? 0
        case .pipes: return max(record, saves.load(PipesSave.self, for: .pipes).puzzleCleared)
        default: return record
        }
    }
}

/// Which levels of a line are cleared, in any order, and which one is up.
nonisolated struct LevelLog: Codable, Equatable {
    private(set) var cleared: IndexSet
    private(set) var current: Int
    private(set) var updatedAt: Date

    /// The first `count` levels cleared in order.
    init(clearedInOrder count: Int = 0) {
        cleared = count > 0 ? IndexSet(1...count) : []
        current = max(count, 0) + 1
        updatedAt = .distantPast
    }

    /// Marks `level` cleared and moves on to the next one that isn't.
    mutating func clear(_ level: Int, at date: Date) {
        cleared.insert(level)
        open(nextOpen(after: level), at: date)
    }

    mutating func open(_ level: Int, at date: Date) {
        current = level
        updatedAt = date
    }

    /// Both devices' cleared levels; the level up is the newer device's.
    func merged(with other: LevelLog) -> LevelLog {
        var merged = updatedAt >= other.updatedAt ? self : other
        merged.cleared = cleared.union(other.cleared)
        return merged
    }

    private func nextOpen(after level: Int) -> Int {
        var next = level + 1
        while cleared.contains(next) { next += 1 }
        return next
    }
}

/// Persists each line's `LevelLog` in UserDefaults, mirrored to iCloud when
/// sync is on.
struct LevelStore {
    private let defaults: UserDefaults
    private let cloud: KeyValueSyncStore?
    private let now: () -> Date

    init(defaults: UserDefaults = .standard,
         cloud: KeyValueSyncStore? = ScoreStore.defaultCloud(),
         now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.cloud = cloud
        self.now = now
    }

    func log(for line: LevelLine) -> LevelLog {
        let local = defaults.data(forKey: line.key).flatMap(Self.decode)
        let remote = cloud?.data(forKey: line.key).flatMap(Self.decode)
        // A record another device wrote after it started keeping a log counts
        // levels cleared in any order, so it can't be read as 1 to N.
        let own = local ?? LevelLog(clearedInOrder: line.clearedInOrder(defaults: defaults,
                                                                        cloud: remote == nil ? cloud : nil))
        return remote.map(own.merged) ?? own
    }

    @discardableResult
    func clear(_ level: Int, on line: LevelLine) -> LevelLog {
        change(line) { $0.clear(level, at: now()) }
    }

    @discardableResult
    func open(_ level: Int, on line: LevelLine) -> LevelLog {
        change(line) { $0.open(level, at: now()) }
    }

    /// Part of Settings → reset. The caller synchronizes the cloud.
    func removeAll() {
        for line in LevelLine.all {
            defaults.removeObject(forKey: line.key)
            cloud?.removeObject(forKey: line.key)
        }
    }

    private func change(_ line: LevelLine, _ edit: (inout LevelLog) -> Void) -> LevelLog {
        var log = log(for: line)
        edit(&log)
        guard let data = try? JSONEncoder().encode(log) else { return log }
        defaults.set(data, forKey: line.key)
        if let cloud {
            cloud.set(data, forKey: line.key)
            cloud.synchronize()
        }
        return log
    }

    private static func decode(_ data: Data) -> LevelLog? {
        try? JSONDecoder().decode(LevelLog.self, from: data)
    }
}
