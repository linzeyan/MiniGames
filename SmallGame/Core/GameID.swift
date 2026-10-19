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
        }
    }
}
