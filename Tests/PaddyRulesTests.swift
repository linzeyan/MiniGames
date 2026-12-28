import Testing
@testable import SmallGame

/// Paddy Patrol's rules: money only moves when an action goes through, each
/// tower and critter does what its card says, and the waves only get harder.
struct PaddyRulesTests {
    private typealias Rules = PaddyRules
    private let plain = PaddyRules.maps[0]

    private func slot(_ col: Int, _ row: Int, on map: PaddyRules.Map) -> Int {
        map.slots.firstIndex(of: PaddyRules.Cell(col, row)) ?? -1
    }

    private func run(_ game: inout PaddyRules.Game, seconds: Double) {
        for _ in 0..<Rules.ticks(seconds) {
            game.step()
        }
    }

    @Test func buildingUpgradingAndSellingMoveTheRightCoins() {
        var game = Rules.Game(map: plain)
        #expect(game.coins == 150)
        let built = game.build(.slingshot, at: 0)
        #expect(built && game.coins == 100)
        let doubled = game.build(.goose, at: 0)
        #expect(!doubled, "the plot is taken")
        let upgraded = game.upgrade(at: 0)
        #expect(upgraded && game.coins == 40)
        #expect(game.towers[0]?.spent == 110)
        let third = game.upgrade(at: 0)
        #expect(!third, "100 for the third level, 40 in hand")
        #expect(game.coins == 40, "a refused upgrade costs nothing")
        let broke = game.build(.firecracker, at: 1)
        #expect(!broke && game.coins == 40 && game.towers[1] == nil)
        let refund = game.sell(at: 0)
        #expect(refund == 77, "70% of 50 + 60")
        #expect(game.coins == 117 && game.towers[0] == nil)
        game.receive(1000)
        let maxed = game.build(.scarecrow, at: 0) && game.upgrade(at: 0) && game.upgrade(at: 0)
        #expect(maxed && game.upgradeCost(at: 0) == nil)
        let beyond = game.upgrade(at: 0)
        #expect(!beyond, "three levels at most")
    }

    @Test func aSnailShrugsOffPebblesAndCracksUnderABlast() {
        #expect(Rules.resistance(.slingshot, against: .snail) == 0.5)
        #expect(Rules.resistance(.firecracker, against: .snail) == 1.5)
        #expect(Rules.resistance(.slingshot, against: .rat) == 1)
        var game = Rules.Game(map: plain)
        game.build(.slingshot, at: slot(2, 9, on: plain))
        let snail = game.send(.snail, at: 1)
        game.step()
        #expect(game.foes.first { $0.id == snail }?.hp == Rules.Critter.snail.hp - 2)
    }

    /// Two scarecrows on one critter add up, but never past the cap.
    @Test func slowsStackUpToACap() {
        #expect(Rules.slow([0.3]) == 0.3)
        #expect(Rules.slow([0.3, 0.4]) == Rules.maxSlow)
        var game = Rules.Game(map: plain)
        game.receive(500)
        game.build(.scarecrow, at: slot(3, 7, on: plain))
        game.build(.scarecrow, at: slot(2, 9, on: plain))
        let rat = game.send(.rat, at: 5)
        game.step()
        let foe = game.foes.first { $0.id == rat }
        #expect(foe?.slow == Rules.maxSlow)
        #expect(abs((foe?.distance ?? 0) - (5 + Rules.Critter.rat.speed * 0.4 * Rules.tick)) < 1e-9)
    }

    /// The slingshot picks the critter closest to the barn, not the nearest.
    @Test func towersShootTheFrontmostCritter() {
        var game = Rules.Game(map: plain)
        game.build(.slingshot, at: slot(3, 7, on: plain))
        let behind = game.send(.rat, at: 4.5)
        let ahead = game.send(.rat, at: 8.5)
        game.step()
        #expect(game.foes.first { $0.id == ahead }?.hp ?? 0 < Rules.Critter.rat.hp)
        #expect(game.foes.first { $0.id == behind }?.hp == Rules.Critter.rat.hp)
    }

