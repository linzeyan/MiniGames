"""Generate the bug, prop and toy sprites for Lunchbox Defense, Bug Swarm,
Toy Dogfight and Trash Truck Dash, Test Tube Sort's and Letter Cross's menu
icons, Cane Train's engine, car, cane and popsicle, Sweet Swap's sweets, Fruit
Fusion's fruit, Box Battle's red-and-blue pencil menu icon, and Idiom Cross's
brush-and-inkstone menu icon.

Same pipeline as the character stands in make_characters.py: Z-Image-Turbo
paints each sprite alone on flat green (magenta or blue for sprites with green
in them, see SCREEN) and the chroma key cuts it out. Bugs
are drawn walking toward the viewer, which is down the screen in the
defense game — the direction they come from. Toy Dogfight's plane and kite
are drawn from above; the copter, crane and blimp read better from the side.
Cane Train's engine and car are drawn from above, front up, and turned by
the scene; asked for a locomotive "from above" alone, the model draws its
face, so the engine's prompt spells out the roof it should see.
Each sprite is fitted into a square canvas; scenes size the node, so only
the aspect ratio matters. Fruit are fitted body-first instead (fit_round), to
line up with their round physics bodies.

    python3 tools/make_props.py [name ...]
"""
import os
import sys
import tempfile

from PIL import Image

from make_characters import OUT, key, mlxgen

SIZE = 192  # 3x the largest node, a 64 pt defense cell
STYLE = ("single 2D mobile game sprite, centered, flat vector illustration, clean thick dark "
         "outline, simple cel shading, bright friendly colors, solid flat pure green background, "
         "no ground, no shadow, no text")
# Art overhaul, group C (raid, train, camp, paddy). Everything the play layer
# shows from above shares one tail, so outline weight and view agree.
GROUP_C_TOP = ("seen from directly above, strict top-down orthographic view, the same bold dark navy outline "
               "all round, " + STYLE)
# Fruit Fusion's physics bodies are circles: each fruit is a ball seen
# face-on, and fit_round lines its body up with the circle. A short stem
# is fine; a green leaf on the green screen would key out to an outline.
STEM = "a tiny brown stem on top"
FRUIT = ("perfectly round ball shape filling the whole frame, a cute happy face with big shiny black "
         "eyes, rosy cheeks and a small smile, front view")

# Group B's top-down tail: the lawn bugs and the lawn set pieces share one
# camera and one outline, so a defense or swarm screen reads as one picture.
LAWN_TOP = ("seen from above at a steep three-quarter angle, its back and all its legs visible, facing down "
            "toward the viewer, even thick dark brown outline, flat cel shading with one shadow tone, light "
            "from the upper left, " + STYLE)
BUG_TOP = ("top-down view seen from directly above, dorsal view, the body lying flat and pointing straight "
           "down with the head at the bottom of the image, the legs spread out symmetrically on both sides, "
           "two big shiny eyes on top of the head, even thick dark brown outline, flat cel shading with one "
           "shadow tone, light from the upper left, " + STYLE)

# name: (seed, prompt). Nothing green on the green screen: the chroma key
# would cut it out. SCREEN paints those sprites on another color.
PROPS = {
    # Lawn bugs (defense and swarm): seen from above like the lawn they walk
    # on, with the outline weight of the rest of the lawn cast (BUG_TOP).
    "bug_ant": (18, ("a cute chibi cartoon red ant, three round body parts in a row: head, thorax and a big "
                    "round abdomen, exactly six thin jointed legs all attached to the middle body part, three on each "
                    "side, two elbowed antennae, "
                    f"{BUG_TOP}")),
    "bug_roach": (1, ("a cute chibi cartoon brown cockroach, a flat glossy oval chestnut brown body, six spiny "
                      f"jointed legs, three on each side, two long curved antennae, {BUG_TOP}")),
    "bug_beetle": (1, ("a cute chibi cartoon Japanese rhinoceros beetle, kabutomushi, a glossy dark mahogany "
                       "brown shell split down the middle into two wing covers, one very long forked horn reaching "
                       "forward past its head, six short jointed insect legs, three on each side, no ears, no arms, "
                       f"{BUG_TOP}")),
    "bug_mosquito": (1, ("a cute chibi cartoon grey mosquito, a slim striped grey body, two opaque pale grey "
                         "wings spread out to the sides, six long thin striped legs, a long thin needle nose, "
                         f"{BUG_TOP}")),
    "def_piggy": (3, f"a cute pink ceramic piggy bank with a coin slot on its back, {STYLE}"),
    "def_slingshot": (2, ("a wooden Y shaped slingshot standing upright with a red rubber band, "
                          f"{STYLE}")),
    "def_schoolbag": (2, ("a sturdy red elementary school backpack with yellow reflective "
                          f"stripes, standing upright, front view, {STYLE}")),
    "def_firecracker": (2, ("a bundle of red Chinese firecrackers tied together with gold "
                            f"paper and a lit sparkling fuse, {STYLE}")),
    "def_slipper": (3, ("a single blue and white rubber flip flop slipper, top view, sole "
                        f"pointing up, {STYLE}")),
    "item_coin": (3, f"a shiny gold coin, front view, {STYLE}"),
    "item_top": (1, ("a wooden spinning top with red and yellow painted rings, seen from the "
                     f"side, {STYLE}")),
    "item_marble": (2, f"a single clear blue glass marble with a swirl inside, shiny, {STYLE}"),
    "item_swatter": (2, ("an electric mosquito swatter racket with a yellow handle and a "
                         f"crackling blue electric mesh, {STYLE}")),
    "item_shoe": (1, f"a single white and red running sneaker, side view, {STYLE}"),
    "item_bun": (1, f"a fluffy white steamed bun with pleated top, {STYLE}"),
    "toy_plane": (2, ("a cute vintage tin toy propeller airplane, glossy red body, cream wings with "
                      "red tips, a round blue cockpit, a two blade propeller at the nose, small rivets, "
                      f"seen from directly above, top-down view, nose pointing up, wings spread wide, {STYLE}")),
    "toy_copter": (3, ("a toy bamboo-copter, exactly two long flat light tan bamboo propeller blades joined in one "
                       "straight line across the middle, a round glossy red wooden bead hub at the center, "
                       + GROUP_C_TOP)),
    "toy_crane": (3, ("a cute origami paper crane folded from bright red paper, wings spread wide, pointed head and "
                      "tail, crisp paper folds with lighter and darker red facets, " + GROUP_C_TOP)),
    "toy_kite": (3, ("a traditional diamond shaped paper kite with bright red, yellow and blue "
                     f"triangle panels and a short ribbon tail, flat front view, {STYLE}")),
    "toy_blimp": (3, ("a big cute toy remote control blimp airship, silver gray body with red stripes, "
                      f"tail fins and two small side propellers, seen from directly above, top-down view, {STYLE}")),
    "toy_balloon": (1, ("a shiny round yellow toy balloon with a curly string tied to a small wooden "
                        f"crate hanging below, front view, {STYLE}")),
    "lab_rack": (3, ("a small wooden test tube rack holding three glass test tubes filled with bright "
                     f"red, blue and yellow potions, front view, {STYLE}")),
    # Pressed into a tube's mouth once it holds one color; drawn ~60 pt wide.
    "lab_cork": (2, ("one short thick cork bottle stopper standing upright, a squat cylinder a little narrower at "
                     "the bottom, a wide flat round top and a flat bottom, light tan cork with a few darker brown "
                     f"specks, front view, {STYLE}")),
    "train_engine": (5, ("a small boxy diesel sugar cane railway locomotive, only its flat roof visible, a square "
                         "footprint exactly as wide as it is long filling the whole picture, a square red cab roof "
                         "with a round yellow headlamp at the top edge, a short dark grey engine hood with a little "
                         "black exhaust pipe, black grab rails and yellow corner steps along both sides, "
                         + GROUP_C_TOP)),
    "train_car": (1, ("a small square open wooden rail flatcar loaded with a neat bundle of pale yellow-green "
                      "sugarcane stalks lying lengthwise, tied with two straw ropes, brown wooden plank sides, dark "
                      "iron corners, " + GROUP_C_TOP)),
    "item_cane": (1, ("a bundle of five short thick pale yellow-green sugarcane stalks with darker olive joint rings, "
                      "tied with a straw rope, cut ends, no leaves, " + STYLE)),
    "item_popsicle": (1, ("a rectangular red bean ice popsicle on a flat wooden stick, pale lilac ice "
                          f"dotted with dark red beans, front view, {STYLE}")),
    # Sweet Swap's six sweets: a different shape for every color, so the
    # board still reads without telling the colors apart.
    "sweet_red": (1, ("a round red and white swirl lollipop, a perfect flat disc with a bold red and white spiral, "
                      "glossy hard candy with a bright white specular highlight and a soft rim light, a very short "
                      f"white stick at the bottom, front view, {STYLE}")),
    "sweet_orange": (1, ("a thick plump orange jelly candy wedge like a chunky citrus segment, a half moon shape "
                         "almost as tall as it is wide, translucent glowing orange coated in sparkling sugar "
                         f"crystals, glossy highlight, flat edge at the bottom, front view, {STYLE}")),
    "sweet_yellow": (1, ("a single square golden yellow milk caramel candy cube with soft rounded corners, creamy "
                         f"glossy surface with a white highlight, front view, {STYLE}")),
    "sweet_blue": (2, ("a cute chubby bright blue glass Ramune marble soda bottle shaped like a round ball, the "
                       "body a big round glass sphere almost as wide as the whole bottle is tall, a short pinched "
                       "neck with one clear glass marble clearly visible inside it, a small blue cap, glossy glass "
                       f"highlights, tilted slightly to the right, front view, {STYLE}")),
    "sweet_purple": (1, ("a plump glossy purple grape gummy candy shaped like a fat water drop, pointed tip at the "
                         "top, round bottom, translucent with tiny sparkling sugar crystals on its surface and a "
                         f"white highlight, front view, {STYLE}")),
    "sweet_pink": (1, ("a puffy soft pink heart shaped marshmallow candy dusted with fine white powdered sugar, "
                       f"squishy pillowy look with a soft highlight, front view, {STYLE}")),
    "sweet_wrap": (1, ("a shiny white cellophane candy wrapper shaped like a bow tie, twisted ends "
                       f"fanning out to the left and right, empty, front view, {STYLE}")),
    "sweet_bomb": (1, ("a shiny round glass marble with rainbow swirls of red, orange, yellow, blue, "
                       f"purple and pink inside, sparkling, no green, front view, {STYLE}")),
    "sweet_jar": (1, ("a round glass candy jar with a red lid, full of colorful candies: red lollipops, "
                      f"orange jelly slices, yellow caramels and pink hearts, no green, front view, {STYLE}")),
    "fruit_1": (1, f"a single longan fruit with smooth light tan brown skin, no leaves, {FRUIT}, {STYLE}"),
    "fruit_2": (2, f"a single kumquat with glossy bright yellow orange skin and {STEM}, {FRUIT}, {STYLE}"),
    "fruit_3": (2, f"a single lychee with bumpy bright red skin and {STEM}, {FRUIT}, {STYLE}"),
    "fruit_4": (2, ("a single Taiwanese wax apple, a plump bell shape with deep glossy crimson red skin and a "
                    f"small crimped pale calyx at the bottom, {STEM}, {FRUIT}, {STYLE}")),
    "fruit_5": (1, ("a single passion fruit with deep purple skin covered in tiny pale speckles and soft dimples, "
                    f"{STEM}, {FRUIT}, {STYLE}")),
    "fruit_6": (2, f"a single guava with smooth pale light green skin, no leaves, {FRUIT}, {STYLE}"),
    "fruit_7": (2, ("a single ripe Taiwanese Irwin mango, glossy skin blushing from rosy red at the top to sunny "
                    "orange yellow at the bottom with a touch of green near the stem and tiny pale dots, "
                    f"{STEM}, {FRUIT}, {STYLE}")),
    "fruit_8": (2, ("a single dragon fruit with bright magenta pink skin and small green tipped scales "
                    f"lying flat on the skin, {FRUIT}, {STYLE}")),
    "fruit_9": (4, ("a single chubby round pineapple, its body a perfect sphere as wide as it is tall, "
                    f"golden yellow diamond pattern skin, a small short tuft of green leaves on top, {FRUIT}, {STYLE}")),
    "fruit_10": (2, f"a single pomelo with smooth pale yellow green skin, no leaves, {FRUIT}, {STYLE}"),
    "fruit_11": (1, f"a single watermelon with dark green skin and black wavy stripes, {FRUIT}, {STYLE}"),
    "dash_truck": (1, ("the back of a Taiwanese garbage truck seen from directly behind, a boxy yellow "
                       "and white compactor truck with a wide open loading hopper at the back, orange "
                       "warning lights on top, red tail lights, a yellow and black striped bumper, "
                       f"rear view, {STYLE}")),
    "dash_scooter": (1, ("a parked red Taiwanese motor scooter seen from directly in front, front view, "
                         "round headlight, wide handlebars with two mirrors, black seat, standing upright "
                         f"on its kickstand, {STYLE}")),
    "dash_cone": (1, f"an orange traffic cone with two white reflective stripes, front view, {STYLE}"),
    # Clothes at head height with open space below: the runner slides under them.
    "dash_laundry": (4, ("a tall Taiwanese laundry rack: a long horizontal bamboo pole held up high on two "
                         "tall thin metal stands, colorful t-shirts, towels and socks hanging from the top "
                         "of the pole on clothes hangers, empty space below the clothes down to the feet "
                         f"of the stands, front view, {STYLE}")),
    "item_bottle": (1, ("a clear plastic water bottle with a blue screw cap and a blue label, standing "
                        f"upright, front view, {STYLE}")),
    "item_can": (1, f"a silver aluminum soda can with a red label, standing upright, front view, {STYLE}"),
    "dash_pole": (1, ("a tall thin grey concrete utility pole with a wooden crossarm near the top, a grey "
                      "transformer box and black power cables cut short at the sides, the whole pole "
                      f"from its base to its top, front view, {STYLE}")),
    "boxes_pencil": (4, ("a single double ended colored pencil sharpened at both ends, the body painted bright red "
                         "on one half of its length and bright blue on the other half, a red lead tip at the red "
                         f"end and a blue lead tip at the blue end, lying diagonally, {STYLE}")),
    # Box Battle's three computer opponents, classmates in the school's white
    # shirt with a navy collar: faces on the picker cards and in the HUD.
    "boxes_rival_deskmate": (1, ("a cute chibi bust portrait of a cheeky Taiwanese elementary school boy, head and "
                                 "shoulders, messy spiky black hair, a white school shirt with a navy blue collar, a "
                                 "small bandage on one cheek, a big toothy grin with one missing front tooth, front "
                                 f"view, {STYLE}")),
    "boxes_rival_leader": (1, ("a cute chibi bust portrait of a confident Taiwanese elementary school girl, head and "
                               "shoulders, a neat high black ponytail with a red hair tie, a white school shirt with "
                               "a navy blue collar, a plain red armband on her upper arm with nothing written on it, "
                               f"a proud determined smile, front view, {STYLE}")),
    "boxes_rival_tutor": (1, ("a cute chibi bust portrait of a clever Taiwanese elementary school boy, head and "
                              "shoulders, neat side parted black hair, big round black glasses, a white school shirt "
                              "with a navy blue collar, holding up a closed plain blue book beside his face with "
                              f"nothing written on it, a calm knowing smile, front view, {STYLE}")),
    "words_cards": (3, ("a small stack of blank white vocabulary flash cards with a red stripe along the top edge "
                        "of each card, held together by one silver metal binder ring through a hole in the top left "
                        "corner, the cards fanned out slightly, nothing written on the cards, front view, "
                        f"{STYLE}")),
    "idioms_brush": (1, ("a Chinese calligraphy brush with a light bamboo handle and a black ink tipped white "
                         "bristle head resting diagonally across a small round black inkstone, front view, "
                         f"{STYLE}")),
    # Lucky Doubles: one blank envelope the scene tints and writes each
    # amount on (the model can't write the right number), and a fanned
    # stack for the menu. Asked blank several ways over: left to itself the
    # model writes a fake blessing on every envelope.
    "envelope_blank": (2, ("a single blank Chinese red envelope lying flat, a plain portrait rectangle taller "
                           "than wide, front face up, smooth glossy bright red paper with a thin plain gold "
                           "border line around the edge, completely blank, nothing printed on it, no "
                           f"characters, no writing, no symbols, no pattern, front view, {STYLE}")),
    "envelopes_icon": (2, ("a small fanned stack of three blank Chinese red envelopes with thin gold borders, "
                           "a shiny gold coin resting on top, nothing printed on them, no characters, no "
                           f"writing, no symbols, front view, {STYLE}")),
    "sudoku_paper": (4, ("a sheet of white worksheet paper held on a small brown clipboard by a silver metal clip at "
                         "the top, printed on the paper a large square grid of many tiny empty squares like fine "
                         "graph paper, nine rows and nine columns, eighty one small squares divided into nine "
                         "blocks by thicker lines, every square empty, no numbers, no writing, front view, "
                         f"{STYLE}")),
    "gomoku_stones": (2, ("two round wooden go stone bowls side by side with their lids off, the left bowl heaped "
                          "with glossy black stones and the right bowl heaped with glossy white stones, warm honey "
                          f"wood, nothing written on them, front view, {STYLE}")),
    # Island Tycoon's pieces: a head-and-shoulders bust each, popping out of
    # a seat-colored disk about 30 pt across, so a face and one prop must
    # read at that size. Nothing green: the keyer would eat it.
    "island_student": (1, ("a cute chibi bust portrait of a cheerful Taiwanese high school boy, head and "
                           "shoulders, short black hair, white school shirt with a navy blue collar and a "
                           f"navy backpack strap over one shoulder, big friendly smile, front view, {STYLE}")),
    "island_grandma": (1, ("a cute chibi bust portrait of a smiling Taiwanese grandma, head and shoulders, "
                           "curly grey permed hair, round gold rimmed glasses, a purple blouse with small pink "
                           f"flowers, warm kind smile, front view, {STYLE}")),
    "island_taxi": (1, ("a cute chibi bust portrait of a friendly middle aged taxi driver, head and shoulders, "
                        "a bright yellow cap, short black hair, a white polo shirt, a big grin and a thumbs up, "
                        f"front view, {STYLE}")),
    "island_engineer": (1, ("a cute chibi bust portrait of a young engineer, head and shoulders, a white hard "
                            "hat, an orange safety vest with silver reflective stripes over a blue shirt, a "
                            f"pencil behind one ear, confident smile, front view, {STYLE}")),
    "island_sales": (1, ("a cute chibi bust portrait of an eager young salesman, head and shoulders, neatly "
                         "combed black hair, a navy blue suit, a white shirt and a red tie, holding up a "
                         f"smartphone beside his face, big smile, front view, {STYLE}")),
    "island_keeper": (1, ("a cute chibi bust portrait of a kindly old Taiwanese temple caretaker, head and "
                          "shoulders, a short white beard, a dark brown traditional robe with a high collar, "
                          "holding three lit red incense sticks with thin grey smoke, gentle smile, front "
                          f"view, {STYLE}")),
    "island_icon": (21, ("a white die with one red dot on its top face, two dark dots on its left face and three dark dots in "
                        "a diagonal line on its right face, beside it a toy house with a red roof as tall as the die, "
                        "and a short stack of shiny gold coins in front, nothing written on them, front view, "
                        f"{STYLE}")),

    # Scout Camp: everything stands on a top-down grass map, drawn front on
    # like the lawn bugs. Anything leafy goes on magenta (see SCREEN).
    "camp_tree": (1, ("a round fluffy cartoon broadleaf tree, a short thick brown trunk and one big round "
                      f"bushy dark green canopy, no fruit, front view, {STYLE}")),
    "camp_stump": (1, ("a short cut tree stump with pale rings on its flat top and brown bark, front view, "
                       f"{STYLE}")),
    "camp_fruit_tree": (2, ("a small round cartoon fruit tree, a short brown trunk and a round light green "
                            f"canopy dotted with many shiny bright red round fruits, front view, {STYLE}")),
    "camp_fruit_bare": (2, ("a small round cartoon fruit tree, a short brown trunk and a round light green "
                            f"canopy, no fruits, front view, {STYLE}")),
    "camp_rock": (1, f"a medium rounded light grey rock with two small cracks, front view, {STYLE}"),
    "camp_rubble": (1, f"a small low pile of grey gravel and pebbles, front view, {STYLE}"),
    "camp_boulder": (1, ("a huge rounded dark slate grey boulder with deep cracks and a flat top, heavy, "
                         f"front view, {STYLE}")),
    "camp_fire": (1, ("a cozy campfire: crossed brown logs inside a ring of grey stones with bright orange "
                      f"and yellow flames, front view, {STYLE}")),
    "camp_tent": (1, ("a small orange canvas camping tent, a triangle A-frame with the front flaps tied open, "
                      f"guy ropes and wooden pegs, front view, {STYLE}")),
    "camp_workbench": (1, ("a sturdy wooden carpentry workbench with a hand saw, a hammer and a few planks "
                           f"on top, front view, {STYLE}")),
    "camp_fence": (1, ("one short section of rustic wooden fence: two posts and two horizontal rails tied "
                       f"with rope, front view, {STYLE}")),
    "camp_lantern": (1, ("a round red paper lantern glowing warm inside, hanging from a short wooden pole "
                         f"stuck upright, front view, {STYLE}")),
    "camp_scout": (1, ("a cute chibi Taiwanese boy scout with a big head, a wide brim khaki hat, a khaki "
                       "short sleeve uniform shirt with a red neckerchief, brown shorts, white socks, brown "
                       f"boots, a small brown backpack straps, standing, full body, facing the viewer, {STYLE}")),
    "camp_spirit": (2, ("a cute chubby round little forest spirit, a soft translucent pale green jelly body "
                        "like a gummy candy, one big leaf worn as a hat, two tiny stubby arms, big friendly "
                        "shiny black eyes, rosy cheeks, a small happy smile, gentle and not scary, floating, "
                        f"front view, {STYLE}")),
    "camp_wood": (1, f"a small bundle of three chopped brown firewood logs tied with rope, front view, {STYLE}"),
    "camp_stone": (1, f"a small heap of three smooth grey stones, front view, {STYLE}"),
    "camp_berry": (1, ("a small cluster of four round shiny red wild berries on a short brown twig, no "
                       f"leaves, front view, {STYLE}")),
    "camp_icon": (1, ("a small orange camping tent with a little campfire in front of it and one round green "
                      f"tree behind it, front view, {STYLE}")),
    "camp_axe": (1, ("a small wood chopping hatchet with a short honey wooden handle and a shiny steel head, "
                     f"lying diagonally, {STYLE}")),
    "camp_backpack": (1, ("a small brown canvas hiking backpack with a rolled red blanket strapped on top and two "
                          f"side pockets, standing upright, front view, {STYLE}")),
    # Typhoon Escape: five household things the scene sets on tiles of their
    # own color (blue, red, yellow, purple, brown), the two marks stuck on
    # tiles, the three specials, the kid and the menu icon. Packaging is
    # asked for blank: the model writes fake labels on cups and radios.
    "flood_slipper": (1, ("a single blue and white Taiwanese rubber flip flop slipper, top view, toe pointing up, "
                          f"blue straps, white sole, {STYLE}")),
    "flood_umbrella": (2, ("a single open red umbrella with a curved wooden handle, seen from the side at a slight "
                           f"angle, thick dark outline, bold simple shapes, {STYLE}")),
    "flood_candle": (1, ("a single short white wax candle with a bright orange flame standing in a small round "
                         f"brass candle dish, front view, {STYLE}")),
    "flood_noodles": (1, ("a single paper cup of instant noodles with its lid peeled half open, curly yellow noodles "
                          "and a pair of wooden chopsticks sticking out, a plain purple and white cup with no label, "
                          f"nothing written on it, front view, {STYLE}")),
    "flood_radio": (1, ("a small vintage portable transistor radio with a brown wooden case, a round silver speaker "
                        "grille, a tuning dial and a long silver antenna pulled out, nothing written on it, front "
                        f"view, {STYLE}")),
    "flood_stairs": (1, ("a small flight of five light brown wooden stairs going up to the right, side view, "
                         f"{STYLE}")),
    "flood_bucket": (1, f"a red plastic water bucket with a white handle, full of blue water, front view, {STYLE}"),
    "flood_flashlight": (1, ("a single yellow plastic flashlight lying horizontally, its lit lens pointing to the "
                             f"right, side view, {STYLE}")),
    "flood_sandbag": (1, f"a single plump tan burlap sandbag tied at the top with rope, front view, {STYLE}"),
    "flood_pump": (1, ("a small orange electric water pump with a coiled blue hose, nothing written on it, front "
                       f"view, {STYLE}")),
    "flood_kid": (1, ("a cute chibi Taiwanese schoolkid in a bright yellow hooded raincoat and red rain boots, "
                      "holding a small flashlight, a worried brave face, standing, full body from head to boots, "
                      f"facing the viewer, {STYLE}")),
    # The water asked for "up to the windows" came out a thin line at the
    # doorstep; the house is asked for half sunk instead.
    "flood_icon": (1, ("a cute small two story house with a red roof, its whole lower half sunk in deep wavy blue "
                       "flood water, slanting rain drops, a yellow raincoat child waving from the roof, nothing "
                       f"written on it, front view, {STYLE}")),
}

