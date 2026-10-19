import Foundation

/// The computer opponents for Box Battle, and the chain analysis they share.
///
/// The endgame of Dots and Boxes is about chains: runs of boxes with two
/// sides drawn, where drawing into one hands the whole run to the other
/// player. Whoever takes a chain can stop two boxes short and hand those back
/// ("double-dealing"), which forces the other player to open the next chain
/// too — that's control, and keeping it is how strong players win.
///
/// Positions are the page's lines as bits (`Board.drawn`): the hard opponent
/// weighs thousands of them for one move.
enum BoxesAI {
    enum Level {
        /// Takes any box it can, otherwise draws anywhere: hands out boxes.
        case easy
        /// Takes any box it can and never hands one out while it has a
        /// choice; when it must, it gives away the shortest chain.
        case normal
        /// The normal player, plus the endgame: plans for control while the
        /// safe lines run out, then weighs every chain and loop to choose
        /// what to give away, and double-deals when keeping control pays.
        case hard
    }

    /// Every line drawn.
    static let full: UInt64 = (1 << UInt64(BoxesRules.lineCount)) - 1
    /// Safe lines left when the hard opponent starts searching ahead through
    /// them for control. The search is exhaustive, so this bounds its cost:
    /// at 12 the slowest move measured 16 ms optimized (0.26 s in a Debug
    /// build) on a Mac. It runs on the main thread after the computer's
    /// 0.35 s pause, so in a release build that's about a frame added to it.
    static let searchFrom = 12

    private static let boxMasks: [UInt64] = BoxesRules.boxLines.map { $0.reduce(0) { $0 | 1 << UInt64($1) } }
    private static let lineBoxes = BoxesRules.lineBoxes

    /// The line `level` draws for the side to move on `board`.
    static func move(_ board: BoxesRules.Board, level: Level, using rng: inout SeededRandom) -> Int {
        let mask = board.drawn
        let captures = captureLines(mask)
        switch level {
        case .easy:
            return pick(captures.isEmpty ? board.openLines : captures, using: &rng)
        case .normal:
            if !captures.isEmpty { return pick(captures, using: &rng) }
            let safe = safeLines(mask)
            return safe.isEmpty ? cheapestGift(mask, using: &rng) : pick(safe, using: &rng)
        case .hard:
            var memo: [UInt64: Int] = [:]
            if !captures.isEmpty { return hardCapture(mask, captures: captures, memo: &memo, using: &rng) }
            let safe = safeLines(mask)
            guard safe.isEmpty else { return hardSafe(mask, safe: safe, memo: &memo, using: &rng) }
            let options = openings(mask).map { ($0.line, worth($0, memo: &memo)) }
            let best = options.map(\.1).max() ?? 0
            return pick(options.filter { $0.1 == best }.map(\.0), using: &rng)
        }
    }

    // MARK: - Reading the page

    static func sides(_ mask: UInt64, _ box: Int) -> Int {
        (mask & boxMasks[box]).nonzeroBitCount
    }

    /// Lines that close a box right now.
    static func captureLines(_ mask: UInt64) -> [Int] {
        var lines: Set<Int> = []
        for box in 0..<BoxesRules.boxCount where sides(mask, box) == 3 {
            lines.insert((boxMasks[box] & ~mask).trailingZeroBitCount)
        }
        return lines.sorted()
    }

    /// Lines that leave no box on three sides, so they give nothing away.
    static func safeLines(_ mask: UInt64) -> [Int] {
        (0..<BoxesRules.lineCount).filter { line in
            mask & 1 << UInt64(line) == 0 && lineBoxes[line].allSatisfy { sides(mask, $0) <= 1 }
        }
    }

    /// The page after every box that can be closed is, in a row, and how
    /// many that was.
    static func takeAll(_ start: UInt64) -> (mask: UInt64, boxes: Int) {
        var mask = start
        var boxes = 0
        var ready = (0..<BoxesRules.boxCount).filter { sides(mask, $0) == 3 }
        while let box = ready.popLast() {
            let missing = boxMasks[box] & ~mask
            // Closed already, by a line that finished it and its neighbor.
            guard missing != 0 else { continue }
            mask |= missing
            for next in lineBoxes[missing.trailingZeroBitCount] {
                switch sides(mask, next) {
                case 4: boxes += 1
                case 3: ready.append(next)
                default: break
                }
            }
        }
        return (mask, boxes)
    }

