import Foundation

/// Pure rules for "Typhoon Escape": a match-3 against flood water rising
/// through the house on a typhoon night. Swap two neighbors to line up three
/// or more of a kind; every move lets the water rise. Some new tiles carry a
/// mark — stairs or a bucket — and a marked tile cleared in any way hands
/// over its mark: enough stairs climb a floor (the water falls 8 cells
/// behind), a bucket bails 3 cells out. The run ends when the water reaches
/// the kid; the record is the highest floor reached.
///
/// Like every match-3 here, a whole move resolves up front into a script of
/// `Step`s the scene only plays back, so what's drawn can't drift from the
/// rules and every rule is unit-testable. Written apart from Sweet Swap on
/// purpose: the two games' rules are free to grow in different directions.
enum FloodRules {
    static let columns = 7
    static let rows = 8
    /// Household things: slipper, umbrella, candle, instant noodles, radio.
    static let kinds = 5
    /// Water this many cells over the board's bottom reaches the kid, who
    /// stands on the landing at the board's top: the run ends.
    static let floodLine: Double = 8
    /// Of every new tile: 5% carry stairs, the next 2.5% a bucket. A move
    /// brings about ten new tiles once cascades are counted; at the plan's
    /// 7% and 4% the greedy bot averaged floor 115 on the old curve, and
    /// with the water's floor below these kept it near floor 9.
    static let stairsChance = 0.05
    static let bucketChance = 0.025
    static let bucketDrop: Double = 3
    /// A floor up, the water is a floor further below.
    static let climbDrop: Double = 8
    /// The run opens with the water still four cells under the board: it
    /// rises into view over the first moves, and the first floor gets the
    /// moves to find its stairs (from 0, one bot run in fifty still drowned
    /// on floor 1; from −4, one in a thousand). It's also as low as the
    /// water ever falls back: left to bank, buckets and climbs sank it
    /// twenty cells downstairs and it showed on the board in one move of
    /// nine — the threat the whole game is about went unseen.
    static let startWater: Double = -4

    /// Stairs to collect on floor `floor` to climb to the next one. Floors
    /// are this game's levels on the shared curve (`DifficultyCurve`): two
    /// stairs through floor 61, so the first forty climb almost by
    /// themselves; four from 168, five from 325. Capped below the old six:
    /// each extra stair is a cliff the greedy bot drowns at in a cluster,
    /// while the rise below keeps closing in smoothly.
    static func stairsNeeded(floor: Int) -> Int {
        Int(DifficultyCurve.value(at: floor, from: 2, to: 5).rounded())
    }

    /// Cells the water rises with every move on floor `floor`: 0.4 to start,
    /// where the old curve began at a whole cell; 2.4 at floor 400, past the
    /// old ceiling of 2.2.
    static func rise(floor: Int, pumped: Bool = false) -> Double {
        DifficultyCurve.value(at: floor, from: 0.4, to: 2.4) * (pumped ? 0.5 : 1)
    }

    /// Row 0 is the bottom: tiles fall toward it, as in the scene.
    struct Cell: Hashable, Comparable {
        let column: Int
        let row: Int

        init(_ column: Int, _ row: Int) {
            self.column = column
            self.row = row
        }

        /// Lowest row first, then leftmost: where a cascade's special lands.
        static func < (lhs: Cell, rhs: Cell) -> Bool {
            (lhs.row, lhs.column) < (rhs.row, rhs.column)
        }

        func isNeighbor(of other: Cell) -> Bool {
            abs(column - other.column) + abs(row - other.row) == 1
        }
    }

    enum Axis: Hashable {
        case row, column
    }

    enum Special: Hashable {
        /// Four in a line: lights up the line it was made along.
        case flashlight(Axis)
        /// An L or a T: bursts the 3×3 around it.
        case sandbag
        /// Five in a line: pumps away every tile of one kind.
        case pump
    }

    /// Stuck on a tile, not a tile of its own: a seventh kind would make
    /// threes too hard to line up.
    enum Mark: Hashable {
        case stairs, bucket
    }

    struct Tile: Hashable {
        /// Nil only for the pump, which takes its partner's kind.
        let kind: Int?
        let special: Special?
        let mark: Mark?

        static func plain(_ kind: Int, _ mark: Mark? = nil) -> Tile {
            Tile(kind: kind, special: nil, mark: mark)
        }

        /// Flashlights and sandbags keep the kind of the line that made them,
        /// so they still match; the pump has none.
        static func special(_ special: Special, kind: Int) -> Tile {
            Tile(kind: special == .pump ? nil : kind, special: special, mark: nil)
        }
    }

