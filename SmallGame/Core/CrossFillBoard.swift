import SpriteKit
import UIKit

/// A crossword-fill level on screen: the grid above, the bank of tiles below,
/// the cursor, and the animations between them. Taps go through
/// `touch(at:)`: the session decides, the board shows it, and the scene hears
/// about it through `onEvent` — sounds, speech, the level clear. Each game
/// dresses it with a `Style`.
final class CrossFillBoard: SKNode {
    struct Style {
        /// Letters on the board and the tiles.
        let fontName: String
        /// Letter size as a share of the cell side.
        let fontScale: CGFloat
        /// Baseline height as a share of the cell side, from its center:
        /// lined paper puts the letters on its line.
        let baseline: CGFloat
        /// Given characters, printed.
        let ink: UIColor
        /// Placed characters, written in.
        let pencil: UIColor
        let tileInk: UIColor
        /// A cell's paper and a tile's card, drawn at the size they're shown.
        let cell: @MainActor (CGFloat) -> UIImage
        let tile: @MainActor (CGSize) -> UIImage
        /// Multiplied over the paper for each cell state.
        let givenTint: UIColor
        let wordTint: UIColor
        let cursorTint: UIColor
        let lockedTint: UIColor
        let wrongTint: UIColor
        /// The narrowest cell its characters stay legible in: a Han character
        /// needs more room than a capital. Every supported phone already gives
        /// a 9×9 board 38 pt or more, so this guards a smaller frame, at the
        /// cost of the board crowding its margins.
        var minCell: CGFloat = 0
        /// A tile's character, up or down from the card's center as a share
        /// of its height: below a word card's red top stripe by default.
        var tileOffset: CGFloat = -0.06
        var dust: UIColor = .white
    }

    enum Event {
        case placed
        case returned
        case judged(slot: Int, isCorrect: Bool)
        case cleared
        /// A locked entry was tapped: the game says it, or shows what it means.
        case tappedLocked(slot: Int)
    }

    private enum T {
        static let maxCell: CGFloat = 96
        static let sideMargin: CGFloat = 16
        static let cellGap: CGFloat = 3
        /// Up to eight tiles a row, as wide as fit; the touch target is the whole pitch.
        static let tilesPerRow = 8
        static let maxPitch: CGFloat = 52
        /// Narrower than the grid's margin so eight tiles a row still get a
        /// 44 pt touch pitch on a 375 pt-wide phone.
        static let bankMargin: CGFloat = 12
        static let tileGap: CGFloat = 5
        static let tileAspect: CGFloat = 1.18
        static let rowGap: CGFloat = 8
        static let bankGap: CGFloat = 22
        static let fly: TimeInterval = 0.16
        static let celebration: TimeInterval = 0.8
    }

    var onEvent: ((Event) -> Void)?
    private(set) var session: CrossFillRules.Session
    private let style: Style
    private let side: CGFloat
    private let origin: CGPoint
    private let tileSize: CGSize
    private let pitch: CGFloat
    /// Where the bank lies; empty once a level clears, so the scene's
    /// announcement can go there without covering the board.
    let bankFrame: CGRect
    private var cells: [CrossFillRules.Cell: SKSpriteNode] = [:]
    private var letters: [CrossFillRules.Cell: SKLabelNode] = [:]
    private var tiles: [SKSpriteNode] = []
    private var homes: [CGPoint] = []
    private let cursor = SKShapeNode()

    private var puzzle: CrossFillRules.Puzzle { session.puzzle }

    var gridFrame: CGRect {
        CGRect(x: origin.x, y: origin.y - side * CGFloat(puzzle.rows),
               width: side * CGFloat(puzzle.columns), height: side * CGFloat(puzzle.rows))
    }

