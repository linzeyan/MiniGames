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

# name: (width, height, seed, prompt)
BACKDROPS = {
    # Up We Go and Down We Go scroll these with the climb (TILES, below): the
    # walls carry the motion at the edges, the middle stays a soft open space
    # behind the platforms the scene draws.
    "bg_tower": (1024, 2224, 1,
                 ("flat 2D cartoon mobile game background, portrait, side view inside a tall old tower at night, "
                  "two straight vertical walls of warm sandstone bricks framing the far left and right edges, each "
                  "about a sixth of the width, the same from top to bottom, small arched windows, wooden beams, "
                  "glowing brass lanterns and climbing green ivy on the walls, the wide middle between the walls "
                  "open to a deep indigo and violet night sky with soft drifting clouds and many small twinkling "
                  "stars, warm orange lantern light against cool night blue, a calm open band of sky along the "
                  "top for the score, flat vector illustration, clean bold shapes, soft cel shading, rich colors, "
                  "not realistic, not 3D, no moon, no battlements, no stairs, no ledges, no platforms, no floor, "
                  "no characters, no people, no animals, no text, no logo, no UI")),
    "bg_shaft": (1024, 2224, 3,
                 ("flat 2D cartoon mobile game background, portrait, side view deep inside a tall vertical "
                  "underground cave shaft, two straight vertical walls of rough layered rock in charcoal, slate "
                  "blue and deep moss green framing the far left and right edges, each about a sixth of the "
                  "width, the same from top to bottom, clusters of glowing teal and violet crystals and hanging "
                  "roots growing flat against the walls, the wide middle a soft open dark space "
                  "with faint glowing dust and a cool blue light from far below, a calm dark band along the top "
                  "for the score, flat vector illustration, clean bold shapes, soft cel shading, rich colors, "
                  "not realistic, not 3D, no ledges, no platforms, no wooden beams, no logs, no shelves, no "
                  "spikes, no ladders, no characters, no people, no animals, no text, no logo, no UI")),
    # Snowball Fight: both squads stand on this snow; the enemies' rows sit at
    # 50-58% of the height, so the field reaches up to a far tree line.
    "bg_snowball": (1024, 2224, 1,
                    ("portrait, a wide snowy field in the mountains seen from a high angle looking across it, deep soft "
                     "snow covering the ground from the bottom edge up to three quarters of the picture, gentle drifts, "
                     "small mounds, scattered footprints and soft blue shadows on the snow, a line of snow covered pine "
                     "trees and a small wooden cabin with a snowy roof across the top fifth, a clear pale winter sky "
                     "above the trees at the very top, bright cold daylight from the upper left, the top band stays "
                     "plain sky and the snow field below stays open, no people, no snowmen, no snow forts, no text, "
                     "flat vector illustration mobile game background, clean shapes, soft cel shading, crisp cold "
                     "colors")),
    # Gone Fishing's sky ends where the water begins: no sea in it, so the
    # scene's wave band is the only horizon (two horizons met here before).
    "bg_fishing_sky": (1280, 720, 1,
                       ("landscape, a bright summer daytime sky over the coast of Taiwan, clear blue deepening toward "
                        "the top, big soft white cumulus clouds, a far green mountainous island coastline with a small "
                        "white lighthouse low along the very bottom edge, the land touching the bottom of the frame, "
                        "no sea, no water, no waves, no boats, no birds, no people, no text, flat vector illustration "
                        "mobile game background, clean shapes, soft cel shading, fresh bright colors")),
    "bg_fishing_water": (1024, 1600, 2,
                         ("portrait, underwater cross-section of a clear tropical sea off Taiwan from just below the "
                          "surface down to the sea floor, bright turquoise at the top deepening to rich deep blue at the "
                          "bottom, soft sunlight rays slanting down from the top, a sandy sea floor with coral, rocks, "
                          "sea grass and shells along the bottom edge, a few small bubbles, open water in the middle, "
                          "no fish, no animals, no divers, no boats, no text, flat vector illustration mobile game "
                          "background, clean shapes, soft cel shading, rich clear colors")),
    # Lunchbox Defense: the scene lays its lane stripes, the hedge strip at
    # the top and the tray at the bottom over this lawn.
    "bg_defense": (1024, 2224, 2,
                   ("portrait, top-down view straight down onto the lawn of a sunny Taiwanese elementary school, bright "
                    "green grass with soft mowed stripes running from top to bottom, small clover patches and a few "
                    "tiny white flowers, a low trimmed hedge and flower beds along the far left and right edges, warm "
                    "wooden decking along the very bottom edge, the grass in the middle evenly lit and open, no "
                    "people, no animals, no insects, no picnic, no lunchbox, no text, flat vector illustration mobile "
                    "game background, clean shapes, soft cel shading, fresh bright colors")),
    # Bug Swarm: the kid runs all over this park, so it has things to run past
    # everywhere, lamplight in the middle too; the HUD band at the top stays dark.
    "bg_swarm": (1024, 2224, 1,
                 ("portrait, top-down view straight down onto a Taiwanese neighborhood park on a summer night, curving "
                  "pale stone footpaths crossing dark blue green lawn, round flower beds, a small sandbox and a slide "
                  "in one corner, a few wooden benches, a little pond at one side, warm yellow pools of light from "
                  "street lamps spread across the whole park including the middle, a few fireflies, deep blue and "
                  "teal night palette with warm amber light, the top band quiet dark grass, no people, no animals, "
                  "no insects, no text, flat vector illustration mobile game background, clean shapes, soft cel "
                  "shading")),
    "bg_raid": (1024, 2224, 1,
                ("portrait, strict top-down orthographic aerial view straight down onto the Taiwanese "
                 "countryside from high above, like a game map, a patchwork of rectangular rice paddies in "
                 "fresh green, deep green and golden yellow, thin pale dirt paths and narrow irrigation "
                 "ditches of blue water between the fields, a few farmhouses with red tiled roofs seen from "
                 "directly above as plain rectangles, round tree canopies seen from directly above as dark "
                 "green blobs with soft shadows, a small winding blue river, every object seen from straight "
                 "above, no horizon, no sky, rich slightly deep colors, flat vector illustration, clean shapes, "
                 "soft cel shading, no people, no animals, no vehicles, no text, no logo, no UI")),
    # Test Tube Sort: the tubes stand in their own racks in front of the
    # chalkboard, so the board is bare; the HUD band at the top is plain wall
    # and the undo/restart buttons sit on the bench edge at the bottom.
    "bg_lab": (1024, 2224, 1,
               ("portrait, inside a Taiwanese elementary school science classroom at dusk seen straight on, a "
                "plain dark teal wall with a row of warm glowing ceiling lamps along the top eighth, kept calm for "
                "the score bar, a wide clean dark green chalkboard with a thin light wooden frame filling the whole "
                "middle from the left edge to the right edge, quiet and blank, only a few tiny faint chalk stars "
                "and bubbles in its four corners, tall wooden cabinets with glass doors holding round flasks, "
                "beakers and a brass microscope only at the far left and right edges, a long honey wooden lab "
                "bench top with a small sink and two little potted plants along the bottom eighth, warm lamp "
                "light from the upper left, rich deep teal, chalkboard green, warm honey wood and soft amber "
                "palette, no test tubes in the middle, no test tube rack, no people, no writing, no letters, "
                "no numbers, flat vector illustration, clean shapes, soft cel shading, subtle paper texture")),
    "bg_train": (1024, 2224, 2,
                 ("portrait, strict top-down aerial view straight down onto the packed dirt loading yard of an "
                  "old Taiwanese sugar mill in warm afternoon light, a wide rectangular yard of light brown "
                  "earth filling almost the whole picture, evenly textured with faint parallel furrows, small "
                  "pebbles, a few dry cane leaves and faint cart ruts, no large objects in the yard, a low "
                  "grassy earth bank framing the yard, beyond the bank narrow strips of tall pale yellow-green "
                  "sugarcane with dry leaves along the very left and right edges, the top eighth of the picture "
                  "a calm band of the long corrugated iron roof of the mill and a few cane tops seen from "
                  "above, flat vector illustration, clean shapes, soft cel shading, warm earthy palette, no "
                  "rails, no train, no people, no animals, no text, no logo, no UI")),
    # Sweet Swap: the tray covers the middle, so the shop frames it: lanterns
    # and a calm wall band above for the HUD, jar shelves at the two edges,
    # the counter with its big jars filling the bottom third under the tray.
    "bg_sweets": (1024, 2224, 1,
                  ("portrait, inside an old Taiwanese neighborhood candy shop in warm late afternoon light seen "
                   "straight on, a dark wooden ceiling beam with a row of glowing round red paper lanterns along "
                   "the very top, under it a calm plain cream plaster wall band kept quiet for the score bar, the "
                   "middle a quiet warm plain wooden wall panel, tall dark wooden shelves crowded with round glass "
                   "candy jars full of colorful lollipops, jelly slices and caramels only along the far left and "
                   "right edges, an old worn wooden shop counter filling the bottom third with big glass jars of "
                   "swirl lollipops and marble soda bottles on top, a small brass bell and a woven bamboo basket "
                   "of wrapped sweets, warm wood brown, cream, cherry red and candy pastel palette, glowing cozy "
                   "light, no signs, no labels, no price tags, no people, no writing, no letters, no numbers, "
                   "flat vector illustration, clean shapes, soft cel shading, subtle paper texture")),
    # Fruit Fusion: the crate fills nearly the whole screen, so only the top
    # quarter and a thin margin show: the stall's canopy and hanging fruit
    # above a calm band for the HUD, and the stall wall behind the crate.
    "bg_fruit": (1024, 2224, 1,
                 ("portrait, a busy Taiwanese traditional market fruit stall in warm afternoon light seen "
                  "straight on, a red and white striped scalloped canvas canopy across the very top, bunches of "
                  "ripe yellow bananas, string bags of oranges and a hanging lamp dangling from the canopy in the "
                  "upper fifth, below them a calm plain pale wooden wall band kept quiet for the score bar, the "
                  "middle and lower part a plain warm wooden plank wall of the stall, stacked bamboo baskets of "
                  "mangoes, guavas and wax apples only at the far left and right edges and the two bottom "
                  "corners, warm cream, tomato red, sunny orange and leafy green palette, lively bright colors, "
                  "no crate in the middle, no signs, no price tags, no people, no writing, no letters, no "
                  "numbers, flat vector illustration, clean shapes, soft cel shading, subtle paper texture")),
    # The scene draws both rows of buildings up to their rooflines, so only
    # the sky between them and the far end of the alley show: no street here.
    "bg_dash": (1216, 992, 1,
                ("landscape, a glowing dusk sky seen down the far end of a narrow Taiwanese old street, a warm "
                 "sunset gradient from golden orange at the bottom through coral pink to deep violet at the top, "
                 "a few soft lit clouds, black power lines sagging across the sky, a low row of distant old "
                 "apartment rooftops with sheet metal add-ons, water tanks on stands and a curved temple roof "
                 "ridge as dark purple silhouettes with a few warm lit windows along the very bottom edge only, "
                 "flat vector illustration, clean shapes, soft cel shading, rich colors, no road, no street, no "
                 "buildings at the left and right edges, no signs, no characters, no people, no text, no logo, "
                 "no UI")),
    # Box Battle lays its own page of graph paper on the middle (the grid has
    # to line up with the dots), so this is the bare desk around it: no
    # notebook, nothing in the middle, the HUD band and the buttons below the
    # page on plain wood.
    "bg_boxes": (1024, 2224, 1,
                 ("portrait, top-down view looking straight down at a light honey wooden school desk at recess, "
                  "smooth wood grain filling the whole picture, warm sunlight from a window falling from the upper "
                  "left with soft leaf shadows, the middle a wide bare empty wooden desk top, a calm plain strip of "
                  "wood along the top eighth for the score bar, a red and blue pencil case, a pink eraser and a "
                  "small pencil sharpener along the top edge just below it, a few colored pencils, a juice box with "
                  "a straw and a couple of glass marbles along the far left and right edges and the bottom corners, "
                  "warm honey wood, cream, cherry red and sky blue palette, rich warm color, no notebook, no book, "
                  "no paper, no ruler, no people, no writing, no letters, no numbers, flat vector illustration, "
                  "clean shapes, soft cel shading, subtle texture")),
    # Letter Cross: one desk surface seen straight down, edge to edge, so the
    # paper cells and the card bank lie on the same wood; the school things
    # keep to the corners, clear of the HUD band and the board. The model
    # can't write real letters, so nothing that carries writing is asked for.
    "bg_words": (1024, 2224, 1,
                 ("portrait, seen from directly above looking straight down, a light maple wooden school desk top "
                  "filling the whole frame edge to edge, no desk edge, no desk legs, no floor, smooth pale wood with "
                  "soft natural grain running from top to bottom, warm afternoon window light from the upper left, "
                  "a soft darker vignette toward the edges, a few small things only in the two bottom corners: a "
                  "short yellow pencil, a pink eraser and two wax crayons in the bottom left corner, a small red "
                  "apple and a sky blue paper clip in the bottom right corner, the top band, the large middle and "
                  "the left and right edges of the picture plain wood with nothing on them, "
                  "warm maple, sky blue and cherry red palette, rich saturated color, flat vector illustration, "
                  "clean shapes, soft cel shading, no paper, no books, no notebook, no chalkboard, no cards, no "
                  "writing, no letters, no numbers")),
    # Idiom Cross: a rosewood study desk seen straight down, edge to edge; the
    # scene's green-ruled cells are the only grid on screen. Nothing lies on
    # the desk: the model put every prop low, behind the character pool.
    # Fake Han characters would jar, so nothing that carries writing is asked for.
    "bg_idioms": (1024, 2224, 1,
                  ("portrait, seen from directly above looking straight down, a bare dark reddish brown rosewood "
                   "study desk top filling the whole frame edge to edge, no desk edge, no desk legs, no floor, "
                   "polished wood with soft long grain running from top to bottom, gentle warm lamp light from the "
                   "upper left, a soft darker vignette toward the edges, an empty clean desk with nothing at all "
                   "on it, warm rosewood and deep cinnabar red palette, rich saturated color, flat vector "
                   "illustration, clean shapes, soft cel shading, no objects, no props, no inkstone, no brush, no "
                   "boxes, no paper, no books, no notebook, no grid, no lines, no writing, no characters, no "
                   "letters, no numbers")),
    # Lucky Doubles: the red New Year tablecloth seen straight down, edge to
    # edge, so the scene's lacquer tray lies flat on it; snacks keep to the
    # corners, clear of the HUD band and the tray. Couplets and blessings
    # would bring fake Han characters, so the props carry no writing.
    "bg_envelopes": (1024, 2224, 1,
                     ("portrait, seen from directly above looking straight down, a bright red Lunar New Year "
                      "tablecloth with a subtle woven damask pattern and soft folds filling the whole frame edge to "
                      "edge, no table edge, no table legs, no floor, a soft darker vignette toward the edges, a few "
                      "small things only in the two bottom corners: a small round red lacquer candy box with gold "
                      "trim and two mandarin oranges with dark leaves in the bottom left corner, a small heap of "
                      "roasted melon seeds, a sprig of pink plum blossoms and a few gold foil coins in the bottom right "
                      "corner, the top band, the large middle and the left and right edges of the picture plain red "
                      "cloth with nothing on them, warm festive crimson, gold and orange palette, "
                      "rich saturated color, soft warm light from the upper left, flat vector illustration, clean "
                      "shapes, soft cel shading, nothing written anywhere, no writing, no characters, no letters, no "
                      "numbers")),
    # Number Place draws the clipboard, its worksheet and the grid itself, so
    # this is only the desk around them: a painted clipboard never lined up
    # with the code's paper. Any digit the model painted would read as part
    # of the puzzle, so writing is ruled out three ways.
    "bg_sudoku": (1024, 2224, 1,
                  ("portrait, top-down view straight from above of a warm honey colored wooden school desk top in a "
                   "sunny Taiwanese classroom, rich wood grain with a few soft knots filling the whole picture, warm "
                   "afternoon window light falling from the upper left with the soft shadow of a window frame across "
                   "the wood, a yellow pencil and a few curled pencil shavings at the far left edge, a small red "
                   "pencil sharpener and a teal paper clip at the far right edge, the top eighth and the whole middle "
                   "of the desk plain quiet wood, warm honey, cream and soft teal palette, flat vector illustration, "
                   "clean shapes, soft cel shading, no clipboard, no paper, no notebook, no book, no grid, no ruler, "
                   "no people, no writing, no letters, no numbers")),
    # Five in a Row: the stone table under the banyan seen straight down, edge
    # to edge, so the scene's wooden board (gomoku_board) lies flat on it in
    # the same view; the tea set and fan keep to the bottom corners. A temple
    # invites a name board and couplets, so writing is ruled out by name.
    "bg_gomoku": (1024, 2224, 1,
                  ("portrait, seen from directly above looking straight down, a smooth light grey granite stone table "
                   "top with fine dark speckles filling the whole frame edge to edge, no table edge, no table legs, "
                   "no ground, dappled sunlight and soft blue grey leaf shadows of a banyan tree falling across the "
                   "stone, a soft darker vignette toward the edges, a few small things only in the two bottom "
                   "corners: a small brown clay teapot and two tiny tea cups in the bottom left corner, a round palm "
                   "leaf fan and two fallen green banyan leaves in the bottom right corner, the top band, the large "
                   "middle and the left and right edges of the picture plain stone with only soft leaf shadow on "
                   "them, cool grey stone, banyan green and warm terracotta palette, rich saturated color, flat vector "
                   "illustration, clean shapes, soft cel shading, no board, no plaques, no signs, no couplets, no "
                   "calligraphy, no writing, no letters, no characters")),
    # Five in a Row's board top: a square of kaya wood the scene clips to a
    # rounded board, rims with an outline and a side edge, and rules with the
    # grid that has to line up with the stones. 1152 px covers the ~380 pt
    # board at 3x.
    "bg_gomoku_board": (1152, 1152, 1,
                        ("seen from directly above looking straight down, a flat surface of warm golden kaya wood "
                         "filling the whole frame edge to edge, natural irregular wood grain with soft growth ring "
                         "figures and gentle color variation, light honey and amber tones, a soft satin sheen, plain "
                         "wood with nothing on it, flat vector illustration, clean shapes, soft cel shading, no lines, "
                         "no grid, no squares, no markings, no stones, no frame, no border, no writing")),
    # Island Tycoon draws its own 8x8 ring of tiles over the middle; around
    # it is open coastal water seen from above, so the board reads as the
    # island. A coast invites harbor signs and boat names: writing is ruled
    # out by name.
    "bg_island": (1024, 2224, 2,
                  ("portrait mobile game background, top-down aerial view of a sunny Taiwanese east coast seen "
                   "straight from above, the top eighth is calm deep blue open sea with soft small waves, below it "
                   "a green mountain headland with a small white lighthouse on a rocky cape and a little fishing "
                   "harbor with three colorful moored fishing boats, the middle half is plain calm clear turquoise "
                   "water with gentle light ripples, the bottom third is a warm golden sandy beach curving across "
                   "the frame with white surf lines, dark volcanic rocks, a few striped beach umbrellas and a red "
                   "lifeguard chair at the far left and right edges, bright turquoise, jade green and warm sand "
                   "palette, sunny and lively, flat vector illustration, clean shapes, soft cel shading, crisp "
                   "details, no people, no signs, no buoys with numbers, no writing, no letters, no logo, no UI")),

    # Scout Camp's ground and stream are textures, not backdrops: the scene
    # repeats them across a 40x40 map under a scrolling camera, so both are
    # made seamless both ways (TILES_2D) and asked for even, objectless.
    "bg_camp": (1280, 1280, 1,
                ("top-down view straight down onto a mountain meadow, short green grass with lighter and darker "
                 "patches, small grass tufts, tiny clover leaves, tiny white and yellow wildflowers and a few "
                 "small fallen leaves scattered evenly, uniform all over like a repeating ground texture, no "
                 "paths, no stones, no trees, no objects, flat vector illustration, clean shapes, soft cel "
                 "shading, fresh green palette, no text")),
    "bg_camp_water": (768, 768, 1,
                      ("top-down view straight down onto the water surface of a shallow clear mountain stream, "
                       "even teal blue water with soft wavy ripples and small pale light glints, uniform all over "
                       "like a repeating water texture, no banks, no stones, no plants, no objects, "
                       "flat vector illustration mobile game background, simple clean shapes, soft gradients, "
                       "subtle texture, muted low-contrast colors, calm uncluttered center area for gameplay, "
                       "no characters, no people, no animals, no text, no logo, no UI")),
    # Typhoon Escape: the floor the kid is on, behind a board of tiles —
    # living room, bedroom, rooftop shack, then round again. The storm is at
    # the window along the top; the wall the board covers is left plain.
    "bg_flood_1f": (1024, 2224, 1,
                    ("portrait mobile game background, inside an old Taiwanese apartment living room at night during "
                     "a typhoon, seen straight from the front, the top eighth is a plain dark navy ceiling with a "
                     "soft round lamp glow, below it a wide aluminium window with heavy slanting rain, dark storm "
                     "clouds and palm trees bending hard in the wind, water streaks on the glass, the middle half "
                     "is a plain warm beige painted wall with a soft lamp-lit gradient, a boxy old television on a "
                     "low wooden cabinet at the far left edge, a standing lamp glowing amber at the far right edge, "
                     "the bottom quarter is a red wooden sofa, a round tea table with a thermos and a tiled floor, "
                     "deep navy blue and warm amber palette, dramatic stormy mood, flat vector illustration, clean "
                     "shapes, soft cel shading, crisp details, no people, no calendar, no posters, no writing, no "
                     "letters, no logo, no UI")),
    "bg_flood_2f": (1024, 2224, 2,
                    ("portrait mobile game background, inside a Taiwanese child's bedroom at night during a typhoon, "
                     "seen straight from the front, the top eighth is a plain dark indigo ceiling, below it a window "
                     "with heavy slanting rain and a bright lightning bolt in dark storm clouds, the middle half is a "
                     "plain pale blue painted wall softly lit by a desk lamp, a wooden bunk bed with a patterned "
                     "quilt at the far left edge, a tall wooden wardrobe at the far right edge, the bottom quarter is "
                     "a wooden floor with a round rug, a toy box and a pair of slippers, deep indigo and soft warm "
                     "yellow palette, dramatic stormy mood, flat vector illustration, clean shapes, soft cel shading, "
                     "crisp details, no people, no posters, no writing, no letters, no logo, no UI")),
    "bg_flood_roof": (1024, 2224, 1,
                      ("portrait mobile game background, inside a Taiwanese rooftop sheet metal shack at night during "
                       "a typhoon, seen straight from the front, the top eighth is plain dark corrugated metal roof "
                       "with a bare light bulb glowing warm, below it a small window with heavy slanting rain, a dark "
                       "stormy sky and a round steel water tank outside, the middle half is a plain ribbed corrugated "
                       "metal wall in slate blue lit warm by the bulb, rusty pipes and a hanging raincoat at the far "
                       "left and right edges, the bottom quarter is a concrete floor with potted plants, a stack of "
                       "red plastic stools and a bucket catching a leak, slate grey blue and rusty orange palette, "
                       "dramatic stormy mood, flat vector illustration, clean shapes, soft cel shading, crisp "
                       "details, no people, no signs, no writing, no letters, no logo, no UI")),
    # Beetle Brigade's beetles climb this trunk and the scene scrolls it as
    # they go, so it's cross-faded into a vertical tile like the paddies.
    "bg_beetles": (1024, 2224, 2,
                   ("portrait mobile game backdrop, extreme close-up of the rough bark of a huge old camphor tree "
                    "filling the whole frame from edge to edge and from top to bottom, so close that neither side of "
                    "the trunk shows, rich warm brown bark with long deep dark vertical fissures and raised ridges "
                    "running straight from top to bottom, thick plates of bark with lighter tan edges, a few "
                    "clumps of bright moss and pale grey green lichen in the fissures, a small dark knot hole low "
                    "on one side, warm dappled summer sunlight with soft round leaf shadows falling across the "
                    "bark, deeper shade along the far left and right edges framing the middle, strong value "
                    "contrast between sunlit ridges and dark grooves, flat vector illustration, clean shapes, "
                    "soft cel shading, crisp detail, no sky, no ground, no branches, no leaves in front, no "
                    "insects, no bugs, no animals, no text, no logo, no UI")),
    # Puppet Stage plays every screen on this stage. The cards sit over the
    # backcloth, the hero stands on the floor about halfway down, and the
    # hand of moves lies over the carved front rail, so those three bands
    # are named; the top band under the HUD is the dark carved frame. A
    # temple stage invites a name board and couplets on its pillars, so
    # writing is ruled out by name.
    "bg_puppets": (1024, 2224, 2,
                   ("portrait mobile game backdrop, straight-on front view of an ornate Taiwanese temple square "
                    "glove puppet theater stage at night filling the whole frame, a dark carved red and gold "
                    "wooden proscenium frame across the top eighth with small carved dragons and clouds, tall "
                    "red lacquered pillars wrapped by carved gold dragons along the far left and right edges, "
                    "heavy deep crimson velvet curtains with gold tassels gathered at both sides, a deep plum "
                    "silk backcloth with faint gold cloud patterns filling the upper middle, a polished dark "
                    "wooden stage floor in gentle perspective about halfway down, the stage's carved red and "
                    "gold front rail with painted panels of peonies and clouds across the lower third, red paper "
                    "lanterns glowing warm in the two top corners, warm lantern light falling from above, rich "
                    "crimson, gold, plum and dark walnut palette, strong contrast between lit gold and deep "
                    "shadow, flat vector illustration, clean shapes, soft cel shading, crisp detail, no puppets, "
                    "no people, no plaques, no signboard, no couplets, no calligraphy, no writing, no letters, "
                    "no characters, no text, no logo, no UI")),
}

