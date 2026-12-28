import CoreGraphics
import Testing
@testable import SmallGame

struct LabLayoutTests {
    private let phone = CGSize(width: 402, height: 874)
    private let small = CGSize(width: 375, height: 667)

    /// The art review found four tubes covering half the width on the first
    /// level: every rack, short or long, now spans most of the safe width,
    /// so the board carries the screen.
    @Test func everyRackFillsMostOfTheSafeWidth() {
        for size in [phone, small] {
            let safe = size.width - 2 * LabLayout.sideMargin
            for count in 4...14 {
                let layout = LabLayout(count: count, in: size)
                let tube = LabTubeNode.width * layout.scale
                let xs = layout.slots.map(\.x)
                let span = (xs.max() ?? 0) - (xs.min() ?? 0) + tube
                #expect(span >= safe * 0.85, "\(count) tubes span \(span) of \(safe) on \(size)")
                #expect(span <= size.width, "\(count) tubes overflow \(size)")
            }
        }
    }

    /// Tubes stay at least as big as they were before the change and never
    /// grow past the cap, and a tube never takes more than its column.
    @Test func tubesGrowWithTheirColumnUpToTheCap() {
        #expect(LabLayout(count: 4, in: phone).scale == LabLayout.maxScale)
        for count in 4...14 {
            let layout = LabLayout(count: count, in: phone)
            #expect(layout.scale >= 0.95 && layout.scale <= LabLayout.maxScale)
            #expect(LabTubeNode.width * layout.scale < layout.column)
        }
    }

    /// Two rows fit between the undo/restart buttons and the HUD, rack feet
    /// to corks, and the rows don't overlap each other's hit areas.
    @Test func twoRowsFitBetweenTheButtonsAndTheHUD() {
        for size in [phone, small] {
            for count in 8...14 {
                let layout = LabLayout(count: count, in: size)
                let scale = layout.scale
                let ys = Set(layout.slots.map(\.y))
                #expect(ys.count == 2)
                let bottom = (ys.min() ?? 0) - 30 * scale
                let top = (ys.max() ?? 0) + LabTubeNode.height * scale + 12 * scale
                #expect(bottom >= 125, "\(count) tubes reach the buttons on \(size)")
                #expect(top <= size.height - 115, "\(count) tubes reach the HUD on \(size)")
                let lowerReach = (ys.min() ?? 0) + (LabTubeNode.height + 50) * scale
                let upperReach = (ys.max() ?? 0) - 12 * scale
                #expect(lowerReach < upperReach, "rows' hit areas overlap with \(count) tubes")
            }
        }
    }
}
