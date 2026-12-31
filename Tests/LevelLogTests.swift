import Foundation
import SpriteKit
import Testing
@testable import SmallGame

/// Levels can be played in any order now. The best stays "how many levels are
/// cleared", so jumping ahead must not inflate it, and nothing a player
/// cleared before the log existed may be lost.
@MainActor
struct LevelLogTests {
    private static let day = Date(timeIntervalSince1970: 1_800_000_000)
    private let lab = LevelLine(game: .lab)

    private func defaults(_ suite: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test func jumpingAheadCountsOneLevelNotAllBefore() {
        let store = LevelStore(defaults: defaults(#function), cloud: nil)
        store.clear(1, on: lab)
        store.open(200, on: lab)
        let log = store.clear(200, on: lab)
        #expect(log.cleared.count == 2)
        #expect(log.current == 201)
        #expect(store.clear(200, on: lab).cleared.count == 2, "a replay counted twice")
    }

    /// Going back to fill a hole moves on past what's already cleared.
    @Test func clearingAHoleMovesOnToTheNextUnclearedLevel() {
        var log = LevelLog(clearedInOrder: 3)
        for level in [5, 6, 9] { log.clear(level, at: Self.day) }
        log.open(4, at: Self.day)
        log.clear(4, at: Self.day)
        #expect(log.current == 7)
    }

    /// A 1.5.3 player with 57 in the lab opens the update with 1 to 57
    /// stamped and level 58 up.
    @Test func anOldRecordBecomesItsLevelsInOrder() {
        let defaults = defaults(#function)
        ScoreStore(defaults: defaults, cloud: nil).submit(57, for: .lab)
        let log = LevelStore(defaults: defaults, cloud: nil).log(for: lab)
        #expect(log.cleared == IndexSet(1...57) && log.current == 58)
    }

    /// Marble Pyramid and Pipe Fixer kept their levels in a save of their own;
    /// Marble Pyramid's best is the sum of seven lines and says nothing about one.
    @Test func oldSavesWithLinesOfTheirOwnAreReadPerLine() {
        let defaults = defaults(#function)
        let saves = SaveStore(defaults: defaults, cloud: nil), scores = ScoreStore(defaults: defaults, cloud: nil)
        var marbles = MarblesSave.initial
        marbles.clear(12, of: .flat, lattice: .triangular)
        marbles.clear(4, of: .triangleStack, lattice: .square)
        saves.save(marbles, for: .marbles)
        scores.submit(marbles.record, for: .marbles)
        var pipes = PipesSave.initial
        pipes.clear(9)
        saves.save(pipes, for: .pipes)
        let store = LevelStore(defaults: defaults, cloud: nil)
        #expect(store.log(for: MarblesSave.levelLine(.flat, lattice: .triangular)).cleared == IndexSet(1...12))
        #expect(store.log(for: MarblesSave.levelLine(.triangleStack, lattice: .square)).current == 5)
        #expect(store.log(for: MarblesSave.levelLine(.pyramid, lattice: .square)).cleared.isEmpty)
        #expect(store.log(for: LevelLine(game: .pipes)).cleared == IndexSet(1...9))
    }

    @Test func twoDevicesKeepBothSetsOfLevels() {
        let cloud = FakeCloud()
        let phone = LevelStore(defaults: defaults(#function + "a"), cloud: cloud, now: { Self.day })
        let pad = LevelStore(defaults: defaults(#function + "b"), cloud: nil, now: { Self.day + 60 })
        phone.clear(3, on: lab)
        pad.clear(90, on: lab)
        cloud.blobs[lab.key] = try? JSONEncoder().encode(pad.log(for: lab))
        let merged = phone.log(for: lab)
        #expect(merged.cleared == IndexSet([3, 90]))
        #expect(merged.current == 91, "the level up is the newer device's")
    }

    /// The other device cleared 3 scattered levels, which its synced best
    /// reports as 3: this device must not take that for levels 1 to 3.
    @Test func anotherDevicesCountIsNotReadAsLevelsInOrder() {
        let cloud = FakeCloud()
        let pad = LevelStore(defaults: defaults(#function + "b"), cloud: cloud)
        for level in [40, 80, 120] { pad.clear(level, on: lab) }
        cloud.values["highscore.lab"] = 3
        let phone = LevelStore(defaults: defaults(#function + "a"), cloud: cloud)
        #expect(phone.log(for: lab).cleared == IndexSet([40, 80, 120]))
    }

    @Test func settingsResetForgetsTheLevels() {
        let defaults = defaults(#function), cloud = FakeCloud()
        let store = LevelStore(defaults: defaults, cloud: cloud)
        for line in LevelLine.all { store.clear(8, on: line) }
        store.removeAll()
        #expect(LevelLine.all.allSatisfy { store.log(for: $0) == LevelLog() })
        #expect(cloud.blobs.isEmpty)
    }

    @Test func everyLineHasAKeyOfItsOwn() {
        #expect(LevelLine.all.count == 9 + MarblesSave.lines.count)
        #expect(Set(LevelLine.all.map(\.key)).count == LevelLine.all.count)
    }

    @Test func theCardHasRoomForTheLevelUpAndEveryClearedOne() {
        #expect(LevelCard.page(of: 1) == 0 && LevelCard.page(of: 40) == 0 && LevelCard.page(of: 41) == 1)
        #expect(LevelCard.pages(for: LevelLog(), on: 1) == 10)
        #expect(LevelCard.pages(for: LevelLog(clearedInOrder: 640), on: 641) == 17)
        #expect(LevelCard.pages(for: LevelLog(), on: 401) == 11)
    }

    /// The pause card's list opens a level in every game that has them; the
    /// scene must be on it, and clearing it must count for it.
    @Test(arguments: GameID.allCases)
    func everyLevelGameOpensTheChosenLevel(_ game: GameID) throws {
        // The simulator may have last played the rush, which has no levels.
        UserDefaults.standard.register(defaults: ["pipes.mode": PipesRules.Mode.puzzle.rawValue])
        let size = CGSize(width: 402, height: 874)
        let scene = MenuView.sceneFactory(for: game)(size)
        let view = SKView(frame: CGRect(origin: .zero, size: size))
        view.presentScene(scene)
        guard game.hasLevels else {
            #expect(scene.levelPlace == nil)
            return
        }
        for level in [150, 7] {
            scene.open(level: level)
            let place = try #require(scene.levelPlace)
            #expect(place.level == level)
            #expect(!place.losesBoard)
        }
        var told: (level: Int, line: LevelLine)?
        scene.onCleared = { level, line in
            told = (level, line)
            var log = LevelLog(clearedInOrder: 2)
            log.clear(level, at: Self.day)
            log.open(31, at: Self.day)
            return log
        }
        #expect(scene.markCleared() == 3)
        #expect(told?.level == 7 && told?.line == scene.levelPlace?.line)
        #expect(scene.upNext == 31)
    }
}