    /// A goose stops rats where it stands; sparrows fly over and monkeys
    /// hop it.
    @Test func geeseHoldGroundCrittersOnly() {
        var game = Rules.Game(map: plain)
        let plot = slot(3, 7, on: plain)
        game.build(.goose, at: plot)
        let rally = game.towers[plot]?.rally.first?.distance ?? 0
        let rat = game.send(.rat, at: rally - 0.5)
        let sparrow = game.send(.sparrow, at: rally - 0.5)
        let monkey = game.send(.monkey, at: rally - 0.5)
        run(&game, seconds: 2)
        #expect(game.foes.first { $0.id == rat }?.distance == rally)
        #expect(game.foes.first { $0.id == rat }?.heldBy == Rules.Hold(slot: plot, goose: 0))
        #expect(game.foes.first { $0.id == sparrow }?.distance ?? 99 > rally + 1)
        #expect(game.foes.first { $0.id == monkey }?.distance ?? 99 > rally + 1)
    }

    /// A goose holds two at a time; the third walks on.
    @Test func aGooseHoldsTwo() {
        var game = Rules.Game(map: plain)
        let plot = slot(3, 7, on: plain)
        game.build(.goose, at: plot)
        let rally = game.towers[plot]?.rally.first?.distance ?? 0
        let rats = (0..<3).map { game.send(.rat, at: rally - 0.3 - Double($0) * 0.05) }
        run(&game, seconds: 1)
        let held = game.foes.filter { rats.contains($0.id) && $0.heldBy != nil }
        #expect(held.count == Rules.gooseHold)
    }

    /// A boar bowls the goose over and keeps going; the goose is back
    /// after its rest, at full health.
    @Test func aBoarKnocksTheGooseAside() {
        var game = Rules.Game(map: plain)
        let plot = slot(3, 7, on: plain)
        game.build(.goose, at: plot)
        let rally = game.towers[plot]?.rally.first?.distance ?? 0
        let boar = game.send(.boar, at: rally - 0.05)
        game.step()
        #expect(game.events.contains(.knocked(slot: plot)))
        #expect(game.towers[plot]?.geese.first?.isUp == false)
        run(&game, seconds: 1)
        #expect(game.foes.first { $0.id == boar }?.distance ?? 0 > rally)
        run(&game, seconds: Rules.gooseRespawn)
        #expect(game.towers[plot]?.geese.first?.isUp == true)
        #expect(game.towers[plot]?.geese.first?.hp == Rules.stats(.goose, level: 1).gooseHP)
    }

    @Test func theThirdGooseLevelSendsTwoGeese() {
        var game = Rules.Game(map: plain)
        game.receive(1000)
        game.build(.goose, at: 0)
        #expect(game.towers[0]?.geese.count == 1)
        game.upgrade(at: 0)
        game.upgrade(at: 0)
        #expect(game.towers[0]?.geese.count == 2)
    }

    /// Critters that get through cost barn hit points; a monkey takes coins
    /// too; the barn at zero ends the run.
    @Test func leaksHurtTheBarnUntilItFalls() {
        var game = Rules.Game(map: plain)
        let end = plain.length(of: 0)
        game.send(.monkey, at: end - 0.05)
        game.step()
        #expect(game.barn == Rules.barnHP - 1)
        #expect(game.coins == Rules.startingCoins - Rules.monkeyTheft)
        for _ in 0..<4 {
            game.send(.boar, at: end - 0.01)
        }
        game.step()
        #expect(game.barn == 0 && game.isOver)
        #expect(game.events.contains(.barnFell))
        let late = game.build(.slingshot, at: 0)
        #expect(!late, "nothing more once the barn has fallen")
    }

