import Foundation

/// Stable identifiers for the mini games.
/// Raw values are persisted as UserDefaults keys (and later Game Center
/// leaderboard IDs), so they must never change.
enum GameID: String, CaseIterable, Identifiable {
    case tower
    case shaft
    case fishing
    case snowball
    case defense
    case swarm
    case raid
    case lab
    case train
    case sweets
    case fruit
    case dash
    case boxes
    case words
    case idioms
    case sudoku
    case envelopes
    case gomoku
    case camp
    case flood
    case beetles
    case puppets
    case island
    case pet
    case quest
    case prism
    case paddy
    case alley
    case gallery
    case marbles
    case rails
    case magnets
    case rooftop
    case machine
    case pipes

    var id: String { rawValue }

    /// Localized display name, resolved from Localizable.xcstrings.
    var displayNameKey: LocalizedStringResource {
        switch self {
        case .tower: LocalizedStringResource("game.tower.name")
        case .shaft: LocalizedStringResource("game.shaft.name")
        case .fishing: LocalizedStringResource("game.fishing.name")
        case .snowball: LocalizedStringResource("game.snowball.name")
        case .defense: LocalizedStringResource("game.defense.name")
        case .swarm: LocalizedStringResource("game.swarm.name")
        case .raid: LocalizedStringResource("game.raid.name")
        case .lab: LocalizedStringResource("game.lab.name")
        case .train: LocalizedStringResource("game.train.name")
        case .sweets: LocalizedStringResource("game.sweets.name")
        case .fruit: LocalizedStringResource("game.fruit.name")
        case .dash: LocalizedStringResource("game.dash.name")
        case .boxes: LocalizedStringResource("game.boxes.name")
        case .words: LocalizedStringResource("game.words.name")
        case .idioms: LocalizedStringResource("game.idioms.name")
        case .sudoku: LocalizedStringResource("game.sudoku.name")
        case .envelopes: LocalizedStringResource("game.envelopes.name")
        case .gomoku: LocalizedStringResource("game.gomoku.name")
        case .camp: LocalizedStringResource("game.camp.name")
        case .flood: LocalizedStringResource("game.flood.name")
        case .beetles: LocalizedStringResource("game.beetles.name")
        case .puppets: LocalizedStringResource("game.puppets.name")
        case .island: LocalizedStringResource("game.island.name")
        case .pet: LocalizedStringResource("game.pet.name")
        case .quest: LocalizedStringResource("game.quest.name")
        case .prism: LocalizedStringResource("game.prism.name")
        case .paddy: LocalizedStringResource("game.paddy.name")
        case .alley: LocalizedStringResource("game.alley.name")
        case .gallery: LocalizedStringResource("game.gallery.name")
        case .marbles: LocalizedStringResource("game.marbles.name")
        case .rails: LocalizedStringResource("game.rails.name")
        case .magnets: LocalizedStringResource("game.magnets.name")
        case .rooftop: LocalizedStringResource("game.rooftop.name")
        case .machine: LocalizedStringResource("game.machine.name")
        case .pipes: LocalizedStringResource("game.pipes.name")
        }
    }

    /// Looping BGM for this game — tighter and faster than the menu track,
    /// so entering a game is audibly a change of gear.
    var musicTrack: String {
        switch self {
        case .tower: "bgm_tower"
        case .shaft: "bgm_shaft"
        case .fishing: "bgm_fishing"
        case .snowball: "bgm_snowball"
        case .defense: "bgm_defense"
        case .swarm: "bgm_swarm"
        case .raid: "bgm_raid"
        case .lab: "bgm_lab"
        case .train: "bgm_train"
        case .sweets: "bgm_sweets"
        case .fruit: "bgm_fruit"
        case .dash: "bgm_dash"
        case .boxes: "bgm_boxes"
        case .words: "bgm_words"
        case .idioms: "bgm_idioms"
        case .sudoku: "bgm_sudoku"
        case .envelopes: "bgm_envelopes"
        case .gomoku: "bgm_gomoku"
        case .camp: "bgm_camp"
        case .flood: "bgm_flood"
        case .beetles: "bgm_beetles"
        case .puppets: "bgm_puppets"
        case .island: "bgm_island"
        case .pet: "bgm_pet"
        case .quest: "bgm_quest"
        case .prism: "bgm_prism"
        case .paddy: "bgm_paddy"
        case .alley: "bgm_alley"
        case .gallery: "bgm_gallery"
        case .marbles: "bgm_marbles"
        case .rails: "bgm_rails"
        case .magnets: "bgm_magnets"
        case .rooftop: "bgm_rooftop"
        case .machine: "bgm_machine"
        case .pipes: "bgm_pipes"
        }
    }

