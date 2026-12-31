import SpriteKit
import UIKit

/// The clipboard with its worksheet: a hardboard plate in the kit's outline,
/// cream paper held by a metal clip, the 9×9 grid with bold box lines,
/// printed clues in ink, the player's digits in blue pencil, notes as small
/// pencil marks, the selection's highlights, and the teacher's red check.
/// Its origin is the grid's center.
final class SudokuBoardNode: SKNode {
    /// Paper past the grid, and hardboard past the paper.
    static let paperEdge: CGFloat = 7
    static let boardEdge: CGFloat = 9
    /// Hardboard above the paper, where the clip grips.
    static let clipBand: CGFloat = 30

    let side: CGFloat
    private var tints: [SKSpriteNode] = []
    private var digits: [SKLabelNode] = []
    private var marks: [SKSpriteNode] = []
    /// One texture per notes bitmask, drawn the first time it shows; up to
    /// 512 of them at ~60 KB, hence emptied with each new sheet.
    private var markTextures: [Int: SKTexture] = [:]
    private let grading = SKNode()

    /// The cell for a screen `width` points wide: 40 pt on a 402 pt phone,
    /// leaving the clipboard a 5 pt gutter each side.
    static func side(forWidth width: CGFloat) -> CGFloat {
        floor((width - 42) / 9)
    }

    /// The clipboard's whole size, for the scene's layout; its middle sits
    /// `clipBand / 2` above the grid's center.
    static func size(side: CGFloat) -> CGSize {
        let width = side * 9 + 2 * (paperEdge + boardEdge)
        return CGSize(width: width, height: width + clipBand)
    }