    /// Calling a wave early pays for the seconds left, and the checkpoint is
    /// the run as that wave began.
    @Test func callingAWaveEarlyPaysAndCheckpoints() {
        var game = Rules.Game(map: plain)
        run(&game, seconds: 5)
        game.build(.slingshot, at: 0)
        let bonus = game.callWave()
        #expect(bonus == 15 * Rules.earlyBonusPerSecond)
        #expect(game.wave == 1)
        #expect(game.events.contains(.waveStarted(1)))
        #expect(game.checkpoint == .init(map: "plain", wave: 1, coins: 100 + bonus, barn: 20,
                                         towers: ["2-9": .init(kind: "slingshot", level: 1, spent: 50)]))
        let again = game.callWave()
        #expect(again == 0, "no clock while the wave files in")
    }

    /// The disabled call button fills as the wave files in: it starts empty,
    /// only grows, and is full when the clock for the next wave starts.
    @Test func waveProgressFillsWhileTheWaveFilesIn() {
        var game = Rules.Game(map: plain)
        game.callWave()
        #expect(game.waveProgress < 0.5)
        var last = game.waveProgress
        while game.secondsToNextWave == nil, !game.isOver {
            game.step()
            #expect(game.waveProgress >= last)
            last = game.waveProgress
        }
        #expect(game.waveProgress == 1)
    }

    @Test func mapsKeepPlotsBesideThePathAndOffIt() {
        for map in Rules.maps {
            let path = map.pathCells
            #expect(Set(map.slots).count == map.slots.count, "\(map.id)")
            for plot in map.slots {
                #expect(!path.contains(plot), "\(map.id) \(plot.id) is on the path")
                #expect((0..<Rules.columns).contains(plot.col) && (0..<Rules.rows).contains(plot.row))
                #expect(plot != map.barn)
                let beside = path.contains { abs($0.col - plot.col) <= 1 && abs($0.row - plot.row) <= 1 }
                #expect(beside, "\(map.id) \(plot.id) is not beside the path")
            }
            for cells in map.paths {
                #expect(cells.first?.row == Rules.rows, "\(map.id) starts above the top row")
                #expect(cells.last == map.barn)
                for (from, to) in zip(cells, cells.dropFirst()) {
                    #expect((from.col == to.col) != (from.row == to.row), "\(map.id) turns at right angles")
                }
            }
        }
        #expect(Rules.maps.map(\.id) == ["plain", "terrace", "river"])
        #expect(Rules.maps[2].paths.count == 2)
        #expect(Rules.maps[1].length(of: 0) > Rules.maps[0].length(of: 0))
    }

    /// Where the river's two paths meet, a goose stands on both.
    @Test func aGooseWhereThePathsMergeGuardsBoth() {
        let river = Rules.maps[2]
        let rally = river.rally(near: Rules.Cell(4, 5).center)
        #expect(Set(rally.map(\.path)) == [0, 1])
    }

    @Test func crittersArriveOnSchedule() {
        func kinds(_ range: ClosedRange<Int>) -> Set<Rules.Critter> {
            Set(range.flatMap { Rules.plan(wave: $0).map(\.critter) })
        }
        #expect(kinds(1...4) == [.rat])
        #expect(!kinds(1...19).contains(.snail) && !kinds(1...39).contains(.monkey))
        #expect(kinds(5...9).contains(.sparrow))
        #expect(kinds(20...39).contains(.snail))
        #expect(kinds(40...60).contains(.monkey))
        for wave in 1...60 {
            let boars = Rules.plan(wave: wave).filter { $0.critter == .boar }.count
            #expect(boars == (wave % 10 == 0 ? 1 : 0), "wave \(wave)")
        }
        #expect(Rules.plan(wave: 77) == Rules.plan(wave: 77))
    }

    /// The first 40 waves stay a beginner's game.
    @Test func theFirstFortyWavesStayGentle() {
        for wave in 1...40 {
            #expect(Rules.hpScale(wave: wave) <= 2.31)
            #expect(Rules.critterCount(wave: wave) <= 9)
            #expect(Rules.spawnGap(wave: wave) >= 1.3)
        }
    }

    /// Nothing ever gets easier from one wave to the next, and the critters
    /// keep toughening past the curve's end.
    @Test func wavesOnlyGetHarder() {
        for wave in 1..<800 {
            #expect(Rules.hpScale(wave: wave + 1) >= Rules.hpScale(wave: wave))
            #expect(Rules.critterCount(wave: wave + 1) >= Rules.critterCount(wave: wave))
            #expect(Rules.spawnGap(wave: wave + 1) <= Rules.spawnGap(wave: wave))
        }
        #expect(Rules.hpScale(wave: 500) > Rules.hpScale(wave: 400))
    }
}
