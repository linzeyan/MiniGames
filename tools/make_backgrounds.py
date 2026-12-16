"""Generate the painted scene backdrops with a local text-to-image model.

Z-Image-Turbo (8-bit MLX) via `mlxgen`. Flat-vector style so the art sits
behind the Kenney sprites without competing: muted colors, empty center.
Each seed is the candidate picked from a batch; the same prompt + seed + size
reproduces it, so prompts are kept verbatim — reordering one changes the art.
Fishing gets separate sky and water images: the model can't be told where the
horizon goes, but the scene's waterline is a fixed fraction of its height.
For the same reason Trash Truck Dash's backdrop is only the skyline above its
horizon: the scene draws the alley to its own vanishing point.
JPEG output: backdrops are opaque, and PNG would be ~4 MB vs ~260 KB.
Toy Dogfight's paddies scroll forever, but the model can't paint a seamless
tile: its bottom band is cross-faded into its top, so stacked copies meet
without a seam.

    python3 tools/make_backgrounds.py [name ...]
"""
import os
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image

# Relative to this script, so a git worktree writes into its own checkout.
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../SmallGame/Resources/Backgrounds/")
MODEL = "/Users/ricky/git/mlx-dir/models/AbstractFramework/z-image-turbo-8bit"
STEPS = 8

FLAT = "flat vector illustration mobile game background"
TAIL = ("simple clean shapes, soft gradients, subtle texture, muted low-contrast colors, "
        "calm uncluttered center area for gameplay, no characters, no people, no animals, "
        "no text, no logo, no UI")