# Beetle Brigade: 25 beetles on one prompt skeleton (side profile facing
# right, the same light, the same chibi build) so five lines of five read as
# one cast; the scene turns them head-up to climb the trunk. The enemies come
# down the trunk, so they're drawn coming toward the viewer, like the
# defense bugs; the bosses face the viewer too, at the top of the screen.
BEETLE = ("a cute chibi cartoon beetle insect: {}, six short stubby legs, side view in full profile facing "
          "right, big round shiny eyes, plump rounded body, soft light from the upper left, " + STYLE)
FOE = ("a cute chibi cartoon {}, crawling toward the viewer, front view, big round shiny eyes, plump "
       "rounded body, soft light from the upper left, " + STYLE)
BEETLES = {
    "beetle_rhino_1": (1, "a small dark brown kabutomushi horned beetle with one short stubby horn on its head"),
    "beetle_rhino_2": (1, ("a glossy chestnut brown Japanese kabutomushi horned beetle with one long forked horn "
                           "curving up from its head and a short horn on its back")),
    "beetle_rhino_3": (1, ("a big glossy dark bronze chalcosoma atlas horned beetle with three long curved "
                           "horns, two from its back and one from its head")),
    "beetle_rhino_4": (1, ("a huge dynastes horned beetle with pale olive yellow wing shells, a black head and a "
                           "very long black horn reaching forward over a second horn")),
    "beetle_rhino_5": (1, ("a majestic kabutomushi horned beetle with a gleaming polished gold shell, a long "
                           "forked golden horn and little sparkles around it")),
    "beetle_stag_1": (1, ("a flat glossy black kuwagata stag beetle with two short wide antler shaped mandibles sticking straight "
                          "out forward from its head, open like a pair of scissors")),
    "beetle_stag_2": (1, ("a reddish brown kuwagata stag beetle with two long curved toothed antler shaped mandibles sticking "
                          "straight out forward from its head, open like a pair of scissors")),
    "beetle_stag_3": (1, ("a kuwagata stag beetle with a black head, bright orange yellow wing shells with black edges "
                          "and two long curved black antler shaped mandibles sticking straight out forward from its "
                          "head, open like a pair of scissors")),
    "beetle_stag_4": (1, ("a big round backed kuwagata stag beetle with dark chestnut wing shells and two thick heavy "
                          "serrated antler shaped mandibles sticking straight out forward from its head, open like a "
                          "pair of scissors")),
    "beetle_stag_5": (1, ("a rainbow kuwagata stag beetle with a shimmering metallic shell of gold, pink and purple and "
                          "two long upturned antler shaped mandibles sticking straight out forward from its head, "
                          "open like a pair of scissors")),
    "beetle_scarab_1": (1, "small round shiny copper brown chafer beetle"),
    "beetle_scarab_2": (1, "round black dung beetle pushing a small round brown ball with its back legs"),
    "beetle_scarab_3": (1, "velvety black flower chafer beetle with small white spots on its back"),
    "beetle_scarab_4": (1, "chafer beetle with a glossy metallic emerald green shell"),
    "beetle_scarab_5": (1, ("long armed chafer beetle with a metallic green back speckled with orange and extremely "
                            "long curved front legs")),
    "beetle_longhorn_1": (1, ("a glossy black longhorn beetle with white spots and two extremely long black and white "
                              "striped antennae, longer than its body, curving back over it")),
    "beetle_longhorn_2": (1, "slender jewel beetle with a shimmering emerald green and copper shell"),
    "beetle_longhorn_3": (2, ("round Pachyrhynchus weevil with a glossy black shell decorated with bright turquoise "
                              "rings and dots, its small head stretched into a very long thin snout like an acorn "
                              "weevil, the snout pointing forward and bending down toward the ground, two tiny "
                              "elbowed antennae sticking out from the middle of the snout, no horn, nothing "
                              "pointing up")),
    "beetle_longhorn_4": (1, ("longhorn beetle with a pale sky blue shell with black bands and long blue and black "
                              "tufted antennae")),
    "beetle_longhorn_5": (1, ("giant king longhorn beetle with a big dark mahogany body, gold trim, strong jaws and "
                              "very long thick antennae")),
    "beetle_glow_1": (1, "round red ladybug with seven black spots"),
    "beetle_glow_2": (1, ("slender firefly beetle with a long narrow flat black body and black wing covers, an "
                          "orange shield over its small black head on the right, two long thin antennae, the "
                          "rear end of its abdomen on the left glowing soft yellow like a lantern, nothing "
                          "glowing at its head")),
    "beetle_glow_3": (1, ("golden tortoise beetle with a clear amber rim around a shiny metallic gold dome "
                          "back")),
    "beetle_glow_4": (1, "net winged beetle with flat bright red veined wing shells and a black head"),
    "beetle_glow_5": (1, ("magical aurora firefly with see-through shimmering pink and blue wings and a big "
                          "glowing pale blue tail lantern")),
}
FOES = {
    "beetles_spider": (1, "fuzzy brown jumping spider with eight legs"),
    "beetles_mantis": (1, "bright green praying mantis raising its two folded front claws"),
    "beetles_centipede": (1, "red and black centipede with many orange legs, curled into an S"),
    "beetles_ant": (1, "black ant with big jaws"),
    "beetles_hornet": (1, ("giant hornet boss with an orange head, a black and yellow striped body, buzzing "
                           "wings and angry eyebrows")),
    "beetles_frog": (1, "big round green tree frog boss sitting with a wide grin and orange toe pads"),
    "beetles_king": (2, ("giant kuwagata stag beetle king boss, two huge long antler shaped serrated mandibles "
                         "sticking straight out forward from its head and open like a pair of scissors, wider than "
                         "its body, a small gold crown between them, a glossy dark mahogany red armored shell with "
                         "gold trim, six strong legs, regal and proud")),
}
PROPS.update({name: (seed, BEETLE.format(text)) for name, (seed, text) in BEETLES.items()})
PROPS.update({name: (seed, FOE.format(text)) for name, (seed, text) in FOES.items()})
# The trunk is seen from straight in front, so a bug on it is seen from
# above: the field draws each beetle dorsal, head up, climbing (_top), and the
# panel and the dex keep the profile above. The foes come down the trunk on
# the same camera, head down, replacing their front views, bosses too. One
# tail for all of them, like group B's BUG_TOP.
BEETLES_TOP = ("top-down view seen from directly above, dorsal view, the body lying flat and pointing straight {} "
               "with the head at the {} of the image, six jointed legs spread out symmetrically, three on each side, "
               "two big round shiny eyes on the head, even thick dark brown outline, flat cel shading with one shadow "
               "tone, light from the upper left, " + STYLE)
BEETLE_TOP_BODY = ("a cute chibi cartoon beetle insect: {}, its two shiny wing covers closed and split down the middle "
                   "of its back, ")
BEETLE_TOP_TEXT = {
    "beetle_rhino_1": ("a small dark brown kabutomushi horned beetle, only one single short thick horn sticking "
                       "straight forward from the middle of the front of its head like a rhinoceros horn, no pincers, "
                       "no mandibles, no side horns"),
    "beetle_rhino_2": ("a glossy chestnut brown Japanese kabutomushi horned beetle, one single long thick horn growing "
                       "straight forward from the middle of its head and forked at the tip like a letter Y, a short "
                       "horn on its back, no pincers, no mandibles"),
    "beetle_rhino_3": ("a big glossy dark bronze chalcosoma atlas horned beetle with three long curved horns reaching "
                       "forward, a long one in the middle from its head and two from its back curving inward beside "
                       "it, no pincers"),
    "beetle_rhino_4": ("a huge dynastes hercules horned beetle with pale olive yellow wing covers, a black head and "
                       "one very long straight black horn reaching forward from its back over a shorter horn from its "
                       "head, no pincers"),
    "beetle_rhino_5": ("a majestic kabutomushi horned beetle with gleaming polished gold wing covers, one single long "
                       "golden horn growing forward from the middle of its head and forked at the tip, no pincers"),
    "beetle_scarab_2": "round black dung beetle with a broad shovel shaped head and spiky front legs",
    "beetle_scarab_5": ("long armed chafer beetle with a metallic green back speckled with orange and extremely long "
                        "curved front legs reaching forward on both sides of its head"),
    "beetle_longhorn_1": ("a glossy black longhorn beetle with white spots and two extremely long black and white "
                          "striped antennae sweeping forward and outward, longer than its body"),
    "beetle_longhorn_4": ("longhorn beetle with a pale sky blue back with black bands and two long blue and black "
                          "tufted antennae sweeping forward and outward"),
    "beetle_longhorn_5": ("giant king longhorn beetle with a big dark mahogany body, gold trim, strong jaws and two "
                          "very long thick antennae sweeping forward and outward"),
    "beetle_glow_2": "firefly with a black body, an orange collar and a softly glowing yellow tail lantern at its rear",
    "beetle_longhorn_3": ("round Pachyrhynchus weevil with a glossy black shell decorated with bright turquoise "
                          "rings and dots, its small head stretched into a very long thin snout like an acorn "
                          "weevil, the snout as thin as a twig and longer than its head, sticking straight forward "
                          "and ending in a tiny pointed tip, two tiny elbowed antennae sticking out sideways from "
                          "the middle of the snout, no horn, no pincers, nothing forked"),
    "beetle_glow_5": ("magical aurora firefly with see-through shimmering pink and blue wings spread out and a big "
                      "glowing pale blue tail lantern at its rear"),
}
# Seeds picked by eye: seed 1 drew the atlas beetle's horns as a stag's
# pincers; the centipede's seed 2 has the longest, clearest legs; the
# mantis's seed 3 keeps spiked claws on the chubby body; the king's seed 2
# left a stray speck beside it.
BEETLE_TOP_SEED = {"beetle_rhino_3": 3, "beetle_longhorn_3": 4, "beetles_centipede": 2, "beetles_hornet": 3,
                   "beetles_frog": 3, "beetles_king": 3, "beetles_mantis": 3}
for _name, (_seed, _text) in BEETLES.items():
    PROPS[f"{_name}_top"] = (BEETLE_TOP_SEED.get(_name, _seed), BEETLE_TOP_BODY.format(BEETLE_TOP_TEXT.get(_name, _text))
                             + BEETLES_TOP.format("up", "top"))