    init(side: CGFloat) {
        self.side = side
        super.init()
        addClipboard(sheet: side * 9 + 2 * Self.paperEdge)
        for cell in 0..<81 {
            let tint = SKSpriteNode(color: .clear, size: CGSize(width: side, height: side))
            tint.position = point(cell)
            tint.zPosition = 1
            addChild(tint)
            tints.append(tint)
            let mark = SKSpriteNode(texture: nil, size: CGSize(width: side, height: side))
            mark.isHidden = true
            mark.position = point(cell)
            mark.zPosition = 3
            addChild(mark)
            marks.append(mark)
            let digit = SKLabelNode()
            digit.verticalAlignmentMode = .center
            digit.horizontalAlignmentMode = .center
            digit.position = point(cell)
            digit.zPosition = 3
            addChild(digit)
            digits.append(digit)
        }
        addChild(lines(thick: false))
        addChild(lines(thick: true))
        grading.zPosition = 6
        addChild(grading)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The hardboard, the paper on it and the clip holding the paper's top edge.
    private func addClipboard(sheet: CGFloat) {
        let board = CGSize(width: sheet + 2 * Self.boardEdge, height: sheet + 2 * Self.boardEdge + Self.clipBand)
        let hardboard = Chrome.plateNode(size: board, fill: SudokuStyle.hardboard, radius: 14)
        hardboard.position = CGPoint(x: 0, y: Self.clipBand / 2)
        hardboard.zPosition = -3
        addChild(hardboard)
        let band = CGRect(x: -board.width / 2, y: (board.height - Self.clipBand) / 2, width: board.width,
                          height: Self.clipBand)
        if let arrows = SecretClue.arrows(on: "clipboard", in: band) {
            arrows.zPosition = -2.5
            addChild(arrows)
        }
        let lip = SKShapeNode(rect: CGRect(x: -board.width / 2 + 5, y: -board.height / 2 + Self.clipBand / 2 + 4,
                                           width: board.width - 10, height: board.height - 10), cornerRadius: 10)
        lip.strokeColor = UIColor(white: 1, alpha: 0.18)
        lip.lineWidth = 1.5
        lip.fillColor = .clear
        lip.zPosition = -2.5
        addChild(lip)
        let paperShadow = SKShapeNode(rect: CGRect(x: -sheet / 2 + 2, y: -sheet / 2 - 3, width: sheet, height: sheet),
                                      cornerRadius: 3)
        paperShadow.fillColor = UIColor(white: 0, alpha: 0.22)
        paperShadow.strokeColor = .clear
        paperShadow.zPosition = -2
        addChild(paperShadow)
        let paper = SKShapeNode(rect: CGRect(x: -sheet / 2, y: -sheet / 2, width: sheet, height: sheet),
                                cornerRadius: 3)
        paper.fillColor = SudokuStyle.paper
        paper.strokeColor = Chrome.ink.withAlphaComponent(0.35)
        paper.lineWidth = 1
        paper.zPosition = -1
        addChild(paper)
        let clipWidth = min(sheet * 0.34, 140)
        let clip = SKSpriteNode(imageNamed: "sudoku_clip")
        clip.size = CGSize(width: clipWidth, height: clipWidth)
        clip.position = CGPoint(x: 0, y: sheet / 2 - 4 + clipWidth * 0.5)
        clip.zPosition = 7
        addChild(clip)
    }

    /// Thin lines inside the boxes, or the bold box lines and the border.
    private func lines(thick: Bool) -> SKShapeNode {
        let half = side * 4.5
        let path = CGMutablePath()
        for index in 0...9 where (index % 3 == 0) == thick {
            let offset = -half + CGFloat(index) * side
            path.move(to: CGPoint(x: offset, y: -half))
            path.addLine(to: CGPoint(x: offset, y: half))
            path.move(to: CGPoint(x: -half, y: offset))
            path.addLine(to: CGPoint(x: half, y: offset))
        }
        let node = SKShapeNode(path: path)
        node.strokeColor = thick ? SudokuStyle.ink : SudokuStyle.rule
        node.lineWidth = thick ? 2.5 : 1
        node.lineCap = .square
        node.zPosition = thick ? 5 : 4
        return node
    }

    func point(_ cell: Int) -> CGPoint {
        CGPoint(x: (CGFloat(SudokuRules.column(cell)) - 4) * side, y: (4 - CGFloat(SudokuRules.row(cell))) * side)
    }

    /// The cell under `location`, given in this node's coordinates.
    func cell(at location: CGPoint) -> Int? {
        let column = Int(floor(location.x / side + 4.5))
        let row = Int(floor(4.5 - location.y / side))
        guard (0..<9).contains(column), (0..<9).contains(row) else { return nil }
        return row * 9 + column
    }

    /// Paints the session: digits and notes, the selection's row, column
    /// and box lightly, the cells sharing its digit more strongly, and every
    /// clash in red.
    func draw(_ session: SudokuRules.Session, selected: Int?) {
        let conflicts = session.conflicts
        let selectedDigit = selected.map(session.digit) ?? 0
        let peers = selected.map { Set(SudokuRules.peers[$0]) } ?? []
        for cell in 0..<81 {
            let digit = session.digit(at: cell)
            let label = digits[cell]
            label.text = digit == 0 ? nil : String(digit)
            if session.isGiven(cell) {
                label.fontName = SudokuStyle.printFont
                label.fontSize = side * 0.6
                label.fontColor = conflicts.contains(cell) ? SudokuStyle.red : SudokuStyle.ink
            } else {
                label.fontName = SudokuStyle.pencilFont
                label.fontSize = side * 0.64
                label.fontColor = conflicts.contains(cell) ? SudokuStyle.red : SudokuStyle.pencil
            }
            let hasNotes = digit == 0 && session.notes[cell] != 0
            marks[cell].isHidden = !hasNotes
            if hasNotes { marks[cell].texture = markTexture(session.notes[cell]) }
            let tint: UIColor? = conflicts.contains(cell) ? SudokuStyle.conflictTint
                : cell == selected ? SudokuStyle.selectedTint
                : selectedDigit != 0 && digit == selectedDigit ? SudokuStyle.sameDigitTint
                : peers.contains(cell) ? SudokuStyle.peerTint : nil
            tints[cell].color = tint ?? .clear
        }
    }

    /// The notes as a 3×3 of small pencil digits, 1 top left to 9 bottom right.
    private func markTexture(_ mask: Int) -> SKTexture {
        if let texture = markTextures[mask] { return texture }
        let size = CGSize(width: side, height: side)
        let font = UIFont(name: SudokuStyle.noteFont, size: side * 0.27) ?? .systemFont(ofSize: side * 0.27)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: SudokuStyle.noteInk]
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            for digit in 1...9 where mask & SudokuRules.bit(digit) != 0 {
                let text = NSAttributedString(string: String(digit), attributes: attributes)
                let bounds = text.size()
                let center = CGPoint(x: side * (CGFloat((digit - 1) % 3) + 0.5) / 3,
                                     y: side * (CGFloat((digit - 1) / 3) + 0.5) / 3)
                text.draw(at: CGPoint(x: center.x - bounds.width / 2, y: center.y - bounds.height / 2))
            }
        }
        let texture = SKTexture(image: image)
        markTextures[mask] = texture
        return texture
    }

    /// A digit just written lands with a small press.
    func pulse(_ cell: Int) {
        let label = digits[cell]
        label.removeAction(forKey: "pulse")
        label.setScale(1.25)
        label.run(.scale(to: 1, duration: 0.12), withKey: "pulse")
    }

    /// The teacher's red pen: a big check stroked across the sheet, then
    /// 甲上 (A+) written beside it.
    func celebrate() {
        grading.removeAllChildren()
        let width = side * 9
        let stroke = [CGPoint(x: -0.3 * width, y: 0.02 * width), CGPoint(x: -0.08 * width, y: -0.22 * width),
                      CGPoint(x: 0.36 * width, y: 0.32 * width)]
        let first = hypot(stroke[1].x - stroke[0].x, stroke[1].y - stroke[0].y)
        let second = hypot(stroke[2].x - stroke[1].x, stroke[2].y - stroke[1].y)
        let check = SKShapeNode()
        check.strokeColor = SudokuStyle.redPen
        check.lineWidth = side * 0.24
        check.lineCap = .round
        check.lineJoin = .round
        grading.addChild(check)
        let drawTime = 0.45
        let draw = SKAction.customAction(withDuration: drawTime) { node, elapsed in
            let length = (first + second) * CGFloat(elapsed / drawTime)
            let path = CGMutablePath()
            path.move(to: stroke[0])
            if length <= first {
                path.addLine(to: Self.along(stroke[0], stroke[1], length / first))
            } else {
                path.addLine(to: stroke[1])
                path.addLine(to: Self.along(stroke[1], stroke[2], (length - first) / second))
            }
            (node as? SKShapeNode)?.path = path
        }
        check.run(draw)
        let grade = SKLabelNode(fontNamed: SudokuStyle.gradeFont)
        grade.text = String(localized: "sudoku.grade")
        grade.fontSize = side * 1.5
        grade.fontColor = SudokuStyle.redPen
        grade.verticalAlignmentMode = .center
        let ring = SKShapeNode(ellipseOf: CGSize(width: max(grade.frame.width, side * 2.4) + side * 0.9,
                                                 height: side * 2.3))
        ring.strokeColor = SudokuStyle.redPen
        ring.lineWidth = side * 0.1
        ring.fillColor = .clear
        grade.addChild(ring)
        grade.position = CGPoint(x: 0.24 * width, y: -0.3 * width)
        grade.zRotation = 0.18
        grade.alpha = 0
        grading.addChild(grade)
        grade.setScale(1.6)
        grade.run(.sequence([.wait(forDuration: drawTime + 0.1),
                             .group([.fadeIn(withDuration: 0.12), .scale(to: 1, duration: 0.16)])]))
        burst(at: grade.position, after: drawTime + 0.16)
    }

    /// Gold stars flying off the grade; nothing under Reduce Motion, where
    /// the circled grade is the cue.
    private func burst(at center: CGPoint, after delay: TimeInterval) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        for index in 0..<7 {
            let star = Chrome.iconNode(.star, size: side * 0.42)
            star.position = center
            star.alpha = 0
            star.zPosition = 1
            grading.addChild(star)
            let angle = CGFloat(index) / 7 * 2 * .pi + 0.3
            let reach = side * CGFloat(2.2 + Double(index % 3) * 0.35)
            let fly = SKAction.moveBy(x: cos(angle) * reach, y: sin(angle) * reach, duration: 0.5)
            fly.timingMode = .easeOut
            star.run(.sequence([.wait(forDuration: delay), .fadeIn(withDuration: 0.04),
                                .group([fly, .rotate(byAngle: 1.2, duration: 0.5),
                                        .sequence([.wait(forDuration: 0.25), .fadeOut(withDuration: 0.25)])]),
                                .removeFromParent()]))
        }
    }

    /// A fresh sheet: no red pen, and the notes textures of the last level
    /// dropped, so the cache only ever holds one level's worth.
    func newSheet() {
        grading.removeAllChildren()
        markTextures.removeAll()
    }

    private static func along(_ start: CGPoint, _ end: CGPoint, _ step: CGFloat) -> CGPoint {
        CGPoint(x: start.x + (end.x - start.x) * step, y: start.y + (end.y - start.y) * step)
    }
}