# name: (width, height, seed, prompt)
BACKDROPS = {
    "bg_tower": (768, 1664, 5,
                 ("portrait, open night sky high above the city, deep indigo at the top fading to "
                  "violet at the bottom, crescent moon in an upper corner, soft layered clouds "
                  "drifting at the left and right edges, tiny stars, low distant city skyline "
                  "silhouette only along the very bottom edge, wide empty sky in the middle, "
                  f"no towers, no tall buildings, {FLAT}, {TAIL}")),
    "bg_shaft": (768, 1664, 11,
                 ("dark underground cave shaft going deep down, rough dark stone walls at the far "
                  "left and right edges, charcoal and deep moss green palette, faint hanging roots, "
                  "a few small glowing teal crystals on the walls, center mostly empty dark space, "
                  f"{FLAT}, portrait, {TAIL}")),
    "bg_snowball": (768, 1664, 42,
                    ("snowy winter field in daytime, pale icy blue sky, row of snow covered pine "
                     "trees and soft hills along the upper quarter, wide flat open snow field below, "
                     f"gentle falling snowflakes, pastel palette, {FLAT}, portrait, {TAIL}")),
    "bg_fishing_sky": (1024, 576, 11,
                       ("landscape, bright daytime sky over a calm sea, soft light blue gradient, "
                        "a few fluffy white clouds, small distant green islands sitting on the "
                        f"horizon along the very bottom edge, {FLAT}, {TAIL}")),
    "bg_fishing_water": (768, 1200, 42,
                         ("portrait, underwater view of a calm tropical sea from surface to sandy "
                          "sea floor, gentle wavy water surface along the very top edge, sunlight "
                          "rays from the top, blue gradient getting darker downward, seaweed and "
                          "coral silhouettes only along the bottom edge, a few tiny bubbles, "
                          f"{FLAT}, {TAIL}")),
    "bg_defense": (768, 1664, 2,
                   ("portrait, top-down view of a sunny elementary schoolyard lawn, soft bright "
                    "grass with a faint mowing texture, a strip of red running track along the very "
                    "top edge, a few tiny white flowers and pebbles near the left and right edges, "
                    f"wide open empty lawn in the middle, {FLAT}, {TAIL}")),
    "bg_swarm": (768, 1664, 2,
                 ("portrait, top-down view of a grassy park field on a summer evening, dusky blue "
                  "green grass, a few small bushes and stones along the edges, soft warm glow of "
                  "street lamps in the corners, wide open empty grass in the middle, "
                  f"{FLAT}, {TAIL}")),
    "bg_raid": (768, 1664, 3,
                ("portrait, top-down aerial view of Taiwanese countryside seen from high above, "
                 "patchwork of rice paddies in soft green and golden yellow, thin dirt paths between "
                 "the fields, a small winding river, a few tiny red brick farmhouses and metal roof "
                 "sheds near the left and right edges, wide open fields in the middle, "
                 f"{FLAT}, {TAIL}")),
    "bg_lab": (768, 1664, 1,
               ("portrait, inside a Taiwanese elementary school science classroom in the evening, a dark "
                "green chalkboard across the upper part with faint chalk sketches of flasks and molecules, "
                "a long wooden lab bench along the very bottom edge, wooden shelves with glass beakers and "
                "jars at the far left and right edges, deep teal and warm wood palette, dim calm lighting, "
                f"wide empty dark wall in the middle, {FLAT}, {TAIL}")),
    "bg_train": (768, 1664, 1,
                 ("portrait, top-down aerial view of a Taiwanese sugar cane plantation in the afternoon, "
                  "dense rows of tall purple-red sugarcane with long leaves along the left, right, top "
                  "and bottom edges, narrow raised earth ridges between the rows, a wide flat empty "
                  "patch of bare light brown dirt filling the middle, warm earthy palette, "
                  f"{FLAT}, {TAIL}")),
    "bg_sweets": (768, 1664, 1,
                  ("portrait, inside an old Taiwanese neighborhood candy shop, wooden shelves lined with "
                   "round glass candy jars at the far left and right edges, a worn wooden shop counter "
                   "along the very bottom edge, a few round paper lanterns hanging along the top edge, "
                   "no signs, warm wood brown and soft cream palette with red accents, cozy afternoon light, "
                   f"wide empty plain cream wall in the middle, {FLAT}, {TAIL}")),
    "bg_fruit": (768, 1664, 1,
                 ("portrait, a Taiwanese market fruit stall in warm afternoon light, a red and white striped "
                  "canopy along the very top edge, wooden crates and bamboo baskets heaped with colorful "
                  "tropical fruit along the very bottom edge, hanging bunches of bananas at the far left and "
                  "right edges, warm cream and soft orange palette, wide empty pale wooden wall in the "
                  f"middle, {FLAT}, {TAIL}")),
    "bg_dash": (1024, 832, 1,
                ("landscape, the skyline above a narrow Taiwanese alley at dusk, glowing orange and pink "
                 "sunset sky fading to purple at the top, dark silhouettes of old apartment rooftops with "
                 "corrugated sheet metal add-ons and water tanks along the left and right edges, a few "
                 "blank vertical shop signboards, black power lines sagging across the sky, the rooftops "
                 f"meeting a dark street level along the very bottom edge, {FLAT}, {TAIL}")),
    # Box Battle draws its own graph paper over the middle (the grid has to
    # line up with the dots); this is the desk around it.
    "bg_boxes": (768, 1664, 3,
                 ("portrait, top-down view of a wooden school desk at recess, an open math exercise book lying flat "
                  "in the middle with plain cream graph paper and faint light blue square grid lines, a pencil case "
                  "and a pink eraser near the top edge, a few colored pencils along the left and right edges, warm "
                  "honey wood and soft cream palette, wide empty plain graph paper in the middle, no writing, no "
                  f"letters, no numbers, {FLAT}, {TAIL}")),
    # The model can't write real letters, and fake ones jar in a spelling
    # game: the board and the pages are asked for blank three ways over.
    "bg_words": (768, 1664, 1,
                 ("portrait, a Taiwanese elementary school English classroom in soft afternoon light, the bottom "
                  "part of a clean empty dark green chalkboard with a wooden chalk ledge across the upper part, a "
                  "few pieces of white chalk and a felt eraser on the ledge, below it a light wooden school desk "
                  "top filling the lower part, an open blank exercise book with faint ruled lines lying on the "
                  "desk near the bottom edge, a yellow pencil and a pink eraser beside it, the chalkboard and the "
                  "pages completely blank with nothing written, no letters, no words, no writing, warm wood and "
                  f"deep green palette, {FLAT}, {TAIL}")),
    # Idiom Cross draws its own green-grid paper over the middle; this is the
    # desk around it. Fake Han characters would jar as much as fake letters.
    "bg_idioms": (768, 1664, 3,
                  ("portrait, top-down view of a wooden school desk during Chinese class, an open Chinese "
                   "composition exercise book lying flat in the middle with plain cream pages and faint green "
                   "square grid boxes, a calligraphy brush resting on a small black inkstone near the top edge, "
                   "a folded white cloth and a few pencils along the left and right edges, warm honey wood and "
                   "soft cream palette with muted green accents, wide empty blank grid paper in the middle, the "
                   "pages completely blank with nothing written, no writing, no letters, no numbers, "
                   f"{FLAT}, {TAIL}")),
    # Lucky Doubles draws its own board of envelopes over the middle; this is
    # the New Year table around it. Couplets and blessings would bring fake
    # Han characters, so the props are ones that carry no writing.
    "bg_envelopes": (768, 1664, 1,
                     ("portrait, top-down view of a square wooden Eight Immortals table at Lunar New Year, "
                      "covered with a plain bright red tablecloth, a round red lacquer candy box, a few "
                      "mandarin oranges with green leaves and small heaps of melon seeds near the left, right, "
                      "top and bottom edges, warm festive red and gold palette, wide empty plain red "
                      "tablecloth in the middle, nothing written anywhere, no writing, no characters, no "
                      f"letters, no numbers, {FLAT}, {TAIL}")),
    # Number Place draws its own worksheet and grid over the middle; this is
    # the desk and the clipboard around it. Any digit the model painted would
    # read as part of the puzzle, so the board is asked for empty.
    "bg_sudoku": (768, 1664, 1,
                  ("portrait, top-down view of a wooden school desk during math class, a large plain light brown "
                   "hardboard clipboard lying flat in the middle with a silver metal clip at its top edge, the "
                   "clipboard completely empty with no paper on it, a red ballpoint pen and a white rectangular "
                   "eraser near the bottom edge, a few pencils and a plastic ruler along the left and right edges, "
                   "warm honey wood and soft beige palette, nothing written anywhere, no writing, no letters, no "
                   f"numbers, no grid, {FLAT}, {TAIL}")),
    # Five in a Row draws its own wooden board over the middle (the grid has
    # to line up with the stones); this is the temple square around it. A
    # temple invites a name board and couplets, so writing is ruled out by
    # name.
    "bg_gomoku": (768, 1664, 4,
                  ("portrait, top-down view of a big round grey granite stone table in the cool shade of an old banyan "
                   "tree in a Taiwanese temple square, dappled sunlight and soft leaf shadows on the stone, a small "
                   "clay teapot, two tiny tea cups and a round palm leaf fan near the top edge of the table, round "
                   "stone stools at the bottom edge, red lacquered temple pillars and grey roof tiles along the far "
                   "left and right edges, hanging banyan aerial roots along the very top edge, muted green, warm "
                   "grey and temple red palette, wide empty plain stone table top in the middle, no plaques, no "
                   "signs, no couplets, no calligraphy, no writing, no letters, no characters, "
                   f"{FLAT}, {TAIL}")),
    # Island Tycoon draws its own 8x8 ring of tiles over the middle; around
    # it is open coastal water seen from above, so the board reads as the
    # island. A coast invites harbor signs and boat names: writing is ruled
    # out by name.
    "bg_island": (768, 1664, 1,
                  ("portrait, top-down aerial view of calm clear turquoise sea off a Taiwanese coast, soft white "
                   "wave foam lines, a strip of pale sandy beach and dark rocks along the far left and right "
                   "edges, two tiny fishing boats and a small white lighthouse near the top edge, a few small "
                   "clouds casting soft shadows near the bottom edge, muted teal, sea blue and warm sand palette, "
                   "wide empty plain calm water in the middle, no signs, no buoys with numbers, no writing, no "
                   f"letters, no characters, {FLAT}, {TAIL}")),

    # Scout Camp's ground and stream are textures, not backdrops: the scene
    # repeats them across a 40x40 map under a scrolling camera, so both are
    # made seamless both ways (TILES_2D) and asked for even, objectless.
    "bg_camp": (768, 768, 1,
                ("top-down view straight down onto a soft meadow lawn, short even green grass with gentle "
                 "lighter and darker patches, a few tiny clover leaves and tiny white flowers scattered evenly, "
                 "uniform all over like a repeating ground texture, no paths, no stones, no trees, no objects, "
                 f"{FLAT}, {TAIL}")),
    "bg_camp_water": (768, 768, 1,
                      ("top-down view straight down onto the water surface of a shallow clear mountain stream, "
                       "even teal blue water with soft wavy ripples and small pale light glints, uniform all over "
                       "like a repeating water texture, no banks, no stones, no plants, no objects, "
                       f"{FLAT}, {TAIL}")),
    # Typhoon Escape: the floor the kid is on, behind a board of tiles —
    # living room, bedroom, rooftop shack, then round again. The storm is at
    # the window along the top; the wall the board covers is left plain.
    "bg_flood_1f": (768, 1664, 1,
                    ("portrait, inside a Taiwanese apartment living room at night during a typhoon, a wide window "
                     "along the upper part with heavy slanting rain, dark storm clouds and palm trees bending in "
                     "the wind outside, a wooden sofa and a small tea table along the very bottom edge, a boxy old "
                     "television on a low cabinet at the far left edge, a standing lamp glowing warm at the far "
                     "right edge, deep navy blue and warm amber palette, wide empty plain wall in the middle, no "
                     f"calendar, no posters, no writing, {FLAT}, {TAIL}")),
    "bg_flood_2f": (768, 1664, 1,
                    ("portrait, inside a Taiwanese child's bedroom at night during a typhoon, a window along the "
                     "upper part with heavy slanting rain and flashes of lightning in dark storm clouds, a wooden "
                     "bunk bed at the far left edge, a wardrobe at the far right edge, a small desk lamp glowing "
                     "warm, a rug along the very bottom edge, deep indigo and soft warm yellow palette, wide empty "
                     f"plain wall in the middle, no posters, no writing, {FLAT}, {TAIL}")),
    "bg_flood_roof": (768, 1664, 1,
                      ("portrait, inside a Taiwanese rooftop sheet metal shack at night during a typhoon, ribbed "
                       "corrugated metal walls, a small window along the upper part with heavy slanting rain and a "
                       "dark stormy sky, a round steel water tank seen through the window, a few potted plants and "
                       "folded plastic stools along the very bottom edge, a bare light bulb hanging at the top "
                       "glowing warm, slate grey blue and rusty orange palette, wide empty plain metal wall in the "
                       f"middle, no signs, no writing, {FLAT}, {TAIL}")),
    # Beetle Brigade's beetles climb this trunk and the scene scrolls it as
    # they go, so it's cross-faded into a vertical tile like the paddies.
    "bg_beetles": (768, 1664, 4,
                   ("portrait, extreme close-up of rough tree bark filling the entire frame edge to edge, the trunk "
                    "of a huge old camphor tree seen so close that neither side of the trunk is visible, warm brown "
                    "bark with long deep vertical grooves and ridges running straight from top to bottom, small "
                    "patches of soft green moss and pale lichen, warm dappled summer sunlight and soft leaf shadows, "
                    f"no sky, no ground, no branches, no leaves, no insects, no bugs, {FLAT}, {TAIL}")),
    # Puppet Stage plays every screen on this stage: the cards and puppets
    # stand on its empty floor. A temple stage invites a name board and
    # couplets on its pillars, so writing is ruled out by name.
    "bg_puppets": (768, 1664, 1,
                   ("portrait, front view of an ornate Taiwanese temple square glove puppet theater stage at night, "
                    "tall red lacquered pillars along the left and right edges, a carved gold wooden frame along "
                    "the top edge, heavy deep red velvet curtains drawn to both sides, a wide empty dark wooden "
                    "stage in the middle, warm lantern glow, curved temple roof tiles and hanging red lanterns "
                    "above the stage, deep red, gold and dark brown palette, no puppets, no plaques, no signboard, "
                    "no couplets, no calligraphy, no writing, no letters, no characters, "
                    f"{FLAT}, {TAIL}")),
}