FOE_TOP_TEXT = {
    "beetles_mantis": ("very chubby round baby praying mantis, bright green, a big round head with two huge round "
                       "eyes at the bottom, a short thick chest, right behind the head two thick chunky folded spiky "
                       "front claws reaching down toward the bottom edge on both sides of the head, a fat round leaf "
                       "shaped abdomen at the top as wide as its whole body, four short thick legs, big chibi "
                       "proportions"),
    "beetles_centipede": ("short chubby red and black centipede with five big wide round segments, each segment "
                          "with exactly one pair of long thin orange legs spread far out to its sides, every leg "
                          "clearly apart from the others, a big round red head with two short antennae"),
}
for _name in ("beetles_spider", "beetles_mantis", "beetles_centipede", "beetles_ant"):
    _tail = BEETLES_TOP.format("down", "bottom").replace(
        "six jointed legs spread out symmetrically, three on each side", "all its legs spread out symmetrically")
    PROPS[_name] = (BEETLE_TOP_SEED.get(_name, 1), f"a cute chibi cartoon {FOE_TOP_TEXT.get(_name, FOES[_name][1])}, "
                                                   f"{_tail}")
BOSSES_TOP = {
    "beetles_hornet": ("giant hornet boss with an orange head, a black and yellow striped abdomen, four big "
                       "see-through buzzing wings spread out flat to both sides, angry eyebrows"),
    "beetles_frog": ("big round green tree frog boss crouching flat, a wide grinning mouth, orange toe pads on its "
                     "four splayed feet"),
    "beetles_king": ("giant kuwagata stag beetle king boss crawling downward, two huge long serrated antler shaped "
                     "mandibles reaching down toward the bottom edge of the image, a small gold crown on its head, a "
                     "glossy dark mahogany red armored shell with gold trim, six strong legs"),
}
for _name, _text in BOSSES_TOP.items():
    _tail = BEETLES_TOP.format("down", "bottom")
    if _name == "beetles_frog":
        _tail = _tail.replace("six jointed legs spread out symmetrically, three on each side",
                              "four legs spread out symmetrically, two on each side")
    PROPS[_name] = (BEETLE_TOP_SEED.get(_name, 1), f"a cute chibi cartoon {_text}, {_tail}")
PROPS["beetles_honey"] = (1, ("a single round glossy golden honeydew drop, like a big shiny bead of amber "
                              f"honey with a white highlight, front view, {STYLE}"))
PROPS["beetles_sap"] = (1, ("a single glowing drop of thick orange tree sap shaped like a teardrop, glossy "
                            f"with a white highlight, front view, {STYLE}"))
PROPS["beetles_icon"] = (1, ("a glossy chestnut brown rhinoceros beetle with a long forked horn standing proudly "
                             f"on a short piece of tree branch, side view, {STYLE}"))
# The nest at the foot of the trunk: a painted tree hollow and the egg in it,
# whole and then cracking as the hatch fills.
PROPS["beetles_hollow"] = (1, ("a round dark tree hollow opening in thick brown bark, a rough raised rim of bark around "
                               "it, soft wood fibers and a little moss at its lip, seen straight on, wider than tall, "
                               f"{STYLE}"))
PROPS["beetles_egg"] = (1, f"a single smooth glossy cream white beetle egg, oval, standing upright, {STYLE}")
PROPS["beetles_egg_cracked"] = (1, ("a single glossy cream white beetle egg, oval, standing upright, a zigzag crack "
                                    f"across its middle with a little light shining out, {STYLE}"))

# The blimp boss spans half the screen, 3x of which needs a bigger canvas;
# so do the bigger fruit (the watermelon is 164 pt across on a 393 pt screen),
# the alley's utility poles towering over the runner, and the truck, a menu icon.
CANVAS = {"toy_blimp": 576, "fruit_5": 256, "fruit_6": 256, "fruit_7": 320, "fruit_8": 352, "fruit_9": 384,
          "fruit_10": 448, "fruit_11": 512, "dash_pole": 576, "dash_truck": 384}
# Green fruit go on magenta; the magenta dragon fruit, scaled in green, on blue.
# The prompt's background is swapped to match, so the keyer and the painting agree.
SCREEN = {"fruit_6": "magenta", "fruit_8": "blue", "fruit_9": "magenta", "fruit_10": "magenta",
          "fruit_11": "magenta"}
# Fitted body-first with fit_round; CANVAS is then the canvas width.
ROUND = {f"fruit_{tier}" for tier in range(1, 12)}
# Lucky Doubles' envelope is drawn about 80 pt tall on every cell; 3x of it.
CANVAS["envelope_blank"] = 288
# Scout Camp's leafy trees, the green spirit and the icon's tree key out on magenta.
SCREEN.update({name: "magenta" for name in ("camp_tree", "camp_fruit_tree", "camp_fruit_bare",
                                            "camp_spirit", "camp_icon")})
# Beetle Brigade's bosses fill a third of the screen's width; green beetles,
# the mantis and the frog go on magenta.
CANVAS.update({"beetles_hornet": 384, "beetles_frog": 384, "beetles_king": 384, "beetles_hollow": 288})
SCREEN.update({name: "magenta" for name in ("beetle_scarab_4", "beetle_scarab_5", "beetle_longhorn_2",
                                            "beetle_longhorn_3", "beetles_mantis", "beetles_frog")})
SCREEN.update({f"{name}_top": "magenta" for name in ("beetle_scarab_4", "beetle_scarab_5", "beetle_longhorn_2",
                                                     "beetle_longhorn_3")})

# Puppet Stage: every hero, monster and boss is a glove puppet (布袋戲偶), so
# one shared description keeps the carved heads and the empty cloth bodies
# alike. A glove puppet has no legs; asked for a "character" the model draws
# feet, so the hem is spelled out. Nothing green: the cast is keyed on green.
PUPPET = ("a single traditional Taiwanese budaixi glove puppet held up from below, a carved and painted wooden "
          "head with a glossy lacquered face, an embroidered silk costume over a hollow cloth body, small "
          "carved wooden hands, the long robe flaring out like a bell and ending at the bottom edge of the "
          "puppet with nothing below it, no legs, no trousers, no feet, no shoes, upright, front view, chibi "
          "proportions with a big head")
PROPS.update({
    "puppet_sister": (1, (f"{PUPPET}, a clever young village girl with two black braids tied with red ribbons, "
                          f"a red cotton blouse with small white flowers and a dark blue apron, bright eyes and a "
                          f"sly smile, {STYLE}")),
    "puppet_liao": (1, (f"{PUPPET}, a dashing folk hero gentleman thief with a cheeky grin, a black head wrap, "
                        f"a short black jacket with white frog buttons and a red sash, holding a folded paper "
                        f"fan, {STYLE}")),
    "puppet_swallow": (1, (f"{PUPPET}, a young swordswoman heroine with a calm brave face, hair in a high bun "
                           f"with a silver pin, a light blue and white silk robe embroidered with a black "
                           f"swallow, holding a slim straight sword, {STYLE}")),
    "puppets_staff": (1, ("a long dry golden tan bamboo staff with clear segment joints, its grip wrapped in red "
                          f"cord, lying diagonally, one single staff, {STYLE}")),
    "puppets_cleaver": (1, ("a wide rectangular Chinese chopping cleaver knife with a shiny steel blade and a dark "
                            f"wooden handle bound with red cord, lying diagonally, one single cleaver, {STYLE}")),
    "puppets_saber": (3, ("a curved single edged Chinese broadsword dao with a gold ring guard, a red silk tassel "
                          "tied with a short cord to the end of its handle, lying diagonally, one single saber in one "
                          f"piece, {STYLE}")),
    "puppets_sword": (1, ("a precious straight double edged Chinese jian sword with an ornate gold hilt set with a "
                          "red gem, a long gold silk tassel, a gleaming silver blade with a soft glow, lying "
                          f"diagonally, one single sword, {STYLE}")),
    "puppets_herb": (1, ("a small bundle of dried medicinal herbs, roots and leaves tied with red string on a folded "
                         f"brown paper wrapper, {STYLE}")),
    "puppets_salve": (1, ("a small round blue and white porcelain medicine jar with a red cloth lid tied with string, "
                          f"a golden ointment glowing at its rim, front view, {STYLE}")),
    "puppets_ingot": (1, f"a shiny silver ingot, a boat shaped yuanbao, {STYLE}"),
    "puppets_icon": (2, ("a miniature Taiwanese glove puppet theater stage, a carved red and gold wooden frame "
                         "with deep red curtains, two colorful glove puppets with big painted heads and silk "
                         "robes fighting on its stage, a hero with a sword and a villain, no plaques, no "
                         f"signboard, no writing, no characters, front view, {STYLE}")),
})
# The heroes and the bosses stand 150-170 pt tall on the stage; drawn at 320.
for _name in ("puppet_sister", "puppet_liao", "puppet_swallow", "puppets_icon"):
    CANVAS[_name] = 320
SCREEN.update({"puppets_herb": "magenta"})

# Action poses for the three heroes: the stand's prompt on the same seed with
# only the pose changed, so the model keeps the same carved head and costume.
PUPPET_HEROES = {
    "sister": "a clever young village girl with two black braids tied with red ribbons, a red cotton blouse with "
              "small white flowers and a dark blue apron, bright eyes",
    "liao": "a dashing folk hero gentleman thief, a black head wrap, a short black jacket with white frog buttons "
            "and a red sash, holding a folded paper fan",
    "swallow": "a young swordswoman heroine, hair in a high bun with a silver pin, a light blue and white silk "
               "robe embroidered with a black swallow, holding a slim straight sword",
}
PUPPET_POSES = {
    "attack": ("lunging forward to the right in a fierce attack, one arm thrust out striking, the robe swinging "
               "back, a determined shout"),
    "hit": "recoiling backward to the left from a blow, eyes squeezed shut, arms thrown up, the robe flapping",
    "win": "triumphant victory pose, both arms raised high in the air, a big proud grin, the robe flaring",
}
PUPPET_POSE = PUPPET.replace("upright, front view", "{}, three-quarter view")
for _hero, _text in PUPPET_HEROES.items():
    for _pose, _pose_text in PUPPET_POSES.items():
        PROPS[f"puppet_{_hero}_{_pose}"] = (1, f"{PUPPET_POSE.format(_pose_text)}, {_text}, {STYLE}")
        CANVAS[f"puppet_{_hero}_{_pose}"] = 512

# The monsters and bosses face the hero across the stage (the scene mirrors
# them), so each is drawn in a fighting stance turned to the right on the
# heroes' pose skeleton, at the size it stands on the stage: monsters 150 pt,
# bosses 170 pt, 3x of it. Bosses get richer costumes and a bigger presence.
PUPPET_STANCE = "standing in a menacing fighting stance turned to the right, one hand raised threatening, a fierce glare"
PUPPET_FOES = {
    "puppet_fox": (1, ("a sly fox spirit with a carved orange fox head, tall pointed black tipped ears, narrow "
                       "golden eyes and a sly grin, a purple silk robe embroidered with silver clouds, a fluffy "
                       "orange tail curling out from behind the robe")),
    "puppet_snake": (1, ("a snake demon whose carved head is a purple scaly cobra head with a spread hood, slit "
                         "yellow eyes and a forked red tongue, a dark grey robe with a silver scale pattern trim")),
    "puppet_bat": (1, ("a bat demon with a carved dark grey face, big pointed ears, red eyes and two small fangs, "
                       "huge black leathery bat wings spread wide behind it, a dark purple robe")),
    "puppet_ruffian": (1, ("a scruffy street ruffian with messy black hair, a scar across his cheek and a nasty "
                           "smirk, a torn grey vest over a patched white shirt, a rope belt, a fist raised")),
    "puppet_hound": (1, ("a snarling guard dog with a carved brown dog head, bared white teeth, a spiked red "
                         "collar, a brown robe with a black sash, claws out")),
    "puppet_thug": (1, ("a burly bald hired thug with a scowl and thick black eyebrows, a brown sleeveless vest "
                        "showing big arms, wrist wraps and two huge fists raised")),
    "puppet_blade": (1, ("a masked swordsman with a red cloth mask over the lower half of his face and narrow "
                         "eyes, a black hood and black clothes, holding a broad curved saber high")),
    "puppet_spear": (1, ("a wandering spearman with a stubbly beard and a bandana, an orange robe with a brown "
                         "belt, holding a long spear with a red tassel pointed forward")),
    "puppet_imp": (1, ("the mountain goblin boss, a carved bright red face with blue striped cheeks like a "
                       "mandrill, wild shaggy brown hair, big yellow teeth and glaring eyes, a cape of big "
                       "leaves over a ragged tan robe, holding a gnarled wooden club")),
    "puppet_black_dog": (1, ("the black dog spirit boss, a carved black wolf dog head with glowing yellow eyes, "
                             "pointed ears and bared fangs, a dark grey and black robe, a broken iron chain hanging "
                             "from an iron collar around its neck")),
    "puppet_tiger_aunt": (1, ("the tiger granny boss, an old granny tiger spirit with an orange striped tiger face, "
                              "long white whiskers and a toothy evil grin, a grey hair bun with a red flower, an old "
                              "woman's dark blue jacket with white embroidery, long tiger claws reaching out")),
    "puppet_croupier": (1, ("the gambling den boss, a fat man with a thin curled mustache, a gold tooth and gold "
                            "rings, a shiny purple silk robe embroidered with gold coins, holding a bamboo dice cup "
                            "up high")),
    "puppet_bully": (1, ("the local bully boss, a hulking man with a big belly, angry thick eyebrows and a red "
                         "bandana, an open black jacket over a white undershirt, cracking his knuckles")),
    "puppet_official": (1, ("the corrupt magistrate boss, an old villain with a white patch painted over his nose "
                            "like an opera clown, a long thin mustache, a black winged official hat and a red "
                            "official robe with a gold square badge, holding a golden abacus")),
    "puppet_monk": (1, ("the wandering monk boss, a big jolly bald monk with round cheeks and a huge grin, a string "
                        "of big wooden prayer beads around his neck, an orange and brown robe, a long wooden monk's "
                        "staff with bronze rings in one hand, no bottle, no jug, no cup")),
    "puppet_bell_blade": (1, ("the bell saber boss, a fierce swordsman with a wide straw hat and a scar across his "
                              "eye, a dark red robe with black armor plates, holding a big saber hung with small "
                              "bronze bells")),
    "puppet_judge": (1, ("the iron faced judge boss, a stern underworld judge with a dark iron grey face, a long "
                         "black beard and fierce red eyebrows, a black official hat with long wings, a dark red "
                         "robe embroidered with gold, holding a giant ink brush like a weapon")),
}
PUPPET_BOSSES = {"puppet_imp", "puppet_black_dog", "puppet_tiger_aunt", "puppet_croupier", "puppet_bully",
                 "puppet_official", "puppet_monk", "puppet_bell_blade", "puppet_judge"}
for _name, (_seed, _text) in PUPPET_FOES.items():
    PROPS[_name] = (_seed, f"{PUPPET_POSE.format(PUPPET_STANCE)}, {_text}, {STYLE}")
    CANVAS[_name] = 512 if _name in PUPPET_BOSSES else 448

# The route map's stops are round carved tokens, the temple sheet gets the
# earth god's shrine, and a won strike leaves a slash trail. Skill cards show
# a vignette of what the move does, one per kind of effect.
PUPPET_TOKEN = ("a round game map token, a thick carved {} lacquered wooden disc with a raised gold rim, on its face "
                "{}, seen straight from the front, no writing, no letters, " + STYLE)
PROPS.update({
    "puppets_node_fight": (1, PUPPET_TOKEN.format("deep red", "two crossed swords with red tassels")),
    "puppets_node_event": (13, PUPPET_TOKEN.format("deep blue", "one open folding paper fan")),
    "puppets_node_temple": (1, PUPPET_TOKEN.format("dark teal", "a small bronze incense burner with three incense "
                                                   "sticks and a curl of smoke")),
    "puppets_node_shop": (1, PUPPET_TOKEN.format("warm gold brown", "a little cloth money pouch and a silver "
                                                 "ingot")),
    "puppets_shrine": (1, ("a small traditional Taiwanese roadside earth god shrine with a curved red tiled roof and "
                           "carved eaves, a kind old white bearded earth god statue in a gold robe seated inside, a "
                           "bronze incense burner with three smoking incense sticks and a plate of oranges in front, "
                           f"no writing, no couplets, no plaques, front view, {STYLE}")),
    "puppets_slash": (1, ("a single sweeping crescent shaped sword slash trail, a bright white and gold core fading "
                          f"to red at its thin tail, glowing, dynamic swoosh, no letters, no characters, {STYLE}")),
})
CANVAS.update({"puppets_shrine": 384})
SCREEN.update({"puppets_node_temple": "magenta"})

# Capsule Pals: every form is a fantasy creature inspired by a Taiwanese
# mountain animal, so one shared description keeps the bodies, eyes and pose
# alike from baby to legend: standing, full body, facing the viewer. Moods
# (happy, sad, asleep, sick) are added by the scene, so the faces stay calm.
CREATURE = ("a cute chibi fantasy creature mascot: {}, standing, full body from head to feet, front view "
            "facing the viewer, big round shiny black eyes with white highlights, a small calm smile, soft "
            "rounded plump body, chubby short limbs, soft light from the upper left, {}")
