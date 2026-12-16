import Foundation

nonisolated extension MachineRules {
    struct Tuning: Equatable, Sendable {
        /// Parts the ball meets on its way, the tube and gate included.
        var chain: Int
        /// Of those, how many are taken out into the tray.
        var removed: Int
        /// Tray parts the machine doesn't need.
        var decoys: Int
        /// Grey blocks set where the working machine never goes.
        var blocks: Int
        var kinds: [Kind]
        /// The part this level shows for the first time.
        var introduces: Kind?
    }

    /// The level each part first turns up on. On that level it is in the
    /// machine for sure, in the tray when it can be.
    static let unlocks: [(kind: Kind, level: Int)] = [
        (.ramp, 1), (.longRamp, 4), (.spring, 8), (.belt, 12), (.fan, 17), (.funnel, 22), (.dominoes, 28),
        (.tube, 34), (.gate, 41), (.seesaw, 48)
    ]

    static func tuning(level: Int) -> Tuning {
        let level = max(1, level)
        let chain = min(9, Int(DifficultyCurve.value(at: level, from: 2, to: 9.99) + (level >= 10 ? 0.5 : 0)))
        let removed = Int(DifficultyCurve.value(at: level, from: 1, to: 6.99))
        return Tuning(chain: chain, removed: min(chain, removed),
                      decoys: level <= DifficultyCurve.easyUntil
                        ? 0 : max(0, Int(DifficultyCurve.value(at: level, from: -0.6, to: 2.99))),
                      blocks: Int(DifficultyCurve.value(at: level, from: 1, to: 6.99)),
                      kinds: unlocks.filter { $0.level <= level }.map(\.kind),
                      introduces: unlocks.first { $0.level == level }?.kind)
    }

    struct Level: Sendable {
        let number: Int
        /// Everything already on the board: the hopper, the beaker, grey
        /// blocks and the parts of the machine left in place.
        let fixed: [Piece]
        /// The parts taken out, in the order the ball meets them.
        let solution: [Piece]
        /// What the tray holds: the solution's kinds and any decoys, in `Kind` order.
        let tray: [Kind]
        let introduces: Kind?

        var whole: [Piece] { fixed + solution }
    }

    static func level(_ number: Int) -> Level {
        let number = max(1, number)
        var tuning = tuning(level: number)
        var rng = SeededRandom(seed: UInt64(number) &* 0x9E37_79B9_7F4A_7C15 ^ 0x6D61_6368_696E_6521)
        for attempt in 0..<240 {
            if attempt == 120 { tuning.chain = max(tuning.removed, tuning.chain - 1) }
            var builder = LevelBuilder(number: number, tuning: tuning, rng: rng)
            if let level = builder.build() { return level }
            rng = builder.rng
        }
        return fallback(number)
    }

    /// A level that is known to work (level 1's machine), should a number
    /// ever fail every attempt.
    static func fallback(_ number: Int) -> Level {
        Level(number: number,
              fixed: [Piece(kind: .hopper, cell: Cell(x: 3, y: 13)), Piece(kind: .ramp, cell: Cell(x: 6, y: 7)),
                      Piece(kind: .beaker, cell: Cell(x: 7, y: 0))],
              solution: [Piece(kind: .ramp, cell: Cell(x: 3, y: 10))], tray: [.ramp], introduces: nil)
    }
}

extension SeededRandom {
    nonisolated mutating func below(_ count: Int) -> Int { count <= 1 ? 0 : Int(next() % UInt64(count)) }
}
