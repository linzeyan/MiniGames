import Foundation

/// Knuth's Algorithm X on dancing links: which rows cover each of the first
/// `primary` columns exactly once and the rest at most once. A row in group
/// `groups[row]` (−1: none) is taken only while its group has `room` left.
/// Columns are numbered from 0; node 0 is the root and column `k`'s header
/// is node `k + 1`.
nonisolated struct ExactCover {
    private var left: [Int] = []
    private var right: [Int] = []
    private var up: [Int] = []
    private var down: [Int] = []
    private var header: [Int] = []
    private var rowOf: [Int] = []
    private var size: [Int]
    private let groupOf: [Int]
    private var room: [Int]

    init(columns: Int, primary: Int? = nil, rows: [[Int]], groups: [Int] = [], room: [Int] = []) {
        let headers = columns + 1
        let ring = (primary ?? columns) + 1
        groupOf = rows.indices.map { groups.isEmpty || groups[$0] < 0 ? room.count : groups[$0] }
        self.room = room + [Int.max]
        size = [Int](repeating: 0, count: headers)
        for node in 0..<headers {
            left.append(node < ring ? (node + ring - 1) % ring : node)
            right.append(node < ring ? (node + 1) % ring : node)
            up.append(node)
            down.append(node)
            header.append(node)
            rowOf.append(-1)
        }
        for (row, cols) in rows.enumerated() {
            var first = -1
            for col in cols {
                let node = up.count
                let top = col + 1
                header.append(top)
                rowOf.append(row)
                up.append(up[top])
                down.append(top)
                down[up[top]] = node
                up[top] = node
                size[top] += 1
                if first < 0 {
                    first = node
                    left.append(node)
                    right.append(node)
                } else {
                    left.append(left[first])
                    right.append(first)
                    right[left[first]] = node
                    left[first] = node
                }
            }
        }
    }

    private var stepsLeft = Int.max

    /// Counts exact covers up to `limit`, keeping the first `keep` (as row
    /// numbers); stops early after `steps` rows tried.
    mutating func solve(limit: Int, keep: Int, steps: Int = .max) -> (count: Int, solutions: [[Int]]) {
        var partial: [Int] = []
        var count = 0
        var kept: [[Int]] = []
        stepsLeft = steps
        search(&partial, &count, &kept, limit: limit, keep: keep)
        return (count, kept)
    }

    private mutating func search(_ partial: inout [Int], _ count: inout Int, _ kept: inout [[Int]],
                                 limit: Int, keep: Int) {
        if right[0] == 0 {
            count += 1
            if kept.count < keep { kept.append(partial.map { rowOf[$0] }) }
            return
        }
        var best = right[0]
        var col = right[best]
        while col != 0 {
            if size[col] < size[best] { best = col }
            col = right[col]
        }
        guard size[best] > 0 else { return }
        cover(best)
        var row = down[best]
        while row != best, count < limit, stepsLeft > 0 {
            let group = groupOf[rowOf[row]]
            guard room[group] > 0 else {
                row = down[row]
                continue
            }
            room[group] -= 1
            stepsLeft -= 1
            partial.append(row)
            var node = right[row]
            while node != row {
                cover(header[node])
                node = right[node]
            }
            search(&partial, &count, &kept, limit: limit, keep: keep)
            node = left[row]
            while node != row {
                uncover(header[node])
                node = left[node]
            }
            partial.removeLast()
            room[group] += 1
            row = down[row]
        }
        uncover(best)
    }

    private mutating func cover(_ col: Int) {
        right[left[col]] = right[col]
        left[right[col]] = left[col]
        var row = down[col]
        while row != col {
            var node = right[row]
            while node != row {
                down[up[node]] = down[node]
                up[down[node]] = up[node]
                size[header[node]] -= 1
                node = right[node]
            }
            row = down[row]
        }
    }

    private mutating func uncover(_ col: Int) {
        var row = up[col]
        while row != col {
            var node = left[row]
            while node != row {
                size[header[node]] += 1
                down[up[node]] = node
                up[down[node]] = node
                node = left[node]
            }
            row = up[row]
        }
        right[left[col]] = col
        left[right[col]] = col
    }
}
