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
# Fruit Fusion's physics bodies are circles: each fruit is a ball seen
# face-on, and fit_round lines its body up with the circle. A short stem
# is fine; a green leaf on the green screen would key out to an outline.
STEM = "a tiny brown stem on top"
FRUIT = ("perfectly round ball shape filling the whole frame, a cute happy face with big shiny black "
         "eyes, rosy cheeks and a small smile, front view")

# name: (seed, prompt). Nothing green on the green screen: the chroma key
# would cut it out. SCREEN paints those sprites on another color.
PROPS = {
    "bug_ant": (1, ("a cute chibi cartoon red ant with big eyes walking toward the viewer, "
                    f"front view, {STYLE}")),
    "bug_roach": (1, ("a cute chibi cartoon brown cockroach with long antennae and big eyes "
                      f"scurrying toward the viewer, front view, {STYLE}")),
    "bug_beetle": (3, ("a cute chibi cartoon big dark purple rhinoceros beetle with a horn and "
                       f"a shiny armored shell walking toward the viewer, front view, {STYLE}")),
    "bug_mosquito": (2, ("a cute chibi cartoon grey mosquito with big eyes, thin striped legs, "
                         f"a long needle nose and see-through wings, flying, front view, {STYLE}")),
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
    "toy_copter": (3, ("a toy bamboo-copter, two light tan wooden propeller blades on a short wooden "
                       f"stick with a round red cap in the middle, seen from above at an angle, {STYLE}")),
    "toy_crane": (3, ("a cute origami paper crane folded from bright red paper, seen from directly "
                      f"above, top-down view, wings spread wide, {STYLE}")),
    "toy_kite": (3, ("a traditional diamond shaped paper kite with bright red, yellow and blue "
                     f"triangle panels and a short ribbon tail, flat front view, {STYLE}")),
    "toy_blimp": (3, ("a big cute toy remote control blimp airship, silver gray body with red stripes, "
                      f"tail fins and two small side propellers, seen from directly above, top-down view, {STYLE}")),
    "toy_balloon": (1, ("a shiny round yellow toy balloon with a curly string tied to a small wooden "
                        f"crate hanging below, front view, {STYLE}")),
    "lab_rack": (3, ("a small wooden test tube rack holding three glass test tubes filled with bright "
                     f"red, blue and yellow potions, front view, {STYLE}")),
    "train_engine": (1, ("a toy steam locomotive seen from directly above, bird's eye top-down view, only the "
                         "roof visible: a long round black boiler pointing up with a red smokestack circle near "
                         "the top end, a red cab roof at the bottom end, gold bands across the boiler, "
                         f"{STYLE}")),
    "train_car": (3, ("a small open wooden rail cart loaded with a neat bundle of purple sugarcane stalks "
                      "lying lengthwise, no leaves, brown wooden planks, dark iron corners, seen from "
                      f"directly above, top-down view, {STYLE}")),
    "item_cane": (1, ("a bundle of five short purple-skinned sugarcane stalks tied with a straw rope, "
                      f"segmented joints, cut ends, no leaves, {STYLE}")),
    "item_popsicle": (1, ("a rectangular red bean ice popsicle on a flat wooden stick, pale lilac ice "
                          f"dotted with dark red beans, front view, {STYLE}")),
    # Sweet Swap's six sweets: a different shape for every color, so the
    # board still reads without telling the colors apart.
    "sweet_red": (1, ("a round red and white swirl lollipop, a perfect flat circle with a bold red "
                      f"spiral, a very short white stick at the bottom, front view, {STYLE}")),
    "sweet_orange": (1, ("a half moon shaped orange jelly candy slice like a citrus segment, sugar "
                         f"coated, flat edge at the bottom, bright orange, front view, {STYLE}")),
    "sweet_yellow": (1, ("a single square golden yellow milk caramel candy block with rounded corners, "
                         f"front view, {STYLE}")),
    "sweet_blue": (1, ("a small bright blue glass Ramune marble soda bottle with a pinched neck and a "
                       f"glass marble inside, front view, {STYLE}")),
    "sweet_purple": (1, ("a glossy purple grape gummy candy shaped like a water drop, pointed tip at the "
                         f"top, round bottom, front view, {STYLE}")),
    "sweet_pink": (1, f"a puffy pink heart shaped marshmallow candy, front view, {STYLE}"),
    "sweet_wrap": (1, ("a shiny white cellophane candy wrapper shaped like a bow tie, twisted ends "
                       f"fanning out to the left and right, empty, front view, {STYLE}")),
    "sweet_bomb": (1, ("a shiny round glass marble with rainbow swirls of red, orange, yellow, blue, "
                       f"purple and pink inside, sparkling, no green, front view, {STYLE}")),
    "sweet_jar": (1, ("a round glass candy jar with a red lid, full of colorful candies: red lollipops, "
                      f"orange jelly slices, yellow caramels and pink hearts, no green, front view, {STYLE}")),
    "fruit_1": (1, f"a single longan fruit with smooth light tan brown skin, no leaves, {FRUIT}, {STYLE}"),
    "fruit_2": (2, f"a single kumquat with glossy bright yellow orange skin and {STEM}, {FRUIT}, {STYLE}"),
    "fruit_3": (2, f"a single lychee with bumpy bright red skin and {STEM}, {FRUIT}, {STYLE}"),
    "fruit_4": (2, f"a single pink wax apple with glossy light pink skin and {STEM}, {FRUIT}, {STYLE}"),
    "fruit_5": (1, f"a single passion fruit with smooth glossy deep purple skin and {STEM}, {FRUIT}, {STYLE}"),
    "fruit_6": (2, f"a single guava with smooth pale light green skin, no leaves, {FRUIT}, {STYLE}"),
    "fruit_7": (2, f"a single ripe Taiwanese Irwin mango with glossy red orange skin and {STEM}, {FRUIT}, {STYLE}"),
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
    "island_icon": (1, ("two white dice with red pips, a small toy house with a red roof and a tiny red pennant "
                        "flag on top, and a short stack of shiny gold coins, grouped together, nothing written "
                        f"on them, front view, {STYLE}")),

    # Scout Camp: everything stands on a top-down grass map, drawn front on
    # like the lawn bugs. Anything leafy goes on magenta (see SCREEN).
    "camp_tree": (1, ("a round fluffy cartoon broadleaf tree, a short thick brown trunk and one big round "
                      f"bushy dark green canopy, no fruit, front view, {STYLE}")),
    "camp_stump": (1, ("a short cut tree stump with pale rings on its flat top and brown bark, a small wood "
                       f"chip beside it, front view, {STYLE}")),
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
    "flood_umbrella": (1, ("a single open red umbrella with a curved wooden handle, seen from the side at a slight "
                           f"angle, {STYLE}")),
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
    "beetle_longhorn_3": (1, ("round weevil with a long snout and a glossy black shell decorated with bright "
                              "turquoise rings and dots")),
    "beetle_longhorn_4": (1, ("longhorn beetle with a pale sky blue shell with black bands and long blue and black "
                              "tufted antennae")),
    "beetle_longhorn_5": (1, ("giant king longhorn beetle with a big dark mahogany body, gold trim, strong jaws and "
                              "very long thick antennae")),
    "beetle_glow_1": (1, "round red ladybug with seven black spots"),
    "beetle_glow_2": (1, "firefly with a black body, an orange collar and a softly glowing yellow tail lantern"),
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
    "beetles_king": (1, ("giant stag beetle king boss wearing a little gold crown, huge glossy black jaws and a "
                         "dark red shell")),
}
PROPS.update({name: (seed, BEETLE.format(text)) for name, (seed, text) in BEETLES.items()})
PROPS.update({name: (seed, FOE.format(text)) for name, (seed, text) in FOES.items()})
PROPS["beetles_honey"] = (1, ("a single round glossy golden honeydew drop, like a big shiny bead of amber "
                              f"honey with a white highlight, front view, {STYLE}"))
