import SpriteKit
import UIKit

/// The alley in perspective: the road with its lane markings, the arcades
/// down both sides with pillars, shop signs and utility poles rushing past,
/// the obstacle rows and recyclables, and the garbage truck up ahead. Every
/// frame it projects each thing from where it is in the world and sorts it
/// by depth; the scene owns the runner and decides trips and pickups.
final class DashTrack: SKNode {
    enum T {
        /// Meters from the alley's middle to the red curb line.
        static let curb = 2.55
        /// The arcade's street-side pillars, and the shop fronts above them.
        static let pillarLine = 2.85
        /// The arcade ceiling: pillar height, the shop fronts' lower edge.
        static let arcadeHeight = 3.0
        static let bay = 5.0
        static let pillarWidth = 0.45
        static let dashLength = 2.0
        static let dashWidth = 0.1
        static let poleEvery = 30.0
        static let poleSide = 2.35
        static let poleHeight = 8.6
        static let signChance = 0.45
        /// The roofline of both rows of shophouses: three storeys, well above
        /// the horizon, so the painted sky shows only between them.
        static let roof = 9.6
        static let storey = 2.9
        /// Meters between water tanks along each roofline.
        static let tankEvery = 15.0
        /// Meters ahead past which things sit under the dusk haze.
        static let hazeFrom = 30.0
        /// Meters behind the runner a thing stays drawn, until it's off screen.
        static let behind = 6.0
        /// Meters inside the horizon over which a newcomer fades in.
        static let fadeIn = 6.0
        /// Meters either side of the runner over which scenery fades out as it
        /// goes by: a pole that close towers up through the HUD.
        static let passBy = 1.5
        static let truckWidth = 2.4
        /// How quickly the drawn truck follows the gap, per second.
        static let truckFollow = 2.5
    }

    let projection: DashRules.Projection
    private(set) var obstacles: [DashObstacleNode] = []
    private(set) var items: [DashItemNode] = []
    /// Rows dealt and not yet passed, nearest first: the demo bot reads ahead from these.
    private(set) var rows: [DashRules.Row] = []

    private var generator: DashRules.RowGenerator
    /// Picks the signboards; the obstacles have their own generator.
    private var rng: SeededRandom
    private var scenery: [DashWorldNode] = []
    private var nextBay = 0
    private let truck = DashWorldNode(texture: DashStyle.truck)
    private var truckAhead = DashRules.truckAhead(gap: DashRules.Gap.start)
    private let markings = SKShapeNode()
    private let litWindows = SKShapeNode()
    private let darkWindows = SKShapeNode()
    private let shutters = SKShapeNode()
    private let shopLight = SKShapeNode()
    private var clock = 0.0

