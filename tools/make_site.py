"""Builds the site/ assets the product page links to.

- img/games/<code>.webp: each game's menu sprite (GameID.menuSprite)
- img/icon.svg, img/icon-180.png: the app icon from the profile README
- img/shots/{menu,quest}.webp: from tools/screenshots.sh output
- fonts/huninn.woff2: jf open Huninn cut down to the characters site/ uses

Usage: uv run --with fonttools --with brotli tools/make_site.py \
           <jf-openhuninn.ttf> [screenshots-dir]
Needs ImageMagick (magick) and cwebp. Rerun after changing any page text.
"""
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
SPRITES = ROOT / "SmallGame/Resources/Sprites"
ICON = pathlib.Path.home() / "git/linzeyan/assets/icons/minigames.svg"

MENU_SPRITES = {
    "tower": "player_jump", "shaft": "tile_spikes", "fishing": "octopus",
    "snowball": "enemy_stand", "defense": "def_slingshot", "swarm": "item_swatter",
    "raid": "toy_plane", "lab": "lab_rack", "train": "train_engine",
    "sweets": "sweet_jar", "fruit": "fruit_11", "dash": "dash_truck",
    "boxes": "boxes_pencil", "words": "words_cards", "idioms": "idioms_brush",
    "sudoku": "sudoku_paper", "envelopes": "envelopes_icon", "gomoku": "gomoku_stones",
    "camp": "camp_icon", "flood": "flood_icon", "beetles": "beetles_icon",
    "puppets": "puppets_icon", "island": "island_icon", "pet": "pet_gacha",
    "quest": "quest_icon", "prism": "prism_icon", "paddy": "paddy_icon",
    "alley": "alley_cat_a", "gallery": "gallery_icon", "marbles": "marbles_icon",
    "rails": "rails_icon", "magnets": "magnets_icon", "rooftop": "rooftop_jump",
    "machine": "machine_icon", "pipes": "pipes_icon",
}
SHOTS = {"menu": "01-menu.png", "quest": "26-quest.png"}


def run(*cmd):
    subprocess.run(cmd, check=True)


def webp(src, dst, width):
    tmp = dst.with_suffix(".png")
    run("magick", str(src), "-resize", f"{width}x{width}>", str(tmp))
    run("cwebp", "-quiet", "-q", "86", "-alpha_q", "100", str(tmp), "-o", str(dst))
    tmp.unlink()


PRIVACY_HEAD = """<!doctype html>
<html lang="zh-Hant-TW">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>隱私權政策 · MiniGames</title>
<link rel="icon" href="../img/icon.svg" type="image/svg+xml">
<link rel="stylesheet" href="../style.css">
</head>
<body>
<header class="top">
  <a class="brand" href="../"><img src="../img/icon.svg" alt="" width="32" height="32">MiniGames</a>
</header>
<main class="doc">
"""
PRIVACY_FOOT = """</main>
<footer><p>© 2026 Ricky Lin · <a href="../">MiniGames</a></p></footer>
</body>
</html>
"""


def inline(text):
    import html
    import re
    text = html.escape(text, quote=False)
    text = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", text)
    return text.replace("GitHub 程式碼儲存庫中提交 issue",
                        '<a href="https://github.com/linzeyan/MiniGames/issues">GitHub 程式碼儲存庫</a>中提交 issue') \
        .replace("open an issue on our GitHub repository",
                 'open an issue on our <a href="https://github.com/linzeyan/MiniGames/issues">GitHub repository</a>')


def privacy_page():
    """site/privacy/ from PRIVACY.md: headings, lists, paragraphs, rules."""
    out, items = [], []
    for line in (ROOT / "PRIVACY.md").read_text().splitlines():
        if items and not line.startswith("- "):
            out.append("<ul>" + "".join(f"<li>{i}</li>" for i in items) + "</ul>")
            items = []
        if line.startswith("- "):
            items.append(inline(line[2:]))
        elif line.startswith("# "):
            out.append(f"<h1>{inline(line[2:])}</h1>")
        elif line.startswith("## "):
            lang = ' lang="en"' if line[3:] == "English" else ""
            out.append(f"<h2{lang}>{inline(line[3:])}</h2>")
        elif line.startswith("### "):
            out.append(f"<h3>{inline(line[4:])}</h3>")
        elif line == "---":
            out.append("<hr>")
        elif line.startswith("最後更新"):
            out.append(f'<p class="updated">{inline(line)}</p>')
        elif line:
            out.append(f"<p>{inline(line)}</p>")
    (SITE / "privacy").mkdir(exist_ok=True)
    (SITE / "privacy/index.html").write_text(PRIVACY_HEAD + "\n".join(out) + "\n" + PRIVACY_FOOT)


def main():
    privacy_page()
    font = pathlib.Path(sys.argv[1])
    shots = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / "build/site-shots"
    for sub in ("img/games", "img/shots", "fonts"):
        (SITE / sub).mkdir(parents=True, exist_ok=True)

    for code, sprite in MENU_SPRITES.items():
        webp(SPRITES / f"{sprite}.png", SITE / f"img/games/{code}.webp", 192)

    (SITE / "img/icon.svg").write_bytes(ICON.read_bytes())
    import base64
    import re
    embedded = re.search(rb"data:image/png;base64,([A-Za-z0-9+/=]+)", ICON.read_bytes()).group(1)
    raw = SITE / "img/icon-raw.png"
    raw.write_bytes(base64.b64decode(embedded))
    run("magick", str(raw), "-resize", "180x180", str(SITE / "img/icon-180.png"))
    raw.unlink()

    for name, file in SHOTS.items():
        webp(shots / file, SITE / f"img/shots/{name}.webp", 660)

    text = "".join(p.read_text() for p in SITE.rglob("*.html"))
    chars = "".join(sorted(set(text) | set("0123456789")))
    from fontTools import subset
    subset.main([str(font), f"--text={chars}", "--flavor=woff2", "--layout-features=*",
                 f"--output-file={SITE / 'fonts/huninn.woff2'}"])
    print("site assets written")


if __name__ == "__main__":
    main()
