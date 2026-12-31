import CoreGraphics

/// Where the tubes stand: one row of up to seven, otherwise two, the odd
/// tube on top. The widest row's tubes share the safe width (at least four
/// columns, so a short rack doesn't spread past a comfortable reach) and
/// grow with their column up to `maxScale`, as far as two rows still fit
/// between the HUD and the buttons.
struct LabLayout {
    static let rowGap: CGFloat = 64
    static let perRow = 7
    static let sideMargin: CGFloat = 16
    /// The widest a tube grows (64 × 224 pt), with a short rack of four.
    static let maxScale: CGFloat = 1.6
    /// A tube's share of its column.
    static let tubeShare: CGFloat = 0.74
    /// The rack's plank under the tube bottoms, at scale 1.
    static let rackBase: CGFloat = 24
    /// The height a row takes, rack feet to cork, at scale 1.
    static let rowSpan: CGFloat = 180
    /// Room kept clear under the rows for the undo and restart buttons, and
    /// over them for the HUD.
    static let buttonClearance: CGFloat = 125
    static let hudClearance: CGFloat = 115
    /// A row's reach at scale 1: down from a slot to the rack's feet, and up
    /// from a slot to the cork's top.
    static let reachBelow: CGFloat = 30
    static let reachAbove: CGFloat = LabTubeNode.height + 12

    let scale: CGFloat
    let column: CGFloat
    /// Each tube's home: the bottom of its round end.
    let slots: [CGPoint]

    init(count: Int, in size: CGSize) {
        let topCount = count <= Self.perRow ? count : (count + 1) / 2
        let rows: CGFloat = count <= Self.perRow ? 1 : 2
        column = (size.width - 2 * Self.sideMargin) / CGFloat(max(4, topCount))
        let half = size.height / 2 - Self.rowGap / 2
        let byHeight = rows == 1 ? Self.maxScale
            : min((half - Self.buttonClearance) / (LabTubeNode.height + Self.reachBelow),
                  (half - Self.hudClearance) / (Self.rackBase + Self.reachAbove))
        let scale = min(Self.maxScale, byHeight, column * Self.tubeShare / LabTubeNode.width)
        self.scale = scale
        let middle = size.height / 2
        let tall = LabTubeNode.height * scale
        let base = Self.rackBase * scale
        slots = (0..<count).map { [column] index in
            let isTop = index < topCount
            let inRow = isTop ? topCount : count - topCount
            let place = CGFloat(isTop ? index : index - topCount) - CGFloat(inRow - 1) / 2
            let y = rows == 1 ? middle - Self.rowSpan / 2 * scale
                : isTop ? middle + Self.rowGap / 2 + base : middle - Self.rowGap / 2 - tall
            return CGPoint(x: size.width / 2 + place * column, y: y)
        }
    }
}
