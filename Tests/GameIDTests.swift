import AVFoundation
import Foundation
import Testing
@testable import SmallGame

struct GameIDTests {
    /// Raw values are persisted as UserDefaults keys; changing them would
    /// silently drop players' saved high scores.
    @Test func rawValuesAreStable() {
        #expect(GameID.tower.rawValue == "tower")
        #expect(GameID.shaft.rawValue == "shaft")
        #expect(GameID.fishing.rawValue == "fishing")
        #expect(GameID.snowball.rawValue == "snowball")
        #expect(GameID.defense.rawValue == "defense")
        #expect(GameID.swarm.rawValue == "swarm")
        #expect(GameID.raid.rawValue == "raid")
        #expect(GameID.lab.rawValue == "lab")
        #expect(GameID.train.rawValue == "train")
        #expect(GameID.sweets.rawValue == "sweets")
        #expect(GameID.fruit.rawValue == "fruit")
        #expect(GameID.dash.rawValue == "dash")
        #expect(GameID.boxes.rawValue == "boxes")
        #expect(GameID.words.rawValue == "words")
        #expect(GameID.idioms.rawValue == "idioms")
        #expect(GameID.sudoku.rawValue == "sudoku")
        #expect(GameID.envelopes.rawValue == "envelopes")
        #expect(GameID.gomoku.rawValue == "gomoku")
        #expect(GameID.camp.rawValue == "camp")
        #expect(GameID.flood.rawValue == "flood")
        #expect(GameID.beetles.rawValue == "beetles")
        #expect(GameID.puppets.rawValue == "puppets")
        #expect(GameID.island.rawValue == "island")
        #expect(GameID.pet.rawValue == "pet")
        #expect(GameID.quest.rawValue == "quest")
        #expect(GameID.prism.rawValue == "prism")
        #expect(GameID.paddy.rawValue == "paddy")
        #expect(GameID.alley.rawValue == "alley")
        #expect(GameID.gallery.rawValue == "gallery")
        #expect(GameID.marbles.rawValue == "marbles")
        #expect(GameID.rails.rawValue == "rails")
        #expect(GameID.magnets.rawValue == "magnets")
        #expect(GameID.rooftop.rawValue == "rooftop")
        #expect(GameID.machine.rawValue == "machine")
        #expect(GameID.pipes.rawValue == "pipes")
        #expect(GameID.allCases.count == 35)
    }

    /// The menu draws its sections in this order; reordering the enum would
    /// shuffle the menu.
    @Test func categoryOrderIsFixed() {
        #expect(GameCategory.allCases == [.action, .puzzle, .versus, .adventure])
    }

    /// Pins each game's menu section, so a game can't quietly move to
    /// another section.
    @Test func categoriesMatchTheMenuPlan() {
        let expected: [GameCategory: [GameID]] = [
            .action: [.tower, .shaft, .fishing, .snowball, .defense, .swarm, .raid, .train, .dash, .paddy, .alley,
                      .rooftop],
            .puzzle: [.lab, .sweets, .fruit, .words, .idioms, .sudoku, .envelopes, .flood, .prism, .gallery, .marbles,
                      .rails, .magnets, .machine, .pipes],
            .versus: [.boxes, .gomoku, .island],
            .adventure: [.camp, .beetles, .puppets, .pet, .quest]
        ]
        for game in GameID.allCases {
            #expect(expected[game.category]?.contains(game) == true, "\(game) is in \(game.category)")
        }
    }

    /// Every game shows up exactly once, in section order, and the menu has
    /// no heading for a section without games.
    @Test func menuSectionsListEveryGameOnce() {
        let sections = MenuView.sections
        #expect(sections.flatMap(\.games).sorted { $0.rawValue < $1.rawValue }
                == GameID.allCases.sorted { $0.rawValue < $1.rawValue })
        #expect(sections.allSatisfy { !$0.games.isEmpty })
        #expect(sections.map(\.category) == [.action, .puzzle, .versus, .adventure])
    }

    /// A track the player can't find or open plays silence with no error a player
    /// would see, so every game, the menu and the camp night must ship one.
    @Test func everyMusicTrackIsBundled() {
        let tracks = GameID.allCases.map(\.musicTrack) + ["bgm_menu", "bgm_camp_night"]
        for track in tracks {
            let url = Bundle.main.url(forResource: track, withExtension: AudioMixer.musicExtension)
            #expect(url != nil, "\(track)")
            let player = url.flatMap { try? AVAudioPlayer(contentsOf: $0) }
            #expect((player?.duration ?? 0) > 1, "\(track)")
        }
    }
}
