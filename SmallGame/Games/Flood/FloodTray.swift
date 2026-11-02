import SpriteKit

/// The board on screen: a node per tile, by cell, and the playback of a
/// move's script. It never decides anything — every change it draws comes
/// from a `Step` — so after a script its nodes are the rules' board. The
/// water, the floor and the HUD are the scene's; it hears about them
/// through the callbacks as their steps come up.
final class FloodTray: SKNode {
    typealias Rules = FloodRules
    typealias Cell = FloodRules.Cell

    private enum T {
        static let tileFill: CGFloat = 0.92
        static let swap: TimeInterval = 0.12
        static let shrink: TimeInterval = 0.18
        /// Extra beat for a wave of blasts to read before the next.
        static let blastBeat: TimeInterval = 0.12
        static let collect: TimeInterval = 0.22
        static let create: TimeInterval = 0.17
        /// Falling tiles accelerate at this many cells per second squared.
        static let gravity: Double = 60
        static let climb: TimeInterval = 0.8
        static let shuffle: TimeInterval = 0.7
    }

    let cellSide: CGFloat
    let frameRect: CGRect
    private let crop = SKCropNode()
    private var nodes: [Cell: FloodTileNode] = [:]
    private var hinted: Rules.Swap?

    var onRise: ((Double) -> Void)?
    var onWave: ((Rules.Wave) -> Void)?
    var onCollect: ((Rules.Tally) -> Void)?
    var onClimb: ((Rules.Climb, TimeInterval) -> Void)?
    var onShuffle: (() -> Void)?

