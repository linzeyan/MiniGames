import SwiftUI

/// Hub screen: pick a game from the card grid, see your best score,
/// toggle sound. Starts the chiptune BGM.
struct MenuView: View {
    private let scores = ScoreStore()
    @State private var isShowingSettings = false
    @State private var path: [GameID] = []
    // ScoreStore is a plain UserDefaults wrapper SwiftUI can't observe, so the
    // cards read this snapshot, reloaded whenever the menu comes back into view.
    @State private var records: [GameID: Int] = [:]
    @State private var shownSection: GameCategory?

    private let columns = [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)]

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                LinearGradient(colors: [Color(red: 0.09, green: 0.12, blue: 0.22),
                                        Color(red: 0.17, green: 0.24, blue: 0.42)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 28) {
                        ForEach(Self.sections, id: \.category) { section in
                            VStack(alignment: .leading, spacing: 12) {
                                Text(section.category.titleKey)
                                    .font(.system(.title3, design: .rounded).weight(.bold))
                                    .foregroundStyle(.white.opacity(0.9))
                                    .padding(.leading, 4)
                                LazyVGrid(columns: columns, spacing: 16) {
                                    ForEach(section.games) { game in
                                        NavigationLink(value: game) {
                                            GameCard(game: game, best: records[game] ?? 0)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    // The last cell of the last section, never a section of its own.
                                    if section.category == Self.sections.last?.category {
                                        ComingSoonCard()
                                    }
                                }
                            }
                            .id(section.category)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(20)
                }
                .scrollPosition(id: $shownSection, anchor: .top)
                .safeAreaInset(edge: .top, spacing: 0) {
                    MenuHeader(shownSection: $shownSection, isShowingSettings: $isShowingSettings)
                }
                // Debug/automation hook: `simctl launch ... -menu.end YES` opens
                // the menu scrolled to its end.
                .defaultScrollAnchor(UserDefaults.standard.bool(forKey: "menu.end") ? .bottom : .top)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: GameID.self) { game in
                GameHostView(game: game, makeScene: Self.sceneFactory(for: game))
            }
            .sheet(isPresented: $isShowingSettings, onDismiss: reloadRecords) {
                SettingsView()
            }
            .onChange(of: path) {
                if path.isEmpty { reloadRecords() }
            }
            .onAppear {
                reloadRecords()
                SettingsStore().migrateLegacyMuteIfNeeded()
                // Soft and slow here; each game switches to its own tighter
                // track on entry.
                AudioManager.shared.playMusic("bgm_menu", volume: 0.22)
                // Debug/automation hook: `simctl launch ... -showSettings YES`
                // opens the sheet for screenshot verification.
                // Debug/automation hook: `simctl launch ... -menu.section versus`
                // jumps to that section as if its chip was tapped.
                if let raw = UserDefaults.standard.string(forKey: "menu.section"),
                   let section = GameCategory.allCases.first(where: { "\($0)" == raw }) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        withAnimation(.easeOut(duration: 0.3)) { shownSection = section }
                    }
                }
                if UserDefaults.standard.bool(forKey: "showSettings") {
                    isShowingSettings = true
                }
                // Debug/automation hook: `simctl launch ... -autoplay shaft`
                // jumps straight into a game for screenshot verification.
                if path.isEmpty,
                   let raw = UserDefaults.standard.string(forKey: "autoplay"),
                   let game = GameID(rawValue: raw) {
                    path.append(game)
                }
            }
        }
    }

    /// Sections in `GameCategory` order, games in `GameID` order; a category
    /// with no games yet gets no heading.
    static let sections: [(category: GameCategory, games: [GameID])] =
        GameCategory.allCases.compactMap { category in
            let games = GameID.allCases.filter { $0.category == category }
            return games.isEmpty ? nil : (category, games)
        }

    private func reloadRecords() {
        records = Dictionary(uniqueKeysWithValues: GameID.allCases.map { ($0, scores.highScore(for: $0)) })
    }

    static func sceneFactory(for game: GameID) -> (CGSize) -> MiniGameScene {
        { size in
            switch game {
            case .tower: TowerScene(size: size)
            case .shaft: ShaftScene(size: size)
            case .fishing: FishingScene(size: size)
            case .snowball: SnowballScene(size: size)
            case .defense: DefenseScene(size: size)
            case .swarm: SwarmScene(size: size)
            case .raid: RaidScene(size: size)
            case .lab: LabScene(size: size, level: Self.startLevel(for: .lab))
            case .train: TrainScene(size: size)
            case .sweets: SweetsScene(size: size)
            case .fruit: FruitScene(size: size)
            case .dash: DashScene(size: size)
            // The record is games won against the computer; the scene counts
            // on from it (Five in a Row too).
            case .boxes: BoxesScene(size: size, wins: ScoreStore().highScore(for: .boxes))
            case .words: WordsScene(size: size, level: Self.startLevel(for: .words))
            case .idioms: IdiomsScene(size: size, level: Self.startLevel(for: .idioms))
            case .sudoku: SudokuScene(size: size, level: Self.startLevel(for: .sudoku))
            // The HUD shows the best beside the score as it climbs.
            case .envelopes: EnvelopesScene(size: size, best: ScoreStore().highScore(for: .envelopes))
            case .gomoku: GomokuScene(size: size, wins: ScoreStore().highScore(for: .gomoku))
            // No record passed in: the camp reads its level from its own save.
            case .camp: CampScene(size: size)
            case .flood: FloodScene(size: size)
            // Picks the saved run up itself (SaveStore).
            case .beetles: BeetlesScene(size: size)
            case .puppets: PuppetsScene(size: size)
            // The record is cycles cleared: it sets the computers' level, the
            // starting cash and what's unlocked.
            case .island: IslandScene(size: size, cycle: ScoreStore().highScore(for: .island))
            // Reads its pet from its own save and settles the time since.
            case .pet: PetScene(size: size)
            // Picks the saved party up itself (SaveStore).
            case .quest: QuestScene(size: size)
            case .prism: PrismScene(size: size, level: Self.startLevel(for: .prism))
            // Picks the saved run up itself (SaveStore).
            case .paddy: PaddyScene(size: size)
            case .alley: AlleyScene(size: size, level: UserDefaults.standard.integer(forKey: "alley.level"))
            // Reads the wall and the boards on the easel from its own save.
            case .gallery: GalleryScene(size: size)
            // Two lines of levels, flat and pyramid; it reads both from its own save.
            case .marbles: MarblesScene(size: size)
            case .rails: RailsScene(size: size, level: Self.startLevel(for: .rails))
            case .magnets: MagnetsScene(size: size, level: Self.startLevel(for: .magnets))
            case .rooftop: RooftopScene(size: size, best: ScoreStore().highScore(for: .rooftop))
            case .machine: MachineScene(size: size, level: Self.startLevel(for: .machine))
            }
        }
    }

    /// A level-based puzzle's progress is its high score: levels cleared, so
    /// play picks up at the next one. Debug/automation hook: `simctl launch
    /// ... -lab.level 41` (or `-words.level 45`) opens a given level for
    /// screenshot verification.
    private static func startLevel(for game: GameID) -> Int {
        let pinned = UserDefaults.standard.integer(forKey: "\(game.rawValue).level")
        return pinned > 0 ? pinned : ScoreStore().highScore(for: game) + 1
    }
}

