"""Generate the character sprites: a Taiwanese schoolkid hero and his rival,
the hero seen from behind for Trash Truck Dash, and the walk frames of Scout
Camp's scout and After-School Quest's class leaders (WALKS, below).

Two local models, because one can't do both jobs:
- Z-Image-Turbo draws each character's standing pose from text.
- Qwen-Image-Edit redraws that stand into the other poses. Prompting each
  pose from scratch gives a different kid every time; editing the stand keeps
  the face, clothes and outline identical.
Both paint on flat green, and a chroma key turns that into alpha — no matting
model is installed, and the thick outlines key cleanly.

Every pose lands on one canvas, feet on the bottom edge: scenes draw the
sprite into a fixed rect that doubles as the hitbox (Rooftop Run's slide is
the exception, see WIDE). The edit model neither
keeps the input resolution nor the character's size in frame, so each pose
states how much of the canvas height it should fill (a crouch is shorter
than a stand) instead of inheriting a scale from its source pixels.
Qwen-Image-Edit takes ~12 min per pose on an M5 Max; the whole run ~38 min
before the walk frames, which add 15 edits (~3 h). Raws for the walk frames
are cached in build/raws/, so re-rolling one seed redraws only that frame.
The GPU is shared; run it behind the lock:

    /usr/bin/lockf -k /tmp/smallgame-mlxgen.lock python3 tools/make_characters.py [name ...]
"""
import hashlib
import os
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image
from scipy import ndimage

# Relative to this script, so a git worktree writes into its own checkout.
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../SmallGame/Resources/Sprites/")
MODELS = "/Users/ricky/git/mlx-dir/models/AbstractFramework/"
CANVAS = (192, 252)  # ~0.76 aspect, the scenes' 26x34 pt player rect; 3x the 56 pt menu icon

STYLE = ("single 2D mobile game character sprite, full body from head to shoes, centered, "
         "facing the viewer, chibi proportions with big head, flat vector illustration, clean "
         "thick dark outline, simple cel shading, bright friendly colors, solid flat pure green "
         "background, no ground, no shadow, no text")
KEEP = ("Keep the exact same character design, face, clothes, colors, thick dark outline and "
        "flat vector style. Full body visible, same scale, same solid flat pure green "
        "background, no ground, no shadow, no text.")

# character: (seed, prompt) for the text-to-image stand
STANDS = {
    "player": (3, ("a cheerful Taiwanese elementary school boy wearing a soft round yellow cloth "
                   "school hat with a short brim all around, white short sleeve school shirt with "
                   "a collar, navy blue shorts, white socks, black sneakers, standing relaxed with "
                   f"arms at his sides, {STYLE}")),
    # Snowball Fight's hero: the same schoolkid dressed for the snow, the
    # school's yellow cap become a yellow beanie, in the warm colors the blue
    # rival team lacks.
    "snow_player": (1, ("a cheerful Taiwanese elementary school boy dressed for the snow, a yellow knit beanie with "
                        "a pom pom, a puffy bright red winter jacket, red mittens, navy blue snow pants, black snow "
                        f"boots, standing relaxed with arms at his sides, {STYLE}")),
    "enemy": (29, ("a mischievous rival kid wearing a blue knit beanie with a white pom pom, puffy "
                   "blue winter jacket, blue scarf, dark pants, black boots, standing relaxed with "
                   f"arms at his sides, {STYLE}")),
}

