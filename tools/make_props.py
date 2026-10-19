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
}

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