/// One tappable game tile: sprite, name, and personal best.
private struct GameCard: View {
    let game: GameID
    let best: Int

    var body: some View {
        VStack(spacing: 12) {
            // UIImage(named:) resolves loose bundle PNGs (the SpriteKit
            // textures); SwiftUI's Image(_:) only searches asset catalogs.
            Image(uiImage: UIImage(named: game.menuSprite) ?? UIImage())
                .resizable()
                .scaledToFit()
                .frame(height: 56)
                .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
            Text(game.displayNameKey)
                .font(.system(.headline, design: .rounded))
                .foregroundStyle(.white)
            Text(game.recordLine(best))
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(.white.opacity(0.75))
        }
        .frame(maxWidth: .infinity, minHeight: 220)
        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
        // The game's own backdrop previews the scene. Top-aligned: backdrops
        // keep their centers empty for gameplay, so the moon / cave mouth /
        // water surface / tree line all sit at the top. The accent wash plus
        // the text shadow keep white text legible on the pale snow art.
        .background(alignment: .top) {
            Image(uiImage: UIImage(named: game.backdrop) ?? UIImage())
                .resizable()
                .scaledToFill()
                .overlay(LinearGradient(colors: game.accentColors.map { $0.opacity(0.7) },
                                        startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(.white.opacity(0.18), lineWidth: 1)
        )
    }
}

/// Placeholder tile promising more games, always the last in the grid.
/// Deliberately inert — it matches the game cards in size, but nothing
/// happens on tap.
private struct ComingSoonCard: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "hammer.fill")
                .font(.system(size: 40))
                .foregroundStyle(.white.opacity(0.45))
                .frame(height: 56)
            Text("menu.coming_soon")
                .font(.system(.headline, design: .rounded))
                .foregroundStyle(.white.opacity(0.7))
            Text("menu.coming_soon.note")
                .font(.system(.caption, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity, minHeight: 220)
        .background(
            RoundedRectangle(cornerRadius: 22)
                .fill(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.07)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(.white.opacity(0.15), style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
        )
        .allowsHitTesting(false)
    }
}

extension GameID {
    /// Bundled sprite shown on the menu card.
    var menuSprite: String {
        switch self {
        case .tower: "player_jump"
        case .shaft: "tile_spikes"
        case .fishing: "octopus"
        case .snowball: "enemy_stand"
        case .defense: "def_slingshot"
        case .swarm: "item_swatter"
        case .raid: "toy_plane"
        case .lab: "lab_rack"
        case .train: "train_engine"
        case .sweets: "sweet_jar"
        case .fruit: "fruit_11"
        case .dash: "dash_truck"
        case .boxes: "boxes_pencil"
        case .words: "words_cards"
        case .idioms: "idioms_brush"
        case .sudoku: "sudoku_paper"
        case .envelopes: "envelopes_icon"
        case .gomoku: "gomoku_stones"
        case .camp: "camp_icon"
        case .flood: "flood_icon"
        case .beetles: "beetles_icon"
        case .puppets: "puppets_icon"
        case .island: "island_icon"
        case .pet: "pet_gacha"
        case .quest: "quest_icon"
        case .prism: "prism_icon"
        case .paddy: "paddy_icon"
        case .alley: "alley_cat_a"
        case .gallery: "gallery_icon"
        case .marbles: "marbles_icon"
        case .rails: "rails_icon"
        case .magnets: "magnets_icon"
        case .rooftop: "rooftop_jump"
        case .machine: "machine_icon"
        }
    }

