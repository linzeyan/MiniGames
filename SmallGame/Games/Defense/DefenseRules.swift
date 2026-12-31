import Foundation

/// Pure rules for "Lunchbox Defense": what each defender and bug costs and
/// does, the coin / slipper bookkeeping, and how the endless bug stream ramps
/// up. Distances are in board cells and damage in pebble hits, so the scene
/// is free to size the board per screen.
enum DefenseRules {
    static let lanes = 5
    static let startingCoins = 150
    /// Coins that trickle in on their own, so a run can never stall broke
    /// with an empty board.
    static let allowance = 25
    static let allowanceInterval: Double = 8
    /// A quiet opening to set up the first defenders.
    static let firstBugDelay: Double = 15
    static let waveLength: Double = 45

    static let piggyIncome = 25
    static let piggyInterval: Double = 12
    static let slingshotInterval: Double = 1.4
    static let firecrackerFuse: Double = 0.8
    static let firecrackerDamage: Double = 20
    /// Blast reach in cells either way along the lane; one lane to each side.
    static let firecrackerReach: Double = 1.5

    static func pay(_ coins: Int, doubled: Bool) -> Int {
        doubled ? coins * 2 : coins
    }

    enum Defender: CaseIterable {
        case piggyBank, slingshot, schoolbag, firecracker

        var cost: Int {
            switch self {
            case .piggyBank, .schoolbag: 50
            case .slingshot: 100
            case .firecracker: 150
            }
        }

        /// Seconds of a 1-bite-per-second chewing it survives.
        var hp: Double {
            self == .schoolbag ? 30 : 4
        }

        /// Seconds before the same card can be played again. The wall and
        /// the bomb recharge slowly, or a full purse would spam them.
        var cooldown: Double {
            switch self {
            case .piggyBank, .slingshot: 5
            case .schoolbag: 20
            case .firecracker: 30
            }
        }
    }

    enum Bug: CaseIterable {
        case ant, roach, beetle

        var hp: Double {
            switch self {
            case .ant: 5
            case .roach: 3
            case .beetle: 16
            }
        }

        /// Cells per second.
        var speed: Double {
            switch self {
            case .ant: 0.3
            case .roach: 0.7
            case .beetle: 0.18
            }
        }

        /// Defender hp chewed per second.
        var bite: Double {
            self == .beetle ? 2 : 1
        }
    }

    static func wave(elapsed: Double) -> Int {
        Int(max(0, elapsed) / waveLength) + 1
    }

    // MARK: - Difficulty

    /// An endless defense has no levels, so every five seconds held counts
    /// as one on the shared curve (waves stay 45 s; they only mark bursts).
    /// The first 3 min 20 s stay gentle; the steps start after 17 minutes.
    static let secondsPerLevel: Double = 5

    static func level(elapsed: Double) -> Int {
        Int(max(0, elapsed) / secondsPerLevel) + 1
    }

    /// Seconds held when `level` begins. The scene's debug/automation hook
    /// `-defense.level N` starts the first run here, to see the late stream
    /// without holding out to it.
    static func start(level: Int) -> Double {
        Double(max(0, level - 1)) * secondsPerLevel
    }

    /// Bugs toughen with the curve, and past its end keep toughening at
    /// the old +0.2 a wave, so a board that holds at one strength forever
    /// still falls eventually.
    static func hpScale(elapsed: Double) -> Double {
        let level = level(elapsed: elapsed)
        let beyond = 0.2 * Double(max(0, level - 400)) * secondsPerLevel / waveLength
        return DifficultyCurve.value(at: level, from: 0.8, to: 4) + beyond
    }

    /// Seconds between single bugs, tightening to a floor.
    static func spawnInterval(elapsed: Double) -> Double {
        DifficultyCurve.value(at: level(elapsed: elapsed), from: 10, to: 1.2)
    }

    /// The pack that storms in as each wave after the first begins: a lone
    /// bug through the gentle opening, ten at the curve's end.
    static func burstSize(elapsed: Double) -> Int {
        Int(DifficultyCurve.value(at: level(elapsed: elapsed), from: 1, to: 10))
    }

    /// Which bug to send for a uniform roll in [0, 1): ants with the odd
    /// fast roach at first, tanky beetles only once the ramp is well under
    /// way (about level 100, eight minutes in).
    static func bug(roll: Double, elapsed: Double) -> Bug {
        let level = level(elapsed: elapsed)
        let beetle = max(0, DifficultyCurve.value(at: level, from: -0.1, to: 0.25))
        let roach = DifficultyCurve.value(at: level, from: 0, to: 0.35)
        if roll < beetle { return .beetle }
        if roll < beetle + roach { return .roach }
        return .ant
    }

    /// Whether a bug `laneOffset` lanes and `rowOffset` cells away from a
    /// firecracker is caught by its blast: the 3x3 block around it.
    static func isInBlast(laneOffset: Int, rowOffset: Double) -> Bool {
        abs(laneOffset) <= 1 && abs(rowOffset) <= firecrackerReach
    }

    struct Cell: Hashable {
        let lane: Int
        let row: Int
    }

    /// Coins, the occupied cells, card recharge and the lanes' slippers.
    struct Board {
        let rows: Int
        private(set) var coins = DefenseRules.startingCoins
        private(set) var occupied: Set<Cell> = []
        /// Lanes whose last-ditch slipper hasn't been thrown yet.
        private(set) var slippers = Set(0..<DefenseRules.lanes)
        private var readyAt: [Defender: Double] = [:]

        init(rows: Int) {
            self.rows = rows
        }

        /// Fraction of the card's recharge still to go: 0 = playable.
        func rechargeLeft(_ defender: Defender, now: Double) -> Double {
            max(0, readyAt[defender, default: 0] - now) / defender.cooldown
        }

        /// Places a defender if the cell is on the board and free, the card
        /// has recharged and the coins cover it.
        mutating func place(_ defender: Defender, at cell: Cell, now: Double) -> Bool {
            guard (0..<DefenseRules.lanes).contains(cell.lane), (0..<rows).contains(cell.row),
                  !occupied.contains(cell), rechargeLeft(defender, now: now) == 0,
                  coins >= defender.cost
            else { return false }
            coins -= defender.cost
            occupied.insert(cell)
            readyAt[defender] = now + defender.cooldown
            return true
        }

        /// The defender on `cell` was eaten or went off.
        mutating func clear(_ cell: Cell) {
            occupied.remove(cell)
        }

        mutating func earn(_ amount: Int) {
            coins += amount
        }

        /// A bug walked off the bottom of `lane`: its slipper swats the lane
        /// clear (true, once per lane), or the lunch is lost (false).
        mutating func breach(lane: Int) -> Bool {
            slippers.remove(lane) != nil
        }
    }
}