# After-School Quest: one area every ten stages, eight in turn. One skeleton
# keeps them a set: night, cozy rather than scary, and a broad stretch of
# floor across the middle where the heroes meet the spirits, seen at a
# child's eye level. Boards and signs invite writing, so it's ruled out.
QUEST_NIGHT = ("portrait mobile game backdrop, at a Taiwanese elementary school at night, cute and cozy, not "
               "scary, {}, a broad open stretch of {} runs across the picture from "
               "about forty to seventy percent down, seen straight on at a child's eye level, the top eighth of "
               "the picture a calm dark band, the moon kept to the right third, soft moonlight and warm lamp "
               "light, deep blue and purple night palette with warm amber accents, rich detail along the back "
               "wall and the edges, clear value contrast between floor and wall, flat vector illustration, clean "
               "shapes, soft cel shading, crisp detail, nothing written anywhere, no writing on boards or signs, "
               "no letters, no characters, no people, no children, no animals, no creatures, no ghosts, no dolls, "
               "no toys, no figures, no text, no logo, no UI")
BACKDROPS.update({name: (1024, 2224, seed, QUEST_NIGHT.format(*text)) for name, (seed, *text) in {
    "bg_quest_classroom": (2, ("a classroom with rows of small wooden desks and chairs pushed against the back wall, "
                            "a green chalkboard wiped clean on the back wall, tall windows with moonlight and "
                            "potted plants on the sills, children's drawings pinned up as plain colored shapes"),
                           "polished wooden classroom floor"),
    "bg_quest_corridor": (1, ("a long open school corridor with a row of green classroom doors and windows along "
                           "the back wall, terrazzo pillars, a stairway at the far end, potted plants and a "
                           "drinking fountain"), "speckled terrazzo corridor floor"),
    "bg_quest_science": (1, ("a science classroom with lab benches along the back wall, shelves of colorful glass "
                          "flasks, a small globe, a model of the solar system hanging from the ceiling"), "grey and white checkered tile floor"),
    "bg_quest_music": (1, ("a music classroom with an upright piano in the left corner, music stands, a drum set "
                        "and xylophones along the back wall, red velvet curtains at the windows"),
                       "warm wooden music room floor"),
    "bg_quest_library": (1, ("a school library with tall shelves of colorful books along the back wall, a reading "
                          "table with a small lamp, a globe on a stand, a ladder against a shelf"),
                         "warm wooden library floor with a long woven rug"),
    "bg_quest_playground": (1, ("outdoors, the school building with lit windows and a big banyan tree behind, a "
                             "jungle gym and a slide at the sides, a full moon and stars"),
                            "red running track and sports field"),
    "bg_quest_stage": (2, ("outdoors, a school assembly platform with a flagpole and a small tiled roof at the "
                        "back, rows of trees and the school building behind, a full moon"),
                       "concrete schoolyard in front of the platform"),
    "bg_quest_rooftop": (1, ("outdoors on a school rooftop, a low railing along the back, a round water tower on "
                          "stilts at one side, city lights and a starry sky beyond"),
                         "grey concrete rooftop floor with painted lines"),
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


SEAM = 96


def cut_vertically(image):
    """Make a texture of separate pieces (bricks, slabs, tiles) repeat downwards. A
    cross-fade shows every piece twice there, so the picture is cut to the length at which
    its rows line up again, along the path where the two ends differ least."""
    pixels = np.asarray(image).astype(np.float32)
    top = pixels[:SEAM]
    best = None
    for length in range(pixels.shape[0] // 2, pixels.shape[0] - SEAM + 1):
        gap = np.abs(top - pixels[length:length + SEAM]).sum(-1)
        cost, steps = gap[:, 0], []
        for x in range(1, gap.shape[1]):
            around = np.stack([np.roll(cost, 1), cost, np.roll(cost, -1)])
            around[0, 0] = around[2, -1] = np.inf
            steps.append(around.argmin(0))
            cost = around.min(0) + gap[:, x]
        if best is None or cost.min() < best[0]:
            best = (cost.min(), length, int(cost.argmin()), steps)
    _, length, row, steps = best
    path = [row]
    for step in reversed(steps):
        path.append(path[-1] + int(step[path[-1]]) - 1)
    keep = np.clip((np.arange(SEAM)[:, None] - np.array(path[::-1])) / 3 + 0.5, 0, 1)[..., None]
    band = top * keep + pixels[length:length + SEAM] * (1 - keep)
    return Image.fromarray(np.concatenate([band, pixels[SEAM:length]]).round().astype(np.uint8))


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
            tile = cut_vertically if name in PIECES else tile_vertically
            image = tile(tile(image).transpose(flip)).transpose(flip)
        image.save(os.path.join(OUT, f"{name}.jpg"), quality=85)


# Capsule Pals: the pet lives on the floor of a child's room (status card
# above, buttons below, so the middle band stays bare floor and wall), and
# fights on a temple-square stage. Posters, calendars and banners invite
# writing, so it's ruled out by name.
BACKDROPS.update({
    "bg_pet": (1024, 2224, 2,
               ("portrait mobile game backdrop, a cozy corner of a Taiwanese child's bedroom on a sunny afternoon "
                "seen straight on, pale mint wallpaper with a tiny cream polka dot pattern on the upper part of "
                "the wall, a wooden window with light lace curtains at the upper left showing green mountains "
                "and a blue sky far away, a small wooden wall shelf at the upper right holding a few little "
                "wooden toys and a potted succulent, a warm honey colored wooden plank floor filling the lower "
                "part of the picture and meeting the wall about two thirds of the way down, a soft round "
                "woven rug on the floor, a small potted plant and a few colorful toy blocks in the bottom "
                "corners, warm sunlight slanting in from the window, the top eighth of the picture a plain "
                "calm strip of wall, flat vector illustration, clean shapes, soft cel shading, crisp detail, "
                "no posters, no calendar, no books, no people, no animals, no writing, no letters, no text, "
                "no logo, no UI")),
    "bg_pet_arena": (1024, 2224, 2,
                     ("portrait mobile game backdrop, a festive Taiwanese temple square at dusk, the curved "
                      "swallowtail roof ridges of a temple decorated with colorful cut porcelain dragons peeking "
                      "out behind tall leafy trees in the upper third, rows of glowing red lanterns strung across "
                      "the sky, a big square wooden fighting stage seen from slightly above filling the lower "
                      "half, its broad flat plank floor ringed by thick red ropes on short posts, the stage's "
                      "front edge about four fifths of the way down, warm orange, pink and purple sunset sky, "
                      "lantern light glowing on the planks, the top eighth of the picture a calm band of sky, "
                      "flat vector illustration, clean shapes, soft cel shading, crisp detail, no doors, no gate, "
                      "no people, no animals, no banners, no plaques, no signboard, no couplets, no writing, no "
                      "letters, no text, no logo, no UI")),
})

# Light the Lanterns: the scene lays its own stone slab board over the middle,
# so the alley keeps to the night sky above the HUD band, the two walls and
# the paving at the bottom; the moon sits off to the right, clear of the
# level plate.
BACKDROPS["bg_prism"] = (1024, 2224, 3,
                         ("portrait, a quiet old Taiwanese alley on Mid-Autumn Festival night seen from above at an "
                          "angle, a deep indigo starry sky along the top eighth with a big glowing full moon in the top "
                          "right corner, red brick walls with small wooden shuttered windows and green iron window "
                          "grilles along the far left and right edges, warm amber light spilling from one window, a "
                          "few potted plants at the foot of the walls, worn grey stone slab paving with moss in the "
                          "cracks filling the middle and the bottom, moonlit cool blue highlights and warm amber "
                          "accents, deep indigo, brick red and warm amber palette, flat vector illustration, clean "
                          "shapes, soft cel shading, no lanterns in the middle, no people, no signs, no writing, "
                          "no letters"))


# Paddy Patrol: the fields seen from straight above, empty of any path or
# building; the scene lays the paths, plots and barn over them in code, so a
# path can change without repainting the map.
PADDY_C = ("the top eighth of the picture a calm even band of fields, the rest evenly detailed with no single big "
           "feature, no path, no road, no dirt track, no buildings, no houses, no bridge, flat vector illustration, "
           "clean shapes, soft cel shading, fresh green and warm earth palette, no people, no animals, no text, no "
           "logo, no UI")
BACKDROPS.update({
    "bg_paddy_plain": (1024, 2224, 2,
                       ("portrait, a top-down bird's eye view straight from above of green rice paddies on a sunny "
                        "Taiwanese plain, like a game map, a patchwork of flooded square rice fields with young green "
                        "rice in neat rows, thin raised earth ridges between the fields, small irrigation ditches of "
                        f"blue water, clumps of tall grass and wildflowers on the ridges, {PADDY_C}")),
    "bg_paddy_terrace": (1024, 2224, 1,
                         ("portrait, a top-down bird's eye view straight from above of terraced rice fields on a "
                          "Taiwanese hillside, like a game map, wide horizontal stepped bands of green and golden rice "
                          "running straight across the picture from edge to edge, curved stone retaining walls between "
                          f"the steps, warm afternoon light, {PADDY_C}")),
    "bg_paddy_river": (1024, 2224, 1,
                       ("portrait, a top-down bird's eye view straight from above of rice paddies beside a river in "
                        "Taiwan, like a game map, a narrow gentle blue river running straight across the whole picture "
                        "from the left edge to the right edge about one fifth of the way down from the top, sandy "
                        "banks with reeds along both banks, green rice fields filling everything below the river and a "
                        f"strip of fields above it, {PADDY_C}")),
})


# Alley Whiskers: the maze is drawn over the middle, so only the HUD band at
# the top, a strip below and the edges show. Shop signs invite writing, so
# they're ruled out by name.
BACKDROPS["bg_alley"] = (1024, 2224, 1,
                         ("portrait mobile game background, an old Taiwanese town at night seen straight down from "
                          "above, top-down bird's eye view like a game map, the top eighth is plain dark grey clay "
                          "roof tiles in shadow, below it rows of grey and terracotta tiled roofs of low red brick "
                          "houses with a string of glowing red paper lanterns across, the middle half is a plain dark "
                          "grey stone paved courtyard, the bottom quarter is more tiled roofs, potted plants, an old "
                          "bicycle and wooden stools along a lane mouth at the far left and right edges, warm amber "
                          "lamp light pools, deep indigo night, brick red and warm amber palette, flat vector "
                          "illustration, clean shapes, soft cel shading, crisp details, no people, no animals, no "
                          "shop signs, no signboard, no writing, no letters, no logo, no UI"))
# Its maze is built from three seamless textures seen straight from above, laid
# 1:1 in code: clay roof tiles on the wall tops, red brick on the faces the
# lane sees, worn stone slabs on the lane.
ALLEY_TEXTURE = ("seen straight down from above, top-down, a seamless repeating game texture, uniform all over, even "
                 "lighting, flat vector illustration, clean shapes, soft cel shading, crisp dark outlines between "
                 "pieces, no objects, no writing, no letters")
BACKDROPS.update({
    "bg_alley_roof": (768, 768, 1, ("rows of curved grey Taiwanese clay roof tiles, overlapping half pipe tiles in "
                                    f"neat columns, cool slate grey with lighter tops, {ALLEY_TEXTURE}")),
    "bg_alley_brick": (768, 768, 1, ("an old red brick wall seen straight from the front, staggered bricks in warm "
                                     f"brick red and rust tones, pale mortar lines, {ALLEY_TEXTURE}")),
    "bg_alley_floor": (768, 768, 1, ("an old lane paved with worn square grey stone slabs of a few sizes, warm beige "
                                     f"grey, dark thin seams, a few small cracks, {ALLEY_TEXTURE}")),
})
TILES_2D.update({"bg_alley_roof", "bg_alley_brick", "bg_alley_floor"})
PIECES = {"bg_alley_roof", "bg_alley_brick", "bg_alley_floor"}

# Masterpiece Jigsaw: one museum wall behind both the scrolling wall of
# paintings and the puzzle frame. The scene hangs the paintings in code, so
# the wall has none; the HUD band at the top is shadowed ceiling, the tray
# covers the wainscot at the bottom.
BACKDROPS["bg_gallery"] = (1024, 2224, 1,
                           ("flat vector illustration mobile game background, clean simple shapes, soft cel shading, "
                            "subtle paper texture, portrait, a museum gallery wall seen straight on and filling the whole "
                            "picture edge to edge, a plain deep bottle green wall with a faint darker green damask "
                            "pattern, a cream crown moulding and a thin brass picture rail across the top eighth, a "
                            "walnut wainscot with simple raised panels across the bottom fifth reaching the bottom edge, "
                            "two warm spotlights at the top throwing soft golden light pools down the wall, darker green "
                            "toward the left and right edges, the wall plain with nothing hanging on it, rich deep jewel "
                            "colors, no paintings, no frames, no floor, no people, no writing"))

# Marble Pyramid: looking down at the shop counter, so the board and the
# pyramid lie on its plank top; the jars keep to a shelf at the top (behind
# the HUD) and the far edges. Signs and price tags invite writing.
BACKDROPS["bg_marbles"] = (1024, 2224, 3,
                           ("flat vector illustration mobile game background, clean simple shapes, soft cel shading, "
                            "subtle paper texture, portrait, top-down view looking straight down from above onto the "
                            "flat wooden counter top of an old corner candy shop in the evening, warm honey brown "
                            "planks with soft wood grain running across, the counter top filling the whole middle and "
                            "the lower two thirds of the picture edge to edge, no front panel, no floor, a dark wooden "
                            "shelf with a row of "
                            "round glass jars of colorful candies and glass marbles across the top fifth in shadow, a "
                            "couple of glass jars at the far left and right edges of the counter, warm lamp glow from the "
                            "top center spreading over the counter, the middle of the counter plain and clear, warm "
                            "brown, amber and teal palette, no people, no signs, no labels, no writing"))

# Coaster Builder: the 3D grass island with the track floats over the
# middle, so the park keeps to a sky band behind the HUD and the far edges;
# the plaza under the island and the tray stays open. The game draws the
# track itself, and signs invite writing.
BACKDROPS["bg_rails"] = (1024, 2224, 1,
                         ("flat vector illustration mobile game background, clean simple shapes, soft cel shading, "
                          "subtle paper texture, portrait, a sunny children's amusement park seen from a high balcony, "
                          "a bright blue sky with soft white clouds across the top quarter, a pastel ferris wheel and a "
                          "striped carousel tent small in the distance at the far left and right of the horizon, "
                          "colorful bunting along the horizon, below it a wide pale cream and soft pink tiled plaza seen "
                          "from above filling the rest of the picture, round flower beds, little trees and a few "
                          "balloons near the left and right edges and the bottom corners, the middle of the plaza open "
                          "and plain, mint, butter yellow, strawberry red and sky blue, no roller coaster, no tracks, "
                          "no people, no writing"))

# Magnet Ball: the scene lays its graph paper over the middle of the desk, so
# only the edges and the bands above and below it show; the HUD band at the
# top stays plain wood. Rulers, books and worksheets invite numbers and
# writing, so they're ruled out.
BACKDROPS["bg_magnets"] = (1024, 2224, 1,
                           ("portrait, a light honey colored wooden school desk top seen from directly above in a sunny "
                            "Taiwanese science classroom, rich smooth wood grain filling the whole picture, warm window "
                            "light falling from the upper left with the soft shadow of a window frame, a few shiny silver "
                            "paper clips and a small red bar magnet near the far left edge, two sharpened colored pencils "
                            "and a small green potted cactus at the far right edge, the top eighth and the whole middle "
                            "of the desk plain quiet wood, warm honey, cream, red and soft teal palette, flat vector "
                            "illustration, clean shapes, soft cel shading, no ruler, no books, no paper, no people, no "
                            "writing, no letters, no numbers"))

# Rooftop Run: only the sky and the far mountains. The scene draws the
# rooftops, the two layers of city silhouettes in front of this and the kite,
# since the roofs are the level and scroll forever; so no buildings here.
BACKDROPS["bg_rooftop"] = (1024, 2224, 2,
                           ("flat 2D cartoon mobile game background, portrait, not realistic, not a photo, a "
                            "bright late afternoon sky over the Taipei basin on a windy day, clear "
                            "saturated blue at the top fading to warm peach and golden yellow near the middle, big "
                            "fluffy white cumulus clouds with soft lilac cel shaded undersides drifting across the "
                            "upper half, two layered blue green mountain ridges of the basin far away across the "
                            "middle of the picture, the nearer ridge darker with soft forest texture, a warm hazy "
                            "glow along the bottom, flat vector illustration, clean shapes, soft cel shading, rich "
                            "colors, no buildings, no rooftops, no city, no towers, no kites, no birds, no people, no "
                            "signs, no writing, no letters, no logo, no UI"))
TILES.update({"bg_tower", "bg_shaft"})

# Chain Reaction: the pegboard shelf fills the middle, so the classroom keeps to
# the windows at the top and the two edges, a bare wall behind the board and
# a black lab bench under the tray. Daylight, to sit apart from bg_lab's
# evening chalkboard; no blackboard or posters, since they invite writing.
BACKDROPS["bg_machine"] = (1024, 2224, 1,
                           ("portrait mobile game background, inside a sunny old Taiwanese junior high school science "
                            "room in the morning, seen straight from the front, the top eighth is a plain pale cream "
                            "ceiling with a long fluorescent light, below it tall wooden framed windows with blue sky, "
                            "green trees and warm sunbeams, tall wooden cabinets with glass doors full of glass flasks, "
                            "beakers and test tube racks at the far left and right edges, the middle half is a plain "
                            "cream wall with a mint green lower half, the bottom quarter is a long glossy black lab "
                            "bench top seen from the front with a brass microscope at the far left and a gas burner "
                            "and a rack of colorful test tubes at the far right, warm cream, mint green, honey wood and "
                            "glass blue palette, bright and cheerful, flat vector illustration, clean shapes, soft cel "
                            "shading, crisp details, no people, no blackboard, no posters, no writing, no letters, no "
                            "labels, no logo, no UI"))
# The pegboard's face, holes drawn over it in code at the cell centers.
BACKDROPS["bg_machine_board"] = (1024, 1600, 1,
                                 ("a flat sheet of light birch plywood seen straight from the front filling the whole "
                                  "frame edge to edge, warm honey beige wood with soft long grain lines and a few "
                                  "small knots, even lighting, flat vector illustration, clean shapes, soft cel "
                                  "shading, no holes, no objects, no frame, no writing, no letters"))
# Pipe Fixer: the scene lays its own tiled roof and pipes over the middle, so
# the sky keeps the HUD band quiet, the rooftop's tanks, railing and the city
# sit just under it and along the edges. Signs and laundry with prints invite
# writing, so they're ruled out.
BACKDROPS["bg_pipes"] = (1024, 2224, 3,
                         ("portrait, the flat rooftop of an old Taiwanese apartment building on a sunny afternoon seen "
                          "from above, a clear soft blue sky with a few small clouds along the top eighth, distant "
                          "apartment rooftops with round blue water tanks on steel stands and a low concrete parapet "
                          "with a green iron railing just below the sky, potted plants, a white styrofoam box of spring "
                          "onions and a bamboo laundry pole along the far left and right edges, square red clay heat "
                          "insulation tiles with grey grout filling the middle and the bottom, warm brick red, sky blue, "
                          "green and concrete grey palette, flat vector illustration, clean shapes, soft cel shading, "
                          "no people, no signs, no writing, no letters"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name in sys.argv[1:] or BACKDROPS:
        width, height, seed, prompt = BACKDROPS[name]
        generate(name, width, height, seed, prompt)
        print(f"  {name}.jpg")
