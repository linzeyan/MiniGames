import SpriteKit

/// The board on screen: a node per sweet, by cell, and the playback of a
/// move's script. It never decides anything — every change it draws comes
/// from a `Step` — so after a script its nodes are the rules' board.
final class SweetsTray: SKNode {
    typealias Rules = SweetsRules
    typealias Cell = SweetsRules.Cell

    private enum T {
        static let sweetFill: CGFloat = 0.9
        static let swap: TimeInterval = 0.12
        static let shrink: TimeInterval = 0.18
        /// Extra beat for a wave of blasts to read before the next.
        static let blastBeat: TimeInterval = 0.1
        static let transform: TimeInterval = 0.3
        static let create: TimeInterval = 0.17
        /// Falling sweets accelerate at this many cells per second squared.
        static let gravity: Double = 60
        static let shuffle: TimeInterval = 0.7
    }

    let cellSide: CGFloat
    let frameRect: CGRect
    private let crop = SKCropNode()
    private var nodes: [Cell: SweetNode] = [:]
    private var hinted: Rules.Swap?
    /// Each cleared wave as it plays, for the scene's score and cheers.
    var onWave: ((Rules.Wave) -> Void)?

    init(frame: CGRect, cellSide: CGFloat) {
        frameRect = frame
        self.cellSide = cellSide
        super.init()
        addChild(SweetsStyle.board(frame, cell: cellSide))
        // Refills slide in from behind the board's top edge, not out of thin air.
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
            if let sweet = board[cell] {
                nodes[cell] = makeNode(sweet, at: point(cell))
            }
        }
    }

    /// Whether every node shows what `board` holds.
    func shows(_ board: Rules.Board) -> Bool {
        board.cells.allSatisfy { nodes[$0]?.sweet == board[$0] } && nodes.count == board.cells.count
    }

    func point(_ cell: Cell) -> CGPoint {
        CGPoint(x: frameRect.minX + (CGFloat(cell.column) + 0.5) * cellSide,
                y: frameRect.minY + (CGFloat(cell.row) + 0.5) * cellSide)
    }

    func cell(at point: CGPoint) -> Cell? {
        guard frameRect.contains(point) else { return nil }
        return Cell(Int((point.x - frameRect.minX) / cellSide), Int((point.y - frameRect.minY) / cellSide))
    }

    private func makeNode(_ sweet: Rules.Sweet, at position: CGPoint) -> SweetNode {
        let node = SweetNode(sweet, side: cellSide * T.sweetFill)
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
        case .swap(let swap): exchange(swap)
        case .transform(let placements): transform(placements)
        case .clear(let wave): clear(wave)
        case .create(let placements): create(placements)
        case .settle(let drops): settle(drops)
        case .shuffle(let placements): shuffle(placements)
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

    private func transform(_ placements: [Rules.Placement]) -> TimeInterval {
        for (index, placement) in placements.enumerated() {
            guard let node = nodes[placement.cell] else { continue }
            node.show(placement.sweet)
            node.popIn(after: Double(index) * 0.02)
        }
        return T.transform
    }

    private func clear(_ wave: Rules.Wave) -> TimeInterval {
        for blast in wave.blasts {
            draw(blast, hitting: wave.cleared)
        }
        for cell in wave.cleared {
            nodes.removeValue(forKey: cell)?.vanish(after: wave.blasts.isEmpty ? 0 : 0.06, duration: T.shrink)
        }
        if !wave.cleared.isEmpty {
            let points = wave.cleared.map(point)
            let middle = CGPoint(x: points.map(\.x).reduce(0, +) / CGFloat(points.count),
                                 y: points.map(\.y).reduce(0, +) / CGFloat(points.count))
            addChild(SweetsStyle.floatingText("+\(wave.points)", at: middle))
        }
        onWave?(wave)
        return T.shrink + (wave.blasts.isEmpty ? 0 : T.blastBeat)
    }

    private func create(_ placements: [Rules.Placement]) -> TimeInterval {
        for placement in placements {
            let node = makeNode(placement.sweet, at: point(placement.cell))
            node.popIn()
            nodes[placement.cell] = node
        }
        return T.create
    }

    /// Falls with constant acceleration — `distance = g t² / 2` — and lands
    /// with a squash. New sweets start stacked above the board.
    private func settle(_ drops: [Rules.Drop]) -> TimeInterval {
        let moving: [(SweetNode, Rules.Drop)] = drops.compactMap { drop in
            if drop.from.row >= Rules.rows {
                return (makeNode(drop.sweet, at: point(drop.from)), drop)
            }
            guard let node = nodes.removeValue(forKey: drop.from) else {
                assertionFailure("no sweet at \(drop.from) to drop")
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

    private func shuffle(_ placements: [Rules.Placement]) -> TimeInterval {
        for node in nodes.values {
            node.vanish(after: 0, duration: 0.2)
        }
        nodes = [:]
        for placement in placements {
            let node = makeNode(placement.sweet, at: point(placement.cell))
            node.popIn(after: 0.25 + Double(placement.cell.column) * 0.03)
            nodes[placement.cell] = node
        }
        return T.shuffle
    }

    // MARK: - Effects

    private func draw(_ blast: Rules.Blast, hitting cleared: Set<Cell>) {
        let center = point(blast.origin)
        switch blast.effect {
        case .line(let axis):
            addChild(beam(through: center, axis: axis))
        case .cross(let width):
            for offset in (-(width / 2)...(width / 2)).map({ CGFloat($0) * cellSide }) {
                addChild(beam(through: CGPoint(x: center.x, y: center.y + offset), axis: .row))
                addChild(beam(through: CGPoint(x: center.x + offset, y: center.y), axis: .column))
            }
        case .square(let radius):
            addChild(SweetsStyle.burst(at: center, side: cellSide * CGFloat(2 * radius + 1) * 1.3))
        case .color:
            addChild(SweetsStyle.rays(from: center, to: cleared.map(point)))
        case .everything:
            addChild(SweetsStyle.flash(frameRect))
        }
    }

    /// A stripe's sweep across the whole board through `center`.
    private func beam(through center: CGPoint, axis: Rules.Axis) -> SKNode {
        let thickness = cellSide * 0.7
        return axis == .row
            ? SweetsStyle.beam(CGRect(x: frameRect.minX, y: center.y - thickness / 2,
                                      width: frameRect.width, height: thickness), vertical: false)
            : SweetsStyle.beam(CGRect(x: center.x - thickness / 2, y: frameRect.minY,
                                      width: thickness, height: frameRect.height), vertical: true)
    }

    // MARK: - Hints

    /// The two sweets of a possible swap nudge toward each other, twice, then rest.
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
