"""Build the app icon as an Icon Composer document (AppIcon.icon).

iOS 26 renders .icon layers as Liquid Glass (lit edges, depth between groups)
and derives the dark / tinted / clear appearances itself; Xcode flattens the
same document into the classic PNG icon for older iOS. Three groups:
- front: the hero jumping with a marble held high, the same kid as the
  in-game sprite (described as make_characters.STANDS["player"]).
- props: a jigsaw piece and a goldfish from the collection (Masterpiece
  Jigsaw, Happy Fishing) flying round him, each in its own corner and its
  own layer so the glass gives them depth.
- back: a white disc turned frosted glass by group translucency. One big
  simple shape is what makes the glass read.

    python3 tools/make_icon.py

Raws are cached in build/raws/icon_<name>-s<seed>.png; delete one to redraw it.
Preview an appearance without Xcode (Default, Dark, TintedDark, ClearLight):
    ictool SmallGame/Resources/AppIcon.icon --export-image --output-file out.png \\
        --platform iOS --rendition Default --width 1024 --height 1024 --scale 1
"""
import json
import os
import shutil
import subprocess

from PIL import Image

from make_characters import MODELS, RAWS, key_green

# Relative to this script, so a git worktree writes into its own checkout.
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../SmallGame/Resources/AppIcon.icon/")
SIZE = 1024

# The kid in an action pose (described as make_characters.STANDS["player"]),
# and two of the collection's pieces flying in behind him; each its own layer
# so Liquid Glass gives them depth. (seed, prompt), drawn on green.
KID_STYLE = ("single 2D mobile game character sprite, centered, chibi proportions with big head, flat vector "
             "illustration, clean thick dark outline, simple cel shading, bright friendly colors, solid flat pure "
             "green background, no ground, no shadow, no text")
PROP_STYLE = ("single 2D mobile game sprite, centered, flat vector illustration, clean thick dark outline, simple "
              "cel shading, bright friendly colors, solid flat pure green background, no ground, no shadow, no text")
ART = {
    "kid": (1, ("a cheerful Taiwanese elementary school boy wearing a soft round yellow cloth school hat with a short "
                "brim all around, white short sleeve school shirt with a collar, navy blue shorts, white socks, black "
                "sneakers, jumping happily up in the air facing the viewer, his right arm raised high holding up a big "
                "shiny red glass marble, his left arm stretched out to the side, knees bent with feet tucked up, big "
                f"excited open mouth smile, full body, {KID_STYLE}")),
    "puzzle": (1, ("one single classic jigsaw puzzle piece on its own, glossy golden yellow cardboard, a square body "
                   "with two round knobs sticking out and two round holes cut in, slightly tilted, front view, no "
                   f"flowers, {PROP_STYLE}")),
    "fish": (1, ("one single cute round orange goldfish leaping, curved tail fin, big friendly eye, side view, "
                 f"{PROP_STYLE.replace('no ground', 'no water, no ground')}")),
}

# name: (height in the icon, center x, center y from the top, degrees counterclockwise)
LAYOUT = {
    "kid": (780, 548, 590, 0),
    "puzzle": (230, 235, 745, 14),
    "fish": (190, 845, 215, 18),
}

DISC = ('<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024">'
        '<circle cx="512" cy="520" r="410" fill="#fff"/></svg>\n')

ICON = {
    "fill": {
        "linear-gradient": ["extended-srgb:0.38000,0.72000,1.00000,1.00000",
                            "extended-srgb:0.07000,0.22000,0.60000,1.00000"],
        "orientation": {"start": {"x": 0.5, "y": 0}, "stop": {"x": 0.5, "y": 0.8}},
    },
    "groups": [
        {
            "layers": [{"image-name": "kid.png", "name": "kid"}],
            "shadow": {"kind": "neutral", "opacity": 0.5},
            # Opaque: a see-through face just looks washed out.
            "translucency": {"enabled": False, "value": 0.5},
        },
        {
            "layers": [{"image-name": "puzzle.png", "name": "puzzle"}, {"image-name": "fish.png", "name": "fish"}],
            "shadow": {"kind": "neutral", "opacity": 0.4},
            "translucency": {"enabled": False, "value": 0.5},
        },
        {
            "layers": [{"image-name": "disc.svg", "name": "disc", "opacity": 0.7}],
            "shadow": {"kind": "neutral", "opacity": 0.5},
            "translucency": {"enabled": True, "value": 0.6},
        },
    ],
    "supported-platforms": {"circles": ["watchOS"], "squares": "shared"},
}


def raw(name):
    seed, prompt = ART[name]
    path = os.path.join(RAWS, f"icon_{name}-s{seed}.png")
    if not os.path.exists(path):
        os.makedirs(RAWS, exist_ok=True)
        width, height = (768, 1024) if name == "kid" else (768, 768)
        subprocess.run(["/usr/bin/lockf", "-k", "/tmp/smallgame-mlxgen.lock", "mlxgen", "generate", "--model",
                        MODELS + "z-image-turbo-8bit", "--prompt", prompt, "--seed", str(seed), "--steps", "8",
                        "--width", str(width), "--height", str(height), "--output", path], check=True)
    return Image.open(path)


def layer(sprite, height, x, y, angle):
    sprite = key_green(sprite)
    sprite = sprite.crop(sprite.getchannel("A").point(lambda a: 255 if a > 25 else 0).getbbox())
    width = round(sprite.width * height / sprite.height)
    sprite = sprite.convert("RGBa").resize((width, height), Image.LANCZOS)
    sprite = sprite.rotate(angle, Image.BICUBIC, expand=True).convert("RGBA")
    canvas = Image.new("RGBA", (SIZE, SIZE))
    canvas.paste(sprite, (x - sprite.width // 2, y - sprite.height // 2), sprite)
    return canvas


if __name__ == "__main__":
    layers = {name: layer(raw(name), *LAYOUT[name]) for name in LAYOUT}
    shutil.rmtree(OUT, ignore_errors=True)
    os.makedirs(OUT + "Assets")
    for name, image in layers.items():
        image.save(OUT + f"Assets/{name}.png")
    with open(OUT + "Assets/disc.svg", "w") as f:
        f.write(DISC)
    with open(OUT + "icon.json", "w") as f:
        json.dump(ICON, f, indent=2)
    print(f"  {OUT}")
