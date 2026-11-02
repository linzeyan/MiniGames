import Foundation

nonisolated extension GomokuAI {
    /// The hard opponent: its own five or the block of the other side's,
    /// then a win by fours if there is one; if the other side has one, only
    /// moves that break it; then alpha-beta over the best twelve
    /// candidates, one ply deeper at a time until the budget runs out,
    /// playing the best move of the last finished depth.
    final class Searcher {
        private let position: Position
        private let budget: Budget
        private let started: UInt64
        private(set) var nodes = 0
        private var isOutOfTime = false
        private var vcfNodes = 0
        private var vcfLimit = 0
        private var isVCFSpent = false
        /// Candidates searched at the root and below it, best first by
        /// attack plus defense. Narrow below the root buys depth: against
        /// the grocer, 6 won 57 of 60 seeded games where 12 won 48.
        static let breadth = 12
        static let innerBreadth = 6
        static let maxDepth = 10
        /// Plies past the nominal depth that forced blocks may run.
        static let maxPly = 16
        static let vcfDepth = 12

        init(_ position: Position, budget: Budget, started: UInt64 = DispatchTime.now().uptimeNanoseconds) {
            self.position = position
            self.budget = budget
            self.started = started
        }

        func move(using rng: inout SeededRandom) -> Int {
            if let forced = position.forced() { return forced }
            let me = position.turn
            let ranked = position.ranked(using: &rng).filter { position.isLegal($0.cell, for: me) }
            guard !ranked.isEmpty else { return position.anyLegal() }
            if let open = ranked.first(where: { position.score($0.cell, me) >= openFourScore }) { return open.cell }
            if let winning = winByFours(limit: budget.nodes / 2) { return winning }
            return deepen(rootMoves(ranked.map(\.cell)))
        }

        /// The best candidates; if the other side has a run of fours, only
        /// moves after which it's gone (a check that ran out of budget
        /// doesn't count as safe).
        private func rootMoves(_ ranked: [Int]) -> [Int] {
            let order = Array(ranked.prefix(Self.breadth))
            position.pass()
            let threat = winByFours(limit: budget.nodes / 2)
            position.pass()
            guard threat != nil else { return order }
            let safe = ranked.prefix(2 * Self.breadth).filter { cell in
                position.play(cell)
                defer { position.undo(cell) }
                return winByFours(limit: budget.nodes / 8) == nil && !isVCFSpent
            }
            return safe.isEmpty ? order : Array(safe.prefix(Self.breadth))
        }

        /// Iterative deepening over `order`: the best move of the last depth
        /// searched to the end.
        private func deepen(_ order: [Int]) -> Int {
            var order = order
            var best = order[0]
            // Even depths only: a leaf with the side that moved first to
            // play again judges the position the same way every time; odd
            // and even leaves disagree, and measured weaker.
            for depth in stride(from: 2, through: Self.maxDepth, by: 2) {
                var values: [Int: Int] = [:]
                var alpha = -Int.max
                var bestHere = order[0]
                for cell in order {
                    position.play(cell)
                    let value = -search(depth: depth - 1, alpha: -Int.max, beta: -alpha, ply: 1)
                    position.undo(cell)
                    if isOutOfTime { break }
                    values[cell] = value
                    if value > alpha {
                        alpha = value
                        bestHere = cell
                    }
                }
                if isOutOfTime { break }
                best = bestHere
                // A sure win or loss won't change with more depth.
                if abs(alpha) >= win / 2 { break }
                order.sort { values[$0, default: -Int.max] > values[$1, default: -Int.max] }
            }
            return best
        }

        private func outOfBudget() -> Bool {
            if isOutOfTime { return true }
            nodes += 1
            if nodes >= budget.nodes
                || (nodes % 8 == 0
                    && Double(DispatchTime.now().uptimeNanoseconds - started) / 1e9 >= budget.seconds) {
                isOutOfTime = true
            }
            return isOutOfTime
        }

        /// `vcf` for the side to move, within `limit` nodes. All the runs of
        /// fours together get half the time, so long fruitless ones still
        /// leave the search its share.
        func winByFours(limit: Int) -> Int? {
            vcfNodes = 0
            vcfLimit = limit
            isVCFSpent = false
            return vcf(depth: 0)
        }

        private func vcfSpent() -> Bool {
            if isVCFSpent { return true }
            vcfNodes += 1
            if vcfNodes >= vcfLimit
                || (vcfNodes % 8 == 0
                    && Double(DispatchTime.now().uptimeNanoseconds - started) / 1e9 >= budget.seconds / 2) {
                isVCFSpent = true
            }
            return isVCFSpent
        }

        /// One pass over the candidates for everything a node needs: the
        /// side to move's and the other side's score at each, the other
        /// side's fives, and the sums the evaluation weighs.
        private struct Scan {
            var moves: [(cell: Int, order: Int, attack: Int)] = []
            var threats: [Int] = []
            var mine = 0
            var theirs = 0
            var bestMine = 0
            var bestTheirs = 0
        }

        private func scan() -> Scan {
            let me = position.turn
            let other = 3 - me
            var scan = Scan()
            scan.moves.reserveCapacity(80)
            for cell in position.candidates {
                let attack = position.score(cell, me)
                let defense = position.score(cell, other)
                if defense >= win { scan.threats.append(cell) }
                scan.moves.append((cell, attack + defense, attack))
                scan.bestMine = max(scan.bestMine, attack)
                scan.bestTheirs = max(scan.bestTheirs, defense)
                scan.mine += min(attack, 5000)
                scan.theirs += min(defense, 5000)
            }
            return scan
        }

        /// Negamax with alpha-beta, from the side to move's view.
        private func search(depth: Int, alpha: Int, beta: Int, ply: Int) -> Int {
            if outOfBudget() { return 0 }
            let scan = scan()
            guard !scan.moves.isEmpty else { return 0 }
            if let settled = tactics(scan, depth: depth, alpha: alpha, beta: beta, ply: ply) { return settled }
            if depth <= 0 || ply >= Self.maxPly { return evaluate(scan) }
            let me = position.turn
            var alpha = alpha
            var best = -Int.max
            var searched = 0
            for move in scan.moves.sorted(by: { $0.order > $1.order }) where searched < Self.innerBreadth {
                guard position.isLegal(move.cell, for: me) else { continue }
                searched += 1
                position.play(move.cell)
                let value = -search(depth: depth - 1, alpha: -beta, beta: -alpha, ply: ply + 1)
                position.undo(move.cell)
                if isOutOfTime { return 0 }
                best = max(best, value)
                alpha = max(alpha, value)
                if alpha >= beta { break }
            }
            return best == -Int.max ? 0 : best
        }

        /// Fives and fours settle a node before any branching: a five to
        /// take wins, two to stop loses, one to stop is the only move (and
        /// costs no depth, up to `maxPly`), an open four to make wins, and
        /// so — short of a counter-four in the block — does a four-three.
        private func tactics(_ scan: Scan, depth: Int, alpha: Int, beta: Int, ply: Int) -> Int? {
            let me = position.turn
            let strongest = scan.moves.filter { $0.attack >= fourThree }.sorted { $0.attack > $1.attack }
            let legal = strongest.first { position.isLegal($0.cell, for: me) }
            if let legal, legal.attack >= win { return win - ply }
            if scan.threats.count >= 2 { return -(win - ply - 1) }
            if let block = scan.threats.first {
                guard position.isLegal(block, for: me) else { return -(win - ply - 1) }
                guard ply < Self.maxPly else { return evaluate(scan) }
                position.play(block)
                let value = -search(depth: depth, alpha: -beta, beta: -alpha, ply: ply + 1)
                position.undo(block)
                return value
            }
            guard let legal else { return nil }
            return legal.attack >= openFourScore ? win - ply - 2 : win / 2 - ply
        }

        /// The side to move's shapes against the other side's, with the
        /// move in hand: a double three it can make now is nearly won (renju's
        /// black scores none). One waiting for the other side leaves a tempo
        /// to find an answer, and often there's none.
        private func evaluate(_ scan: Scan) -> Int {
            if scan.bestMine >= doubleThree { return win / 4 }
            let margin = scan.mine - scan.theirs
            return scan.bestTheirs >= doubleThree ? margin - win / 8 : margin
        }

        /// A win by fours alone for the side to move: each four forces the
        /// one block, until a five or an open four. The first move of one,
        /// or nil. A block that makes a four of its own ends the line.
        private func vcf(depth: Int) -> Int? {
            if vcfSpent() { return nil }
            let me = position.turn
            let other = 3 - me
            let cells = position.candidates
            if let five = cells.first(where: { position.makesFive($0, me) && position.isLegal($0, for: me) }) {
                return five
            }
            guard depth < Self.vcfDepth, !cells.contains(where: { position.makesFive($0, other) }) else {
                return nil
            }
            let fours = cells.filter { position.makesFour($0, me) }
                .sorted { position.score($0, me) > position.score($1, me) }
            for cell in fours where position.isLegal(cell, for: me) {
                position.play(cell)
                defer { position.undo(cell) }
                let ends = position.fivePoints(me, around: cell)
                guard let block = ends.first else { continue }
                if ends.count >= 2 { return cell }
                if !position.isLegal(block, for: other) { return cell }
                position.play(block)
                let counter = !position.fivePoints(other, around: block).isEmpty
                let wins = !counter && vcf(depth: depth + 1) != nil
                position.undo(block)
                if wins { return cell }
                if isVCFSpent { return nil }
            }
            return nil
        }
    }
}