# sprite name: (character, None for the stand itself or (seed, edit prompt),
#               fraction of the canvas height the pose fills)
POSES = {
    "player_stand": ("player", None, 0.85),
    "player_jump": ("player", (2, ("Make this same boy jump in the air: both arms raised up high, "
                                   "knees bent with feet tucked up, excited open-mouth smile. "
                                   f"{KEEP}")), 1.0),
    "player_duck": ("player", (3, ("Make this same boy squat all the way down like a frog about to leap: "
                                   "both sneakers flat on the floor side by side, knees bent wide apart, "
                                   "arms pulled back, determined face. "
                                   f"{KEEP}")), 0.8),
    # Down We Go's spikes and ceiling, Up We Go's fall off the bottom.
    "player_hurt": ("player", (1, ("Make this same boy get hurt: flinching backward off balance, eyes squeezed "
                                   "shut, mouth open in a loud ouch, both arms flung up beside his head, one knee "
                                   f"raised. {KEEP}")), 0.85),
    "enemy_stand": ("enemy", None, 0.85),
    "enemy_hit": ("enemy", (1, ("Make this same kid get hit by a snowball: leaning back off "
                                "balance, eyes squeezed shut as X marks, white snow splattered on "
                                f"his face and jacket. {KEEP}")), 0.8),
    "snow_player_stand": ("snow_player", None, 0.85),
    "snow_player_throw": ("snow_player", (1, ("Make this same boy throw a snowball overhand: his right arm raised "
                                              "high behind his head holding a white snowball, his left arm "
                                              "reaching forward, leaning into the throw, determined smile. "
                                              f"{KEEP}")), 0.85),
    "snow_player_hit": ("snow_player", (1, ("Make this same boy get hit by a snowball: leaning back off balance, "
                                            "eyes squeezed shut, white snow splattered on his face and jacket. "
                                            f"{KEEP}")), 0.8),
    "snow_enemy_throw": ("enemy", (1, ("Make this same kid throw a snowball overhand: his right arm raised high "
                                       "behind his head holding a white snowball, his left arm reaching forward, "
                                       f"leaning into the throw, cheeky grin. {KEEP}")), 0.85),
    # Bug Swarm's kid walking: one stride, edited from the stand; the other
    # stride is its mirror image (SWARM_MIRRORS).
    "swarm_kid_walk": ("player", (1, ("Make this same boy walk toward the viewer: his left knee lifted with that "
                                      "sneaker off the ground, his right leg straight, his arms swinging, body and "
                                      f"face still facing the viewer. {KEEP}")), 0.85),
}

# Snowball Fight's rival squad: the rival's frames with his blue jacket,
# beanie and scarf turned to another cool color, so the squad is three kids
# and always the cold team against the hero's red and yellow.
SNOW_RECOLORS = {"b": 0.78, "c": 0.47}  # target hue for the rival's blues
SWARM_MIRRORS = {"swarm_kid_walk_b": "swarm_kid_walk"}


def snow_recolor(source, hue):
    """Rotate the blue pixels of a finished sprite to `hue`, keeping their
    lightness and saturation, so outline, skin and snow stay as drawn."""
    rgba = np.asarray(Image.open(source).convert("RGBA")).astype(np.float32) / 255
    hsv = np.asarray(Image.open(source).convert("RGB").convert("HSV")).astype(np.float32) / 255
    blue = (hsv[..., 0] > 0.52) & (hsv[..., 0] < 0.72) & (hsv[..., 1] > 0.25) & (hsv[..., 2] > 0.18)
    hsv[..., 0] = np.where(blue, hue, hsv[..., 0])
    rgb = np.asarray(Image.fromarray((hsv * 255).round().astype(np.uint8), "HSV").convert("RGB"))
    out = np.dstack([rgb, (rgba[..., 3] * 255).round().astype(np.uint8)])
    return Image.fromarray(out, "RGBA")


def make_snow_squad():
    for variant, hue in SNOW_RECOLORS.items():
        for pose, source in (("stand", "enemy_stand"), ("hit", "enemy_hit"), ("throw", "snow_enemy_throw")):
            snow_recolor(os.path.join(OUT, f"{source}.png"), hue).save(os.path.join(OUT, f"snow_enemy_{variant}_{pose}.png"))
            print(f"  snow_enemy_{variant}_{pose}.png")


def make_swarm_mirrors():
    for name, source in SWARM_MIRRORS.items():
        Image.open(os.path.join(OUT, f"{source}.png")).transpose(Image.FLIP_LEFT_RIGHT).save(os.path.join(OUT, f"{name}.png"))
        print(f"  {name}.png")

