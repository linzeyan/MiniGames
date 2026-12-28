import Testing
import UIKit
@testable import SmallGame

/// The road is painted with random grain, pebbles and tufts; a player must
/// see the same road on every launch of a map, and the baked image must stay
/// the size of the road's box so it costs no more memory than the flat one.
@MainActor
struct PaddyRoadTests {
    private let lines = [[CGPoint(x: 40, y: 40), CGPoint(x: 40, y: 200), CGPoint(x: 160, y: 200)]]
    private let size = CGSize(width: 200, height: 240)

    @Test func aMapPaintsTheSameRoadEveryTime() {
        let first = PaddyRoad.image(lines: lines, size: size, cell: 40, seed: "plain").pngData()
        let again = PaddyRoad.image(lines: lines, size: size, cell: 40, seed: "plain").pngData()
        #expect(first != nil)
        #expect(first == again)
    }

    @Test func eachMapGetsItsOwnGrain() {
        let plain = PaddyRoad.image(lines: lines, size: size, cell: 40, seed: "plain").pngData()
        let river = PaddyRoad.image(lines: lines, size: size, cell: 40, seed: "river").pngData()
        #expect(plain != river)
    }

    @Test func theBakedRoadIsOneImageTheSizeOfItsBox() {
        let image = PaddyRoad.image(lines: lines, size: size, cell: 40, seed: "plain")
        #expect(image.size == size)
        #expect(image.scale == UIGraphicsImageRendererFormat.preferred().scale)
    }
}
