import SwiftUI

/// A small picture beside one tutorial rule: a game's own sprite, a kit icon
/// or a kit button glyph, with a touch mark when the rule is a gesture.
struct RulePicture: Equatable {
    enum Art: Equatable {
        case sprite(String)
        case icon(Chrome.Icon)
        case glyph(Chrome.Glyph)
    }

    enum Touch: Equatable {
        case tap, hold, swipe, drag
    }

    let art: Art
    var touch: Touch?
}

private func pic(_ sprite: String, _ touch: RulePicture.Touch? = nil) -> RulePicture {
    RulePicture(art: .sprite(sprite), touch: touch)
}

private func icon(_ icon: Chrome.Icon) -> RulePicture {
    RulePicture(art: .icon(icon))
}

private func glyph(_ glyph: Chrome.Glyph) -> RulePicture {
    RulePicture(art: .glyph(glyph))
}

extension GameID {
    /// One picture per line of `instructionsKey`, in order. A translation
    /// with more lines gets them on its last lines.
    var rulePictures: [RulePicture] {
        switch self {
        case .tower: [pic("player_duck", .hold), pic("player_jump"), pic("player_hurt"), pic("tower_planet")]
        case .shaft: [pic("player_stand", .drag), pic("climb_grass"), pic("shaft_ceiling"), pic("shaft_spikes"),
                      pic("shaft_belt")]
        case .fishing: [pic("fishing_hook", .tap), pic("fishing_icon", .tap), pic("fish_mackerel"), pic("fish_golden"),
                        icon(.clock)]
        case .snowball: [pic("snowball_ball", .tap), pic("snow_player_stand", .drag), pic("snow_player_throw"),
                         pic("enemy_hit"), icon(.heart)]
        case .defense: [pic("def_lunchbox"), pic("def_slingshot", .tap), pic("def_piggy"), pic("def_slipper"),
                        pic("bug_beetle")]
        case .swarm: [pic("swarm_kid_walk", .drag), pic("item_swatter"), pic("swarm_candy_pink"), icon(.heart),
                      pic("bug_mosquito")]
        case .raid: [pic("toy_plane", .drag), pic("toy_copter"), pic("toy_balloon"), pic("def_firecracker"),
                     pic("toy_kite"), pic("toy_blimp")]
        case .train: [pic("train_engine", .swipe), pic("train_engine", .drag), pic("item_cane"), pic("train_car"),
                      pic("item_popsicle")]
        case .dash: [pic("dash_truck"), pic("dash_run_a", .swipe), pic("dash_scooter"), pic("dash_jump"),
                     pic("item_bottle")]
        case .paddy: [pic("paddy_rat"), pic("paddy_plot", .tap), pic("paddy_slingshot_1"), pic("paddy_boar"),
                      pic("item_coin"), pic("paddy_barn")]
        case .alley: [pic("alley_cat_a", .swipe), pic("alley_cat_run_1", .swipe), pic("alley_fish"),
                      pic("alley_dog_blackie"), pic("alley_flakes")]
        case .rooftop: [pic("toy_kite"), pic("rooftop_jump", .tap), pic("rooftop_slide", .swipe), pic("rooftop_cling"),
                        pic("rooftop_tank"), pic("rooftop_run_b")]
        case .lab: [pic("lab_rack", .tap), pic("lab_rack"), pic("lab_cork"), glyph(.check), glyph(.undo)]
        case .sweets: [pic("sweet_red", .drag), pic("sweet_yellow"), pic("sweet_wrap"), pic("sweet_bomb"),
                       glyph(.swap), pic("sweet_jar")]
        case .fruit: [pic("fruit_3", .hold), pic("fruit_4"), pic("fruit_6"), pic("fruit_11"), icon(.clock)]
        case .words: [pic("words_cards", .tap), glyph(.check), glyph(.play), glyph(.swap), pic("words_bulb")]
        case .idioms: [pic("idioms_brush", .tap), glyph(.check), glyph(.picture), glyph(.swap), glyph(.hint)]
        case .sudoku: [pic("sudoku_paper", .tap), glyph(.border), glyph(.close), pic("sudoku_tool_pencil"),
                       pic("sudoku_tool_eraser"), pic("sudoku_clip")]
        case .envelopes: [pic("envelope_blank", .swipe), pic("envelopes_icon"), pic("envelope_blank"),
                          pic("envelopes_firecracker"), glyph(.stop)]
        case .flood: [pic("flood_slipper", .drag), pic("flood_kid_float"), pic("flood_stairs"), pic("flood_bucket"),
                      pic("flood_flashlight")]
        case .prism: [pic("prism_lantern_on"), pic("prism_slab"), pic("prism_mirror", .tap), pic("prism_prism", .drag),
                      pic("prism_cellophane"), pic("prism_flashlight"), glyph(.undo)]
        case .gallery: [pic("gallery_frame_gilt", .tap), pic("gallery_icon", .drag), glyph(.border), glyph(.picture),
                        pic("gallery_lamp")]
        case .marbles: [pic("marbles_icon"), glyph(.lock), pic("marbles_icon", .swipe), glyph(.flip), glyph(.swap),
                        pic("marbles_icon", .drag), glyph(.hint), icon(.flag), icon(.layers), glyph(.rotate)]
        case .rails: [pic("rails_icon", .tap), glyph(.rotate), icon(.flag), pic("rails_icon", .drag), glyph(.hint)]
        case .magnets: [pic("magnets_disc", .hold), icon(.bolt), pic("magnets_launcher"), pic("magnets_eraser"),
                        pic("magnets_ball"), pic("magnets_disc", .drag), glyph(.hint)]
        case .machine: [pic("machine_spring", .drag), pic("machine_plank", .tap), pic("machine_beaker"),
                        pic("machine_bolt"), glyph(.hint)]
        case .pipes: [pic("pipes_icon"), pic("pipes_faucet", .tap), glyph(.lock), glyph(.hint),
                      pic("pipes_tank_a", .tap), pic("pipes_planter"), icon(.star)]
        case .boxes: [pic("boxes_pencil", .tap), glyph(.check), icon(.flag), pic("boxes_pencil", .hold),
                      pic("boxes_rival_tutor")]
        case .gomoku: [pic("gomoku_stones", .tap), icon(.star), pic("gomoku_stones", .hold), glyph(.close),
                       pic("gomoku_grandpa")]
        case .island: [pic("island_icon"), pic("island_house"), pic("island_corner_start"), icon(.coin),
                       pic("island_student")]
        case .camp: [pic("camp_scout", .tap), pic("camp_wood"), pic("camp_axe"), icon(.clock), pic("camp_spirit"),
                     pic("camp_tent")]
        case .beetles: [pic("beetles_egg", .tap), pic("beetles_honey"), pic("beetles_king"),
                        pic("beetle_rhino_1", .tap), pic("beetles_sap"), pic("beetles_hollow")]
        case .puppets: [pic("puppet_liao"), pic("puppets_node_fight"), pic("puppets_slash"), pic("puppets_sword"),
                        pic("puppets_salve"), pic("puppet_liao_attack"), pic("puppets_shrine")]
        case .pet: [pic("pet_gacha"), icon(.clock), pic("pet_food"), pic("pet_mood_sick"), pic("pet_child_wild"),
                    pic("pet_bear_legend")]
        case .quest: [pic("quest_hero_monitor"), pic("quest_coin"), pic("quest_hero_arts_act", .tap),
                      pic("quest_gear_ruler"), pic("quest_boss_piano"), pic("quest_star"), icon(.clock)]
        }
    }