    /// Scene backdrop reused as the card art (fishing shows its water half).
    var backdrop: String {
        switch self {
        case .tower: "bg_tower.jpg"
        case .shaft: "bg_shaft.jpg"
        case .fishing: "bg_fishing_water.jpg"
        case .snowball: "bg_snowball.jpg"
        case .defense: "bg_defense.jpg"
        case .swarm: "bg_swarm.jpg"
        case .raid: "bg_raid.jpg"
        case .lab: "bg_lab.jpg"
        case .train: "bg_train.jpg"
        case .sweets: "bg_sweets.jpg"
        case .fruit: "bg_fruit.jpg"
        case .dash: "bg_dash.jpg"
        case .boxes: "bg_boxes.jpg"
        case .words: "bg_words.jpg"
        case .idioms: "bg_idioms.jpg"
        case .sudoku: "bg_sudoku.jpg"
        case .envelopes: "bg_envelopes.jpg"
        case .gomoku: "bg_gomoku.jpg"
        case .camp: "bg_camp.jpg"
        case .flood: "bg_flood_1f.jpg"
        case .beetles: "bg_beetles.jpg"
        case .puppets: "bg_puppets.jpg"
        case .island: "bg_island.jpg"
        case .pet: "bg_pet.jpg"
        case .quest: "bg_quest_classroom.jpg"
        case .prism: "bg_prism.jpg"
        case .paddy: "bg_paddy_plain.jpg"
        case .alley: "bg_alley.jpg"
        case .gallery: "bg_gallery.jpg"
        case .marbles: "bg_marbles.jpg"
        case .rails: "bg_rails.jpg"
        case .magnets: "bg_magnets.jpg"
        case .rooftop: "bg_rooftop.jpg"
        case .machine: "bg_machine.jpg"
        }
    }