# After-School Quest: one area every ten stages, eight in turn. One skeleton
# keeps them a set: night, cozy rather than scary, and an empty stretch of
# floor across the middle where the heroes meet the spirits, seen at a
# child's eye level. Boards and signs invite writing, so it's ruled out.
QUEST_AREA = ("portrait, at a Taiwanese elementary school at night, cute and cozy, not scary, {}, soft "
              "moonlight, a wide empty stretch of floor across the middle of the picture, seen straight on at a "
              "child's eye level, deep blue and purple night palette with warm accents, nothing written anywhere, "
              f"no writing on boards or signs, no letters, {FLAT}, {TAIL}")
BACKDROPS.update({name: (768, 1664, 1, QUEST_AREA.format(text)) for name, text in {
    "bg_quest_classroom": ("a classroom with small wooden desks and chairs pushed against the back wall, a big "
                           "empty green chalkboard, tall windows with moonlight"),
    "bg_quest_corridor": ("a long school corridor with a row of classroom doors and windows along the back wall, "
                          "a stairway at the far end, potted plants"),
    "bg_quest_science": ("a science classroom with lab benches, glass beakers and a small globe on shelves along "
                         "the back wall"),
    "bg_quest_music": ("a music classroom with an upright piano in a corner, music stands, drums and xylophones "
                       "along the back wall"),
    "bg_quest_library": "a school library with tall shelves of colorful books along the back wall, reading tables",
    "bg_quest_playground": ("outdoors, a school sports field with a red running track across the middle, the "
                            "school building and a big banyan tree behind, a full moon and stars"),
    "bg_quest_stage": ("outdoors, a school assembly platform with a flagpole and a small roof at the back, the "
                       "open schoolyard in front, a full moon"),
    "bg_quest_rooftop": ("outdoors on a school rooftop, a low railing along the back, a round water tower, city "
                         "lights and a starry sky beyond"),
}.items()})