    /// The over card's picture: the hero cheering on a new record, down or
    /// sad otherwise; a game without a hero shows its key object (or the
    /// threat that won). Nil for games that never end on the over card.
    func overPose(cheering: Bool) -> String? {
        let poses: (String, String)? = switch self {
        case .tower, .shaft, .fishing, .swarm: ("player_jump", "player_hurt")
        case .snowball: ("snow_player_throw", "snow_player_hit")
        case .defense: ("def_lunchbox", "bug_ant")
        case .raid: ("toy_plane", "toy_blimp")
        case .train: ("train_engine", "train_car")
        case .dash: ("dash_jump", "dash_truck")
        case .paddy: ("paddy_goose_3", "paddy_boar")
        case .alley: ("alley_cat_a", "alley_cat_caught")
        case .rooftop: ("rooftop_jump", "rooftop_fall")
        case .sweets: ("sweet_bomb", "sweet_jar")
        case .fruit: ("fruit_11", "fruit_1")
        case .envelopes: ("envelopes_firecracker", "envelope_blank")
        case .flood: ("flood_kid_cheer", "flood_kid_float")
        default: nil
        }
        return cheering ? poses?.0 : poses?.1
    }
}

/// A rule's picture: the art in a fixed square, a touch badge in its corner.
struct RulePictureView: View {
    let picture: RulePicture
    let accent: Color
    let side: CGFloat

    var body: some View {
        art
            .frame(width: side, height: side)
            .overlay(alignment: .bottomTrailing) {
                if let touch = picture.touch {
                    TouchBadge(touch: touch, fill: accent)
                        .frame(width: side * 0.6, height: side * 0.6)
                        .offset(x: side * 0.14, y: side * 0.1)
                }
            }
            .accessibilityHidden(true)
    }