# Trash Truck Dash's hero, seen from behind, is drawn from text rather than
# edited from the stand: from behind there's no face to keep, turning the stand
# round in the edit model lost the hat and clothes, and each edit ran ~90 min
# on a busy GPU. One shared description keeps hat, shirt, shorts and bag alike;
# the seeds were picked by eye for the bag on the same side in every pose and
# the two running frames kicking opposite feet (the prompt's left and right
# don't survive the back view).
BACK = ("single 2D mobile game character sprite, full body from head to shoes, centered, seen from "
        "directly behind, back view, chibi proportions with big head, flat vector illustration, clean "
        "thick dark outline, simple cel shading, bright friendly colors, solid flat pure green "
        "background, no ground, no shadow, no text")
KID = ("a Taiwanese elementary school boy seen from directly behind, wearing a soft round yellow cloth "
       "school hat with a short brim all around, white short sleeve school shirt with a collar, navy blue "
       "shorts, white socks, black sneakers, holding a bulging white plastic trash bag tied at the top in "
       "his left hand")
RUN = (f"{KID}, running away from the viewer, the sole of his left sneaker kicked up high behind him, "
       f"his right foot down, {BACK}")

# sprite name: (seed, prompt, fraction of the canvas height the pose fills)
BACKS = {
    "dash_run_a": (3, RUN, 0.85),
    "dash_run_b": (1, RUN, 0.85),
    "dash_jump": (3, (f"{KID}, jumping high up in the air away from the viewer, both knees tucked up "
                      f"under him, his right arm raised, {BACK}"), 1.0),
    "dash_slide": (3, (f"{KID}, squatting down very low with his back to the viewer, knees deeply "
                       f"bent, head ducked down between his shoulders, {BACK}"), 0.55),
}


# Walk cycles for characters whose stand make_props.py drew: Scout Camp's
# scout and After-School Quest's five class leaders. The frames are edited
# from that stand's raw (Z-Image redraws it from the same seed and prompt),
# so the face, clothes and props carry over. The scout's side stride is
# edited from his side stand, so it shares that profile; his back is drawn
# from text, for the reason given above BACK. Each frame is laid out on the
# stand's own finished sprite: same canvas, same body height, same floor,
# head over the same spot, so swapping frames moves the legs and not the
# head. The stand PNGs themselves are left as they are. Seeds were picked by
# eye; where a second stride never came out, the notes below say what the
# scene does instead.
SCOUT_KEEP = ("Keep the exact same boy scout: same face, wide brim khaki hat, khaki shirt, red neckerchief, "
              "brown shorts, white socks, brown boots and small brown backpack, same colors, thick dark "
              f"outline and flat vector style. {KEEP}")
SCOUT_BACK = ("a cute chibi Taiwanese boy scout with a big head seen from directly behind, back view, the "
              "back of a wide brim khaki hat, short black hair at the nape, a khaki short sleeve uniform shirt "
              "with the red neckerchief's point hanging down his back, a small brown backpack on his back, "
              "brown shorts, white socks, brown boots, {}, single 2D mobile game sprite, full body, centered, "
              "flat vector illustration, clean thick dark outline, simple cel shading, bright friendly "
              "colors, solid flat pure green background, no ground, no shadow, no text")
HERO_KEEP = ("Keep the exact same kid: same face, hair, school uniform, colors and the same thing held in "
             f"hand, side view in full profile facing right, thick dark outline and flat vector style. {KEEP}")
# One stride per class leader, held while they run and bounced a step at a
# time by the scene. Alternating it with the stand would flip some of them
# from facing the viewer to profile every step, and a second stride failed:
# in profile the edit model draws the other foot forward as the same stride
# line for line (flat shading draws both legs alike), and asked for the legs
# gathered between strides, from the stand or from the stride, it drew the
# stride again (sports, seed 1: sleeves recolored the first time, the
# shading gone grainy the second).
HERO_RUN = ("Make this same kid run to the right: a running stride, the left leg reaching forward with the "
            "knee bent and the right leg pushing off far behind with the shoe sole showing, leaning "
            f"forward a little. {HERO_KEEP}")