    /// The menu section the card sits in.
    var category: GameCategory {
        switch self {
        case .tower, .shaft, .fishing, .snowball, .defense, .swarm, .raid, .train, .dash, .paddy, .alley,
             .rooftop: .action
        case .lab, .sweets, .fruit, .words, .idioms, .sudoku, .envelopes, .flood, .prism, .gallery, .marbles,
             .rails, .magnets, .machine, .pipes: .puzzle
        case .boxes, .gomoku, .island: .versus
        case .camp, .beetles, .puppets, .pet, .quest: .adventure
        }
    }

    /// Numbered levels cleared one at a time: the pause card lists them all.
    var hasLevels: Bool {
        switch self {
        case .lab, .words, .idioms, .sudoku, .prism, .marbles, .rails, .magnets, .machine, .pipes: true
        default: false
        }
    }

    /// Plays on a `Board3D`.
    var hasBoard3D: Bool { self == .marbles || self == .rails }

    /// The game's `SaveStore` type, if it keeps more than its record. The
    /// save fixture tests walk this to find every type that has shipped.
    var saveType: (any GameSave.Type)? {
        switch self {
        case .tower, .shaft, .fishing, .snowball, .defense, .swarm, .raid, .train, .dash,
             .lab, .sweets, .fruit, .words, .idioms, .boxes, .envelopes, .gomoku, .flood, .prism, .alley, .rails,
             .magnets, .rooftop, .machine: nil
        case .sudoku: SudokuSave.self
        case .camp: CampSave.self
        case .beetles: BeetlesSave.self
        case .puppets: PuppetsSave.self
        case .island: IslandSave.self
        case .pet: PetSave.self
        case .quest: QuestSave.self
        case .paddy: PaddySave.self
        case .gallery: GallerySave.self
        case .marbles: MarblesSave.self
        case .pipes: PipesSave.self
        }
    }

    /// First-play how-to text shown by GameHostView.
    var instructionsKey: LocalizedStringResource {
        switch self {
        case .tower: LocalizedStringResource("instructions.tower")
        case .shaft: LocalizedStringResource("instructions.shaft")
        case .fishing: LocalizedStringResource("instructions.fishing")
        case .snowball: LocalizedStringResource("instructions.snowball")
        case .defense: LocalizedStringResource("instructions.defense")
        case .swarm: LocalizedStringResource("instructions.swarm")
        case .raid: LocalizedStringResource("instructions.raid")
        case .lab: LocalizedStringResource("instructions.lab")
        case .train: LocalizedStringResource("instructions.train")
        case .sweets: LocalizedStringResource("instructions.sweets")
        case .fruit: LocalizedStringResource("instructions.fruit")
        case .dash: LocalizedStringResource("instructions.dash")
        case .boxes: LocalizedStringResource("instructions.boxes")
        case .words: LocalizedStringResource("instructions.words")
        case .idioms: LocalizedStringResource("instructions.idioms")
        case .sudoku: LocalizedStringResource("instructions.sudoku")
        case .envelopes: LocalizedStringResource("instructions.envelopes")
        case .gomoku: LocalizedStringResource("instructions.gomoku")
        case .camp: LocalizedStringResource("instructions.camp")
        case .flood: LocalizedStringResource("instructions.flood")
        case .beetles: LocalizedStringResource("instructions.beetles")
        case .puppets: LocalizedStringResource("instructions.puppets")
        case .island: LocalizedStringResource("instructions.island")
        case .pet: LocalizedStringResource("instructions.pet")
        case .quest: LocalizedStringResource("instructions.quest")
        case .prism: LocalizedStringResource("instructions.prism")
        case .paddy: LocalizedStringResource("instructions.paddy")
        case .alley: LocalizedStringResource("instructions.alley")
        case .gallery: LocalizedStringResource("instructions.gallery")
        case .marbles: LocalizedStringResource("instructions.marbles")
        case .rails: LocalizedStringResource("instructions.rails")
        case .magnets: LocalizedStringResource("instructions.magnets")
        case .rooftop: LocalizedStringResource("instructions.rooftop")
        case .machine: LocalizedStringResource("instructions.machine")
        case .pipes: LocalizedStringResource("instructions.pipes")
        }
    }
}

/// Menu sections. Declaration order is the menu's order.
enum GameCategory: CaseIterable {
    case action
    case puzzle
    case versus
    case adventure

    var titleKey: LocalizedStringResource {
        switch self {
        case .action: LocalizedStringResource("menu.section.action")
        case .puzzle: LocalizedStringResource("menu.section.puzzle")
        case .versus: LocalizedStringResource("menu.section.versus")
        case .adventure: LocalizedStringResource("menu.section.adventure")
        }
    }
}