    /// Lays the level out in `frame`: the bank along its bottom, the grid
    /// centered in the rest, cells as big as fit up to 96 pt and no smaller
    /// than the style's floor.
    init(puzzle: CrossFillRules.Puzzle, style: Style, frame: CGRect) {
        session = CrossFillRules.Session(puzzle: puzzle)
        self.style = style
        let count = max(puzzle.bank.count, 1)
        let rows = (count + T.tilesPerRow - 1) / T.tilesPerRow
        // A full row keeps clear of the screen edges; its outer tiles have no
        // gap beyond them, hence the one gap added back.
        pitch = min(T.maxPitch, (frame.width - 2 * T.bankMargin + T.tileGap) / CGFloat(T.tilesPerRow))
        let width = pitch - T.tileGap
        tileSize = CGSize(width: width, height: (width * T.tileAspect).rounded())
        let bankHeight = CGFloat(rows) * (tileSize.height + T.rowGap)
        bankFrame = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: bankHeight)
        let gridTop = frame.maxY
        let gridBottom = frame.minY + bankHeight + T.bankGap
        side = floor(max(style.minCell, min(T.maxCell, (frame.width - 2 * T.sideMargin) / CGFloat(puzzle.columns),
                                            (gridTop - gridBottom) / CGFloat(puzzle.rows))))
        origin = CGPoint(x: frame.midX - side * CGFloat(puzzle.columns) / 2,
                         y: (gridTop + gridBottom) / 2 + side * CGFloat(puzzle.rows) / 2)
        super.init()
        layCells()
        let perRow = (count + rows - 1) / rows
        for tile in puzzle.bank.indices {
            let row = tile / perRow
            let inRow = min(perRow, puzzle.bank.count - row * perRow)
            let x = frame.midX + (CGFloat(tile % perRow) - CGFloat(inRow - 1) / 2) * pitch
            let y = frame.minY + bankHeight - (CGFloat(row) + 0.5) * (tileSize.height + T.rowGap)
            homes.append(CGPoint(x: x, y: y))
        }
        layTiles()
        cursor.path = CGPath(roundedRect: CGRect(x: -side / 2, y: -side / 2, width: side, height: side),
                             cornerWidth: 6, cornerHeight: 6, transform: nil)
        cursor.strokeColor = style.pencil
        cursor.lineWidth = 2.5
        cursor.zPosition = 3
        addChild(cursor)
        refresh()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func layCells() {
        let paper = SKTexture(image: style.cell(side - T.cellGap))
        for cell in puzzle.cells {
            let node = SKSpriteNode(texture: paper, size: CGSize(width: side - T.cellGap, height: side - T.cellGap))
            node.position = point(cell)
            node.colorBlendFactor = 1
            node.addChild(Self.shadow(under: node.size))
            let label = SKLabelNode(fontNamed: style.fontName)
            label.fontSize = side * style.fontScale
            label.verticalAlignmentMode = .baseline
            label.position = CGPoint(x: 0, y: side * style.baseline)
            node.addChild(label)
            addChild(node)
            cells[cell] = node
            letters[cell] = label
        }
    }

    private func layTiles() {
        let card = SKTexture(image: style.tile(tileSize))
        for (index, character) in puzzle.bank.enumerated() {
            let tile = SKSpriteNode(texture: card, size: tileSize)
            tile.position = homes[index]
            tile.zPosition = 5
            tile.addChild(Self.shadow(under: tileSize))
            let label = SKLabelNode(fontNamed: style.fontName)
            label.text = String(character)
            label.fontSize = tileSize.width * style.fontScale * 1.05
            label.fontColor = style.tileInk
            label.verticalAlignmentMode = .center
            label.position = CGPoint(x: 0, y: tileSize.height * style.tileOffset)
            tile.addChild(label)
            addChild(tile)
            tiles.append(tile)
        }
    }

    // MARK: - Input

    /// Taps on the grid or the bank; anything else is ignored.
    func touch(at point: CGPoint) {
        guard !session.isCleared else { return }
        if let cell = cell(at: point) {
            tap(cell)
        } else if let tile = tile(at: point) {
            place(tile)
        }
    }

    /// Unlimited help: the selected blank's right tile.
    func hint() {
        guard !session.isCleared, let move = session.hint() else { return }
        play(move)
    }

    /// One step of the debug demo, played through the same paths as taps.
    func playDemoStep() {
        guard let action = session.demoAction() else { return }
        switch action {
        case .tap(let cell): tap(cell)
        case .place(let tile): place(tile)
        case .hint: hint()
        }
    }

