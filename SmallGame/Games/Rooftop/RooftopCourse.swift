import Foundation

extension RooftopRules {
    static let nominalBuilding = 24.0
    static let minGap = 1.6
    static let firstRoof = 34.0

    static let lowFrom = 3
    static let coopFrom = 4
    static let shedFrom = 6
    static let slopeFrom = 10
    static let highFrom = 14
    static let awningFrom = 20
    static let tallShedFrom = 30

    static let awningDepth = 1.4
    static let awningLift = 1.35
    static let grilleDepth = 0.7
    static let comfortableShed = 2.3

    static func landing(speed: Double) -> Double { 3 + 0.45 * speed }
    static func runway(speed: Double) -> Double { 2 + 0.55 * speed }
    static func wallRunway(speed: Double) -> Double { 1.5 + 0.6 * speed }
    static func spacing(speed: Double) -> Double { 1 + 0.5 * speed }

    struct Generator {
        private var rng: SeededRandom
        private(set) var level: Int
        private var x: Double
        private var height = 0.0
        private var gap = 0.0
        private var nextID = 0
        private var isFirst = true

        init(seed: UInt64, level: Int = 1) {
            rng = SeededRandom(seed: seed)
            self.level = max(1, level)
            x = Double(self.level - 1) * nominalBuilding
        }

        mutating func next() -> Building {
            let speed = targetSpeed(level: level)
            var building = Building(level: level, blocks: [])
            let start = x + gap
            if isFirst {
                isFirst = false
                building.blocks = [Block(x0: start, x1: start + firstRoof, top: height)]
            } else {
                compose(&building, from: start, speed: speed)
            }
            x = building.x1
            height = building.endHeight
            let rise = nextRise()
            gap = nextGap(speed: speed, rise: rise)
            height += rise
            level += 1
            return building
        }

        private func knob(_ easiest: Double, _ hardest: Double) -> Double {
            DifficultyCurve.value(at: level, from: easiest, to: hardest)
        }

        private mutating func uniform(_ low: Double, _ high: Double) -> Double {
            low + (high - low) * rng.unit()
        }

        private mutating func chance(_ odds: Double) -> Bool {
            rng.unit() < odds
        }

        private mutating func nextRise() -> Double {
            guard level > 2 else { return 0 }
            let up = height < -20 || (height <= 20 && chance(0.35))
            return up ? uniform(0.3, knob(0.6, 1.6)) : -uniform(0.5, knob(1.5, 5))
        }

        private mutating func nextGap(speed: Double, rise: Double) -> Double {
            let longest = gapShare * reach(speed: speed, rise: rise)
            let share = uniform(knob(0.3, 0.55), knob(0.55, 1))
            return min(longest, max(minGap, longest * share))
        }

        private mutating func compose(_ building: inout Building, from start: Double, speed: Double) {
            let withShed = level >= shedFrom && chance(knob(0.25, 0.45))
            let withSlope = level >= slopeFrom && chance(knob(0.2, 0.35))
            let roofLength = uniform(knob(18, 16), knob(30, 28))
            var cursor = start
            let lead = max(roofLength * (withShed || withSlope ? 0.55 : 1),
                           landing(speed: speed) + (withShed ? wallRunway(speed: speed) + 1 : runway(speed: speed)))
            flat(&building, from: &cursor, length: lead, clearStart: landing(speed: speed),
                 clearEnd: withShed ? wallRunway(speed: speed) + awningDepth : runway(speed: speed))
            if withShed {
                shed(&building, from: &cursor)
                let after = max(4, 2 + 0.5 * speed) + (withSlope ? 0 : roofLength * 0.3)
                flat(&building, from: &cursor, length: after, clearStart: landing(speed: speed) + 0.5 * speed,
                     clearEnd: runway(speed: speed))
            }
            if withSlope {
                let length = uniform(4, 8)
                let drop = length * uniform(0.25, 0.36)
                building.blocks.append(Block(x0: cursor, x1: cursor + length, top: height, drop: drop,
                                             surface: .slope))
                cursor += length
                height -= drop
                flat(&building, from: &cursor, length: runway(speed: speed) + uniform(1, 4), clearStart: 99,
                     clearEnd: 0)
            }
            if level >= coopFrom, chance(0.3), let roof = building.blocks.first {
                building.coops.append(uniform(roof.x0 + 2, roof.x1 - 3))
            }
        }

        private mutating func flat(_ building: inout Building, from cursor: inout Double, length: Double,
                                   clearStart: Double, clearEnd: Double) {
            let speed = targetSpeed(level: level)
            let block = Block(x0: cursor, x1: cursor + length, top: height)
            building.blocks.append(block)
            cursor += length
            guard level >= lowFrom else { return }
            var spot = block.x0 + clearStart
            let density = knob(0.12, 0.45)
            while true {
                let kind = obstacleKind()
                guard spot + kind.width <= block.x1 - clearEnd else { break }
                if chance(density) {
                    building.obstacles.append(Obstacle(id: nextID, kind: kind, x0: spot, base: height))
                    nextID += 1
                    spot += kind.width + spacing(speed: speed)
                } else {
                    spot += 2
                }
            }
        }

        private mutating func obstacleKind() -> ObstacleKind {
            if level >= highFrom, chance(knob(0.3, 0.45)) {
                return chance(0.5) ? .laundry : .quilt
            }
            return [ObstacleKind.tank, .aircon, .plants][Int(rng.next() % 3)]
        }

        private mutating func shed(_ building: inout Building, from cursor: inout Double) {
            let tallest = level >= tallShedFrom ? knob(2.6, 3.4) : 2.2
            let rise = uniform(1.2, tallest)
            let length = uniform(4, 9)
            let wall = cursor
            if rise > comfortableShed {
                let pick = rng.unit()
                if level >= awningFrom, pick < 0.4 {
                    building.ledges.append(Ledge(x0: wall - awningDepth, x1: wall, y: height + awningLift,
                                                 kind: .awning))
                } else if pick < 0.75 {
                    building.ledges.append(Ledge(x0: wall - grilleDepth, x1: wall, y: height + rise * 0.5,
                                                 kind: .grille))
                }
            }
            building.blocks.append(Block(x0: wall, x1: wall + length, top: height + rise, surface: .shed))
            cursor += length
        }
    }

    struct Course {
        private(set) var buildings: [Building] = []
        private var generator: Generator?

        init(seed: UInt64, level: Int = 1) {
            generator = Generator(seed: seed, level: level)
            extend(to: 0)
        }

        init(buildings: [Building]) {
            self.buildings = buildings
        }

        var start: Double { buildings.first?.x0 ?? 0 }
        var startHeight: Double { buildings.first?.startHeight ?? 0 }

        mutating func extend(to x: Double) {
            guard var generator else { return }
            while (buildings.last?.x1 ?? -.infinity) < x || buildings.isEmpty {
                buildings.append(generator.next())
            }
            self.generator = generator
        }

        mutating func prune(before x: Double) {
            buildings.removeAll { $0.x1 < x }
        }

        func buildings(from low: Double, to high: Double) -> [Building] {
            buildings.filter { $0.x1 >= low && $0.x0 <= high }
        }

        func blocks(from low: Double, to high: Double) -> [Block] {
            buildings(from: low, to: high).flatMap(\.blocks).filter { $0.x1 >= low && $0.x0 <= high }
        }

        func level(at x: Double) -> Int {
            (buildings.last { $0.x0 <= x } ?? buildings.first)?.level ?? 1
        }
    }
}