    /// Card gradient echoing each game's scene palette.
    var accentColors: [Color] {
        switch self {
        case .tower: [Color(red: 0.32, green: 0.28, blue: 0.62), Color(red: 0.2, green: 0.16, blue: 0.42)]
        case .shaft: [Color(red: 0.3, green: 0.52, blue: 0.32), Color(red: 0.16, green: 0.36, blue: 0.2)]
        case .fishing: [Color(red: 0.2, green: 0.48, blue: 0.72), Color(red: 0.1, green: 0.28, blue: 0.5)]
        case .snowball: [Color(red: 0.45, green: 0.58, blue: 0.74), Color(red: 0.28, green: 0.4, blue: 0.58)]
        case .defense: [Color(red: 0.42, green: 0.6, blue: 0.28), Color(red: 0.24, green: 0.4, blue: 0.16)]
        case .swarm: [Color(red: 0.3, green: 0.36, blue: 0.5), Color(red: 0.14, green: 0.2, blue: 0.3)]
        case .raid: [Color(red: 0.84, green: 0.6, blue: 0.24), Color(red: 0.58, green: 0.36, blue: 0.12)]
        case .lab: [Color(red: 0.2, green: 0.5, blue: 0.48), Color(red: 0.1, green: 0.3, blue: 0.3)]
        case .train: [Color(red: 0.62, green: 0.3, blue: 0.42), Color(red: 0.4, green: 0.16, blue: 0.26)]
        case .sweets: [Color(red: 0.86, green: 0.38, blue: 0.5), Color(red: 0.5, green: 0.16, blue: 0.3)]
        case .fruit: [Color(red: 0.86, green: 0.36, blue: 0.4), Color(red: 0.56, green: 0.16, blue: 0.24)]
        case .dash: [Color(red: 0.72, green: 0.36, blue: 0.46), Color(red: 0.32, green: 0.18, blue: 0.4)]
        case .boxes: [Color(red: 0.26, green: 0.4, blue: 0.68), Color(red: 0.14, green: 0.22, blue: 0.44)]
        case .words: [Color(red: 0.24, green: 0.44, blue: 0.4), Color(red: 0.12, green: 0.26, blue: 0.26)]
        case .idioms: [Color(red: 0.72, green: 0.32, blue: 0.22), Color(red: 0.42, green: 0.14, blue: 0.1)]
        case .sudoku: [Color(red: 0.62, green: 0.46, blue: 0.3), Color(red: 0.36, green: 0.24, blue: 0.14)]
        case .envelopes: [Color(red: 0.84, green: 0.18, blue: 0.16), Color(red: 0.5, green: 0.05, blue: 0.08)]
        case .gomoku: [Color(red: 0.36, green: 0.5, blue: 0.3), Color(red: 0.18, green: 0.28, blue: 0.16)]
        case .camp: [Color(red: 0.86, green: 0.5, blue: 0.2), Color(red: 0.2, green: 0.3, blue: 0.2)]
        case .flood: [Color(red: 0.2, green: 0.4, blue: 0.62), Color(red: 0.08, green: 0.16, blue: 0.32)]
        case .beetles: [Color(red: 0.56, green: 0.42, blue: 0.2), Color(red: 0.3, green: 0.2, blue: 0.08)]
        case .puppets: [Color(red: 0.74, green: 0.2, blue: 0.16), Color(red: 0.36, green: 0.07, blue: 0.08)]
        case .island: [Color(red: 0.16, green: 0.56, blue: 0.62), Color(red: 0.06, green: 0.3, blue: 0.4)]
        case .pet: [Color(red: 0.9, green: 0.42, blue: 0.36), Color(red: 0.36, green: 0.5, blue: 0.3)]
        case .quest: [Color(red: 0.36, green: 0.3, blue: 0.62), Color(red: 0.14, green: 0.12, blue: 0.3)]
        case .prism: [Color(red: 0.82, green: 0.36, blue: 0.2), Color(red: 0.12, green: 0.12, blue: 0.3)]
        case .paddy: [Color(red: 0.62, green: 0.6, blue: 0.22), Color(red: 0.24, green: 0.36, blue: 0.14)]
        case .alley: [Color(red: 0.64, green: 0.29, blue: 0.19), Color(red: 0.12, green: 0.1, blue: 0.17)]
        case .gallery: [Color(red: 0.79, green: 0.64, blue: 0.31), Color(red: 0.07, green: 0.18, blue: 0.13)]
        case .marbles: [Color(red: 0.2, green: 0.55, blue: 0.72), Color(red: 0.3, green: 0.17, blue: 0.1)]
        case .rails: [Color(red: 0.9, green: 0.36, blue: 0.36), Color(red: 0.16, green: 0.24, blue: 0.42)]
        case .magnets: [Color(red: 0.85, green: 0.25, blue: 0.18), Color(red: 0.12, green: 0.23, blue: 0.39)]
        case .rooftop: [Color(red: 0.24, green: 0.48, blue: 0.88), Color(red: 0.12, green: 0.16, blue: 0.27)]
        case .machine: [Color(red: 0.89, green: 0.27, blue: 0.48), Color(red: 0.14, green: 0.15, blue: 0.16)]
        }
    }