PETS = {
    "pet_baby": (1, ("a tiny round fluffy cream white puffball baby creature with two tiny leaf sprouts on top "
                     "of its head and little pink paws")),
    "pet_child_calm": (1, ("a small round sky blue fluffy cloud puff creature with little round ears, stubby "
                           "paws and a gentle sleepy smile")),
    "pet_child_wild": (1, ("a small round orange creature with brown tiger stripes, pointy ears, a cheeky grin "
                           "showing one tiny fang and a curly tail, mischievous look")),
    "pet_bear_teen": (1, ("a young Formosan black bear cub creature with fluffy black fur, a cream yellow V "
                          "shaped crescent moon mark on its chest, round ears and chunky paws")),
    "pet_bear_legend": (1, ("a majestic mountain guardian Formosan black bear spirit with thick black fur, a "
                            "glowing golden V shaped crescent moon mark on its chest and a small evergreen "
                            "juniper bonsai tree growing out of its back, strong and proud")),
    "pet_cat_teen": (1, ("a young Taiwan leopard cat kitten creature with grey brown fur covered in black "
                         "spots, two white stripes on its forehead, round ears and a long ringed tail")),
    "pet_cat_legend": (1, ("a mystical leopard cat spirit with golden fur marked with big cloud shaped clouded "
                           "leopard rosettes, a long elegant tail curling into a swirl of white mist, a small "
                           "glowing jade gem on its forehead")),
    "pet_pangolin_teen": (1, ("a young Formosan pangolin creature covered in overlapping brown scales like a "
                              "pinecone, a small pointy pink snout, little claws and a curled tail")),
    "pet_pangolin_legend": (1, ("a mighty pangolin guardian spirit covered in shining golden armor scales with "
                                "glowing amber edges, a crest of small crystal rocks on its head and a big "
                                "curled armored tail")),
    "pet_owl_teen": (1, ("a young collared scops owl owlet creature, round fluffy grey brown feathers, small "
                         "pointed ear tufts, huge round orange eyes and tiny feet")),
    "pet_owl_legend": (1, ("a wise moonlight owl sage spirit with silver and lavender feathers, tall ear tufts, "
                           "a glowing crescent moon mark on its forehead and wings opened a little like a cape")),
    "pet_chicken_teen": (1, ("a goofy plump Taiwanese country chicken chick creature with brown and golden "
                             "feathers, a small floppy red comb, a little orange beak and a silly dopey look")),
    "pet_chicken_legend": (1, ("a proud goofy big rooster hero creature with glossy red and golden feathers, a "
                               "huge red comb, black tail feathers with a blue sheen, a puffed out chest and one "
                               "wing raised like a champion")),
}
PROPS.update({name: (seed, CREATURE.format(text, STYLE)) for name, (seed, text) in PETS.items()})
PROPS.update({
    "pet_egg": (1, ("a big round mystery egg standing upright, a glossy cream white shell with small brown and "
                    f"orange speckles and a tiny golden star mark, no face, front view, {STYLE}")),
    "pet_gacha": (1, ("a vintage red capsule toy vending machine from an old Taiwanese corner shop, a clear "
                      "round dome on top full of colorful plastic capsules, a big silver turn handle and a "
                      f"small chute at the bottom, no stickers, no writing, front view, {STYLE}")),
    "pet_poop": (1, f"a cute cartoon brown swirl of poop shaped like soft serve, glossy, no face, {STYLE}"),
    "pet_food": (1, f"a small blue and white porcelain bowl full of white rice with a fried egg on top, {STYLE}"),
    "pet_snack": (1, ("three little golden brown Taiwanese egg cakes shaped like round puffy bubbles, warm and "
                      f"fluffy, {STYLE}")),
    "pet_syringe": (2, ("one single cute cartoon medicine syringe, only one, with a light blue liquid inside, a "
                        f"white plunger and a short silver needle, lying diagonally, {STYLE}")),
    "pet_house": (1, ("a little pet house made from an open brown corrugated cardboard box with visible flute "
                      "edges and packing tape, its four top flaps sticking up open, a round hole cut in the front "
                      f"as a door, no writing, no labels, no wood, front view, {STYLE}")),
})
# The pet stands about 150 pt tall in the room; 3x of it. Leafy, jade and
# misty forms go on magenta.
CANVAS.update({name: 448 for name in PETS})
CANVAS.update({"pet_egg": 320, "pet_gacha": 384, "pet_house": 384})
SCREEN.update({name: "magenta" for name in ("pet_baby", "pet_bear_legend", "pet_cat_legend")})

# Asleep as a pose: each form's prompt on its own seed with the stance and the
# face changed, so the room shows it sleeping instead of an emoji.
PET_MOODS = {
    "sleep": ("curled up lying on its tummy fast asleep, eyes peacefully closed as gentle curved lines, a tiny "
              "peaceful smile, a little bubble at its nose"),
}
PET_MOOD_TEXT = {
    "pet_bear_teen_sleep": ("curled up lying on its side fast asleep, its belly and chest facing the viewer with "
                            "the cream V shaped crescent moon mark on its chest, eyes peacefully closed as gentle "
                            "curved lines, a tiny peaceful smile, a little bubble at its nose"),
}
PET_MOOD_SEED = {"pet_bear_teen_sleep": 6}
PET_MOOD = CREATURE.replace("standing, ", "{}, ").replace(
    "big round shiny black eyes with white highlights, a small calm smile, ", "")
for _form, (_seed, _text) in PETS.items():
    for _mood, _mood_text in PET_MOODS.items():
        _name = f"{_form}_{_mood}"
        PROPS[_name] = (PET_MOOD_SEED.get(_name, _seed),
                        PET_MOOD.format(_text, PET_MOOD_TEXT.get(_name, _mood_text), STYLE))
        CANVAS[_name] = 448
        if _form in ("pet_baby", "pet_bear_legend", "pet_cat_legend"):
            SCREEN[_name] = "magenta"

# Sick and happy are edits of each form's own stand with Qwen-Image-Edit (see
# EDITS), so the face, markings and colors stay the pet's; a fresh text prompt
# on the same seed drifts (the bear's sleep pose moved its chest moon).
PET_KEEP = ("Keep the exact same creature design, face, colors, markings, thick dark outline and flat vector style. "
            "Full body visible, the same solid flat pure {} background, no ground, no shadow, no text.")
PET_EDITS = {
    "sick": ("Make this same creature look sick with a fever: slumped and droopy, eyes half closed and tired, "
             "two small flat round pink blush spots on its cheeks, two small sweat drops on its forehead, a wobbly "
             "frown, a folded white wet towel lying on top of its head. "),
    "happy": ("Make this same creature overjoyed: hopping up with joy, both arms or wings raised up high, eyes "
              "closed in delight as happy upward curved arcs, a big open mouth smile, rosy cheeks. "),
}
PET_EDIT_SEED = {"pet_baby_happy": 2, "pet_child_calm_happy": 2, "pet_child_wild_happy": 2,
                 "pet_bear_legend_sick": 2, "pet_cat_legend_sick": 2, "pet_owl_legend_happy": 2,
                 "pet_owl_teen_sick": 2, "pet_owl_teen_happy": 2, "pet_cat_teen_happy": 2,
                 "pet_pangolin_teen_happy": 2}
PET_EDIT_KEEP = {
    "pet_cat_teen_happy": "Keep its thin black whiskers, three on each side of its face. ",
    "pet_owl_teen_sick": ("Keep the bright orange ring around each eye exactly as before, even with the eyes half "
                          "closed. "),
    "pet_owl_teen_happy": ("Keep the bright orange ring around each eye exactly as before, even with the eyes "
                           "closed. "),
    "pet_pangolin_teen_happy": ("Keep the same big pinecone of many overlapping brown scales covering its head, "
                                "back and sides, with as many scales as before. "),
    "pet_bear_legend_sick": ("Keep the golden V shaped crescent moon mark on its chest, glowing a little dimmer, "
                             "and keep the small evergreen bonsai tree growing out of its back. "),
}
EDIT_MIRROR = {"pet_bear_legend_sick"}
# name: (source sprite, seed, instruction); drawn on the source's screen color.
EDITS = {}
for _form in PETS:
    for _mood, _mood_text in PET_EDITS.items():
        _screen = SCREEN.get(_form, "green")
        _name = f"{_form}_{_mood}"
        EDITS[_name] = (_form, PET_EDIT_SEED.get(_name, 1),
                        _mood_text + PET_EDIT_KEEP.get(_name, "") + PET_KEEP.format(_screen))
        CANVAS[f"{_form}_{_mood}"] = 448
        SCREEN[f"{_form}_{_mood}"] = _screen

# Care buttons and mood bubbles carry painted icons in the props' sticker style.
PROPS.update({
    "pet_icon_play": (1, f"a small round red and yellow striped toy ball with a white star, {STYLE}"),
    "pet_icon_train": (1, f"a small pair of chunky red cartoon dumbbells crossed, {STYLE}"),
    "pet_icon_clean": (1, ("a small wooden scrub brush with stiff bristles and a heap of white soap foam and "
                           f"shiny bubbles, an object only, no face, no eyes, no character, {STYLE}")),
    "pet_icon_lamp_on": (2, ("a small cute yellow desk lamp switched on, a round bright bulb under its shade and "
                             f"three short thick yellow light rays, front view, {STYLE}")),
    "pet_icon_lamp_off": (2, ("a small cute dark blue desk lamp switched off, a round grey bulb under its shade, "
                              f"front view, one single object, {STYLE}")),
    "pet_mood_sleep": (1, f"a small yellow crescent moon wearing a striped nightcap, two tiny stars, {STYLE}"),
    "pet_mood_sick": (14, ("one single thermometer, a thick rounded white tube with a big round red bulb at the bottom, a "
                          "thick red line rising out of the bulb halfway up the tube, four short dark marks along one "
                          f"side, slightly tilted, {STYLE}")),
    "pet_mood_sad": (1, f"a single big glossy light blue teardrop, {STYLE}"),
    "pet_mood_grumpy": (1, f"a small grey storm cloud with a little zigzag of lightning, {STYLE}"),
})

# After-School Quest: five class leaders on one skeleton (side profile facing
# right, the hero kid's chibi build and school uniform) so they read as one
# class; they stand on the left of the battle and face the monsters coming
# from the right. Monsters and school legends are cute, never scary, and drawn
# turned toward the heroes. The stationery gear are icons; rarity is the
# frame the scene draws around them, so each kind is one sprite.
QUEST_KID = ("a cute chibi cartoon Taiwanese elementary school {}, side view in full profile facing right, full "
             "body from head to shoes, big head, big round shiny eyes, white short sleeve school shirt with a "
             "collar, {}, white socks, black sneakers, soft light from the upper left, nothing written anywhere, "
             + STYLE)
QUEST_MOB = ("a cute chibi cartoon {} that has come alive, a cute face with big round shiny eyes and rosy cheeks "
             "on the object itself, turned to the left, three-quarter view, soft light from the upper left, nothing "
             "written anywhere, " + STYLE)
QUEST_BOSS = ("a cute chibi cartoon {}, a friendly school legend boss, not scary, facing the viewer, big round "
              "shiny eyes, rosy cheeks, soft light from the upper left, nothing written anywhere, " + STYLE)
QUEST_GEAR = ("a single {}, school stationery, game item icon, three-quarter view, soft light from the upper "
              "left, no letters, no numbers, nothing written on it, " + STYLE)
QUEST_HEROES = {
    "quest_hero_sports": (1, ("boy, the class sports captain: a sturdy boy with short spiky black hair and a red "
                              "sweatband on his forehead, holding a big red rubber dodgeball in front of him like "
                              "a shield", "navy blue shorts")),
    "quest_hero_discipline": (1, ("girl, the class discipline officer: a girl with a high black ponytail and a "
                                  "serious little frown, a silver whistle on a red cord around her neck, a plain "
                                  "red armband on her sleeve, one arm pointing forward", "a navy blue pleated skirt")),
    "quest_hero_arts": (3, ("boy, the class art leader: a boy with neat black hair and round glasses, holding up a "
                            "long white chalk stick like a magic wand, a little puff of white chalk dust at its "
                            "tip", "navy blue shorts")),
    "quest_hero_hygiene": (1, ("girl, the class cleaning leader: a girl with two short pigtails and a light blue "
                               "bandana tied over her hair, holding a big straw broom", "a navy blue pleated skirt")),
    "quest_hero_monitor": (1, ("girl, the class president: a confident girl with a neat black bob haircut and a "
                               "plain yellow sash across her chest, holding a small brown clipboard, one hand "
                               "raised", "a navy blue pleated skirt")),
}
QUEST_MOBS = {
    "quest_mob_dust": (1, "fluffy round cloud of white chalk dust with tiny stubby arms"),
    "quest_mob_plane": (1, "folded white paper airplane, blank paper"),
    "quest_mob_sock": (1, "single lost red and white striped sock hopping on its toe"),
    "quest_mob_bento": (1, "round silver metal lunchbox with its lid floating open and a scoop of rice peeking out"),
    "quest_mob_chair": (1, "small wooden school chair walking on its four legs"),
    "quest_mob_boot": (1, "single yellow rubber rain boot hopping along"),
}
QUEST_BOSSES = {
    "quest_boss_homework": (2, "tall wobbly stack of blue school exercise books, the whole stack is the "
                               "character, one big face on the front of the stack, the top book flapping open "
                               "like wings, blank pages"),
    "quest_boss_stairs": (2, "short wooden staircase of five steps seen from the side, the staircase itself is "
                             "the character with no one standing on it, big mischievous eyes and a grin painted "
                             "across the risers, stubby legs under the bottom step"),
    "quest_boss_model": (1, "smiling wooden art class mannequin doll dancing on tiptoe with its arms raised"),
    "quest_boss_piano": (1, "little black upright piano playing itself, its white keys grinning like teeth, "
                            "music notes floating around it"),
    "quest_boss_portrait": (12, "framed painting of a curly haired old music teacher in a gold frame, his eyes "
                               "glancing sideways, a plain dark red canvas behind him filling the whole frame"),
    "quest_boss_shadow": (1, "dark navy blue shadow kid running fast, made of soft shadow, glowing white eyes"),
    "quest_boss_statue": (1, "small bronze statue of a kind middle aged cartoon school headmaster with round "
                             "glasses, a neat comb over and a suit with a bow tie, holding a long pointer stick, "
                             "stepping off its stone pedestal, the whole statue cast in shiny bronze, a made up "
                             "cartoon person, not any real person"),
    "quest_boss_tank": (1, "round light blue metal water tank standing on four thin metal legs like a rooftop "
                           "water tower, a cute face on the tank singing with its mouth open, music notes around it"),
}
QUEST_GEARS = {
    "quest_gear_ruler": (1, "wooden ruler with plain tick marks"),
    "quest_gear_compass": (1, "metal drawing compass with a pencil leg"),
    "quest_gear_protractor": (1, "clear light blue plastic half circle protractor with plain tick marks"),
    "quest_gear_setsquare": (1, "clear orange plastic triangle set square"),
    "quest_gear_stapler": (1, "red stapler"),
    "quest_gear_marker": (1, "bundle of three markers, red, blue and yellow"),
    "quest_gear_pencilcase": (1, "shiny blue tin pencil case with a little cartoon rocket painted on its lid"),
    "quest_gear_pad": (22, "thin flat rectangular pink plastic writing board with rounded corners, a yellow star and two small white "
                          "clouds printed in its middle"),
    "quest_gear_eraser": (13, "chunky white rectangular eraser with a wide blue paper band around its middle, both white ends "
                             "showing"),
    "quest_gear_dictionary": (1, "thick red dictionary book with a gold spine"),
    "quest_gear_glue": (1, "small bottle of white school glue with an orange cap"),
    "quest_gear_sharpener": (1, "small silver metal pencil sharpener with curly wood shavings"),
}
PROPS.update({name: (seed, QUEST_KID.format(*text)) for name, (seed, text) in QUEST_HEROES.items()})
PROPS.update({name: (seed, QUEST_MOB.format(text)) for name, (seed, text) in QUEST_MOBS.items()})
PROPS.update({name: (seed, QUEST_BOSS.format(text)) for name, (seed, text) in QUEST_BOSSES.items()})
PROPS.update({name: (seed, QUEST_GEAR.format(text)) for name, (seed, text) in QUEST_GEARS.items()})
PROPS["quest_coin"] = (1, f"a single shiny gold coin with a plain star in the middle, front view, {STYLE}")
PROPS["quest_star"] = (1, f"a single glossy yellow star sticker with a white highlight, front view, {STYLE}")
PROPS["quest_icon"] = (1, ("a yellow flashlight shining a soft beam, a cute little white bedsheet ghost peeking "
                           f"out of the beam and smiling, nothing written anywhere, {STYLE}"))
# Heroes stand ~96 pt tall and the bosses ~150 pt wide in the battle; 3x of it.
CANVAS.update({name: 288 for name in QUEST_HEROES})
CANVAS.update({name: 448 for name in QUEST_BOSSES})
SCREEN["quest_gear_eraser"] = "magenta"

# Each class leader's attack pose: the stand's prompt with the pose changed, on
# its own seed unless another one keeps the kid closer to the stand.
QUEST_ACTS = {
    "quest_hero_sports": "winding up and hurling the big red rubber dodgeball forward with both arms, mouth open shouting",
    "quest_hero_discipline": "leaning forward blowing the silver whistle hard, one arm thrust out pointing, cheeks puffed",
    "quest_hero_arts": ("one arm stretched out forward, the long white chalk stick gripped in that closed fist "
                         "like a wand, a small burst of chalk dust at the far tip of the chalk"),
    "quest_hero_hygiene": "swinging the big straw broom forward in a wide sweep, a cloud of dust flying",
    "quest_hero_monitor": "raising the brown clipboard high and calling out with one arm stretched forward",
}
QUEST_ACT_SEEDS = {"quest_hero_arts": 4, "quest_hero_hygiene": 3}
for _name, (_seed, (_kid, _legs)) in QUEST_HEROES.items():
    PROPS[f"{_name}_act"] = (QUEST_ACT_SEEDS.get(_name, _seed), QUEST_KID.format(_kid + ", " + QUEST_ACTS[_name], _legs))
    CANVAS[f"{_name}_act"] = 288
PROPS["quest_fx_chalk"] = (1, ("one thick short stick of white classroom chalk lying level, three round puffs of pale "
                               f"grey chalk dust in a row behind its left end, side view, {STYLE}"))