# frame name: (stand sprite it is laid out on, source to edit — the stand,
#              another frame, or None for text-to-image — seed, prompt,
#              body height against the stand's)
WALKS = {
    # Asked to walk toward the viewer, the edit turned him three-quarters
    # to the right for both strides; asked to stay square on and only lift a
    # knee, the stride reads as coming down the map. The other stride is
    # its mirror image (MIRRORS).
    "camp_scout_front_a": ("camp_scout", "camp_scout", 1, (
        "Keep this same boy scout facing straight toward the viewer, front view, his body and face not "
        "turned at all. Only his legs change: his left knee lifted up in front of him with that boot "
        "raised off the ground, his right leg straight, standing on his right foot. His arms stay down "
        f"at his sides. {SCOUT_KEEP}"), 1.0),
    "camp_scout_side": ("camp_scout", "camp_scout", 1, (
        "Turn this same boy scout to face right: side view in full profile facing right, standing "
        f"upright with his arms at his sides, the small brown backpack on his back. {SCOUT_KEEP}"), 1.0),
    "camp_scout_side_a": ("camp_scout", "camp_scout_side", 1, (
        "Make this same boy scout walk to the right, side view in full profile facing right: his left "
        "leg striding forward, his right leg behind him pushing off, his arms swinging the opposite "
        f"way. {SCOUT_KEEP}"), 1.0),
    # No second side stride: asked for the other foot forward (seed 1), for
    # the passing pose (seed 1) or for the near leg behind (seed 2), the
    # profile came out the same stride line for line, flat shading drawing
    # both legs alike. The scene alternates this stride with the side stand.
    "camp_scout_back": ("camp_scout", None, 14, SCOUT_BACK.format(
        "standing still with his arms at his sides and both feet together, the backpack has one flap closed by a "
        "single yellow buckle, the neckerchief's point tucked under the backpack"), 1.0),
    "camp_scout_back_b": ("camp_scout", None, 2, SCOUT_BACK.format(
        "walking away from the viewer, the sole of his right boot lifted behind him, his left foot down"), 1.0),
    # Seed 1 gave arts navy hair and outline, and hygiene a hand brush for
    # a broom and a bun for her pigtails.
    **{f"quest_hero_{hero}_run": (f"quest_hero_{hero}", f"quest_hero_{hero}", seed, HERO_RUN, 1.0)
       for hero, seed in (("sports", 1), ("discipline", 1), ("arts", 2), ("hygiene", 2), ("monitor", 1))},
}
# Frames drawn as another frame's mirror image. The scout is near enough
# symmetric front and back, and the prompt's left and right don't survive
# either view (from behind, seeds 1 and 2 both lifted the same boot), so the
# other stride is the first one flipped.
MIRRORS = {"camp_scout_back_a": "camp_scout_back_b", "camp_scout_front_b": "camp_scout_front_a"}
# Edited and drawn raws are kept here between runs, so re-rolling one stride
# doesn't redraw the side stand it is edited from (~12 min an edit).
RAWS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../build/raws/")


def mlxgen(model, output, prompt, seed, steps, extra):
    subprocess.run(["mlxgen", "generate", "--model", MODELS + model, "--prompt", prompt,
                    "--seed", str(seed), "--steps", str(steps), "--output", output, *extra],
                   check=True)


def draw_stand(character, output):
    """Text-to-image stand; make_icon.py reuses it so the icon kid is this kid."""
    seed, prompt = STANDS[character]
    mlxgen("z-image-turbo-8bit", output, prompt, seed, 8, ["--width", "768", "--height", "1024"])


EDGE = 3        # px either side of the cut-out line that may be partly transparent
SAME = 34       # RGB distance still counted as the painted background
HOLE = 60       # px of pure background enclosed by the subject before it is a hole