# Scrolling backdrops, and the rows cross-faded to make them repeat.
TILES = {"bg_raid"}
TILES.add("bg_beetles")
BLEND = 256
# Repeated in both directions: cross-faded down the rows, then down the columns.
TILES_2D = {"bg_camp", "bg_camp_water"}


def tile_vertically(image):
    """Fade the bottom BLEND rows into the top ones and drop them: the tile's
    last row then runs straight into its own first row when stacked."""
    pixels = np.asarray(image).astype(np.float32)
    cut = pixels.shape[0] - BLEND
    keep = np.linspace(0, 1, BLEND)[:, None, None]
    top = pixels[:BLEND] * keep + pixels[cut:] * (1 - keep)
    return Image.fromarray(np.concatenate([top, pixels[BLEND:cut]]).round().astype(np.uint8))


def generate(name, width, height, seed, prompt):
    with tempfile.TemporaryDirectory() as tmp:
        png = os.path.join(tmp, f"{name}.png")
        subprocess.run(["mlxgen", "generate", "--model", MODEL, "--prompt", prompt,
                        "--steps", str(STEPS), "--seed", str(seed),
                        "--width", str(width), "--height", str(height), "--output", png],
                       check=True)
        image = Image.open(png).convert("RGB")
        if name in TILES:
            image = tile_vertically(image)
        if name in TILES_2D:
            flip = Image.Transpose.TRANSPOSE
            image = tile_vertically(tile_vertically(image).transpose(flip)).transpose(flip)
        image.save(os.path.join(OUT, f"{name}.jpg"), quality=85)