PROPS["quest_fx_spark"] = (1, ("a small bright cartoon impact burst star, white center with yellow and orange "
                               f"spikes, {STYLE}"))
CANVAS.update({"quest_fx_chalk": 128, "quest_fx_spark": 128})

# Light the Lanterns: the pieces sit one to a 50 pt square seen from above, so
# the mirrors are drawn lying flat and level and the scene turns them to 45°.
# The prism and the cellophane are drawn in code (exact edges for the light);
# the lantern is plain white paper, tinted in code to the color it wants.
PROPS.update({
    "prism_flashlight": (1, ("a small old fashioned metal flashlight lying on its side, red body with a silver "
                             "ribbed head, the lens on the right end, horizontal, side view, " + STYLE)),
    "prism_mirror": (1, ("a long narrow rectangular mirror strip in a thin dark wooden frame, lying flat, perfectly "
                         "horizontal, a bright silver reflective face with a white glint, top view, " + STYLE)),
    "prism_splitter": (1, ("a long narrow rectangular pane of pale sky blue glass in a thin brass frame, perfectly "
                           "horizontal, semi reflective with a white glint, top view, " + STYLE)),
    "prism_lantern_off": (1, ("a single round traditional paper lantern, plain white paper, thin bamboo ribs, a small "
                              "black cap on top and bottom, a short red tassel hanging below, unlit, front view, "
                              "nothing written on it, " + STYLE)),
    "prism_lantern_on": (1, ("a single round traditional paper lantern glowing warmly from inside, plain white paper, "
                             "thin bamboo ribs, a small black cap on top and bottom, a short red tassel hanging below, "
                             "lit, front view, nothing written on it, " + STYLE)),
    "prism_pot": (2, ("a small round terracotta flower pot with a bushy green leafy plant, seen from slightly above, "
                      + STYLE)),
    "prism_icon": (1, ("a big triangular prism of thick pale blue glass standing upright, one white beam of light "
                       "entering its left side and a wide fan of three solid beams, red, green and blue, leaving its "
                       "right side, " + STYLE)),
})
SCREEN.update({"prism_pot": "magenta", "prism_icon": "white"})


# Paddy Patrol: four towers in three levels each, the goose that waddles out
# onto the path, five critters drawn side-on facing right (the scene flips
# them), the barn they head for, a plot and the menu icon. Scarecrows carry
# ribbons and pinwheels that may come out green, so they go on magenta.
PADDY_TOWER = ("a cute chibi cartoon {}, a tower defense unit, three-quarter view from slightly above, soft light "
               "from the upper left, nothing written anywhere, " + STYLE)
PADDY_CRITTER = ("a cute chibi cartoon {}, side view facing right, big round shiny eyes, soft light from the upper "
                 "left, " + STYLE)
PADDY_FARMER = "old Taiwanese farmer grandpa in a conical bamboo hat and a white sleeveless undershirt"
PADDY_TOWERS = {
    "paddy_slingshot_1": (1, f"{PADDY_FARMER} sitting on a small wooden stool holding a wooden Y shaped slingshot"),
    "paddy_slingshot_2": (1, f"{PADDY_FARMER} standing on a low bamboo platform, aiming a big wooden slingshot"),
    "paddy_slingshot_3": (1, f"{PADDY_FARMER} on a tall bamboo lookout tower with a straw roof, a slingshot in "
                             "each hand and a basket of pebbles"),
    "paddy_firecracker_1": (1, "small wooden street stall cart with strings of red firecrackers hanging from it"),
    "paddy_firecracker_2": (1, "bigger red wooden firecracker stall with golden trim, piles of red firecracker rolls "
                               "and one lit fuse"),
    "paddy_firecracker_3": (2, "festive red and gold firecracker stand with a rack of little red rockets, many "
                               "firecracker strings and bright sparks"),
    "paddy_scarecrow_1": (1, "simple scarecrow made of straw on a wooden cross, a conical bamboo hat and an old "
                             "blue shirt"),
    "paddy_scarecrow_2": (1, "scarecrow with a conical bamboo hat and an old blue shirt, shiny ribbons and tin cans "
                             "tied to its arms"),
    "paddy_scarecrow_3": (1, "big proud scarecrow with a conical bamboo hat, red and yellow pinwheels and shiny "
                             "silver strips on its arms, holding a bamboo pole with a red flag"),
    "paddy_goose_1": (2, "small bamboo goose pen with a straw roof"),
    "paddy_goose_2": (1, "wooden goose house with a red tin roof and a little water bowl"),
    "paddy_goose_3": (1, "big wooden goose barn with a red tin roof, a tiny round pond beside it and a brass bell"),
}
PADDY_CRITTERS = {
    "paddy_goose": (1, "big white farm goose with an orange beak, honking, walking"),
    "paddy_rat": (1, "brown field mouse with big round ears and a long tail, running"),
    "paddy_sparrow": (1, "small brown sparrow flying with its wings spread"),
    "paddy_snail": (1, "golden apple snail with a big round brownish yellow spiral shell, crawling"),
    "paddy_monkey": (1, "cheeky Formosan rock macaque monkey with grey brown fur and a pink face, running on all "
                        "fours"),
    "paddy_boar": (1, "big wild boar with small white tusks and dark bristly brown fur, charging"),
}
PROPS.update({name: (seed, PADDY_TOWER.format(text)) for name, (seed, text) in PADDY_TOWERS.items()})
PROPS.update({name: (seed, PADDY_CRITTER.format(text)) for name, (seed, text) in PADDY_CRITTERS.items()})
PROPS["paddy_barn"] = (1, ("a small traditional Taiwanese red brick granary farmhouse with a curved grey tiled roof "
                           "and stacked rice sacks by its wooden door, front view, nothing written anywhere, "
                           f"{STYLE}"))
PROPS["paddy_plot"] = (1, f"a round flat wooden plank platform seen from straight above, empty, {STYLE}")
PROPS["paddy_icon"] = (1, ("a cute scarecrow with a conical bamboo hat standing in golden ripe rice stalks, nothing "
                           f"written anywhere, {STYLE}"))
CANVAS.update({"paddy_barn": 288, "paddy_boar": 256})
SCREEN.update({name: "magenta" for name in ("paddy_scarecrow_1", "paddy_scarecrow_2", "paddy_scarecrow_3",
                                            "paddy_icon")})

# Alley Whiskers: a stray cat and the four dogs that patrol the old alley,
# side on and facing right (the scene flips them). Each walk frame and each
# scared dog is its stand's prompt with only the pose changed, on the same
# seed, so the model keeps the same animal.
ALLEY_CAT = ("a cute chibi cartoon Taiwanese street cat, white fur with orange and black calico patches, a short "
             "bent tail, big round eyes, side view in full profile facing right, {}, " + STYLE)
ALLEY_DOG = ("a cute chibi cartoon Taiwanese street dog, {}, side view in full profile facing right, big round "
             "eyes, {}, " + STYLE)
ALLEY_DOGS = {
    "blackie": "a big black mixed breed dog with a tan chest and a red collar",
    "yellow": "a lean golden tan Formosan mountain dog with pointed ears and a curled tail",
    "spots": "a white dog with big brown spots and one floppy ear",
    "chubby": "a chubby round light brown dog with short legs and droopy ears",
}
ALLEY_TROT = "walking along happily"
ALLEY_SCARED = "scared, tail tucked between its legs, ears pressed flat back, eyes wide, cowering"
PROPS.update({
    "alley_cat_a": (1, ALLEY_CAT.format("trotting, right front paw reaching forward and left hind paw pushing off")),
    "alley_cat_b": (1, ALLEY_CAT.format("trotting, left front paw reaching forward and right hind paw pushing off")),
    "alley_cat_caught": (1, ALLEY_CAT.format("startled, fur puffed up, ears flat, eyes squeezed shut, paws splayed")),
    "alley_fish": (1, f"a single small dried silver anchovy fish snack, top view, {STYLE}"),
    "alley_flakes": (1, f"a small heap of pale pink curly bonito flakes on a little white round dish, {STYLE}"),
    "alley_kennel": (1, ("a small wooden dog kennel with a red clay tiled roof and an empty dark arched doorway, "
                         f"front view, {STYLE}")),
})
PROPS.update({f"alley_dog_{name}": (1, ALLEY_DOG.format(text, ALLEY_TROT)) for name, text in ALLEY_DOGS.items()})
PROPS.update({f"alley_dog_{name}_scared": (2 if name == "yellow" else 1, ALLEY_DOG.format(
    text + ", its whole body drawn in pale icy blue tones", ALLEY_SCARED + ", big sweat drops flying off its head"))
    for name, text in ALLEY_DOGS.items()})
ALLEY_SNACKS = [
    "a grilled Taiwanese sausage on a bamboo stick",
    "a tanghulu skewer of shiny red candied hawthorn berries",
    "three small golden Taiwanese egg puff cakes shaped like round little chicks, in a white paper bag",
    "a round golden wheel cake with red bean filling, cut in half",
    "a paper cup of golden fried sweet potato balls with a bamboo skewer",
    "a grilled corn on the cob glazed with brown soy sauce",
    "a big fluffy pink cotton candy on a stick",
    "a clear cup of bubble milk tea with black tapioca pearls and a fat straw",
]
PROPS.update({f"alley_snack_{index}": (1, f"{text}, Taiwanese night market snack, {STYLE}")
              for index, text in enumerate(ALLEY_SNACKS)})
CANVAS.update({name: 256 for name in PROPS if name.startswith(("alley_cat", "alley_dog", "alley_kennel"))})

# Masterpiece Jigsaw's menu icon: an easel with jigsaw pieces, no real painting on it.
PROPS["gallery_icon"] = (1, ("a small wooden painter's easel holding a blank canvas with four big colorful jigsaw "
                             "puzzle pieces fitted together on it, red, yellow and blue pieces, no picture on the canvas, "
                             f"{STYLE}"))

# Marble Pyramid: only the menu icon; the marbles are drawn in code. No green
# or blue glass on the green screen.
PROPS["marbles_icon"] = (1, ("a small triangular pyramid stacked from shiny round glass marbles, red, orange, yellow, "
                             f"purple and clear marbles with swirls inside, {STYLE}"))


# Coaster Builder: the menu icon only; the track is drawn in code. No green
# cubes on the green screen.
PROPS["rails_icon"] = (1, ("three smooth plain pastel pink, butter yellow and sky blue cubes without studs stacked "
                           "together, a small roller coaster track of two thin silver rails with red cross ties running "
                           "over the top cube and curving down its side, one red open coaster cart with two seats on "
                           f"the track, {STYLE}"))


# Masterpiece Jigsaw's frames and picture light, drawn as sprites so they
# sit next to museum photos as moulding, not as flat code shapes. The frames
# are 9-sliced by the scene: square, ornament only in the corners, plain
# repeating moulding along the sides, the opening keyed out with the screen.
PROPS["gallery_frame_gilt"] = (1, ("an empty ornate carved gilded gold picture frame, perfectly square, seen straight on "
                                   "from the front, a wide moulding with a raised rounded profile and a darker inner "
                                   "lip, small carved acanthus leaf ornaments only in the four corners, plain smooth "
                                   "beaded gold moulding running evenly along all four sides, bright gold leaf "
                                   "highlights on the top left, deep amber shading on the bottom right, the square "
                                   f"opening inside the frame is the same empty flat pure green background, {STYLE}"))
PROPS["gallery_lamp"] = (1, ("a brass museum picture light lamp seen from the front: a long horizontal half cylinder brass "
                             "shade on a short curved brass arm rising from a small round wall mount below it, the shade "
                             f"opening facing down, polished brass highlights, {STYLE}"))
CANVAS.update({"gallery_frame_gilt": 768, "gallery_lamp": 384})
# Walnut, the frame of a painting still waiting: the gilt frame's own carving
# restained, so the two 9-slice the same and the finished painting's swap
# from one to the other changes only the finish.
WALNUT = ((0.14, 0.09, 0.05), (0.55, 0.38, 0.24))


def gallery_walnut(gilt):
    import numpy as np
    rgba = np.asarray(gilt).astype(np.float32) / 255
    alpha = rgba[..., 3:]
    light = np.clip((rgba[..., :3] @ np.array([0.299, 0.587, 0.114], dtype=np.float32))[..., None] / 0.85, 0, 1)
    dark, bright = (np.array(c, dtype=np.float32) for c in WALNUT)
    rgb = dark + (bright - dark) * light ** 1.8
    return Image.fromarray(np.dstack([rgb, alpha]).__mul__(255).round().astype(np.uint8), "RGBA")