PROPS["beetles_sap"] = (1, ("a single glowing drop of thick orange tree sap shaped like a teardrop, glossy "
                            f"with a white highlight, front view, {STYLE}"))
PROPS["beetles_icon"] = (1, ("a glossy chestnut brown rhinoceros beetle with a long forked horn standing proudly "
                             f"on a short piece of tree branch, side view, {STYLE}"))

# The blimp boss spans half the screen, 3x of which needs a bigger canvas;
# so do the bigger fruit (the watermelon is 164 pt across on a 393 pt screen),
# the alley's utility poles towering over the runner, and the truck, a menu icon.
CANVAS = {"toy_blimp": 576, "fruit_6": 256, "fruit_7": 288, "fruit_8": 352, "fruit_9": 384,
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
CANVAS.update({"beetles_hornet": 384, "beetles_frog": 384, "beetles_king": 384})
SCREEN.update({name: "magenta" for name in ("beetle_scarab_4", "beetle_scarab_5", "beetle_longhorn_2",
                                            "beetle_longhorn_3", "beetles_mantis", "beetles_frog")})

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
    "puppet_fox": (1, (f"{PUPPET}, a sly fox spirit with orange fur, tall pointed ears and narrow eyes, a "
                       f"purple robe, {STYLE}")),
    "puppet_snake": (2, (f"{PUPPET}, a snake demon whose carved head is a purple scaly snake head facing "
                         f"the viewer, a forked red tongue and yellow eyes, a dark grey robe, {STYLE}")),
    "puppet_bat": (1, (f"{PUPPET}, a bat demon with big black leathery wings spread wide, pointed ears and "
                       f"small fangs, a dark purple robe, {STYLE}")),
    "puppet_ruffian": (1, (f"{PUPPET}, a scruffy street ruffian with messy hair, a scar on his cheek and a "
                           f"smirk, a torn grey vest, {STYLE}")),
    "puppet_hound": (1, (f"{PUPPET}, a snarling brown guard dog head with a spiked red collar, a brown "
                         f"robe, {STYLE}")),
    "puppet_thug": (1, (f"{PUPPET}, a burly bald hired thug with a frown and thick eyebrows, a brown sleeveless "
                        f"vest, big fists, {STYLE}")),
    "puppet_blade": (1, (f"{PUPPET}, a masked swordsman in black clothes with a red cloth mask over his face, "
                         f"holding a broad saber, {STYLE}")),
    "puppet_spear": (1, (f"{PUPPET}, a wandering spearman with a stubbly beard, an orange robe, holding a "
                         f"spear with a red tassel, {STYLE}")),
    "puppet_imp": (1, (f"{PUPPET}, a mountain goblin with a bright red face, blue striped cheeks like a "
                       f"mandrill, shaggy brown hair and big teeth, a leaf cape, {STYLE}")),
    "puppet_black_dog": (1, (f"{PUPPET}, a black dog spirit with glowing yellow eyes and pointed ears, a dark "
                             f"robe and a broken iron chain around its neck, {STYLE}")),
    "puppet_tiger_aunt": (1, (f"{PUPPET}, an old granny tiger spirit, an orange striped tiger face with "
                              f"whiskers and a toothy grin, a grey bun with a red flower, an old woman's dark "
                              f"blue jacket, {STYLE}")),
    "puppet_croupier": (1, (f"{PUPPET}, a fat gambling den boss with a thin mustache and gold rings, a shiny "
                            f"purple silk robe, holding a bamboo dice cup, {STYLE}")),
    "puppet_bully": (1, (f"{PUPPET}, a hulking local bully with a big belly, angry eyebrows and a red "
                         f"bandana, an open black jacket, {STYLE}")),
    "puppet_official": (1, (f"{PUPPET}, a corrupt old magistrate villain with a white patch painted over his "
                            f"nose like an opera clown, a long thin mustache, a black winged official hat and "
                            f"a red official robe, holding a golden abacus, {STYLE}")),
    "puppet_monk": (1, (f"{PUPPET}, a big jolly drunken monk with a bald head, rosy cheeks and wooden prayer "
                        f"beads, an orange robe, holding a wine gourd, {STYLE}")),
    "puppet_bell_blade": (1, (f"{PUPPET}, a fierce swordsman with a straw hat and a scar, a dark red robe, "
                              f"holding a saber hung with small bronze bells, {STYLE}")),
    "puppet_judge": (1, (f"{PUPPET}, a stern underworld judge with a dark iron grey face, a long black beard "
                         f"and fierce eyebrows, a black official hat and a dark red robe, holding a big ink "
                         f"brush, {STYLE}")),
    "puppets_weapon": (1, f"a short straight sword with a red tassel on its hilt, lying diagonally, {STYLE}"),
    "puppets_gourd": (1, (f"an orange brown medicine gourd calabash tied with a red cord around its waist, "
                          f"{STYLE}")),
    "puppets_ingot": (1, f"a shiny silver ingot, a boat shaped yuanbao, {STYLE}"),
    "puppets_icon": (2, ("a miniature Taiwanese glove puppet theater stage, a carved red and gold wooden frame "
                         "with deep red curtains, two colorful glove puppets with big painted heads and silk "
                         "robes fighting on its stage, a hero with a sword and a villain, no plaques, no "
                         f"signboard, no writing, no characters, front view, {STYLE}")),
})
# The heroes and the bosses stand about 110 pt tall in a battle; 3x of it.
for _name in ("puppet_sister", "puppet_liao", "puppet_swallow", "puppet_imp", "puppet_black_dog",
              "puppet_tiger_aunt", "puppet_croupier", "puppet_bully", "puppet_official", "puppet_monk",
              "puppet_bell_blade", "puppet_judge", "puppets_icon"):
    CANVAS[_name] = 320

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
    "quest_boss_portrait": (1, "framed painting of a curly haired old music teacher in a gold frame, his eyes "
                               "glancing sideways"),
    "quest_boss_shadow": (1, "dark navy blue shadow kid running fast, made of soft shadow, glowing white eyes"),
    "quest_boss_statue": (1, "small bronze statue of a kind round old school headmaster with a bow tie stepping off "
                             "its stone pedestal, a made up cartoon person"),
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
    "quest_gear_pad": (1, "translucent pink plastic school desk pad with rounded corners"),
    "quest_gear_eraser": (1, "white rectangular eraser in a blue paper sleeve"),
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
    "prism_icon": (1, ("a clear glass triangular prism splitting a white beam of light into a red, green and blue "
                       "rainbow fan, a small glowing red paper lantern beside it, " + STYLE)),
})
SCREEN.update({"prism_pot": "magenta", "prism_icon": "blue"})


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
PROPS.update({f"alley_dog_{name}_scared": (1, ALLEY_DOG.format(text, ALLEY_SCARED))
              for name, text in ALLEY_DOGS.items()})
ALLEY_SNACKS = [
    "a grilled Taiwanese sausage on a bamboo stick",
    "a tanghulu skewer of shiny red candied hawthorn berries",
    "three small golden egg puff cakes shaped like little fish",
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
PROPS["machine_icon"] = (1, ("a small clear glass laboratory beaker with bright pink liquid inside, a short wooden "
                             "ramp leaning into it with a shiny silver steel ball rolling down the ramp, a red coil "
                             f"spring and two white dominoes standing beside the beaker, {STYLE}"))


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


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        for name in sys.argv[1:] or PROPS:
            seed, prompt = PROPS[name]
            screen = SCREEN.get(name, "green")
            raw = os.path.join(tmp, f"{name}.png")
            draw(seed, prompt.replace("pure green background", f"pure {screen} background"), raw)
            fitter = fit_round if name in ROUND else fit
            fitter(key(Image.open(raw), screen), CANVAS.get(name, SIZE)).save(os.path.join(OUT, f"{name}.png"))
            print(f"  {name}.png")