/// The row of number keys under the board: nine 40×56 pt keys with no gaps
/// between them, so the whole strip is touch area. A digit that's on the
/// board nine times goes pale. Its origin is the strip's center.
final class SudokuKeypadNode: SKNode {
    static let keySize = CGSize(width: 40, height: 56)
    private var labels: [SKLabelNode] = []
    private var flashes: [SKSpriteNode] = []

    override init() {
        super.init()
        let width = Self.keySize.width * 9
        let card = Chrome.plateNode(size: CGSize(width: width, height: Self.keySize.height), fill: SudokuStyle.paper,
                                    radius: 12)
        card.zPosition = -1
        addChild(card)
        let path = CGMutablePath()
        for index in 1..<9 {
            let x = -width / 2 + CGFloat(index) * Self.keySize.width
            path.move(to: CGPoint(x: x, y: -Self.keySize.height / 2 + 10))
            path.addLine(to: CGPoint(x: x, y: Self.keySize.height / 2 - 10))
        }
        let dividers = SKShapeNode(path: path)
        dividers.strokeColor = SudokuStyle.rule
        dividers.lineWidth = 1
        dividers.zPosition = 1
        addChild(dividers)
        for digit in 1...9 {
            let flash = SKSpriteNode(color: SudokuStyle.sameDigitTint, size: Self.keySize)
            flash.position = center(of: digit)
            flash.alpha = 0
            flash.zPosition = 0.5
            addChild(flash)
            flashes.append(flash)
            let label = SKLabelNode(fontNamed: SudokuStyle.printFont)
            label.text = String(digit)
            label.fontSize = 28
            label.verticalAlignmentMode = .center
            label.position = center(of: digit)
            label.zPosition = 2
            addChild(label)
            labels.append(label)
        }
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func center(of digit: Int) -> CGPoint {
        CGPoint(x: (CGFloat(digit) - 5) * Self.keySize.width, y: 0)
    }

    /// The key under `location` (this node's coordinates), 1–9.
    func digit(at location: CGPoint) -> Int? {
        guard abs(location.y) <= Self.keySize.height / 2 else { return nil }
        let digit = Int(floor(location.x / Self.keySize.width + 4.5)) + 1
        return (1...9).contains(digit) ? digit : nil
    }

    /// Notes mode writes the digits in pencil, so the keys say which mode
    /// a tap will use.
    func draw(isNotesMode: Bool, complete: Set<Int>) {
        for (index, label) in labels.enumerated() {
            label.fontName = isNotesMode ? SudokuStyle.pencilFont : SudokuStyle.printFont
            label.fontColor = isNotesMode ? SudokuStyle.pencil : SudokuStyle.ink
            label.alpha = complete.contains(index + 1) ? 0.25 : 1
        }
    }

    func flash(_ digit: Int) {
        let flash = flashes[digit - 1]
        flash.removeAllActions()
        flash.alpha = 0.9
        flash.run(.fadeOut(withDuration: 0.25))
    }
}