    init(frame: CGRect, cellSide: CGFloat) {
        frameRect = frame
        self.cellSide = cellSide
        super.init()
        addChild(FloodStyle.board(frame, cell: cellSide))
        // Refills slide in from behind the top edge and the climb's lost row
        // slides out under the bottom one, not into thin air.
        let mask = SKSpriteNode(color: .white, size: frame.size)
        mask.position = CGPoint(x: frame.midX, y: frame.midY)
        crop.maskNode = mask
        crop.zPosition = 2
        addChild(crop)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Drops whatever is shown and lays `board` out fresh.
    func lay(_ board: Rules.Board) {
        removeAction(forKey: "script")
        nodes.values.forEach { $0.removeFromParent() }
        nodes = [:]
        hinted = nil
        for cell in board.cells {
            if let tile = board[cell] {
                nodes[cell] = makeNode(tile, at: point(cell))
            }
        }
    }

    /// Whether every node shows what `board` holds.
    func shows(_ board: Rules.Board) -> Bool {
        board.cells.allSatisfy { nodes[$0]?.tile == board[$0] } && nodes.count == board.cells.count
    }

    func point(_ cell: Cell) -> CGPoint {
        CGPoint(x: frameRect.minX + (CGFloat(cell.column) + 0.5) * cellSide,
                y: frameRect.minY + (CGFloat(cell.row) + 0.5) * cellSide)
    }

    func cell(at point: CGPoint) -> Cell? {
        guard frameRect.contains(point) else { return nil }
        return Cell(Int((point.x - frameRect.minX) / cellSide), Int((point.y - frameRect.minY) / cellSide))
    }

    private func makeNode(_ tile: Rules.Tile, at position: CGPoint) -> FloodTileNode {
        let node = FloodTileNode(tile, side: cellSide * T.tileFill)
        node.position = position
        crop.addChild(node)
        return node
    }

    // MARK: - Playback

    func play(_ steps: [Rules.Step], then done: @escaping () -> Void) {
        stopHint()
        playNext(steps[...], then: done)
    }

    private func playNext(_ steps: ArraySlice<Rules.Step>, then done: @escaping () -> Void) {
        guard let step = steps.first else {
            done()
            return
        }
        run(.sequence([.wait(forDuration: perform(step)), .run { [weak self] in
            self?.playNext(steps.dropFirst(), then: done)
        }]), withKey: "script")
    }

    /// Starts one step's animation; returns how long to wait before the next.
    private func perform(_ step: Rules.Step) -> TimeInterval {
        switch step {
        case .swap(let swap): return exchange(swap)
        case .rise(let level):
            // The water rises under the clears, not before them.
            onRise?(level)
            return 0
        case .clear(let wave): return clear(wave)
        case .collect(let tally):
            onCollect?(tally)
            return T.collect
        case .create(let placements): return create(placements)
        case .settle(let drops): return settle(drops)
        case .climb(let climb): return self.climb(climb)
        case .shuffle(let placements): return shuffle(placements)
        }
    }

    /// A swap that lines nothing up: there and back.
    func refuse(_ swap: Rules.Swap, then done: @escaping () -> Void) {
        stopHint()
        guard let moved = nodes[swap.from], let other = nodes[swap.to] else {
            done()
            return
        }
        let (start, end) = (point(swap.from), point(swap.to))
        moved.run(.sequence([.move(to: end, duration: T.swap), .move(to: start, duration: T.swap)]))
        other.run(.sequence([.move(to: start, duration: T.swap), .move(to: end, duration: T.swap)]))
        run(.sequence([.wait(forDuration: T.swap * 2), .run(done)]), withKey: "script")
    }

    private func exchange(_ swap: Rules.Swap) -> TimeInterval {
        let moved = nodes[swap.from]
        let other = nodes[swap.to]
        moved?.run(.move(to: point(swap.to), duration: T.swap))
        other?.run(.move(to: point(swap.from), duration: T.swap))
        nodes[swap.to] = moved
        nodes[swap.from] = other
        return T.swap
    }

    private func clear(_ wave: Rules.Wave) -> TimeInterval {
        for blast in wave.blasts {
            draw(blast, hitting: wave.cleared)
        }
        for cell in wave.cleared {
            nodes.removeValue(forKey: cell)?.vanish(after: wave.blasts.isEmpty ? 0 : 0.06, duration: T.shrink)
        }
        onWave?(wave)
        return T.shrink + (wave.blasts.isEmpty ? 0 : T.blastBeat)
    }

    private func create(_ placements: [Rules.Placement]) -> TimeInterval {
        for placement in placements {
            let node = makeNode(placement.tile, at: point(placement.cell))
            node.popIn()
            nodes[placement.cell] = node
        }
        return T.create
    }

    /// Falls with constant acceleration — `distance = g t² / 2` — and lands
    /// with a squash. New tiles start stacked above the board.
    private func settle(_ drops: [Rules.Drop]) -> TimeInterval {
        let moving: [(FloodTileNode, Rules.Drop)] = drops.compactMap { drop in
            if drop.from.row >= Rules.rows {
                return (makeNode(drop.tile, at: point(drop.from)), drop)
            }
            guard let node = nodes.removeValue(forKey: drop.from) else {
                assertionFailure("no tile at \(drop.from) to drop")
                return nil
            }
            return (node, drop)
        }
        var longest: TimeInterval = 0
        for (node, drop) in moving {
            nodes[drop.to] = node
            let duration = (2 * Double(drop.from.row - drop.to.row) / T.gravity).squareRoot()
            longest = max(longest, duration)
            let fall = SKAction.move(to: point(drop.to), duration: duration)
            fall.timingFunction = { $0 * $0 }
            node.run(.sequence([fall, .run { node.squash() }]))
        }
        return longest + 0.06
    }

    /// The whole board scrolls down a row as the kid goes up: the bottom
    /// row sinks out of sight, the new one comes down from the top.
    private func climb(_ climb: Rules.Climb) -> TimeInterval {
        var shifted: [Cell: FloodTileNode] = [:]
        for (cell, node) in nodes {
            let below = Cell(cell.column, cell.row - 1)
            let scroll = SKAction.move(to: point(below), duration: T.climb)
            scroll.timingMode = .easeInEaseOut
            if cell.row == 0 {
                node.run(.sequence([scroll, .removeFromParent()]))
            } else {
                node.run(scroll)
                shifted[below] = node
            }
        }
        for placement in climb.row {
            let node = makeNode(placement.tile, at: point(Cell(placement.cell.column, Rules.rows)))
            let scroll = SKAction.move(to: point(placement.cell), duration: T.climb)
            scroll.timingMode = .easeInEaseOut
            node.run(scroll)
            shifted[placement.cell] = node
        }
        nodes = shifted
        onClimb?(climb, T.climb)
        return T.climb + 0.15
    }

    private func shuffle(_ placements: [Rules.Placement]) -> TimeInterval {
        onShuffle?()
        for node in nodes.values {
            node.vanish(after: 0, duration: 0.2)
        }
        nodes = [:]
        for placement in placements {
            let node = makeNode(placement.tile, at: point(placement.cell))
            node.popIn(after: 0.25 + Double(placement.cell.column) * 0.03)
            nodes[placement.cell] = node
        }
        return T.shuffle
    }

    // MARK: - Effects

    private func draw(_ blast: Rules.Blast, hitting cleared: Set<Cell>) {
        let center = point(blast.origin)
        switch blast.effect {
        case .line(.row):
            addChild(FloodStyle.beam(CGRect(x: frameRect.minX, y: center.y - cellSide * 0.35,
                                            width: frameRect.width, height: cellSide * 0.7), vertical: false))
        case .line(.column):
            addChild(FloodStyle.beam(CGRect(x: center.x - cellSide * 0.35, y: frameRect.minY,
                                            width: cellSide * 0.7, height: frameRect.height), vertical: true))
        case .square:
            addChild(FloodStyle.burst(at: center, side: cellSide * 3.6))
        case .kind:
            addChild(FloodStyle.jets(from: center, to: cleared.map(point)))
        }
    }

    // MARK: - Hints

    /// The two tiles of a possible swap nudge toward each other, twice, then rest.
    func showHint(_ swap: Rules.Swap) {
        guard hinted == nil, let first = nodes[swap.from], let second = nodes[swap.to] else { return }
        hinted = swap
        let dx = (point(swap.to).x - point(swap.from).x) * 0.12
        let dy = (point(swap.to).y - point(swap.from).y) * 0.12
        for (node, sign) in [(first, CGFloat(1)), (second, -1)] {
            let nudge = SKAction.moveBy(x: dx * sign, y: dy * sign, duration: 0.14)
            nudge.timingMode = .easeInEaseOut
            node.run(.repeatForever(.sequence([nudge, nudge.reversed(), nudge, nudge.reversed(),
                                               .wait(forDuration: 0.8)])), withKey: "hint")
        }
    }

    var isHinting: Bool { hinted != nil }

    func stopHint() {
        guard let swap = hinted else { return }
        hinted = nil
        for cell in [swap.from, swap.to] {
            nodes[cell]?.removeAction(forKey: "hint")
            nodes[cell]?.position = point(cell)
        }
    }
}