    @ViewBuilder private var art: some View {
        switch picture.art {
        case .sprite(let name):
            let image = UIImage(named: name) ?? UIImage()
            if image.size.width > image.size.height * 2.2 {
                // A long strip (a platform, a ledge) would shrink to a line:
                // show its end as a swatch instead, edged in ink.
                let swatch = RoundedRectangle(cornerRadius: 5, style: .continuous)
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: side, height: side * 0.5, alignment: .leading)
                    .clipShape(swatch)
                    .overlay(swatch.stroke(Color(Chrome.ink), lineWidth: 2))
            } else {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            }
        case .icon(let kind):
            Image(uiImage: UIImage(cgImage: Chrome.icon(kind, size: 48).cgImage()))
                .resizable()
                .scaledToFit()
                .padding(side * 0.1)
        case .glyph(let kind):
            Circle()
                .fill(accent)
                .overlay(Circle().stroke(Color(Chrome.ink), lineWidth: Chrome.outline))
                .background(Circle().fill(Color(Chrome.ink)).offset(y: 2))
                .overlay {
                    Image(uiImage: UIImage(cgImage: Chrome.glyph(kind, size: 40).cgImage()))
                        .resizable()
                        .scaledToFit()
                        .padding(side * 0.2)
                }
                .padding(side * 0.06)
        }
    }
}

/// The gesture as the kit's sticker: a game-colored disc, the touch drawn
/// in white with an ink edge (a dot under three ticks for a tap, a dot in a
/// ring for a hold, a double arrow for a swipe, a dot pulling an arrow for
/// a drag).
struct TouchBadge: View {
    let touch: RulePicture.Touch
    let fill: Color

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let box = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
            let ink = Color(Chrome.ink)
            let disc = Path(ellipseIn: box.insetBy(dx: 1.5, dy: 1.5))
            context.fill(disc.offsetBy(dx: 0, dy: 1.5), with: .color(ink))
            context.fill(disc, with: .color(fill))
            context.stroke(disc, with: .color(ink), lineWidth: 2)
            let marks = marks(in: box.insetBy(dx: side * 0.22, dy: side * 0.22))
            for (path, isFill) in marks {
                if isFill {
                    context.fill(path, with: .color(.white))
                    context.stroke(path, with: .color(ink), lineWidth: 1.2)
                } else {
                    let width = max(1.6, side * 0.09)
                    context.stroke(path, with: .color(ink),
                                   style: StrokeStyle(lineWidth: width + 2, lineCap: .round, lineJoin: .round))
                    context.stroke(path, with: .color(.white),
                                   style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                }
            }
        }
    }

    private func marks(in box: CGRect) -> [(Path, Bool)] {
        let mid = CGPoint(x: box.midX, y: box.midY)
        let unit = box.width
        let dot = { (center: CGPoint, radius: CGFloat) in
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }
        switch touch {
        case .tap:
            let center = CGPoint(x: mid.x, y: mid.y + unit * 0.16)
            var ticks = Path()
            for degrees in [-140.0, -90.0, -40.0] {
                let angle = degrees * .pi / 180
                ticks.move(to: CGPoint(x: center.x + cos(angle) * unit * 0.36, y: center.y + sin(angle) * unit * 0.36))
                ticks.addLine(to: CGPoint(x: center.x + cos(angle) * unit * 0.62,
                                          y: center.y + sin(angle) * unit * 0.62))
            }
            return [(ticks, false), (dot(center, unit * 0.22), true)]
        case .hold:
            return [(dot(mid, unit * 0.44), false), (dot(mid, unit * 0.2), true)]
        case .swipe:
            var arrow = Path()
            let left = CGPoint(x: box.minX, y: mid.y), right = CGPoint(x: box.maxX, y: mid.y)
            arrow.move(to: left)
            arrow.addLine(to: right)
            for (tip, sign) in [(left, CGFloat(1)), (right, CGFloat(-1))] {
                arrow.move(to: CGPoint(x: tip.x + sign * unit * 0.3, y: tip.y - unit * 0.28))
                arrow.addLine(to: tip)
                arrow.addLine(to: CGPoint(x: tip.x + sign * unit * 0.3, y: tip.y + unit * 0.28))
            }
            return [(arrow, false)]
        case .drag:
            var arrow = Path()
            let start = CGPoint(x: box.minX + unit * 0.18, y: box.maxY - unit * 0.18)
            let tip = CGPoint(x: box.maxX, y: box.minY)
            arrow.move(to: start)
            arrow.addLine(to: tip)
            arrow.move(to: CGPoint(x: tip.x - unit * 0.42, y: tip.y))
            arrow.addLine(to: tip)
            arrow.addLine(to: CGPoint(x: tip.x, y: tip.y + unit * 0.42))
            return [(arrow, false), (dot(start, unit * 0.2), true)]
        }
    }
}