    /// `from` holds the tile the player moved; it ends up on `to`.
    struct Swap: Hashable {
        let from: Cell
        let to: Cell
    }

    /// Straight lines of one kind joined where they cross, and the special
    /// the group leaves behind, if any.
    struct Match: Equatable {
        let kind: Int
        let cells: Set<Cell>
        let reward: Special?
    }

    enum Effect: Equatable {
        case line(Axis)
        case square
        /// Every tile of this kind.
        case kind(Int)
    }

    struct Blast: Equatable {
        let origin: Cell
        let effect: Effect
    }

    /// Tiles cleared together: a cascade's matches, or the specials the wave
    /// before set off. `stairs` and `buckets` are the cleared cells whose
    /// marks were collected.
    struct Wave: Equatable {
        /// 1 for the move itself, then 2, 3… as refills match on their own.
        let cascade: Int
        let blasts: [Blast]
        let cleared: Set<Cell>
        let stairs: [Cell]
        let buckets: [Cell]
    }

    /// Where a wave's marks leave the run: the water after its buckets, the
    /// stairs held toward the next floor after its stairs.
    struct Tally: Equatable {
        let stairs: [Cell]
        let buckets: [Cell]
        let water: Double
        let stairsHeld: Int
    }

    struct Placement: Equatable {
        let cell: Cell
        let tile: Tile
    }

    /// A tile falling into place. New ones start above the board, at rows
    /// `rows`, `rows + 1`… of their column.
    struct Drop: Equatable {
        let tile: Tile
        let from: Cell
        let to: Cell
    }

    /// A floor up: every tile moves down a row, the bottom row goes under
    /// the water, and a new row arrives at the top.
    struct Climb: Equatable {
        let floor: Int
        let water: Double
        let stairsHeld: Int
        let lost: [Placement]
        let row: [Placement]
    }

    /// The resolution script, played back in order by the scene.
    enum Step: Equatable {
        case swap(Swap)
        /// The water after this move's rise.
        case rise(Double)
        case clear(Wave)
        /// The marks the wave before collected.
        case collect(Tally)
        /// Specials earned by this cascade's matches, set on cleared cells.
        case create([Placement])
        /// Gravity, then refills from the top.
        case settle([Drop])
        case climb(Climb)
        /// Nothing could be swapped: the same tiles, dealt again.
        case shuffle([Placement])
    }

    /// One run: the board, the floor and the water.
    struct Game {
        private(set) var board: Board
        private(set) var floor = 1
        /// Stairs collected toward the next floor.
        private(set) var stairs = 0
        /// Cells over the board's bottom; below zero the water is downstairs.
        private(set) var water: Double = 0
        private(set) var moves = 0
        /// Water Pump: the water rises half as fast.
        var isPumped = false

        init(seed: UInt64) {
            self.init(board: Board(seed: seed), water: FloodRules.startWater)
        }

        init(board: Board, floor: Int = 1, water: Double = 0) {
            self.board = board
            self.floor = floor
            self.water = water
        }

        var isOver: Bool { water >= FloodRules.floodLine }
        var stairsNeeded: Int { FloodRules.stairsNeeded(floor: floor) }

        /// Plays `swap` through to a settled board: the water rises, every
        /// mark cleared is collected, enough stairs climb (more than once if
        /// there are), and a board left without a move is shuffled. Nil, and
        /// nothing spent, when the swap is refused or the run is over.
        mutating func play(_ swap: Swap) -> [Step]? {
            guard !isOver, let resolved = board.resolve(swap) else { return nil }
            moves += 1
            water += FloodRules.rise(floor: floor, pumped: isPumped)
            var script: [Step] = []
            for step in resolved {
                script.append(step)
                if case .swap = step {
                    script.append(.rise(water))
                }
                if case .clear(let wave) = step, !wave.stairs.isEmpty || !wave.buckets.isEmpty {
                    stairs += wave.stairs.count
                    water = max(water - FloodRules.bucketDrop * Double(wave.buckets.count), FloodRules.startWater)
                    script.append(.collect(Tally(stairs: wave.stairs, buckets: wave.buckets, water: water,
                                                 stairsHeld: stairs)))
                }
            }
            while stairs >= stairsNeeded {
                stairs -= stairsNeeded
                floor += 1
                water = max(water - FloodRules.climbDrop, FloodRules.startWater)
                let shift = board.climb()
                script.append(.climb(Climb(floor: floor, water: water, stairsHeld: stairs,
                                           lost: shift.lost, row: shift.row)))
            }
            if !board.hasMove {
                script.append(.shuffle(board.shuffle()))
            }
            return script
        }
    }
}
