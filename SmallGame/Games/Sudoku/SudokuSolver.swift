import Foundation

nonisolated extension SudokuRules {
    /// The highest technique tier `grid` needs, solving the way a person
    /// does: always the easiest technique that makes progress, a harder one
    /// only when nothing easier does. Nil when tiers up to `cap` can't finish
    /// it. Every step is a forced deduction, so a finished solve also proves
    /// the solution unique.
    static func grade(_ grid: [Int], cap: Int = maxTechnique) -> Int? {
        LogicSolver.run(grid, cap: cap, record: false).grade
    }

    /// The order the logic solver fills blanks in; the demo plays it.
    static func logicOrder(_ grid: [Int]) -> [Int] {
        LogicSolver.run(grid, cap: maxTechnique, record: true).order
    }

    /// Candidate bitmasks and the singles → locked candidates → subsets
    /// ladder. The generator runs it for every clue it tries, hundreds of
    /// times for a hard level, and the 300 ms budget is measured in a Debug
    /// build — where range loops, nested arrays, closures and the generic
    /// `<<` are calls, fifty times slower than optimized code. Hence raw
    /// buffers, flat tables, `while` loops and masking shifts.
    nonisolated struct LogicSolver {
        /// `tables`: 27 units × 9 cells, then 81 cells × 20 peers, then 54
        /// crossings × 15 (3 shared, 6 rest of box, 6 rest of line).
        private static let peerBase = 27 * 9
        private static let crossingBase = peerBase + 81 * 20
        private static let tables: [Int] = SudokuRules.units.flatMap { $0 } + SudokuRules.peers.flatMap { $0 }
            + SudokuRules.crossings.flatMap { $0.shared + $0.restOfBox + $0.restOfLine }

        private let values: UnsafeMutablePointer<Int>
        private let masks: UnsafeMutablePointer<Int>
        private let table: UnsafePointer<Int>
        /// A unit's open cells (0–8), then each digit's places among them (9–17).
        private let scratch: UnsafeMutablePointer<Int>
        private var blanks = 0
        /// The fill order, kept only when asked for: the generator's many
        /// solves only want the grade.
        private let isRecording: Bool
        private var order: [Int] = []

        /// The grade, and with `record` the fill order and the grid as far
        /// as the solve got.
        static func run(_ grid: [Int], cap: Int, record: Bool) -> (grade: Int?, order: [Int], values: [Int]) {
            let values = UnsafeMutablePointer<Int>.allocate(capacity: 81)
            let masks = UnsafeMutablePointer<Int>.allocate(capacity: 81)
            let scratch = UnsafeMutablePointer<Int>.allocate(capacity: 18)
            defer {
                values.deallocate()
                masks.deallocate()
                scratch.deallocate()
            }
            return tables.withUnsafeBufferPointer { buffer in
                guard let table = buffer.baseAddress else { return (nil, [], grid) }
                var solver = LogicSolver(values: values, masks: masks, table: table, scratch: scratch,
                                         isRecording: record)
                solver.load(grid)
                let grade = solver.solve(cap: cap)
                return (grade, solver.order, record ? Array(UnsafeBufferPointer(start: values, count: 81)) : [])
            }
        }

        private init(values: UnsafeMutablePointer<Int>, masks: UnsafeMutablePointer<Int>,
                     table: UnsafePointer<Int>, scratch: UnsafeMutablePointer<Int>, isRecording: Bool) {
            self.values = values
            self.masks = masks
            self.table = table
            self.scratch = scratch
            self.isRecording = isRecording
        }

        private mutating func load(_ grid: [Int]) {
            grid.withUnsafeBufferPointer { source in
                var cell = 0
                while cell < 81 {
                    values[cell] = source[cell]
                    cell += 1
                }
            }
            var cell = 0
            while cell < 81 {
                masks[cell] = 0
                if values[cell] == 0 {
                    var mask = 0x1FF
                    let base = Self.peerBase + cell &* 20
                    var index = 0
                    while index < 20 {
                        let digit = values[table[base + index]]
                        if digit != 0 { mask &= ~(1 &<< (digit - 1)) }
                        index += 1
                    }
                    masks[cell] = mask
                    blanks += 1
                }
                cell += 1
            }
        }

        private mutating func solve(cap: Int) -> Int? {
            var hardest = 1
            while blanks > 0 {
                if singles() { continue }
                if cap >= 2, lockedCandidates() {
                    if hardest < 2 { hardest = 2 }
                    continue
                }
                if cap >= 3, subsets() {
                    hardest = 3
                    continue
                }
                return nil
            }
            return hardest
        }

        private mutating func place(_ cell: Int, _ digit: Int) {
            values[cell] = digit
            masks[cell] = 0
            blanks -= 1
            if isRecording { order.append(cell) }
            let clear = ~(1 &<< (digit - 1))
            let base = Self.peerBase + cell &* 20
            var index = 0
            while index < 20 {
                masks[table[base + index]] &= clear
                index += 1
            }
        }

        /// Tier 1: naked singles (one candidate left in a cell) and hidden
        /// singles (a digit with one place left in a unit). Filled cells
        /// have no candidates, so they never look like a single.
        private mutating func singles() -> Bool {
            var placed = false
            var cell = 0
            while cell < 81 {
                let mask = masks[cell]
                if mask != 0, mask & (mask - 1) == 0 {
                    place(cell, mask.trailingZeroBitCount + 1)
                    placed = true
                }
                cell += 1
            }
            var base = 0
            while base < 27 * 9 {
                var once = 0
                var twice = 0
                var index = 0
                while index < 9 {
                    let mask = masks[table[base + index]]
                    twice |= once & mask
                    once |= mask
                    index += 1
                }
                var lone = once & ~twice
                while lone != 0 {
                    let digitBit = lone & -lone
                    lone &= lone - 1
                    // An earlier placement in this pass may have taken it.
                    index = 0
                    while index < 9 {
                        if masks[table[base + index]] & digitBit != 0 {
                            place(table[base + index], digitBit.trailingZeroBitCount + 1)
                            placed = true
                            break
                        }
                        index += 1
                    }
                }
                base += 9
            }
            return placed
        }

        /// Tier 2: pointing (a box's candidates for a digit all on one line
        /// clear it from the rest of that line) and claiming (a line's
        /// candidates all in one box clear it from the rest of that box).
        private func lockedCandidates() -> Bool {
            var base = Self.crossingBase
            while base < Self.crossingBase + 54 * 15 {
                let shared = masks[table[base]] | masks[table[base + 1]] | masks[table[base + 2]]
                if shared != 0 {
                    var restOfBox = 0
                    var restOfLine = 0
                    var index = 0
                    while index < 6 {
                        restOfBox |= masks[table[base + 3 + index]]
                        restOfLine |= masks[table[base + 9 + index]]
                        index += 1
                    }
                    let pointed = clear(shared & ~restOfBox, from: base + 9)
                    let claimed = clear(shared & ~restOfLine, from: base + 3)
                    if pointed || claimed { return true }
                }
                base += 15
            }
            return false
        }

        /// Takes `digits` out of the six cells listed from `table[start]`.
        private func clear(_ digits: Int, from start: Int) -> Bool {
            guard digits != 0 else { return false }
            var changed = false
            var index = start
            while index < start + 6 {
                if masks[table[index]] & digits != 0 {
                    masks[table[index]] &= ~digits
                    changed = true
                }
                index += 1
            }
            return changed
        }

        /// Tier 3: naked and hidden pairs, then triples.
        private func subsets() -> Bool {
            var size = 2
            while size <= 3 {
                var base = 0
                while base < 27 * 9 {
                    var open = 0
                    var index = 0
                    while index < 9 {
                        let cell = table[base + index]
                        if values[cell] == 0 {
                            scratch[open] = cell
                            open += 1
                        }
                        index += 1
                    }
                    if open > size, nakedSubset(size, open: open) || hiddenSubset(size, open: open) { return true }
                    base += 9
                }
                size += 1
            }
            return false
        }

        /// `size` open cells whose candidates together are `size` digits:
        /// those digits go nowhere else in the unit.
        private func nakedSubset(_ size: Int, open: Int) -> Bool {
            var first = 0
            while first < open {
                let firstMask = masks[scratch[first]]
                var second = first + 1
                while firstMask.nonzeroBitCount <= size, second < open {
                    let pair = firstMask | masks[scratch[second]]
                    if size == 2, pair.nonzeroBitCount == 2,
                       clearOpen(pair, open: open, sparing: 1 &<< first | 1 &<< second) {
                        return true
                    }
                    var third = second + 1
                    while size == 3, pair.nonzeroBitCount <= 3, third < open {
                        let triple = pair | masks[scratch[third]]
                        if triple.nonzeroBitCount == 3,
                           clearOpen(triple, open: open, sparing: 1 &<< first | 1 &<< second | 1 &<< third) {
                            return true
                        }
                        third += 1
                    }
                    second += 1
                }
                first += 1
            }
            return false
        }

        /// Takes `digits` out of every open cell not in the `kept` bitmask.
        private func clearOpen(_ digits: Int, open: Int, sparing kept: Int) -> Bool {
            var changed = false
            var index = 0
            while index < open {
                if kept & (1 &<< index) == 0, masks[scratch[index]] & digits != 0 {
                    masks[scratch[index]] &= ~digits
                    changed = true
                }
                index += 1
            }
            return changed
        }

        /// `size` digits that together fit only `size` open cells: those
        /// cells hold nothing else.
        private func hiddenSubset(_ size: Int, open: Int) -> Bool {
            // Each digit's places, as a bitmask over the open cells.
            let places = scratch + 9
            var digit = 0
            while digit < 9 {
                var spots = 0
                var index = 0
                while index < open {
                    if masks[scratch[index]] & (1 &<< digit) != 0 { spots |= 1 &<< index }
                    index += 1
                }
                places[digit] = spots
                digit += 1
            }
            var first = 0
            while first < 9 {
                var second = first + 1
                while places[first] != 0, second < 9 {
                    let pair = places[first] | places[second]
                    if places[second] != 0, pair.nonzeroBitCount <= size {
                        if size == 2, pair.nonzeroBitCount == 2, keepOnly(1 &<< first | 1 &<< second, in: pair) {
                            return true
                        }
                        var third = second + 1
                        while size == 3, third < 9 {
                            let triple = pair | places[third]
                            if places[third] != 0, triple.nonzeroBitCount == 3,
                               keepOnly(1 &<< first | 1 &<< second | 1 &<< third, in: triple) {
                                return true
                            }
                            third += 1
                        }
                    }
                    second += 1
                }
                first += 1
            }
            return false
        }

        /// Narrows the open cells in the `cells` bitmask to `digits`.
        private func keepOnly(_ digits: Int, in cells: Int) -> Bool {
            var changed = false
            var index = 0
            while index < 9 {
                if cells & (1 &<< index) != 0, masks[scratch[index]] & ~digits != 0 {
                    masks[scratch[index]] &= digits
                    changed = true
                }
                index += 1
            }
            return changed
        }
    }
}