# Capsule Pals: the pet lives on the floor of a child's room (status card
# above, buttons below, so the middle band stays bare floor and wall), and
# fights on a temple-square stage. Posters, calendars and banners invite
# writing, so it's ruled out by name.
BACKDROPS.update({
    "bg_pet": (768, 1664, 1,
               ("portrait, a cozy corner of a Taiwanese child's bedroom in the daytime, a light warm wooden floor "
                "filling the lower half, a pale mint and cream wall, a window with light curtains in the upper "
                "left showing green mountains far away, a small potted plant and a few toy blocks along the very "
                "bottom edge, a wide empty floor in the middle, no posters, no calendar, no books, no writing, "
                f"{FLAT}, {TAIL}")),
    "bg_pet_arena": (768, 1664, 3,
                     ("portrait, a festive Taiwanese temple square at dusk, only the curved swallowtail roof "
                      "ridges of a temple with colorful dragon figurines peeking out behind tall leafy trees in "
                      "the upper third, rows of red lanterns strung across the sky, a big square wooden fighting "
                      "stage with red ropes filling the lower half, its wide flat floor empty, warm orange and "
                      "purple sky, no doors, no gate, no people, no banners, no plaques, no signboard, no "
                      f"couplets, no writing, no letters, {FLAT}, {TAIL}")),
})