    /// The card's record line: a best score; for the level puzzles, levels
    /// cleared; for Box Battle and Five in a Row, games won against the
    /// computer; for Scout Camp, the camp level; for Typhoon Escape, the
    /// highest floor reached; for Beetle Brigade, the highest stage reached;
    /// for Puppet Stage, plays cleared, then once all three are (the record
    /// is plays cleared + the endless best round) the endless round; for
    /// Island Tycoon, cycles cleared; for Capsule Pals, the forms in its
    /// book; for After-School Quest, the highest stage reached; for Paddy
    /// Patrol, the highest wave reached on any map; for Masterpiece Jigsaw,
    /// the paintings hung; for Marble Pyramid, levels
    /// cleared on the flat tray and the pyramid together; for Coaster Builder,
    /// Magnet Ball and Chain Reaction, levels cleared; for Rooftop Run, the farthest run in meters.
    func recordLine(_ best: Int) -> LocalizedStringKey {
        switch self {
        case .lab, .words, .idioms, .sudoku, .prism, .marbles, .rails, .magnets, .machine:
            "menu.cleared \(best)"
        case .boxes, .gomoku: "menu.wins \(best)"
        case .camp: "menu.camp_level \(best)"
        case .flood: "menu.floor \(best)"
        case .beetles, .quest: "menu.stage \(best)"
        case .puppets: best <= 3 ? "menu.plays \(best)" : "menu.endless \(best - 3)"
        case .island: "menu.cycles \(best)"
        case .pet: "menu.dex \(best)"
        case .paddy: "menu.wave \(best)"
        case .gallery: "menu.hung \(best)"
        case .rooftop: "menu.meters \(best)"
        default: "menu.best \(best)"
        }
    }

    func scoreLine(_ score: Int) -> LocalizedStringKey {
        self == .rooftop ? "game.meters \(score)" : "game.score \(score)"
    }

    func bestLine(_ best: Int) -> LocalizedStringKey {
        self == .rooftop ? "game.best_meters \(best)" : "game.best \(best)"
    }
}

#Preview {
    MenuView()
}