    /// With no safe line left: the line that hands over the fewest boxes.
    private static func cheapestGift(_ mask: UInt64, using rng: inout SeededRandom) -> Int {
        let gifts = (0..<BoxesRules.lineCount).filter { mask & 1 << UInt64($0) == 0 }
            .map { ($0, takeAll(mask | 1 << UInt64($0)).boxes) }
        let fewest = gifts.map(\.1).min() ?? 0
        return pick(gifts.filter { $0.1 == fewest }.map(\.0), using: &rng)
    }

    // MARK: - Chains and loops

    /// One way to open a chain or loop: the line, the boxes it hands over,
    /// the page once they're taken, and what the taker hands back to keep
    /// control — two of a chain, four of a loop; nil when they can't.
    struct Opening {
        let line: Int
        let boxes: Int
        let after: UInt64
        let back: Int?
    }

    /// The chains and loops of a page with no safe line and nothing to take,
    /// one opening each. Every open line is then part of one: a line between
    /// two boxes with fewer than two sides would be safe.
    static func openings(_ mask: UInt64) -> [Opening] {
        var seen = Set<Int>()
        var result: [Opening] = []
        for box in 0..<BoxesRules.boxCount where sides(mask, box) == 2 && !seen.contains(box) {
            let lines = openLines(of: box, mask)
            let ahead = walk(from: box, along: lines[0], mask)
            let line: Int
            let isLoop = ahead.isLoop
            var members = [box] + ahead.boxes
            if isLoop {
                line = lines[0]
            } else {
                let behind = walk(from: box, along: lines[1], mask)
                members += behind.boxes
                // A pair is opened down the middle, so the taker can't hand
                // it back; a longer chain from its end.
                line = members.count != 2 ? ahead.exit : ahead.boxes.isEmpty ? lines[1] : lines[0]
            }
            seen.formUnion(members)
            let taken = takeAll(mask | 1 << UInt64(line))
            let back: Int? = isLoop ? 4 : taken.boxes >= 3 ? 2 : nil
            result.append(Opening(line: line, boxes: taken.boxes, after: taken.mask, back: back))
        }
        return result
    }

    private static func openLines(of box: Int, _ mask: UInt64) -> [Int] {
        BoxesRules.boxLines[box].filter { mask & 1 << UInt64($0) == 0 }
    }

    private static func neighbor(of box: Int, across line: Int) -> Int? {
        lineBoxes[line].first { $0 != box }
    }

    /// Follows a chain from `start` through `line`: the two-sided boxes
    /// beyond it, and the line where the run leaves the chain — or that it
    /// came back round to `start`, a loop.
    private static func walk(from start: Int, along line: Int, _ mask: UInt64)
        -> (boxes: [Int], exit: Int, isLoop: Bool) {
        var boxes: [Int] = []
        var current = start
        var line = line
        while let next = neighbor(of: current, across: line), sides(mask, next) == 2 {
            if next == start { return (boxes, line, true) }
            boxes.append(next)
            line = openLines(of: next, mask).first { $0 != line } ?? line
            current = next
        }
        return (boxes, line, false)
    }

    /// Value of a page with nothing to take, for the player to move, over
    /// the boxes still open: the margin they finish ahead (or behind) by if
    /// both sides play on perfectly. While safe lines last only those are
    /// tried; after, the player must open a chain or loop, and the other
    /// either takes it all and moves next, or keeps control by handing the
    /// last boxes back.
    static func value(_ mask: UInt64, memo: inout [UInt64: Int]) -> Int {
        guard mask != full else { return 0 }
        if let known = memo[mask] { return known }
        let safe = safeLines(mask)
        let best = safe.isEmpty
            ? openings(mask).map { worth($0, memo: &memo) }.max() ?? 0
            : safe.map { -value(mask | 1 << UInt64($0), memo: &memo) }.max() ?? 0
        memo[mask] = best
        return best
    }