# Light the Lanterns: the board lies on the stone slabs of the alley's middle
# stretch, so the walls, windows and moon keep to the top and the edges.
BACKDROPS["bg_prism"] = (768, 1664, 1,
                         ("portrait, a quiet old Taiwanese alley on Mid-Autumn Festival night seen from above at an "
                          "angle, red brick walls with small wooden windows along the far left and right edges, a big "
                          "full moon low in a deep indigo sky along the top edge, a few unlit paper lanterns strung "
                          "across the top, a wide empty stretch of worn grey stone slab pavement filling the middle and "
                          "the bottom, deep indigo, brick red and warm amber palette, no people, no signs, no writing, "
                          f"no letters, {FLAT}, {TAIL}"))


# Paddy Patrol: the fields seen from straight above, empty of any path or
# building; the scene lays the paths, plots and barn over them in code, so a
# path can change without repainting the map.
PADDY_FIELD = ("portrait, a top-down bird's eye view straight from above of {}, like a game map, no path, no road, "
               "no dirt track, no buildings, no houses, no bridge, {}, {}")
BACKDROPS.update({
    "bg_paddy_plain": (768, 1664, 1, PADDY_FIELD.format(
        "green rice paddies on a sunny Taiwanese plain, a patchwork of flooded square rice fields with young green "
        "rice in neat rows", FLAT, TAIL)),
    "bg_paddy_terrace": (768, 1664, 2, PADDY_FIELD.format(
        "terraced rice fields on a Taiwanese hillside, wide stepped bands of green and golden rice running across "
        "the picture, warm afternoon light", FLAT, TAIL)),
    "bg_paddy_river": (768, 1664, 1, PADDY_FIELD.format(
        "rice paddies beside a river in Taiwan, a gentle blue river running across the very top edge with bamboo "
        "on its far bank, green rice fields filling everything below", FLAT, TAIL)),
})


# Alley Whiskers: the maze is drawn over the middle, so only the HUD band at
# the top, a strip below and the edges show. Shop signs invite writing, so
# they're ruled out by name.
BACKDROPS["bg_alley"] = (768, 1664, 1,
                         ("portrait, a quiet old Taiwanese alley at night seen from high above, red brick walls and "
                          "grey clay roof tiles along the left and right edges, green iron window grilles, a few warm "
                          "red paper lanterns, potted plants and an old bicycle, a wide empty stone paved lane down "
                          "the middle, deep indigo night with warm amber lamp light, no shop signs, no signboard, "
                          f"no writing, no letters, {FLAT}, {TAIL}"))

# Masterpiece Jigsaw: a small museum room whose walls the scene hangs the
# paintings on in code, so the walls stay bare. Real paintings in the art would
# clash with the ones the player hangs, so none are drawn.
BACKDROPS["bg_gallery"] = (768, 1664, 1,
                           ("portrait, inside a quiet small art museum room in the evening seen straight on, a tall bare "
                            "wall painted deep bottle green filling almost the whole picture, a thin dark wooden picture "
                            "rail near the top, a polished warm wooden floor and a dark baseboard along the very bottom "
                            "edge, soft warm light pools on the wall, no paintings, no picture frames, no pictures on the "
                            "wall, no posters, no sculptures, no benches, no people, no signs, no writing, no letters, "
                            f"{FLAT}, {TAIL}"))

# Marble Pyramid: the tray or the pyramid sits on the shop counter's bare
# middle, the tray of pieces below it; jars and shelves keep to the top and
# the edges. Shop signs and price tags invite writing, so they're ruled out.
BACKDROPS["bg_marbles"] = (768, 1664, 1,
                           ("portrait, inside an old Taiwanese corner grocery shop in the evening, seen from above the "
                            "counter, glass jars full of colorful candies and glass marbles on dark wooden shelves along "
                            "the top and the left and right edges, a warm hanging lamp glow from the top, a wide empty "
                            "dark wooden counter top filling the middle and the bottom, warm brown, amber and teal "
                            "palette, no people, no shop signs, no price tags, no labels, no writing, no letters, "
                            f"{FLAT}, {TAIL}"))

