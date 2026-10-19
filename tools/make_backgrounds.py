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
}

# Scrolling backdrops, and the rows cross-faded to make them repeat.
TILES = {"bg_raid"}
BLEND = 256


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
        image.save(os.path.join(OUT, f"{name}.jpg"), quality=85)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name in sys.argv[1:] or BACKDROPS:
        width, height, seed, prompt = BACKDROPS[name]
        generate(name, width, height, seed, prompt)
        print(f"  {name}.jpg")