def key(img):
    """Flat background -> alpha, whatever color the model really painted (asked for magenta it
    paints dull pink). The background is what the picture's border reaches, its soft shadow
    included, plus enclosed patches of the same color; everything else stays opaque and keeps
    its own colors. Only the EDGE px next to it are blended, against the subject color beside
    them, so outlines don't glow. Smoke and steam over the background become white, as clear as
    they are thin."""
    rgb = np.asarray(img.convert("RGB")).astype(np.float32)
    back = np.median(np.concatenate([rgb[0], rgb[-1], rgb[:, 0], rgb[:, -1]]), axis=0)
    shade = np.clip(rgb @ back / (back @ back), 0.45, 1.05)
    off = np.linalg.norm(rgb - shade[..., None] * back, axis=-1)
    grey = rgb.mean(axis=-1)
    steep = ndimage.maximum_filter(grey, 3) - ndimage.minimum_filter(grey, 3)
    pure = np.linalg.norm(rgb - back, axis=-1) < SAME
    paint, tint = back - back.mean(), rgb - grey[..., None]
    share = tint @ paint / (paint @ paint)
    hue_off = np.linalg.norm(tint - share[..., None] * paint, axis=-1)
    same_hue = hue_off < SAME * 0.4
    shadow = (off < SAME * 0.6) | (same_hue & (share > 0.8) & (shade > 0.6) & (grey < back.mean()))
    haze = 1 - share
    smoke = same_hue & (haze > 0.2) & (haze < 0.9) & (
        np.abs(grey - back.mean() - haze * (255 - back.mean())) < SAME * 0.4)
    puffs, _ = ndimage.label(ndimage.binary_opening(smoke, iterations=EDGE))
    smoke &= ndimage.binary_dilation((np.bincount(puffs.ravel()) >= HOLE * 4)[puffs] & (puffs > 0), iterations=EDGE)
    beside = ndimage.binary_dilation(off >= SAME, iterations=EDGE)
    clear = pure | (shadow & ((steep < 14) | ~beside)) | smoke
    patches, _ = ndimage.label(clear)
    rim = np.unique(np.concatenate([patches[0], patches[-1], patches[:, 0], patches[:, -1]]))
    outside = np.isin(patches, rim[rim > 0])
    holes, count = ndimage.label(pure & ~outside)
    if count:
        size = np.bincount(holes.ravel())
        big = np.flatnonzero(size >= HOLE)
        outside |= np.isin(holes, big[big > 0])
    leftover = (hue_off < SAME * 0.8) & (share > 0.7) & (shade > 0.6) & (grey < back.mean()) & (steep < 14)
    outside = ndimage.binary_dilation(outside, iterations=EDGE * 5, mask=leftover | outside)
    left, count = ndimage.label(~outside)
    size = np.bincount(left.ravel(), minlength=count + 1)
    faint = ndimage.mean(off, left, np.arange(count + 1)) < SAME
    outside |= ((size < 400) & faint)[left] & (left > 0)
    solid = ndimage.distance_transform_edt(~outside) > EDGE
    reach = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    subject = rgb[tuple(reach)]
    span = subject - back
    mix = ((rgb - back) * span).sum(axis=-1) / np.maximum((span ** 2).sum(axis=-1), 1)
    alpha = np.where(outside, 0, np.where(solid, 1, np.clip(mix, 0, 1)))
    band = ~outside & ~solid
    rgb[band] = subject[band]
    smoke &= outside
    rgb[smoke] = 255
    alpha[smoke] = haze[smoke]
    return Image.fromarray(np.dstack([rgb, alpha * 255]).round().astype(np.uint8), "RGBA")


def solid(sprite):
    return sprite.getchannel("A").point(lambda a: 255 if a > 25 else 0)