def gallery_frame(raw, side):
    """A frame raw -> the moulding alone, its outer edge on the canvas edge.
    The model paints the frame on white with only the opening green, so the
    usual border-sampled key can't measure the screen: the opening's middle
    is the sample, the white outside is cropped off. Prints the moulding's
    share of the side, GalleryStyle.frameBorder."""
    import numpy as np
    rgb = np.asarray(raw.convert("RGB")).astype(np.float32)
    strength = rgb[..., 1] - np.maximum(rgb[..., 0], rgb[..., 2])
    h, w = strength.shape
    bg = np.median(strength[h * 2 // 5:h * 3 // 5, w * 2 // 5:w * 3 // 5])
    moulding = (rgb.min(axis=-1) < 225) & (strength < bg * 0.5)
    rows = np.where(moulding.mean(axis=1) > 0.5)[0]
    cols = np.where(moulding.mean(axis=0) > 0.5)[0]
    box = (cols[0], rows[0], cols[-1] + 1, rows[-1] + 1)
    lo, hi = bg * 0.25, bg * 0.6
    alpha = np.clip((hi - strength) / (hi - lo), 0, 1)
    rgb[..., 1] -= np.maximum(strength, 0)
    rgba = Image.fromarray(np.dstack([rgb, alpha * 255]).round().astype(np.uint8), "RGBA").crop(box)
    opening = np.where(np.asarray(rgba.getchannel("A"))[rgba.height // 2] < 128)[0]
    print(f"  moulding {opening[0] / rgba.width:.3f} left, {1 - (opening[-1] + 1) / rgba.width:.3f} right")
    return rgba.convert("RGBa").resize((side, side), Image.LANCZOS).convert("RGBA")

# Menu cards: icons drawn for the card, with the same outline as the hero
# sprites around them. The shaft kid is the hero described as in
# make_characters.STANDS["player"].
PROPS["fishing_icon"] = (1, ("a cartoon bamboo fishing rod bent in a deep curve, a plump grey pink tilapia fish with big "
                             "round eyes leaping out of a splash of bright blue water on the end of the line, drops "
                             f"flying, {STYLE}"))
PROPS["shaft_icon"] = (14, ("a cheerful Taiwanese elementary school boy wearing a soft round yellow cloth school hat with "
                           "a short brim all around, white short sleeve school shirt with a collar, navy blue shorts, "
                           "white socks, black sneakers, in mid air dropping down, both arms flung up above his head, "
                           "knees bent, wide surprised eyes and a round open mouth, a wide grey stone ledge topped with "
                           "a row of big sharp silver spikes some way below his shoes, chibi proportions with big "
                           f"head, {STYLE}"))
PROPS["coming_soon_icon"] = (1, ("a closed brown cardboard box sealed with a strip of yellow tape, a small wooden toy "
                                 "hammer leaning against its side, a red ribbon bow on top, a few nails "
                                 f"lying beside it, {STYLE}"))
CANVAS.update({"fishing_icon": 384, "shaft_icon": 384, "coming_soon_icon": 384})


# Magnet Ball: everything on the desk seen from straight above, lying flat,
# so the scene can lay each piece over its round or boxy hit shape. The open
# textbook, the straw holes, the turntable and the steel ball are drawn in
# code. The disc magnet is plain grey so the scene tints it blue (the
# player's) or red (the same-pole one). Nothing printed: labels invite writing.
MAGNETS_TOP = "seen from directly above, top-down view, lying flat, no writing, no letters"
PROPS.update({
    "magnets_eraser": (1, ("a single plain white rectangular school eraser with a plain sky blue paper sleeve around "
                           f"its middle, lying horizontally, {MAGNETS_TOP}, {STYLE}")),
    "magnets_pencilcase": (1, ("a long flat rectangular tin pencil case with rounded corners, closed, a glossy pastel "
                               "yellow lid with a few small red and blue stars, lying horizontally, "
                               f"{MAGNETS_TOP}, {STYLE}")),
    "magnets_glue": (1, ("a round bottle of white school glue, a round bright orange cap in the middle, perfectly "
                         f"circular outline, {MAGNETS_TOP}, {STYLE}")),
    "magnets_iron": (1, ("a round opaque grey tin box full of shiny silver steel paper clips, open, perfectly circular "
                         f"outline, {MAGNETS_TOP}, {STYLE}")),
    "magnets_teacher": (1, ("a big chunky red horseshoe magnet with shiny silver tips, the opening pointing down, "
                            f"{MAGNETS_TOP}, {STYLE}")),
    "magnets_disc": (1, ("a single round flat ceramic disc magnet, a plain matte light grey top, a thin shiny silver "
                         f"rim, perfectly circular, {MAGNETS_TOP}, {STYLE}")),
    "magnets_bell": (1, ("a single shiny round golden jingle bell with a small slot and a little loop on top, "
                         f"{MAGNETS_TOP}, {STYLE}")),
    "magnets_cup": (1, ("a white paper cup with a red rim stripe, looking straight down into the empty cup, perfectly "
                        f"round, {MAGNETS_TOP}, {STYLE}")),
    "magnets_icon": (1, ("a big red horseshoe magnet with silver tips pulling a shiny silver steel ball toward it, a "
                         f"small white paper cup with a red rim beside them, {STYLE}")),
})
CANVAS.update({"magnets_pencilcase": 288, "magnets_teacher": 256})


# Rooftop Run: the things standing on the roofs, side on. The roofs, the
# rooftop sheds, the awnings and the window grilles are drawn in code, since
# their sizes are the level's geometry; the laundry rack is Dash's and the kite
# Toy Dogfight's. The plant rack's leaves key out on magenta.
PROPS.update({
    "rooftop_tank": (1, ("a short round stainless steel rooftop water tank lying on a low rusty iron stand, side "
                         f"view, shiny silver metal bands, {STYLE}")),
    "rooftop_ac": (2, ("an outdoor air conditioner compressor unit, a white metal box with a big round black fan "
                       f"grille on its front, standing on two small metal feet, front view, {STYLE}")),
    "rooftop_plants": (1, ("a low rusty iron plant shelf rack with two tiers of terracotta potted plants with "
                           f"leafy plants, front view, {STYLE}")),
    "rooftop_quilt": (1, ("a big thick pink quilt with red flower patterns hanging folded over a long bamboo pole "
                          "held up high on two tall thin metal stands, empty space below the quilt down to the "
                          f"feet of the stands, front view, {STYLE}")),
    "rooftop_coop": (1, ("a wooden rooftop pigeon loft, a boxy hut of grey weathered planks with a sloping metal "
                         "roof and a row of small square openings, standing on short wooden legs, three grey "
                         f"pigeons perched on the roof, front view, {STYLE}")),
    "rooftop_pigeon": (1, ("a single grey city pigeon flying to the right with both wings spread wide up, side "
                           f"view, purple and teal sheen on its neck, {STYLE}")),
})
CANVAS.update({"rooftop_tank": 256, "rooftop_quilt": 288, "rooftop_coop": 288})
SCREEN["rooftop_plants"] = "magenta"


# Chain Reaction: the menu icon only; the parts are drawn in code. No green
# glass or liquid on the green screen.
PROPS["machine_icon"] = (14, ("a shiny silver steel ball rolling down a short wooden ramp on the left towards three white "
                             "dominoes standing in a row on the right, a small clear glass laboratory beaker of bright "
                             f"pink liquid behind them, every object whole, {STYLE}"))


# Pipe Fixer: the rooftop tanks (one blue, one orange; the scene tells them
# apart by a mark as well), a flat's brass tap, the two things on the roof the
# rush's water can't pass, and the menu icon. The pipes themselves are drawn in
# code so their ends meet at the cell edges. Spring onions are green, so the
# planter goes on magenta.
PIPES_TANK = ("a single round cylindrical {} plastic rooftop water tank with a domed lid and a small round hatch, "
              "standing on a short grey steel frame, three-quarter view from slightly above, nothing written on it, "
              + STYLE)
PROPS.update({
    "pipes_tank_a": (1, PIPES_TANK.format("bright blue")),
    "pipes_tank_b": (1, PIPES_TANK.format("bright orange")),
    "pipes_faucet": (1, ("a single shiny brass water faucet tap with a round cross shaped handle on top and the spout "
                         "pointing down, front view, " + STYLE)),
    "pipes_ac": (1, ("a small white air conditioner outdoor unit with a big round black fan grille, a box seen from "
                     "above at a slight angle, nothing written on it, " + STYLE)),
    "pipes_planter": (1, ("a white styrofoam box used as a planter, full of bright green spring onions, seen from "
                          "slightly above, nothing written on it, " + STYLE)),
    "pipes_icon": (1, ("a cute round blue plastic rooftop water tank with a grey pipe running down from it and bending "
                       "into a shiny brass faucet dripping one blue water drop, nothing written anywhere, " + STYLE)),
})
SCREEN.update({"pipes_planter": "magenta"})

# Gone Fishing: one picture per species, side on and facing right (the scene
# flips the ones swimming left). The
# boat, rod and hook are the scene's action pieces. All are cropped to the
# subject (FIT_WIDE): the scene sizes each from its own aspect.
FISH = ("a cute cartoon {}, swimming, side view in full profile facing right, one big round shiny eye, "
        "fins drawn clearly, " + STYLE)
FISHES = {
    "fish_anchovy": (1, "small slender silver anchovy with a blue back"),
    "fish_sardine": (1, "small silver sardine with a deep blue back and a row of dark spots along its side"),
    "fish_herring": (1, "silver herring with a steel blue back and a forked tail"),
    "fish_clownfish": (1, "bright orange clownfish with three white bands edged in black"),
    "fish_mullet": (1, "plump grey mullet with a silver belly and thin dark stripes along its side"),
    "fish_mackerel": (1, "mackerel with wavy dark blue stripes on a blue back and a shiny silver belly"),
    "fish_snapper": (1, "bright crimson red snapper with a pink belly and spiny red fins"),
    "fish_flounder": (2, ("flounder, a flatfish with a wide flat body shaped like an oval leaf, one frilly fin running "
                          "all along its top edge and another all along its bottom edge, sandy brown with big dark "
                          "round spots, two eyes close together on the same side of its head")),
    "fish_bass": (1, "silver grey sea bass with a dark grey back and a spiny dorsal fin"),
    "fish_carp": (1, "golden orange koi carp with white patches, long whiskers and big scales"),
    "fish_angelfish": (1, "tall triangular angelfish with purple and yellow stripes and long flowing fins"),
    "fish_cod": (1, "chunky brown speckled cod with a pale belly and a small chin barbel"),
    "fish_salmon": (1, "salmon with pink silver sides, small black spots and a dark blue back"),
    "fish_tuna": (1, "big bluefin tuna with a dark navy back, a silver belly and small yellow finlets"),
    "fish_puffer": (1, "round yellow pufferfish puffed up into a spiky ball with tiny fins"),
    "fish_swordfish": (1, "deep blue swordfish with a long pointed sword bill and a tall sail fin"),
    "fish_shark": (1, "friendly grey shark with a white belly, a tall dorsal fin and a toothy smile"),
    "fish_golden": (1, "legendary shining golden fish with gleaming gold scales, long flowing golden fins and "
                       "little sparkles around it"),
}
PROPS.update({name: (seed, FISH.format(text)) for name, (seed, text) in FISHES.items()})
PROPS.update({
    "fish_jellyfish": (1, ("a cute cartoon pink jellyfish with a round glossy bell, two big shiny eyes and long wavy "
                           f"frilly tentacles hanging below, front view, {STYLE}")),
    "fish_ray": (1, ("a cute cartoon blue grey manta ray gliding, seen from above, wide triangular wings, its head "
                     f"and two big shiny eyes on the right, a thin tail to the left, {STYLE}")),
    "fish_turtle": (1, ("a cute cartoon green sea turtle swimming to the right, side view, four paddle flippers, a "
                        f"brown patterned shell, one big round shiny eye, {STYLE}")),
    "octopus": (1, ("a cute cartoon red orange octopus with a round head, two big shiny eyes and eight curling "
                    f"tentacles with pale suckers, front view, {STYLE}")),
    "junk_can": (1, ("an old dented rusty tin can lying on its side, a faded plain red band around it, nothing "
                     f"written on it, {STYLE}")),
    "junk_boot": (1, f"an old worn brown leather boot with a flapping loose sole and a broken lace, side view, {STYLE}"),
    "fishing_boat": (1, ("a small wooden rowing boat seen from the side, empty, nobody in it, warm brown planks "
                         "with visible wood grain, a white painted top rim, a red stripe along the hull, two oars "
                         f"resting inside, side view, {STYLE}")),
    "fishing_rod": (1, ("a long thin bamboo fishing rod lying perfectly horizontal, a cork handle with a small "
                        f"silver reel at the left end, the thin tip at the right end, no line, side view, {STYLE}")),
    "fishing_hook": (1, f"a single shiny silver J shaped fishing hook with a small red bead at its eye, {STYLE}"),
})
SCREEN.update({"fish_turtle": "magenta"})
# Cropped to the subject at this width instead of padded into a square.
FIT_WIDE = {name: 256 for name in [*FISHES, "fish_jellyfish", "fish_ray", "fish_turtle", "junk_can",
                                    "junk_boot", "fishing_hook"]}
FIT_WIDE.update({"fishing_boat": 512, "fishing_rod": 512})
# Painted on a wide raw, so the long pieces aren't squeezed into a square.
RAW_SIZE = {"fishing_boat": (1024, 512), "fishing_rod": (1280, 384)}

# Snowball Fight: the ball, and two pieces of scenery on the snow field.
PROPS.update({
    "snowball_ball": (1, ("a single round snowball of packed white snow, soft pale blue shading on its lower "
                          f"right, a few tiny sparkles, {STYLE}")),
    "snowball_fort": (1, ("a low curved wall of stacked white snow bricks, a small snow fort, pale blue shadows "
                          f"between the bricks, front view, {STYLE}")),
    "snowball_snowman": (1, ("a cute small snowman with a red knit scarf, a carrot nose, coal eyes and smile, two "
                             f"stick arms and a small blue bucket on its head, front view, {STYLE}")),
})

# Bug Swarm's candy, the experience the kid collects.
PROPS.update({
    "swarm_candy_pink": (1, ("a single round wrapped hard candy, glossy pink candy with a white highlight in a pink "
                             f"and white striped wrapper twisted at both ends, {STYLE}")),
    "swarm_candy_gold": (1, ("a single round wrapped hard candy, glossy golden yellow candy with a white highlight "
                             f"in a shiny gold wrapper twisted at both ends, {STYLE}")),
})

# Lunchbox Defense: the hedge the bugs crawl out from under, across the top
# of the lawn, and the lunchbox they are after, below the board.
PROPS.update({
    "def_hedge": (1, ("a long straight low garden hedge of round trimmed shrubs dotted with small white and pink "
                      "flowers, a strip of dark soil along its bottom edge with three small ant hill holes, seen "
                      f"from above, a long horizontal strip filling the frame from left to right, {STYLE}")),
    "def_lunchbox": (1, ("an open Taiwanese bento lunchbox of shiny silver metal on a red and white checked picnic "
                         "cloth, white rice, a fried egg, a slice of braised pork and a sausage inside, no green "
                         f"vegetables, seen from above, {LAWN_TOP}")),
})
SCREEN.update({"def_hedge": "magenta"})
FIT_WIDE.update({"def_hedge": 1280, "def_lunchbox": 384})
RAW_SIZE.update({"def_hedge": (1536, 448), "def_lunchbox": (1024, 768)})

PROPS.update({
    "camp_tree_pine": (1, ("a cartoon Taiwan red cypress conifer tree, a short straight brown trunk and a tall cone "
                           "shaped canopy of layered deep forest green boughs, front view, " + STYLE)),
    "camp_tree_bamboo": (1, ("a cartoon clump of tall bamboo, six green bamboo stalks with pale joint rings growing "
                             "from one spot, leafy tops, front view, " + STYLE)),
    "camp_clearing": (1, ("single 2D mobile game ground decal, centered, an irregular round patch of bare trampled "
                          "light brown earth seen from directly above, strict top-down view, no outline at all, its "
                          "edge breaks up softly into small grass tufts, a few small pebbles and twigs, flat vector "
                          "illustration, simple cel shading, solid flat pure green background, no shadow, no text")),
    "camp_tent_2": (1, ("a bigger orange canvas family camping tent with a front porch awning on two wooden poles, a "
                        "small red pennant flag on top, guy ropes and wooden pegs, front view, " + STYLE)),
    "camp_tent_3": (1, ("a large sturdy khaki canvas scout patrol tent on a low wooden platform, door flaps tied "
                        "open, a tall wooden pole beside it with a red flag, a small lantern hanging at the door, front "
                        "view, " + STYLE)),
    "camp_fire_2": (3, ("a campfire in a ring of grey stones, three long wooden poles standing around it with their "
                        "tops tied together in a tripod, a black cooking pot hanging on a chain from the top of the "
                        "poles above bright orange flames, front view, " + STYLE)),
    "camp_fire_3": (1, ("a big cozy bonfire in a wide ring of grey stones, tall orange and yellow flames, a black "
                        "cooking pot on a wooden tripod, two short log seats beside it, front view, " + STYLE)),
    "camp_workbench_2": (1, ("a sturdy wooden carpentry workbench with a vise on one end, a hand saw, a hammer and "
                             "planks on top, a small rack of hanging tools above it, front view, " + STYLE)),
    "camp_workbench_3": (1, ("a small open wooden workshop shed with a slanted plank roof on four posts, a long "
                             "workbench under it full of tools, a few planks leaning on the side, front view, "
                             + STYLE)),
})
CANVAS["camp_clearing"] = 768
SCREEN.update({name: "magenta" for name in ("train_car", "item_cane", "camp_tree_pine", "camp_tree_bamboo",
                                            "camp_clearing")})
PADDY_SLING = ("proudly holding up in one fist a big wooden slingshot shaped like the letter Y, a straight tight red "
               "rubber band joining its two tips like a crossbar, his other hand on his hip")
PADDY_GEESE = "big white farm geese with orange beaks and orange feet"
PROPS.update({name: (seed, PADDY_TOWER.format(text)) for name, (seed, text) in {
    "paddy_slingshot_1": (24, f"{PADDY_FARMER} sitting on a small wooden stool, {PADDY_SLING}"),
    "paddy_slingshot_2": (23, f"{PADDY_FARMER} standing on a low square bamboo platform, {PADDY_SLING}, a small "
                             "basket of grey pebbles at his feet"),
    "paddy_slingshot_3": (21, f"{PADDY_FARMER} standing on top of a tall bamboo lookout tower with a straw roof, "
                             f"{PADDY_SLING}, a basket of grey pebbles beside him"),
    "paddy_goose_1": (1, "low round bamboo fence goose pen on a patch of straw, one big white farm goose with an "
                         "orange beak standing inside"),
    "paddy_goose_2": (1, "bamboo fence goose pen with a little straw-roofed shed at the back and a round wooden tub "
                         "of water in front, one big white farm goose with an orange beak honking inside"),
    "paddy_goose_3": (1, f"large bamboo fence goose pen with a straw-roofed shed and a small round blue pond, two "
                         f"{PADDY_GEESE} standing proudly inside"),
    "paddy_firecracker_1": (1, "small wooden street stall cart on two wheels, long strings of red firecrackers "
                               "hanging from its roof edge, red paper boxes stacked on its counter, one lit sparkling "
                               "fuse"),
}.items()})
SCREEN.update({name: "magenta" for name in ("paddy_slingshot_1", "paddy_slingshot_2", "paddy_slingshot_3",
                                            "paddy_goose_1", "paddy_goose_2", "paddy_goose_3")})

# Lucky Doubles' firecracker: one cracker, strung by the scene into a braided
# string that goes off from the bottom up. Five in a Row's three neighbors:
# a head-and-shoulders bust each for the opponent cards and the HUD. The
# crossword games' hint button: a bulb on a HUD plate. Nothing green: the
# keyer would eat it.
PROPS.update({
    "envelopes_firecracker": (1, ("a single red Chinese firecracker, a short thick paper tube wrapped in shiny red "
                                  "paper with a thin gold band at each end, a short twisted grey fuse sticking out "
                                  f"of the top, standing upright, front view, nothing written on it, {STYLE}")),
    "gomoku_kid": (1, ("a cute chibi bust portrait of a cheeky Taiwanese elementary school boy about eight years old, "
                       "head and shoulders, short spiky black hair, a white school shirt with a navy blue collar, a "
                       f"small bandage on one cheek, a big confident grin, front view, {STYLE}")),
    "gomoku_grocer": (2, ("a cute chibi bust portrait of a friendly middle-aged Taiwanese corner grocery shop owner, "
                          "clearly a grown man of about fifty, head and shoulders, short black hair going grey at "
                          "the temples, a thick black mustache, round face with plump cheeks, a white undershirt under "
                          "a dark blue work apron, a pencil tucked behind one ear, a warm smile, front view, "
                          f"{STYLE}")),
    "gomoku_grandpa": (1, ("a cute chibi bust portrait of a kind old Taiwanese grandpa, head and shoulders, bald head "
                           "with white hair at the sides, small round glasses, a short white beard and mustache, a "
                           "light beige short sleeve shirt, holding a round palm leaf fan by his shoulder, a calm "
                           f"knowing smile, front view, {STYLE}")),
    "words_bulb": (1, ("a cute glowing yellow light bulb with a silver screw base and a small white shine "
                       f"highlight, upright, front view, {STYLE}")),
})


# Puzzle boards (Number Place, Light the Lanterns, Magnet Ball): pieces lying
# on a board seen from straight above share one tail, so their outlines and
# light agree; the HUD tools are stickers in the same outline.
PUZZLE_TOP = ("seen from directly above, top-down view, lying flat, single 2D mobile game sprite, centered, flat "
              "vector illustration, clean thick dark outline, simple cel shading, soft light from the upper left, "
              "bright friendly colors, solid flat pure green background, no ground, no shadow, no text, no writing, "
              "no letters")
PUZZLE_STICKER = ("single 2D mobile game icon sticker, centered, flat vector illustration, clean thick dark outline, "
                  "simple cel shading, soft light from the upper left, bright friendly colors, solid flat pure green "
                  "background, no ground, no shadow, no text, no writing, no letters")
PROPS.update({
    "sudoku_clip": (1, ("a single wide shiny silver metal spring clamp on its own, a flat rounded rectangular steel "
                        "plate with two rivets and a curved lever with a round hole on top, isolated object, nothing "
                        f"attached below it, horizontal, {PUZZLE_TOP}")),
    "sudoku_tool_pencil": (1, ("a short yellow wooden pencil with a pink eraser in a silver band and a sharpened "
                               f"tip, diagonal from lower left to upper right, {PUZZLE_STICKER}")),
    "sudoku_tool_eraser": (2, ("a chunky white rectangular school eraser with a blue paper sleeve around its "
                               f"middle, tilted slightly, {PUZZLE_STICKER}")),
    "sudoku_tool_undo": (2, ("a thick glossy orange curved arrow making a U turn back to the left, rounded "
                             f"arrow head, {PUZZLE_STICKER}")),
    "sudoku_tool_hint": (1, ("a glowing yellow light bulb with a silver screw base and three short white light "
                             f"rays, {PUZZLE_STICKER}")),
    "prism_slab": (2, ("one single square grey stone paving slab filling the whole frame, one plain smooth flat "
                       "face with no pattern, no bricks and no inner border, slightly rounded corners, cool "
                       "moonlit blue grey with a few faint pale specks, a soft lighter bevel on the top and left "
                       f"edges, {PUZZLE_TOP}")),
    "prism_prism": (1, ("a clear glass triangular prism, an equilateral triangle of thick pale sky blue glass with "
                        "bevelled edges, a bright white glint on one edge and a small rainbow of red, yellow, green "
                        f"and blue along another edge, one corner pointing up, {PUZZLE_TOP}")),
    "prism_cellophane": (2, ("a square sheet of crinkled clear white cellophane film held in a thick cream "
                             "cardboard frame with a thick dark outline, soft white glints on the crinkles, "
                             f"{PUZZLE_TOP}")),
    "magnets_player": (1, ("a chunky round blue magnet button, a glossy blue dome top with a white glint, a thick "
                           f"shiny silver metal rim, perfectly circular, {PUZZLE_TOP}")),
    "magnets_pusher": (1, ("a chunky round red magnet button, a glossy red dome top with a white glint, a thick "
                           f"shiny silver metal rim, perfectly circular, {PUZZLE_TOP}")),
    "magnets_ball": (1, ("a single shiny polished steel ball bearing, a chrome silver sphere with a bright white "
                         f"highlight at the upper left and a darker lower right, perfectly round, {PUZZLE_TOP}")),
    "magnets_turntable": (2, ("a round light wooden lazy susan turntable seen straight down like a coin lying "
                              "flat, a perfectly circular smooth wooden disc with no visible side edge and no "
                              "perspective, a darker groove ring near its rim and a small silver metal pin in the "
                              f"center, {PUZZLE_TOP}")),
    "magnets_launcher": (1, ("a small spring plunger launcher lying horizontally, a round red wooden knob on the "
                             "left end, a shiny silver coil spring in the middle, a short silver rod ending in a "
                             f"small flat round pad on the right end, {PUZZLE_TOP}")),
})
SCREEN.update({"sudoku_clip": "magenta", "prism_prism": "magenta", "prism_cellophane": "magenta",
               "magnets_ball": "magenta"})
CANVAS.update({"magnets_turntable": 384, "sudoku_clip": 288, "magnets_launcher": 288})


# Chain Reaction's parts, drawn as the objects they are (2026-12-27 art
# overhaul): the scene lays them on the pegboard seen from the front and
# stretches the plank, girder, belt, funnel and tray to the cells they cover,
# so each long part is drawn alone and straight. Player parts are wood and
# color; the level's fixed parts are dark gunmetal steel. Glass goes on
# magenta so the screen doesn't key out its blue-green tint.
MACHINE_PART = "{}, seen straight from the front, flat side view, soft light from the upper left, " + STYLE
MACHINE_STEEL = "dark gunmetal grey steel with silver rivets"
PROPS.update({
    "machine_plank": (1, MACHINE_PART.format(
        "a single long straight plank of light honey colored wood lying horizontally, visible wood grain, rounded "
        "ends, a round brass screw near each end")),
    "machine_girder": (1, MACHINE_PART.format(
        f"a single long straight flat bar of {MACHINE_STEEL} lying horizontally, beveled edges, a hex bolt near "
        "each end")),
    "machine_block": (1, MACHINE_PART.format(
        f"a single heavy square block of {MACHINE_STEEL}, beveled edges with a bright highlight along the top "
        "edge, a silver hex bolt in each corner")),
    "machine_spring": (1, MACHINE_PART.format(
        "a single bright red metal coil spring standing upright between a small grey steel base plate at the "
        "bottom and a flat red push plate on top")),
    "machine_spring_iron": (1, MACHINE_PART.format(
        "a single dark gunmetal grey steel coil spring standing upright between a small steel base plate with "
        "two bolts at the bottom and a flat steel push plate on top")),
    "machine_fan": (1, MACHINE_PART.format(
        "a small square sky blue metal box fan housing with rounded corners and a round silver wire grille cage, "
        "the inside of the cage plain dark navy, no blades")),
    "machine_fan_iron": (1, MACHINE_PART.format(
        f"a small square box fan housing of {MACHINE_STEEL}, rounded corners and a round wire grille cage, the "
        "inside of the cage plain dark navy, no blades")),
    "machine_blades": (1, MACHINE_PART.format(
        "a single three blade white plastic fan propeller with a round grey hub in the center")),
    "machine_belt": (1, MACHINE_PART.format(
        "a short conveyor belt lying horizontally, a black ribbed rubber belt looped around two shiny silver "
        "rollers at the ends, a thin grey steel side frame")),
    "machine_funnel": (1, MACHINE_PART.format(
        "a wide clear glass laboratory funnel, a wide open bowl on top narrowing to a short straight spout at "
        "the bottom, pale sky blue glass with white highlights and a thick rim")),
    "machine_funnel_iron": (1, MACHINE_PART.format(
        f"a wide sheet metal hopper funnel of {MACHINE_STEEL}, a wide open top narrowing to a short square spout "
        "at the bottom")),
    "machine_domino": (1, MACHINE_PART.format(
        "a single ivory white domino tile standing upright, tall and narrow, rounded corners, a black line across "
        "the middle and one black dot above and below")),
    "machine_domino_iron": (1, MACHINE_PART.format(
        f"a single tall narrow upright plate of {MACHINE_STEEL}, rounded corners, shaped like a domino tile")),
    "machine_fulcrum": (1, MACHINE_PART.format(
        "a small solid wedge shaped stand of light honey colored wood, a triangle with its point at the top and "
        "a brass pin at the point")),
    "machine_fulcrum_iron": (1, MACHINE_PART.format(
        f"a small solid triangle shaped stand of {MACHINE_STEEL}, its point at the top with a hex pin")),
    "machine_beaker": (1, MACHINE_PART.format(
        "a single empty clear glass laboratory beaker with a small pouring lip, white measuring lines on its "
        "side, pale sky blue glass with white highlights, thick rim")),
    "machine_tube": (1, MACHINE_PART.format(
        "a single empty clear glass test tube standing upright, open at the top with a thick rim, rounded "
        "bottom, pale sky blue glass with white highlights")),
    "machine_hopper": (1, MACHINE_PART.format(
        f"a small chute funnel dispenser of {MACHINE_STEEL}, open at the top, a short spout at the bottom")),
    "machine_ball": (1, MACHINE_PART.format(
        "a single shiny polished silver steel ball bearing, perfectly round, a bright white highlight at the "
        "upper left")),
    "machine_gate": (1, MACHINE_PART.format(
        "a single red and white striped barrier bar standing upright, a small grey steel hinge cap at the top")),
    "machine_button": (1, MACHINE_PART.format(
        "a single big round red push button on a short wide grey steel base")),
    "machine_bolt": (1, MACHINE_PART.format("a single round silver hex bolt head")),
    "machine_tray": (1, MACHINE_PART.format(
        "a long shallow empty wooden parts tray box lying horizontally, low honey colored wooden walls, seen "
        "from the front and slightly above, dark wooden floor inside, brass corner brackets")),
})
SCREEN.update({name: "magenta" for name in ("machine_funnel", "machine_beaker", "machine_tube")})
CANVAS.update({name: 512 for name in ("machine_plank", "machine_girder", "machine_belt", "machine_funnel",
                                      "machine_funnel_iron", "machine_tray")})
CANVAS.update({name: 256 for name in ("machine_block", "machine_spring", "machine_spring_iron", "machine_fan",
                                      "machine_fan_iron", "machine_beaker", "machine_ball")})


# Typhoon Escape (2026-12-27 overhaul): the ladder up the side and its
# landing, drawn like the kid beside them; the kid swept up in a swim ring for
# the end. (flood_umbrella above: seed 2 with a bolder outline.)
PROPS.update({
    "flood_ladder": (1, ("a straight vertical wooden ladder segment, two light brown side rails and four round "
                         f"rungs, iron nails at each rung, front view, {STYLE}")),
    "flood_landing": (1, ("a short thick wooden plank platform with two small iron brackets underneath, side "
                          f"view, horizontal, {STYLE}")),
    "flood_kid_float": (1, ("a cute chibi Taiwanese schoolkid in a bright yellow hooded raincoat sitting inside a "
                            "red and white inflatable swim ring, both arms waving up for help, a worried face, "
                            f"facing the viewer, {STYLE}")),
})
CANVAS.update({"flood_ladder": 256, "flood_kid_float": 256})


# Island Tycoon's twenty northern lands and the ring's corners (user approved,
# 2026-12-27): one small diorama per real place, all on the same square base
# and the same view, so the ring reads as one board. No lettering anywhere:
# the scene writes the names.
ISLAND_LOT = ("a tiny cute isometric diorama of {}, {}, a recognisable real landmark on a small square "
              "grassy base, three-quarter view from above, soft light from the upper left, no signs, no lettering, "
              + STYLE)
ISLAND_LANDS = {
    "keelung": "Keelung harbor, a red and white lighthouse on a stone pier, a blue fishing boat and a container crane",
    "jiufen": "Jiufen old street, steep stone stairs lined with glowing red paper lanterns and a wooden teahouse",
    "yehliu": "Yehliu Geopark, a tall mushroom shaped sandstone rock like a queen's head on a yellow rocky shore",
    "jinshan": "the Jinshan coast, two candlestick shaped sea stacks standing in blue sea by a rocky green cape",
    "daxi": "Daxi old street, a row of red brick baroque shophouse facades with carved arched tops",
    "shimen": "Shimen Reservoir, a big curved concrete dam holding blue water between green hills, water spilling",
    "zhongli": "a busy night market stall with a red awning, steaming food and hanging lanterns",
    "lalashan": "Lalashan, a giant ancient red cypress tree in misty mountain forest with a little wooden walkway",
    "neiwan": "Neiwan line, a small blue and white diesel train on a single track by a green mountain village",
    "beipu": "a Hakka red brick courtyard house with a curved tiled roof and a big pottery bowl of green lei cha tea",
    "nanliao": "Nanliao fishing harbor, colorful kites flying over a sandy shore and a white wind turbine",
    "zhubei": "a quiet Hakka village of old red tile roof houses in front of a row of modern apartment towers",
    "yingge": "Yingge pottery, a potter's wheel and a stack of blue and white ceramic vases and bowls",
    "sanxia": "Sanxia Zushi Temple, an ornate temple with carved stone pillars and swallowtail roof ridges",
    "bali": "the Bali riverside, a bicycle on a waterfront path with Guanyin mountain across a wide river",
    "tamsui": "Fort San Domingo in Tamsui, a small square red brick fort with white arches",
    "beitou": "Beitou thermal valley, a steaming jade green hot spring pond with a wooden bathhouse",
    "shilin": "Shilin night market, glowing food stalls with red lanterns, fried chicken and bubble tea",
    "ximending": "the Red House in Ximending, an octagonal red brick theater building with white trim",
    "xinyi": "Taipei 101, a tall blue green glass skyscraper shaped like stacked bamboo segments",
}
PROPS.update({f"island_land_{slug}": (1, ISLAND_LOT.format(text, "northern Taiwan"))
              for slug, text in ISLAND_LANDS.items()})
# The other four maps (user approved, 2026-12-27), same skeleton: the real
# landmark, or the thing the place is known for, picked so two tiles of one
# map don't look alike at tile size. Value: (seed, subject).
ISLAND_MAP_LANDS = {
    "central Taiwan": {
        "nanzhuang": (1, "Nanzhuang old street, small old wooden houses with yellow osmanthus flowers by a stone "
                         "bridge over a mountain creek"),
        "sanyi": (1, "Sanyi wood carving, a big hand carved wooden owl statue and carved wooden figures beside a "
                     "carpenter's bench with chisels"),
        "shengxing": (1, "Shengxing old station, a small Japanese era wooden railway station with a grey tile roof "
                         "beside a single track entering a tunnel in green hills"),
        "tongxiao": (2, "Flying Cow Ranch, a big black and white dairy cow standing on green pasture in front of a "
                        "small red barn"),
        "gukeng": (1, "Gukeng coffee, green coffee trees with bright red coffee cherries on a terraced hillside and a "
                      "steaming cup of coffee"),
        "douliu": (1, "an orange orchard, small trees heavy with round bright orange citrus fruit and a bamboo basket "
                      "full of oranges"),
        "beigang": (1, "Beigang Chaotian Temple, an ornate red and gold Mazu temple with dragon roof ridges and a big "
                       "stone incense burner in front"),
        "xiluo": (2, "Xiluo Bridge, a long bold red steel truss bridge filling the base, crossing a wide river"),
        "wanggong": (1, "the Wanggong lighthouse, a tall black and white striped octagonal lighthouse on wet tidal "
                        "flats with oyster racks"),
        "tianwei": (1, "Tianwei flower gardens, neat rows of colorful flowers and potted plants beside a small "
                       "glass greenhouse"),
        "baguashan": (1, "Baguashan Great Buddha, a giant dark seated Buddha statue on a green hill top"),
        "lukang": (1, "Lukang old street, a narrow winding lane of red brick walls and red brick paving between old "
                      "Fujian style houses"),
        "zhushan": (1, "a tall green bamboo forest with fresh bamboo shoots and a little bamboo footbridge"),
        "jiji": (1, "the Jiji green tunnel, a road running under an arch of tall camphor trees with a bicycle"),
        "cingjing": (1, "Cingjing farm, fluffy white sheep on a green mountain meadow with a small European style "
                        "farmhouse"),
        "sunmoonlake": (1, "Sun Moon Lake, a deep blue mountain lake with a tall slender pagoda on a green hilltop "
                           "and a small boat on the water"),
        "dajia": (2, "Dajia taro, a big brown taro root cut in half showing pale purple speckled flesh, round "
                     "purple taro pastries and big heart shaped taro leaves"),
        "gaomei": (1, "Gaomei wetland, a row of white wind turbines over shining shallow tidal flats with a wooden "
                      "boardwalk"),
        "tunghai": (2, "the Luce Memorial Chapel, two tall curved roof halves of golden yellow diamond tiles "
                       "leaning together like hands in prayer with a thin strip of glass along the ridge, a modern "
                       "church on a green lawn"),
        "fengjia": (1, "Fengjia night market, a lively street of food stalls with colorful striped umbrellas and "
                       "strings of light bulbs"),
    },
    "southern Taiwan": {
        "budai": (1, "the Budai high heel church, a giant blue glass high heeled shoe shaped building by the sea"),
        "dongshi": (2, "Dongshi oysters, a big pile of rough grey oyster shells, one opened showing the oyster, on a "
                       "wooden raft at the edge of a calm sea with bamboo oyster racks"),
        "fenqihu": (2, "the Fenqihu railway lunch box, an open round metal lunch box seen from above filled with white "
                       "rice, a fried pork chop, a braised egg and pickles, a small red mountain train behind it"),
        "alishan": (1, "Alishan, a small red forest train among giant ancient cypress trees above a sea of clouds "
                       "at sunrise"),
        "jiadong": (1, "Pingtung wax apples, a heap of glossy dark red bell shaped wax apple fruit under a wax apple "
                       "tree"),
        "sandimen": (2, "Sandimen, two tall carved wooden Paiwan indigenous totem posts with snake patterns and "
                        "strings of colorful glass beads at the end of a footbridge over a mountain river"),
        "wutai": (2, "Wutai, a small Rukai indigenous house whose walls and roof are made of flat stacked grey "
                     "slate plates, a wooden door, white lily flowers in front"),
        "donggang": (1, "Donggang bluefin tuna, a giant bluefin tuna fish on a harbor dock beside a fishing boat"),
        "yanshui": (1, "the Yanshui beehive fireworks festival, a tall wooden rack shooting bright colorful firework "
                       "rockets into the night sky"),
        "qigu": (1, "the Qigu salt mountain, a big white hill of salt with steps up its side beside square salt "
                    "pans"),
        "chihkan": (1, "Chihkan Tower in Tainan, two red Chinese pavilion towers with curved roofs on a red brick "
                       "base"),
        "anping": (1, "Anping Old Fort, a white lookout tower on top of old red brick walls with a small old "
                      "cannon"),
        "meinong": (1, "Meinong oil paper umbrellas, colorful painted paper umbrellas opened in a row beside a "
                       "rice field"),
        "cijin": (1, "Cijin, a small blue and white passenger ferry by a sandy beach and a seafood grill with shrimp "
                     "and squid skewers"),
        "lotuspond": (1, "the Dragon and Tiger Pagodas on Lotus Pond, two seven story pagodas on a lake reached "
                         "through the open mouths of a big dragon and a big tiger"),
        "pier2": (1, "the Pier-2 art center, an old red brick harbor warehouse painted with colorful murals and a "
                     "giant friendly robot sculpture"),
        "manzhou": (1, "Manzhou, a flock of grey-faced buzzard hawks soaring over green tropical hills"),
        "eluanbi": (1, "the Eluanbi lighthouse, a tall round white lighthouse on a green tropical cape above blue "
                       "sea"),
        "hengchun": (1, "the Hengchun old town gate, a stone city gate with a red tiled Chinese gate tower on top"),
        "kenting": (4, "Kenting, a white sand beach with two coconut palms and, in the turquoise sea, one wide "
                    "jagged grey rock shaped like a triangle with a sharp pointed top, cracked and flat sided"),
    },
    "eastern Taiwan": {
        "fuli": (1, "the Sixty Stone Mountain, a hillside covered in bright orange daylily flowers with a little "
                    "red pavilion"),
        "yuli": (2, "Yuli noodles, a big white bowl of thick yellow noodles in clear broth topped with sliced pork, "
                    "bean sprouts and green onions, chopsticks resting on the bowl"),
        "guangfu": (1, "the Guangfu sugar factory, Japanese era wooden houses and a tall red brick factory chimney "
                       "with bundles of sugar cane"),
        "ruisui": (1, "Ruisui rafting, a yellow rubber raft with paddles on a rushing river between rocky gorge "
                      "walls"),
        "changbin": (1, "the Baxian caves, a tall sea cliff with several dark caves above the Pacific coast"),
        "shitiping": (1, "Shitiping, stepped terraces of grey white coral rock with tide pools by a deep blue sea"),
        "chenggong": (1, "Sanxiantai, a long wavy footbridge of eight red and yellow arches crossing the sea to a "
                         "small rocky island"),
        "dulan": (1, "Dulan surfing, a colorful surfboard standing in the sand by a blue wave at the foot of a green "
                     "mountain"),
        "guanshan": (1, "the Guanshan bike path, a bicycle on a bridge with red railings over an irrigation canal "
                        "among green rice fields"),
        "luye": (1, "Luye highland, colorful hot air balloons floating over green tea fields"),
        "chishang": (1, "Chishang rice fields, a straight country road through golden rice paddies with one lone "
                        "tree and blue mountains"),
        "zhiben": (1, "Zhiben hot springs, a steaming rocky outdoor hot spring pool by a forest stream and a small "
                      "waterfall"),
        "liyulake": (1, "Liyu Lake, a calm green lake among mountains with white swan shaped pedal boats"),
        "qixingtan": (2, "Qixingtan, a curved shore covered in smooth round grey and white pebbles where small blue "
                         "waves wash in, a little stack of balanced pebbles on the beach"),
        "dongdamen": (3, "Dongdamen night market, a Taiwanese grilled sausage cart with a red and white striped "
                         "awning, plump sausages on a glowing charcoal grill, strings of round light bulbs above"),
        "taroko": (1, "Taroko Gorge, a small red roofed shrine on a white marble cliff above a waterfall and a "
                      "turquoise river"),
        "suao": (1, "Nanfang'ao harbor, colorful fishing boats under a big white single arch bridge"),
        "toucheng": (2, "the Lanyang Museum, a modern museum building with one steeply slanted roof like a tilted "
                        "wedge, walls of grey stone and glass stripes, standing at the edge of a shallow pond"),
        "luodong": (1, "the Luodong forestry park, a pond with floating logs and an old wooden logging train car"),
        "jiaoxi": (1, "a Jiaoxi hot spring foot bath, a steaming stone foot bath pool with wooden benches and a bowl "
                      "of hot spring eggs"),
    },
    "Taiwan's outlying islands": {
        "juguang": (1, "the blue tears of Matsu, a rocky island shore at night with glowing bright blue waves"),
        "dongyin": (1, "the Dongyin lighthouse, a white lighthouse and keeper's house on a steep rocky sea cliff"),
        "beigan": (1, "Chinbe village, old square granite stone houses stacked on a steep green hillside above the "
                      "sea"),
        "nangan": (1, "the Matsu goddess statue, a giant white stone statue of the sea goddess on a green hill top "
                      "above the sea"),
        "lieyu": (1, "a Kinmen wind lion god, a small stone lion statue standing upright wearing a red cape"),
        "jinhu": (1, "Kinmen peanut candy, blocks of crunchy peanut brittle candy in a paper box with peanuts"),
        "jinsha": (1, "the Shanhou folk village, rows of old Minnan houses with red tile swallowtail roofs"),
        "jincheng": (1, "Juguang Tower in Kinmen, a three story Chinese palace style tower with green roofs on a "
                        "stone base by a pond"),
        "guishan": (24, "a green mountain island in the open blue sea, one big wide rounded forest hill and, joined to it "
                       "by a low neck of land, one much smaller round forest hill at the left end, grey rocky cliffs "
                       "and white surf along the shore, blue water all around"),
        "liuqiu": (2, "the Liuqiu vase rock, a tall brown coral rock with a narrow bottom and a wide top like a "
                      "flower vase, a tuft of green bushes on its top, standing in turquoise water"),
        "orchid": (4, "a Tao tatala canoe from Orchid Island, side view of a long narrow wooden rowing boat lying on a "
                      "pebble beach, both ends curving up high into pointed tips, its hull painted white with red "
                      "and black zigzag lines and round eye patterns"),
        "greenisland": (1, "Green Island, a spotted sika deer beside a small white lighthouse on a green grassy "
                           "cape"),
        "huxi": (2, "the parting sea of Kuibishan, a winding path of black rocks and sand crossing turquoise sea at "
                    "low tide to a tall dark rocky islet, waves on both sides of the path"),
        "jibei": (2, "Jibei sand spit, a long narrow tongue of bright white sand curving far out into turquoise sea, "
                     "a big striped beach umbrella and a yellow banana boat on the water"),
        "xiyu": (1, "Penghu basalt, a cliff of tall dark hexagonal basalt columns by a small pond"),
        "baisha": (1, "the Tongliang great banyan, a giant old banyan tree spread over many poles like a green roof "
                      "beside a small temple"),
        "hujing": (1, "the Hujing sunken city, a small fishing boat over clear water above old sunken stone walls, a "
                      "small cliff island behind"),
        "wangan": (1, "Wang-an green sea turtles, a big green sea turtle crawling on a flat sandy beach with one low "
                    "flat strip of blue water along its edge"),
        "qimei": (1, "the Qimei twin hearts stone weir, two heart shaped stone fish traps in shallow turquoise sea"),
        "magong": (1, "Penghu cactus ice, a cup of bright purple pink cactus fruit ice cream beside a prickly pear "
                      "cactus with red fruit"),
    },
}
PROPS.update({f"island_land_{slug}": (seed, ISLAND_LOT.format(text, region))
              for region, lands in ISLAND_MAP_LANDS.items() for slug, (seed, text) in lands.items()})
ISLAND_CORNER = ("{}, a cute small game board corner illustration, three-quarter view from above, soft light from the "
                 "upper left, no lettering, " + STYLE)
PROPS.update({
    "island_corner_start": (2, ISLAND_CORNER.format(
        "a plain red arch gate with yellow, blue and green balloons on top over a short road")),
    "island_corner_rest": (1, ISLAND_CORNER.format(
        "a cozy roadside rest stop pavilion with a red roof and a cup of steaming tea on a stone table")),
    "island_corner_typhoon": (22, ISLAND_CORNER.format(
        "a palm tree bent far over sideways by a storm, all its leaves blown to the right, a dark grey storm cloud "
        "above it, slanting blue raindrops and one curly light blue swirl of wind")),
    "island_corner_rail": (1, ISLAND_CORNER.format(
        "a white Taiwanese high speed train with an orange and black stripe, front three-quarter view")),
    "island_chance": (1, ISLAND_CORNER.format(
        "a single face down orange playing card with a big white question mark on its back")),
    "island_house": (1, ("a tiny cute house with a red tiled roof, white walls and a green door, isometric "
                         f"three-quarter view from above, {STYLE}")),
})
SCREEN.update({name: "magenta" for name in PROPS if name.startswith("island_land_")})
SCREEN.update({"island_land_dajia": "blue", "island_land_magong": "blue"})
SCREEN.update({"island_corner_start": "magenta", "island_corner_rest": "magenta", "island_corner_rail": "magenta",
               "island_corner_typhoon": "magenta"})


# Alley Whiskers (2026-12-27 overhaul): a full four-frame trot for the cat
# and the dogs on the stands' seeds and a red lantern for the walls. The
# scared dogs above are drawn pale blue instead of tinted in code, and the egg
# puffs are shaped the Taiwanese way.
ALLEY_STRIDE = [
    "trotting, right front paw reaching far forward and left hind paw pushing off behind",
    "trotting mid stride, all four paws tucked under the body",
    "trotting, left front paw reaching far forward and right hind paw pushing off behind",
    "trotting mid stride, front paws together and hind paws together under the body, body slightly raised",
]
PROPS.update({f"alley_cat_run_{index}": (1, ALLEY_CAT.format(pose)) for index, pose in enumerate(ALLEY_STRIDE)})
PROPS.update({f"alley_dog_{name}_run_{index}": (1, ALLEY_DOG.format(text, pose))
              for name, text in ALLEY_DOGS.items() for index, pose in enumerate(ALLEY_STRIDE)})
PROPS.update({
    "alley_lantern": (1, f"a single round red paper lantern with gold caps and a short gold tassel, glowing, {STYLE}"),
})
CANVAS.update({name: 256 for name in PROPS if name.startswith(("alley_cat_run", "alley_dog_"))})

# Sweet Swap's shopkeeper behind the tray: a half figure in the wall band
# above the board, whose top edge hides her waist; she cheers on big chains.
PROPS["sweets_owner"] = (1, ("a cheerful plump middle aged Taiwanese corner shop auntie, short curly black permed "
                             "hair, round rosy cheeks and a warm kind smile, a pastel pink blouse with rolled up "
                             "sleeves under a red and white gingham apron, her hands resting together in front of "
                             "her, half body portrait from the waist up, the figure cut off straight across at the "
                             "waist, facing the viewer, chibi proportions with a big head, " + STYLE))
CANVAS["sweets_owner"] = 384
EDITS["sweets_owner_cheer"] = ("sweets_owner", 1, (
    "Make this same shop auntie cheer in delight: both hands thrown up beside her face, eyes squeezed happily shut, "
    "a big open mouth laugh. Keep the exact same face, hair, clothes, colors, thick dark outline and flat vector "
    "style, the same half body framing cut off at the waist, the same solid flat pure green background, no ground, "
    "no shadow, no text."))
CANVAS["sweets_owner_cheer"] = 384


def edit_canvas(source, screen, output):
    """A finished sprite back on its flat screen color, 768 px, for the edit model to redraw."""
    color = {"green": (0, 255, 0), "magenta": (255, 0, 255), "blue": (0, 0, 255)}[screen]
    sprite = Image.open(os.path.join(OUT, f"{source}.png")).convert("RGBA")
    sprite = sprite.crop(sprite.getchannel("A").getbbox())
    scale = EDIT_BODY / max(sprite.size)
    sprite = sprite.resize((round(sprite.width * scale), round(sprite.height * scale)), Image.LANCZOS)
    canvas = Image.new("RGBA", (768, 768), (*color, 255))
    canvas.alpha_composite(sprite, ((768 - sprite.width) // 2, (768 - sprite.height) // 2))
    canvas.convert("RGB").save(output)


def draw_edit(name, output):
    source, seed, prompt = EDITS[name]
    image = output + ".in.png"
    edit_canvas(source, SCREEN.get(name, "green"), image)
    mlxgen("qwen-image-edit-2511-8bit", output, prompt, seed, 20,
           ["--image", image, "--width", "768", "--height", "768"])


def draw(seed, prompt, output):
    mlxgen("z-image-turbo-8bit", output, prompt, seed, 8, ["--width", "768", "--height", "768"])


def fit(sprite, side=SIZE):
    """Crop to the subject and center it in the square canvas."""
    sprite = sprite.crop(sprite.getchannel("A").point(lambda a: 255 if a > 25 else 0).getbbox())
    scale = side / max(sprite.size)
    size = (round(sprite.width * scale), round(sprite.height * scale))
    # Premultiplied resize, as in make_characters.place.
    sprite = sprite.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")
    canvas = Image.new("RGBA", (side, side))
    canvas.alpha_composite(sprite, ((side - size[0]) // 2, (side - size[1]) // 2))
    return canvas


EDIT_BODY = 600  # px the source sprite fills in the edit model's 768 px input


def fit_floor(sprite, side):
    """An edited pose at its source's scale (the source filled the canvas
    and EDIT_BODY px of the edit input), shrunk only if it would overflow,
    standing on the canvas floor: the scene swaps it for the stand in place."""
    sprite = sprite.crop(sprite.getchannel("A").point(lambda a: 255 if a > 25 else 0).getbbox())
    scale = min(side / EDIT_BODY, side / max(sprite.size))
    size = (round(sprite.width * scale), round(sprite.height * scale))
    sprite = sprite.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")
    canvas = Image.new("RGBA", (side, side))
    canvas.alpha_composite(sprite, ((side - size[0]) // 2, side - size[1]))
    return canvas


def fit_wide(sprite, width):
    """Crop to the subject and scale it to `width`, keeping its own aspect."""
    sprite = sprite.crop(sprite.getchannel("A").point(lambda a: 255 if a > 25 else 0).getbbox())
    size = (width, round(sprite.height * width / sprite.width))
    return sprite.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")


def fit_round(sprite, side):
    """Fruit: the body's width — a stem or crown is narrower — fills the
    canvas width, its bottom on the canvas floor, and whatever rises above
    it makes the canvas taller. The scene centers the physics circle half a
    width up from the bottom, so the body sits exactly in its circle. Cropped
    at half alpha: a soft shadow the screen key left faint would otherwise
    widen the crop and shrink the body."""
    sprite = sprite.crop(sprite.getchannel("A").point(lambda a: 255 if a > 128 else 0).getbbox())
    size = (side, round(sprite.height * side / sprite.width))
    sprite = sprite.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")
    canvas = Image.new("RGBA", (side, max(side, size[1])))
    canvas.alpha_composite(sprite, (0, canvas.height - size[1]))
    return canvas


# The magenta key also cuts the hedge's pink flowers out, leaving holes the
# lawn shows through; close them with leaf green.
DEF_FILL_HOLES = {"def_hedge"}


STRAY_LINES = {"paddy_slingshot_3": ((355, 158), (397, 197))}


def erase_line(raw, start, end):
    """Paint a thin line the model added over the background back to background."""
    import numpy as np
    pixels = np.asarray(raw.convert("RGB")).copy()
    along = np.subtract(end, start) / np.hypot(*np.subtract(end, start))
    y, x = np.mgrid[:raw.height, :raw.width]
    dx, dy = x - start[0], y - start[1]
    run, off = dx * along[0] + dy * along[1], np.abs(dx * along[1] - dy * along[0])
    line = (run >= -2) & (run <= np.hypot(*np.subtract(end, start)) + 2) & (off < 5) & (pixels[..., 0] > 90)
    pixels[line] = np.median(pixels[0], axis=0)
    return Image.fromarray(pixels)


def sudoku_grid(sprite):
    """The model can't count: it prints 5 x 6 squares. Rule the paper 9 x 9 instead."""
    from PIL import ImageDraw
    zoom, left, top, cell = 8, 37, 45, 13
    sheet = sprite.resize((sprite.width * zoom, sprite.height * zoom), Image.LANCZOS)
    pen = ImageDraw.Draw(sheet)
    pen.rectangle([(left - 4) * zoom, (top - 10) * zoom, (left + 9 * cell + 4) * zoom, (top + 9 * cell + 9) * zoom],
                  fill=(255, 255, 255, 255))
    for line in sorted(range(10), key=lambda n: n % 3 == 0):
        width = 2.4 if line % 3 == 0 else 1
        color = (45, 52, 84, 255) if line % 3 == 0 else (150, 160, 185, 255)
        for box in ((line * cell - width / 2, -1.2, line * cell + width / 2, 9 * cell + 1.2),
                    (-1.2, line * cell - width / 2, 9 * cell + 1.2, line * cell + width / 2)):
            pen.rectangle([round((v + (left, top)[i % 2]) * zoom) for i, v in enumerate(box)], fill=color)
    return sheet.resize(sprite.size, Image.LANCZOS)


def def_fill_holes(sprite):
    from PIL import ImageFilter
    alpha = sprite.getchannel("A")
    closed = alpha.filter(ImageFilter.MaxFilter(19)).filter(ImageFilter.MinFilter(19))
    mask = Image.new("L", sprite.size, 0)
    mask.putdata([255 if c >= 128 and a < 128 else 0 for c, a in zip(closed.getdata(), alpha.getdata())])
    leaf = Image.new("RGBA", sprite.size, (63, 154, 53, 255))
    sprite.paste(leaf, (0, 0), mask)
    return sprite


DROP_HAZE = {"pet_owl_legend"}


def drop_haze(sprite):
    from PIL import ImageChops, ImageFilter
    alpha = sprite.getchannel("A")
    near = alpha.point(lambda a: 255 if a >= 128 else 0).filter(ImageFilter.MaxFilter(9))
    sprite.putalpha(ImageChops.multiply(alpha, near))
    return sprite


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        for name in sys.argv[1:] or [*PROPS, *EDITS]:
            screen = SCREEN.get(name, "green")
            raw = os.path.join(tmp, f"{name}.png")
            if name in EDITS:
                draw_edit(name, raw)
                sprite = fit_floor(key(Image.open(raw)), CANVAS.get(name, SIZE))
                if name in EDIT_MIRROR:
                    sprite = sprite.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
                sprite.save(os.path.join(OUT, f"{name}.png"))
                print(f"  {name}.png")
                continue
            seed, prompt = PROPS[name]
            prompt = prompt.replace("pure green background", f"pure {screen} background")
            if name in RAW_SIZE:
                width, height = RAW_SIZE[name]
                mlxgen("z-image-turbo-8bit", raw, prompt, seed, 8, ["--width", str(width), "--height", str(height)])
            else:
                draw(seed, prompt, raw)
            out = os.path.join(OUT, f"{name}.png")
            if name == "gallery_frame_gilt":
                gilt = gallery_frame(Image.open(raw), CANVAS[name])
                gilt.save(out)
                gallery_walnut(gilt).save(os.path.join(OUT, "gallery_frame_walnut.png"))
                continue
            image = Image.open(raw)
            if name in STRAY_LINES:
                image = erase_line(image, *STRAY_LINES[name])
            if name in FIT_WIDE:
                sprite = fit_wide(key(image), FIT_WIDE[name])
            else:
                fitter = fit_round if name in ROUND else fit
                sprite = fitter(key(image), CANVAS.get(name, SIZE))
            if name in DEF_FILL_HOLES:
                sprite = def_fill_holes(sprite)
            if name in DROP_HAZE:
                sprite = drop_haze(sprite)
            if name == "sudoku_paper":
                sprite = sudoku_grid(sprite)
            sprite.save(out)
            print(f"  {name}.png")