# Coaster Builder: the 3D block track sits in the middle, so the park keeps to
# the sky and the two far edges; the middle and bottom are a bare pale plaza.
# Signs and banners invite writing, and the game draws the track itself.
BACKDROPS["bg_rails"] = (768, 1664, 1,
                         ("portrait, a sunny children's amusement park seen from above the plaza, bright blue sky with "
                          "a few soft white clouds at the top, a pastel ferris wheel and a merry-go-round far away on "
                          "the left and right edges, strings of small pastel bunting flags and a few balloons near the "
                          "top, a wide empty pale cream paved plaza and light grass filling the middle and the bottom, "
                          "pastel candy colors, mint, butter yellow, strawberry red and sky blue, no roller coaster, "
                          "no rails, no tracks, no people, no signs, no banners, no writing, no letters, no logos, "
                          f"{FLAT}, {TAIL}"))

# Magnet Ball: the ball rolls on a school desk the scene draws over the middle,
# so only the edges show: the desk's wood, the classroom floor beyond it.
# Rulers, books and worksheets invite numbers and writing, so they're ruled out.
BACKDROPS["bg_magnets"] = (768, 1664, 1,
                           ("portrait, a light honey colored wooden school desk top seen from directly above in a sunny "
                            "Taiwanese classroom, smooth wood grain filling the whole picture, soft warm window light "
                            "falling from the upper left, two sharpened colored pencils lying along the very top edge, a "
                            "small green potted cactus in the very bottom right corner, a wide empty desk top in the "
                            "middle, warm honey, cream and soft teal palette, no ruler, no books, no paper, no people, "
                            f"no writing, no letters, no numbers, {FLAT}, {TAIL}"))

# Rooftop Run: only the sky and the far mountains. The scene draws the
# rooftops, the two layers of city silhouettes in front of this and the kite,
# since the roofs are the level and scroll forever; so no buildings here.
BACKDROPS["bg_rooftop"] = (768, 1664, 1,
                           ("portrait, a wide open late afternoon sky over Taipei on a windy day, clear warm blue at "
                            "the top fading to soft peach and golden yellow near the bottom, a few big fluffy white "
                            "clouds drifting across the upper half, a low hazy blue green mountain ridge far away "
                            "along the bottom quarter, no buildings, no rooftops, no city, no kites, no birds, no "
                            f"people, no signs, no writing, no letters, {FLAT}, {TAIL}"))

# Chain Reaction: the pegboard shelf fills the middle, so the classroom keeps to
# the windows at the top and the two edges, a bare wall behind the board and
# a black lab bench under the tray. Daylight, to sit apart from bg_lab's
# evening chalkboard; no blackboard or posters, since they invite writing.
BACKDROPS["bg_machine"] = (768, 1664, 1,
                           ("portrait, inside a sunny old Taiwanese junior high school science room in the morning, "
                            "tall windows with pale blue sky and soft daylight along the top, wooden cabinets with "
                            "glass doors holding glass flasks, beakers and test tube racks at the far left and right "
                            "edges, a wide empty plain cream wall with a mint green lower half filling the middle, "
                            "a long black lab bench top along the very bottom edge, warm cream, mint green, light "
                            "wood and glass blue palette, no people, no blackboard, no posters, no writing, no "
                            f"letters, no labels, {FLAT}, {TAIL}"))
# Pipe Fixer: the scene lays its own tiled roof and pipes over the middle, so
# the rooftop's tanks, railings and the city keep to the top and the edges.
# Signs and laundry with prints invite writing, so they're ruled out.
BACKDROPS["bg_pipes"] = (768, 1664, 1,
                         ("portrait, the flat rooftop of an old Taiwanese apartment building on a sunny afternoon seen "
                          "from above, two round blue plastic water tanks on steel stands and a low concrete parapet "
                          "with a green iron railing along the top edge, distant apartment rooftops and a pale blue sky "
                          "beyond, potted plants and a bamboo laundry pole along the far left and right edges, a wide "
                          "empty floor of square red clay heat insulation tiles filling the middle and the bottom, "
                          "warm brick red, sky blue and concrete grey palette, no people, no signs, no writing, "
                          f"no letters, {FLAT}, {TAIL}"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name in sys.argv[1:] or BACKDROPS:
        width, height, seed, prompt = BACKDROPS[name]
        generate(name, width, height, seed, prompt)
        print(f"  {name}.jpg")