    private func tap(_ cell: CrossFillRules.Cell) {
        switch session.tap(cell) {
        case .returned(let tile):
            fly(tile, home: true, from: point(cell))
            onEvent?(.returned)
        case .locked(let slot):
            for (step, cell) in puzzle.slots[slot].cells.enumerated() {
                cells[cell]?.run(.sequence([.wait(forDuration: 0.04 * Double(step)), .scale(to: 1.1, duration: 0.08),
                                            .scale(to: 1, duration: 0.1)]))
            }
            onEvent?(.tappedLocked(slot: slot))
        case .selected, nil:
            break
        }
        refresh()
    }

    private func place(_ tile: Int) {
        guard let move = session.place(tile) else { return }
        play(move)
    }

    /// Shows a move: tiles it sent back fly home, the placed one flies in —
    /// straight across when it was taken off another cell — and once it lands,
    /// any entry it filled is judged.
    private func play(_ move: CrossFillRules.Move) {
        for tile in move.returned where tile != move.tile {
            fly(tile, home: true, from: tiles[tile].position)
        }
        fly(move.tile, home: false, to: point(move.cell))
        onEvent?(.placed)
        refresh()
        guard !move.judged.isEmpty else { return }
        run(.sequence([.wait(forDuration: T.fly), .run { [weak self] in self?.judge(move.judged) }]))
    }

    private func judge(_ judgements: [CrossFillRules.Judgement]) {
        for judgement in judgements {
            let slotCells = puzzle.slots[judgement.slot].cells
            if judgement.isCorrect {
                for (step, cell) in slotCells.enumerated() {
                    cells[cell]?.run(.sequence([.wait(forDuration: 0.05 * Double(step)),
                                                .scale(to: 1.15, duration: 0.08), .scale(to: 1, duration: 0.12)]))
                    puff(at: point(cell), after: 0.05 * Double(step), count: 6)
                }
            } else {
                for cell in slotCells {
                    shake(cell)
                }
            }
            onEvent?(.judged(slot: judgement.slot, isCorrect: judgement.isCorrect))
        }
        if session.isCleared {
            celebrate()
            onEvent?(.cleared)
        }
    }

    // MARK: - Drawing

    /// Each cell's character and tint, and the cursor, from the session. A
    /// tile on its way in shows once it lands, and so does the verdict on the
    /// entries it fills: green or red before the last letter arrives gives
    /// the answer away.
    private func refresh() {
        let landing = Set(session.tiles.filter { tiles[$0.value].action(forKey: "fly") != nil }.keys)
        let settled = puzzle.slots.indices.filter { !puzzle.slots[$0].cells.contains(where: landing.contains) }
        let locked = Set(settled.filter(session.locked.contains).flatMap { puzzle.slots[$0].cells })
        let wrong = Set(settled.filter(session.isWrong).flatMap { puzzle.slots[$0].cells })
        let word = session.currentSlot.map { Set(puzzle.slots[$0].cells) } ?? []
        for (cell, node) in cells {
            let label = letters[cell]
            label?.text = landing.contains(cell) ? nil : session.character(at: cell).map { String($0) }
            label?.fontColor = puzzle.given.contains(cell) ? style.ink : style.pencil
            node.color = locked.contains(cell) ? style.lockedTint
                : wrong.contains(cell) ? style.wrongTint
                : cell == session.cursor ? style.cursorTint
                : word.contains(cell) ? style.wordTint
                : puzzle.given.contains(cell) ? style.givenTint : .white
        }
        if let cell = session.cursor {
            cursor.isHidden = false
            cursor.position = point(cell)
        } else {
            cursor.isHidden = true
        }
    }

    /// A tile flies home to the bank, or into a cell where it shrinks to the
    /// letter it leaves written there.
    private func fly(_ tile: Int, home: Bool, from start: CGPoint? = nil, to end: CGPoint? = nil) {
        let node = tiles[tile]
        node.removeAction(forKey: "fly")
        if let start {
            node.position = start
        }
        let target = home ? homes[tile] : end ?? homes[tile]
        let shrink = (side - T.cellGap) / tileSize.width
        if node.isHidden {
            // Sitting in a cell as its letter: back to a card where it is.
            node.isHidden = false
            node.setScale(shrink)
        }
        let move = SKAction.group([.move(to: target, duration: T.fly), .scale(to: home ? 1 : shrink, duration: T.fly)])
        move.timingMode = .easeOut
        node.zPosition = home ? 5 : 6
        node.run(.sequence([move, .run { [weak self, weak node] in
            if !home { node?.isHidden = true }
            node?.removeAction(forKey: "fly")
            self?.refresh()
        }]), withKey: "fly")
    }