    /// What opening `opening` is worth to the player who draws it.
    private static func worth(_ opening: Opening, memo: inout [UInt64: Int]) -> Int {
        let rest = value(opening.after, memo: &memo)
        let takeAll = -opening.boxes - rest
        guard let back = opening.back else { return takeAll }
        return min(takeAll, 2 * back - opening.boxes + rest)
    }

    // MARK: - The hard opponent

    /// Safe lines while they're plentiful; once few enough are left to
    /// search them all, the one that leaves the other player to open the
    /// first chain — the long chain rule, played out instead of estimated.
    private static func hardSafe(_ mask: UInt64, safe: [Int], memo: inout [UInt64: Int],
                                 using rng: inout SeededRandom) -> Int {
        guard safe.count <= searchFrom else { return pick(safe, using: &rng) }
        let options = safe.map { ($0, -value(mask | 1 << UInt64($0), memo: &memo)) }
        let best = options.map(\.1).max() ?? 0
        return pick(options.filter { $0.1 == best }.map(\.0), using: &rng)
    }

    /// Boxes on offer: all of them, unless this is the endgame and keeping
    /// control is worth more than the boxes handed back for it.
    private static func hardCapture(_ mask: UInt64, captures: [Int], memo: inout [UInt64: Int],
                                    using rng: inout SeededRandom) -> Int {
        let after = takeAll(mask).mask
        guard after != full, safeLines(after).isEmpty else { return pick(captures, using: &rng) }
        if let deal = doubleDeal(mask), value(after, memo: &memo) < -deal.back {
            return deal.line
        }
        return shortestRunCapture(mask)
    }

    /// The double-dealing line, when the boxes on offer are exactly the
    /// last of a chain or loop: the far side of a chain's last two, leaving
    /// them as one domino; or the middle of a loop's last four, two dominoes.
    static func doubleDeal(_ mask: UInt64) -> (line: Int, back: Int)? {
        let after = takeAll(mask).mask
        let offered = (0..<BoxesRules.boxCount).filter { sides(mask, $0) < 4 && sides(after, $0) == 4 }
        let ready = offered.filter { sides(mask, $0) == 3 }
        let rest = offered.filter { sides(mask, $0) == 2 }
        switch (offered.count, ready.count) {
        case (2, 1):
            let missing = (boxMasks[ready[0]] & ~mask).trailingZeroBitCount
            let far = openLines(of: rest[0], mask).filter { $0 != missing }
            guard lineBoxes[missing].contains(rest[0]), let line = far.first else { return nil }
            return (line, 2)
        case (4, 2):
            let shared = openLines(of: rest[0], mask).filter { lineBoxes[$0].contains(rest[1]) }
            guard let line = shared.first else { return nil }
            return (line, 4)
        default:
            return nil
        }
    }

    /// Takes from the shortest run on offer first, so a chain opened in the
    /// middle ends as the two boxes a double-deal needs, not two singles.
    private static func shortestRunCapture(_ mask: UInt64) -> Int {
        let ready = (0..<BoxesRules.boxCount).filter { sides(mask, $0) == 3 }
        let shortest = ready.min { runLength(from: $0, mask) < runLength(from: $1, mask) } ?? ready[0]
        return (boxMasks[shortest] & ~mask).trailingZeroBitCount
    }

    /// Boxes taken following one run from `box`, a box at a time.
    private static func runLength(from box: Int, _ start: UInt64) -> Int {
        var mask = start
        var current = box
        var count = 0
        while true {
            let missing = boxMasks[current] & ~mask
            mask |= missing
            count += 1
            guard let next = neighbor(of: current, across: missing.trailingZeroBitCount) else { return count }
            switch sides(mask, next) {
            case 4: return count + 1
            case 3: current = next
            default: return count
            }
        }
    }

    private static func pick<T>(_ items: [T], using rng: inout SeededRandom) -> T {
        items[Int(rng.next() % UInt64(items.count))]
    }
}