    /// `start` is the meters already run: past 0 only for a debug run started
    /// at a later level, which must not deal every row and pillar before it.
    init(size: CGSize, seed: UInt64, start: Double = 0) {
        projection = DashRules.Projection(size: size)
        generator = DashRules.RowGenerator(seed: seed, from: start)
        rng = SeededRandom(seed: seed ^ 0x5EED)
        nextBay = Int(start / T.bay)
        super.init()
        let street = SKSpriteNode(texture: Self.paintStreet(size: size, projection: projection), size: size)
        street.anchorPoint = .zero
        street.zPosition = -5
        addChild(street)
        let haze = SKSpriteNode(texture: Self.paintHaze(size: CGSize(width: 320, height: 120)))
        haze.position = projection.vanishingPoint
        haze.zPosition = 100 - CGFloat(T.hazeFrom)
        addChild(haze)
        markings.fillColor = UIColor(white: 1, alpha: 0.5)
        litWindows.fillColor = UIColor(red: 1, green: 0.82, blue: 0.48, alpha: 1)
        darkWindows.fillColor = UIColor(red: 0.3, green: 0.24, blue: 0.36, alpha: 1)
        shutters.fillColor = UIColor(red: 0.62, green: 0.64, blue: 0.7, alpha: 1)
        shopLight.fillColor = UIColor(red: 1, green: 0.76, blue: 0.42, alpha: 1)
        for shape in [markings, litWindows, darkWindows, shutters, shopLight] {
            shape.strokeColor = .clear
            shape.zPosition = -4
            addChild(shape)
        }
        for shape in [litWindows, darkWindows, shutters, shopLight] {
            shape.strokeColor = Chrome.ink
            shape.lineWidth = 1.5
            shape.lineJoin = .round
        }
        DashStyle.sized(truck, meters: T.truckWidth, wide: true, pointsPerMeter: projection.pointsPerMeter)
        truck.anchorPoint = CGPoint(x: 0.5, y: 0)
        let shadow = DashStyle.shadow(width: truck.size.width)
        shadow.zPosition = -0.01
        truck.addChild(shadow)
        addChild(truck)
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Brings the alley to the runner having covered `distance` meters.
    /// `gap` places the truck; past 1 it drives off over the horizon.
    func update(distance: Double, dt: Double, gap: Double) {
        clock += dt
        deal(through: distance + DashRules.viewDistance + 1)
        build(through: distance + DashRules.viewDistance)
        rows.removeAll { $0.mark < distance - 1 }
        for node in obstacles where !node.isKnocked {
            place(node, distance: distance)
        }
        for node in items where !node.isTaken {
            place(node, distance: distance)
            let turn = CGFloat(cos(clock * 5 + node.mark))
            node.xScale *= abs(turn) < 0.25 ? (turn < 0 ? -0.25 : 0.25) : turn
        }
        for node in scenery {
            place(node, distance: distance)
            // Gone over the last 0.8 m before it passes, not ghosting by.
            let passing = (node.mark - distance - T.passBy) / 0.8
            node.alpha = min(node.alpha, CGFloat(max(0, passing)))
        }
        let target = gap > 1 ? DashRules.viewDistance + 5 : DashRules.truckAhead(gap: gap)
        truckAhead += (target - truckAhead) * min(1, dt * T.truckFollow)
        truck.mark = distance + truckAhead
        truck.lift = 0.03 * sin(clock * 15) // the engine idling
        place(truck, distance: distance)
        cull(distance: distance)
        drawMarkings(distance: distance)
        drawWindows(distance: distance)
        drawShops(distance: distance)
    }

    /// Where the truck is on screen, for the bag to fly to.
    var truckHopper: CGPoint {
        CGPoint(x: truck.position.x, y: truck.position.y + truck.size.height * truck.yScale * 0.5)
    }

    var truckScale: CGFloat {
        truck.yScale
    }

    /// The runner tripped on it: it tumbles off to one side.
    func knock(_ node: DashObstacleNode) {
        node.isKnocked = true
        let away: CGFloat = node.lane < 0 ? -1 : node.lane > 0 ? 1 : (Bool.random() ? 1 : -1)
        node.run(.sequence([.group([.rotate(byAngle: -away * 0.9, duration: 0.35),
                                    .moveBy(x: away * 40, y: -10, duration: 0.35),
                                    .fadeOut(withDuration: 0.35)]),
                            .removeFromParent()]))
    }

    /// Picked up: it flies off to `point` in the scene, toward the score.
    func take(_ node: DashItemNode, to point: CGPoint) {
        node.isTaken = true
        node.zPosition = 150
        let target = convert(point, from: scene ?? self)
        node.run(.sequence([.group([.move(to: target, duration: 0.35), .scale(to: 0.4, duration: 0.35)]),
                            .removeFromParent()]))
    }

    // MARK: - Dealing the alley

    private func deal(through horizon: Double) {
        while generator.nextMark <= horizon {
            let row = generator.next()
            rows.append(row)
            for lane in DashRules.lanes {
                guard let kind = row.obstacle(in: lane) else { continue }
                let node = DashStyle.makeObstacle(kind, pointsPerMeter: projection.pointsPerMeter)
                node.lane = lane
                node.side = Double(lane) * DashRules.laneMeters
                node.mark = row.mark
                node.isHidden = true
                addChild(node)
                obstacles.append(node)
            }
            for item in row.items {
                let node = DashStyle.makeItem(item, pointsPerMeter: projection.pointsPerMeter)
                node.side = Double(item.lane) * DashRules.laneMeters
                node.mark = item.mark
                node.lift = item.height
                node.isHidden = true
                addChild(node)
                items.append(node)
            }
        }
    }

    /// A pillar each side at every bay, sometimes a shop sign beside it, and
    /// a utility pole now and then, alternating sides.
    private func build(through horizon: Double) {
        while Double(nextBay) * T.bay <= horizon {
            let mark = Double(nextBay) * T.bay
            for sign in [-1.0, 1.0] {
                let pillar = DashWorldNode(texture: DashStyle.pillar)
                pillar.size = CGSize(width: CGFloat(T.pillarWidth) * projection.pointsPerMeter,
                                     height: CGFloat(T.arcadeHeight) * projection.pointsPerMeter)
                // The shaded strip is the pillar's side, seen on the edge facing the road.
                pillar.isMirrored = sign > 0
                add(pillar, side: sign * T.pillarLine, mark: mark)
                if rng.unit() < T.signChance {
                    let texture = DashStyle.signs[Int(rng.unit() * Double(DashStyle.signs.count))]
                    let board = DashWorldNode(texture: texture)
                    DashStyle.sized(board, meters: 1.9, pointsPerMeter: projection.pointsPerMeter)
                    board.lift = T.arcadeHeight + 0.4
                    add(board, side: sign * (T.pillarLine - 0.45), mark: mark + T.bay / 2)
                }
            }
            let tankEvery = Int(T.tankEvery / T.bay)
            if nextBay % tankEvery == 0 {
                let tank = DashWorldNode(texture: DashStyle.tank)
                DashStyle.sized(tank, meters: 2.0, pointsPerMeter: projection.pointsPerMeter)
                tank.lift = T.roof - 0.1
                let side = (nextBay / tankEvery) % 2 == 0 ? -1.0 : 1.0
                add(tank, side: side * (T.pillarLine + 1.2), mark: mark + 2)
            }
            let poleEvery = Int(T.poleEvery / T.bay)
            if nextBay % poleEvery == poleEvery / 2 {
                let pole = DashWorldNode(texture: DashStyle.pole)
                DashStyle.sized(pole, meters: T.poleHeight, pointsPerMeter: projection.pointsPerMeter)
                add(pole, side: (nextBay / poleEvery) % 2 == 0 ? -T.poleSide : T.poleSide, mark: mark + 1)
            }
            nextBay += 1
        }
    }

    private func add(_ node: DashWorldNode, side: Double, mark: Double) {
        node.anchorPoint = CGPoint(x: 0.5, y: 0)
        node.side = side
        node.mark = mark
        node.isHidden = true
        addChild(node)
        scenery.append(node)
    }

    // MARK: - Projection

    /// Projects a thing to the screen, scaled by distance, sorted by depth
    /// (nearer on top; the runner sits at 100), fading in near the horizon.
    private func place(_ node: DashWorldNode, distance: Double) {
        let ahead = node.mark - distance
        guard ahead < DashRules.viewDistance else {
            node.isHidden = true
            return
        }
        node.isHidden = false
        node.position = projection.point(x: node.side, height: node.lift, ahead: ahead)
        let scale = projection.scale(ahead: ahead)
        node.xScale = node.isMirrored ? -scale : scale
        node.yScale = scale
        node.zPosition = 100 - CGFloat(ahead)
        node.alpha = CGFloat(min(1, (DashRules.viewDistance - ahead) / T.fadeIn))
    }

    private func cull(distance: Double) {
        let gone = distance - T.behind
        for node in obstacles where node.mark < gone && !node.isKnocked {
            node.removeFromParent()
        }
        for node in items where node.mark < gone && !node.isTaken {
            node.removeFromParent()
        }
        for node in scenery where node.mark < gone {
            node.removeFromParent()
        }
        obstacles.removeAll { $0.parent == nil || $0.isKnocked }
        items.removeAll { $0.parent == nil || $0.isTaken }
        scenery.removeAll { $0.parent == nil }
    }

    /// Dashed lines between the lanes, scrolling toward the runner.
    private func drawMarkings(distance: Double) {
        let path = CGMutablePath()
        let first = (distance - T.behind) / T.bay
        for index in Int(first.rounded(.down))...Int((distance + DashRules.viewDistance) / T.bay) {
            let near = Double(index) * T.bay - distance
            let far = min(near + T.dashLength, DashRules.viewDistance)
            guard far > near else { continue }
            for line in [-0.5, 0.5] {
                let middle = line * DashRules.laneMeters
                quad(path, [projection.point(x: middle - T.dashWidth / 2, ahead: near),
                            projection.point(x: middle + T.dashWidth / 2, ahead: near),
                            projection.point(x: middle + T.dashWidth / 2, ahead: far),
                            projection.point(x: middle - T.dashWidth / 2, ahead: far)])
            }
        }
        markings.path = path
    }

    /// A window in each storey above each bay, some lit for the evening.
    private func drawWindows(distance: Double) {
        let lit = CGMutablePath()
        let dark = CGMutablePath()
        let first = (distance - T.behind) / T.bay
        for index in Int(first.rounded(.down))...Int((distance + DashRules.viewDistance) / T.bay) {
            let near = Double(index) * T.bay + 1.1 - distance
            let far = min(near + T.bay - 2.2, DashRules.viewDistance)
            guard far > near else { continue }
            for (number, sign) in [-1.0, 1.0].enumerated() {
                let side = sign * T.pillarLine
                for storey in 0..<2 {
                    let low = 3.8 + Double(storey) * T.storey
                    let corners = [projection.point(x: side, height: low, ahead: near),
                                   projection.point(x: side, height: low + 1.6, ahead: near),
                                   projection.point(x: side, height: low + 1.6, ahead: far),
                                   projection.point(x: side, height: low, ahead: far)]
                    // Same window lit or dark every time it comes past.
                    quad((index * 7 + number * 3 + storey * 2) % 5 < 2 ? dark : lit, corners)
                }
            }
        }
        litWindows.path = lit
        darkWindows.path = dark
    }

    /// The shop fronts behind the pillars: a rolled-down shutter, or an open
    /// shop with its light on.
    private func drawShops(distance: Double) {
        let shut = CGMutablePath()
        let open = CGMutablePath()
        let first = (distance - T.behind) / T.bay
        for index in Int(first.rounded(.down))...Int((distance + DashRules.viewDistance) / T.bay) {
            let near = Double(index) * T.bay + 0.5 - distance
            let far = min(near + T.bay - 1.0, DashRules.viewDistance)
            guard far > near else { continue }
            for (number, sign) in [-1.0, 1.0].enumerated() {
                let side = sign * (T.pillarLine + 0.05)
                let isShut = (index * 5 + number * 2) % 4 == 0
                let path = isShut ? shut : open
                quad(path, [projection.point(x: side, height: 0, ahead: near),
                            projection.point(x: side, height: 2.5, ahead: near),
                            projection.point(x: side, height: 2.5, ahead: far),
                            projection.point(x: side, height: 0, ahead: far)])
                if isShut {
                    for slat in stride(from: 0.45, to: 2.5, by: 0.45) {
                        path.move(to: projection.point(x: side, height: slat, ahead: near))
                        path.addLine(to: projection.point(x: side, height: slat, ahead: far))
                    }
                }
            }
        }
        shutters.path = shut
        shopLight.path = open
    }

    private func quad(_ path: CGMutablePath, _ corners: [CGPoint]) {
        path.addLines(between: corners)
        path.closeSubpath()
    }
}
