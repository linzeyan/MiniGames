"""Generate the wide sprites of Up We Go, Down We Go and Trash Truck Dash:
platforms and the shaft's ceiling spikes, painted in the same thick
dark outline and cel shading as the characters, on a flat screen color the
chroma key cuts out (make_characters.key).

make_props.py fits every sprite into a square canvas; a platform is five
times as wide as it is tall, so here each one is drawn on a landscape raw,
cropped to the subject and scaled to a width (WIDTH), its height following.
The scenes size the node from the texture's own aspect.

    /usr/bin/lockf -k /tmp/smallgame-mlxgen.lock python3 tools/make_ledges.py [name ...]
"""
import os
import sys
import tempfile

from PIL import Image

from make_characters import OUT, key, mlxgen

LEDGE = ("single 2D mobile game platform sprite, seen straight from the side, one long flat horizontal slab "
         "filling the width of the picture, a flat walkable top, rounded finished ends at the left and right, "
         "flat vector illustration, clean thick dark outline, simple cel shading, light from the upper left, "
         "bright friendly colors, solid flat pure green background, nothing else in the picture, no shadow, "
         "no text")

# name: (seed, prompt, screen color, width px)
LEDGES = {
    # Shared by both climbers: grass is the safe platform, snow crumbles.
    "climb_grass": (1, ("a floating ledge of brown earth with a thick layer of bright green grass on its flat "
                        f"top, a few small pebbles and roots in the soil, {LEDGE}"), "magenta", 384),
    "climb_snow": (1, ("a floating ledge of packed white snow over pale blue ice, visible cracks running through "
                       f"the ice, small icicles hanging under it, {LEDGE}"), "green", 384),
    # Up We Go's moving platform: the tutorial calls it purple.
    "tower_planet": (1, ("a floating flat slab of glossy purple space rock with round craters and a few tiny "
                         f"glowing yellow crystals, {LEDGE}"), "green", 384),
    # Down We Go: spikes hurt, sand is the conveyor.
    "shaft_spikes": (1, ("a grey stone slab with a dense row of sharp steel spikes standing up along its whole "
                         f"top, each spike tip painted red, {LEDGE}"), "green", 384),
    "shaft_belt": (1, ("a conveyor belt platform: a golden sand colored belt with a row of dark arrow marks "
                       "pointing the same way, wrapped around round grey steel rollers at both ends, yellow and "
                       f"black hazard stripes along its side, {LEDGE}"), "green", 384),
    "shaft_ceiling": (1, ("a long horizontal row of many sharp rusty iron spikes hanging straight down from a "
                          "rough dark grey rock beam, all spikes the same size and evenly spaced, the beam and "
                          "spikes reaching the left and right edges of the picture, single 2D mobile game sprite, "
                          "flat vector illustration, clean thick dark outline, simple cel shading, solid flat pure "
                          "green background, no shadow, no text"), "green", 768),
}


def ledge_draw(seed, prompt, output):
    mlxgen("z-image-turbo-8bit", output, prompt, seed, 8, ["--width", "1024", "--height", "512"])


def ledge_fit(sprite, width):
    """Crop to the subject and scale it to `width`, height following."""
    sprite = sprite.crop(sprite.getchannel("A").point(lambda a: 255 if a > 25 else 0).getbbox())
    size = (width, round(sprite.height * width / sprite.width))
    return sprite.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")


def ledge_make(name, seed=None, out_dir=OUT):
    default, prompt, screen, width = LEDGES[name]
    seed = default if seed is None else seed
    with tempfile.TemporaryDirectory() as tmp:
        raw = os.path.join(tmp, f"{name}.png")
        ledge_draw(seed, prompt.replace("pure green background", f"pure {screen} background"), raw)
        path = os.path.join(out_dir, f"{name}.png")
        ledge_fit(key(Image.open(raw), screen), width).save(path)
    return path


if __name__ == "__main__":
    for name in sys.argv[1:] or LEDGES:
        print(f"  {ledge_make(name)}")