    private func shake(_ cell: CrossFillRules.Cell) {
        guard let node = cells[cell] else { return }
        node.removeAction(forKey: "shake")
        node.position = point(cell)
        node.run(.sequence([.moveBy(x: -6, y: 0, duration: 0.05),
                            .moveBy(x: 12, y: 0, duration: 0.08), .moveBy(x: -10, y: 0, duration: 0.07),
                            .moveBy(x: 4, y: 0, duration: 0.05)]), withKey: "shake")
    }

    /// A wave across the board, corner to corner, in `T.celebration`; the
    /// decoys left in the bank fade away.
    private func celebrate() {
        for (index, tile) in tiles.enumerated() where session.tileCells[index] == nil {
            tile.run(.fadeOut(withDuration: 0.3))
        }
        let reach = Double(max(puzzle.columns + puzzle.rows - 2, 1))
        for (cell, node) in cells {
            let delay = (T.celebration - 0.3) * Double(cell.column + cell.row) / reach
            puff(at: point(cell), after: delay, count: 4)
            node.run(.sequence([.wait(forDuration: delay), .group([.scale(to: 1.2, duration: 0.14),
                                                                   .rotate(byAngle: 0.12, duration: 0.14)]),
                                .group([.scale(to: 1, duration: 0.16), .rotate(toAngle: 0, duration: 0.16)])]))
        }
    }

    private func puff(at center: CGPoint, after delay: TimeInterval, count: Int) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        let puff = SKNode()
        puff.position = center
        puff.zPosition = 7
        let dust = style.dust
        let side = side
        addChild(puff)
        puff.run(.sequence([.wait(forDuration: delay), .run { [weak puff] in
            for index in 0..<count {
                let angle = CGFloat(index) / CGFloat(count) * 2 * .pi + CGFloat.random(in: -0.4...0.4)
                let speck = SKSpriteNode(texture: Self.speck, size: CGSize(width: 6, height: 6))
                speck.color = dust
                speck.colorBlendFactor = 1
                speck.setScale(CGFloat.random(in: 0.6...1.2))
                let reach = side * CGFloat.random(in: 0.45...0.75)
                let fly = SKAction.moveBy(x: cos(angle) * reach, y: sin(angle) * reach, duration: 0.35)
                fly.timingMode = .easeOut
                speck.run(.group([fly, .fadeOut(withDuration: 0.35)]))
                puff?.addChild(speck)
            }
        }, .wait(forDuration: 0.36), .removeFromParent()]))
    }

    private static let speck = SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12)).image {
        $0.cgContext.setFillColor(UIColor.white.cgColor)
        $0.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: 12, height: 12))
    })

    private static func shadow(under size: CGSize) -> SKSpriteNode {
        let shadow = Chrome.shadow(width: size.width * 1.2, height: size.height * 1.18, alpha: 0.32)
        shadow.position = CGPoint(x: size.width * 0.04, y: -size.height * 0.07)
        shadow.zPosition = -1
        return shadow
    }

    // MARK: - Geometry

    private func point(_ cell: CrossFillRules.Cell) -> CGPoint {
        CGPoint(x: origin.x + (CGFloat(cell.column) + 0.5) * side, y: origin.y - (CGFloat(cell.row) + 0.5) * side)
    }

    private func cell(at point: CGPoint) -> CrossFillRules.Cell? {
        let column = Int(floor((point.x - origin.x) / side))
        let row = Int(floor((origin.y - point.y) / side))
        let cell = CrossFillRules.Cell(column: column, row: row)
        return puzzle.answers[cell] == nil ? nil : cell
    }

    /// The bank tile under a finger: its whole pitch, gaps included.
    private func tile(at point: CGPoint) -> Int? {
        tiles.indices.first { index in
            session.tileCells[index] == nil
                && abs(point.x - homes[index].x) <= pitch / 2
                && abs(point.y - homes[index].y) <= (tileSize.height + T.rowGap) / 2
        }
    }
}