def head_x(sprite):
    """Middle of the top third of a cropped sprite: the head, which stays put
    while a stride swings the legs and arms out to either side."""
    alpha = np.asarray(solid(sprite)) > 0
    return float(np.nonzero(alpha[:max(1, alpha.shape[0] // 3)])[1].mean())


def place(sprite, height, canvas=CANVAS, floor=0, head=None):
    """Scale to `height` of the canvas and stand it `floor` px above the
    canvas floor; centered, or with its head at x = `head`."""
    sprite = sprite.crop(solid(sprite).getbbox())
    scale = canvas[1] * height / sprite.height
    size = (round(sprite.width * scale), round(sprite.height * scale))
    if size[0] > canvas[0] or size[1] > canvas[1] - floor:
        fit = min(canvas[0] / size[0], (canvas[1] - floor) / size[1])
        print(f"    pose overflows the canvas, shrunk to {fit:.0%}")
        size = (round(size[0] * fit), round(size[1] * fit))
    x = (canvas[0] - size[0]) // 2
    if head is not None:
        x = round(head - head_x(sprite) * size[0] / sprite.width)
        if not 0 <= x <= canvas[0] - size[0]:
            print("    pose reaches past the canvas side, pushed back in")
            x = min(max(x, 0), canvas[0] - size[0])
    # Premultiplied resize: straight-alpha resampling drags the keyed-out
    # background color into the edge pixels.
    sprite = sprite.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")
    out = Image.new("RGBA", canvas)
    out.alpha_composite(sprite, (x, canvas[1] - floor - size[1]))
    return out


def stance(png):
    """How a finished stand sprite sits on its canvas, for its frames to
    match: (canvas, body height fraction, floor px, head x px)."""
    sprite = Image.open(png).convert("RGBA")
    left, top, right, bottom = solid(sprite).getbbox()
    body = sprite.crop((left, top, right, bottom))
    return sprite.size, (bottom - top) / sprite.height, sprite.height - bottom, left + head_x(body)


def walk_raw(name, sprite_raw):
    """The raw for a WALKS frame, from the cache when its inputs haven't
    changed. `sprite_raw(name)` gives the raw of a make_props stand."""
    _, source, seed, prompt, _ = WALKS[name]
    key = hashlib.sha256(repr((source, seed, prompt)).encode()).hexdigest()[:12]
    raw = os.path.join(RAWS, f"{name}-{key}.png")
    if os.path.exists(raw):
        return raw
    os.makedirs(RAWS, exist_ok=True)
    if source is None:
        mlxgen("z-image-turbo-8bit", raw, prompt, seed, 8, ["--width", "768", "--height", "1024"])
    else:
        image = walk_raw(source, sprite_raw) if source in WALKS else sprite_raw(source)
        mlxgen("qwen-image-edit-2511-8bit", raw, prompt, seed, 20, ["--image", image])
    return raw


def make_walks(names):
    import make_props  # imports this module; only the walk frames need it

    def sprite_raw(name):
        raw = os.path.join(RAWS, f"{name}-stand.png")
        if not os.path.exists(raw):
            os.makedirs(RAWS, exist_ok=True)
            make_props.draw(*make_props.PROPS[name], raw)
        # The stand's raw is redrawn, not stored: if the model drifted, the
        # frames would no longer match the shipped stand.
        redrawn = make_props.fit(key(Image.open(raw)), make_props.CANVAS.get(name, make_props.SIZE))
        shipped = Image.open(os.path.join(OUT, f"{name}.png")).convert("RGBA")
        drift = np.abs(np.asarray(redrawn, np.int16) - np.asarray(shipped, np.int16)).max()
        print(f"  {name} stand redrawn, max channel drift from the shipped sprite: {drift}")
        return raw

    for name in names:
        stand, _, _, _, height = WALKS[MIRRORS.get(name, name)]
        canvas, body, floor, head = stance(os.path.join(OUT, f"{stand}.png"))
        raw = Image.open(walk_raw(MIRRORS.get(name, name), sprite_raw))
        if name in MIRRORS:
            raw = raw.transpose(Image.FLIP_LEFT_RIGHT)
        sprite = place(key(raw), body * height, canvas, floor, head)
        sprite.save(os.path.join(OUT, f"{name}.png"))
        print(f"  {name}.png")


# Rooftop Run's runner, side on and facing right, drawn from text like the
# Dash kid (BACKS): one shared description keeps her hair, tracksuit and shoes
# alike from pose to pose; the seeds were picked by eye.
ROOF_KID = ("a cheerful Taiwanese elementary school girl with a short black bob haircut and a small red hair "
            "clip, wearing a sky blue and white school sports tracksuit jacket, navy blue track pants with a "
            "white side stripe, white sneakers")
ROOF_SIDE = ("single 2D mobile game character sprite, full body from head to shoes, centered, side view in full "
             "profile facing right, chibi proportions with big head, flat vector illustration, clean thick dark "
             "outline, simple cel shading, bright friendly colors, solid flat pure green background, no ground, "
             "no shadow, no text")
ROOF_POSES = {
    "rooftop_run_a": (1, ("running fast to the right, her front leg reaching far forward with the knee bent, her "
                          "back leg pushing off far behind with the shoe sole showing, arms pumping, leaning "
                          "forward"), 0.85),
    "rooftop_run_b": (2, ("running fast to the right, mid stride with one knee lifted high in front of her and "
                          "the other foot under her body, arms pumping, leaning forward"), 0.85),
    "rooftop_run_pass": (1, ("running fast to the right, caught in the passing position: her knees close together "
                             "under her hips, her back foot kicked up high behind her with the knee bent, her front "
                             "leg straight under her body with the shoe flat on the ground, arms pumping, leaning "
                             "forward"), 0.85),
    "rooftop_jump": (3, ("leaping forward through the air to the right like a long jumper, her front knee "
                         "raised high, her back leg trailing behind her, both arms swung forward, excited open "
                         "mouth smile"), 0.9),
    "rooftop_slide": (10, ("doing a baseball slide feet first to the right, lying back low along the ground on one "
                           "hip, her shoulders and head leaned far back close to the ground, her short legs "
                           "stretched out straight forward flat along the ground, both hands down on the ground "
                           "behind her hips, no raised arm, big head, chibi body"), 0.823),
    "rooftop_cling": (2, ("pressing both palms flat against an invisible wall in front of her at face height, "
                          "one knee raised with that shoe sole pushed forward, her body upright, determined face, "
                          "nothing in her hands, no wall, no ledge, no bar"), 0.9),
    "rooftop_fall": (2, ("falling down, arms and legs flailing in the air, eyes wide, surprised round open "
                         "mouth"), 0.85),
}
BACKS.update({name: (seed, f"{ROOF_KID}, {pose}, {ROOF_SIDE}", height)
              for name, (seed, pose, height) in ROOF_POSES.items()})
# The slide lies along the ground, so it gets a wide canvas at the stride
# frames' pixels per metre (252 px = 1.765 m) and a landscape raw. Its height
# fraction makes her 0.83 m tall, under the 0.85 m poles; her hair is then
# 93% of its running size (measured on the hair blob).
WIDE = {"rooftop_slide": (288, 144)}
# Stride frames keep the head where the first one has it, so it doesn't
# jitter sideways while the legs swing.
HEAD_LIKE = {"rooftop_run_pass": "rooftop_run_a"}


if __name__ == "__main__":
    if sys.argv[1:] == ["snow_squad"]:
        make_snow_squad()
        sys.exit()
    if sys.argv[1:] == ["swarm_mirrors"]:
        make_swarm_mirrors()
        sys.exit()
    names = sys.argv[1:] or [*POSES, *BACKS, *WALKS, *MIRRORS]
    make_walks([name for name in names if name in WALKS or name in MIRRORS])
    names = [name for name in names if name not in WALKS and name not in MIRRORS]
    with tempfile.TemporaryDirectory() as tmp:
        stands = {}
        for character in STANDS:
            if any(POSES[name][0] == character for name in names if name in POSES):
                stands[character] = os.path.join(tmp, f"{character}.png")
                draw_stand(character, stands[character])
        for name in names:
            if name in BACKS:
                seed, prompt, height = BACKS[name]
                raw = os.path.join(tmp, f"{name}.png")
                size = ["--width", "1024", "--height", "768"] if name in WIDE else ["--width", "768", "--height", "1024"]
                mlxgen("z-image-turbo-8bit", raw, prompt, seed, 8, size)
            else:
                character, edit, height = POSES[name]
                raw = stands[character]
                if edit is not None:
                    seed, prompt = edit
                    raw = os.path.join(tmp, f"{name}.png")
                    mlxgen("qwen-image-edit-2511-8bit", raw, prompt, seed, 20,
                           ["--image", stands[character]])
            head = stance(os.path.join(OUT, f"{HEAD_LIKE[name]}.png"))[3] if name in HEAD_LIKE else None
            place(key(Image.open(raw)), height, WIDE.get(name, CANVAS), head=head).save(
                os.path.join(OUT, f"{name}.png"))
            print(f"  {name}.png")
