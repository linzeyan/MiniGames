"""Build the word lists the crossword games ship, from the raw sources.

The raw files live in the main checkout's art-src/wordlists/ (gitignored, like
the Kenney packs; docs/games/words.md says where each came from). They are
untrusted input: parsed as text, never executed — run this with `python3 -I`.

English, for Letter Cross: `words_en.txt`, one `word<TAB>tier` per line.
  1. the curriculum's 2,000 reference words (tables 1 and 2 of appendix 5 of
     Taiwan's 2018 English curriculum guidelines)
  2. SCOWL size 10 words not in tier 1
  3. SCOWL size 20 words not in tiers 1-2
Single lowercase words only, US spelling (SCOWL's english + american files,
never british/variant). Regular inflections (-s -es -ed -ing -er -est) go when
their base is listed too; curriculum words stay as listed, since it chose its
headwords (news, glasses, shorts, later) on purpose. Agent nouns survive the
-er rule: an -er only counts as an inflection when its -est sibling exists,
so taller goes but teacher, banner and better stay. Every length is shipped;
the game picks the lengths it uses. The SCOWL notice ships beside the list,
verbatim, for the Settings credits page.

Chinese, for Idiom Cross: `idioms_zh.json`, a list of {headword, source,
tier, definition}, from two MOE dictionaries (CC BY-ND 3.0 TW: headwords and
definitions are never altered, never converted to simplified characters).
  1. the main entries (主條) of 《成語典》: the idioms
  2. the sayings of 《重編國語辭典修訂本》 on tools/sayings_allowlist.txt
  3. 《成語典》's other entries: variant forms of a main entry (紙上譚兵,
     殺人如草) and clipped ones (無可奈), whose definitions nearly all just
     point at another entry (猶「…」, 見「…」條). Kept for the solver, never dealt
Headwords are Han characters only: entries with punctuation, a character
outside the Basic Multilingual Plane, or a definition that shows a character
as a picture (`&xxxx.jpg;`, `.gif`, `.png`) are left out. Excel's `_x000D_` line breaks
become newlines, the character-code conversion the license allows. Each
dictionary's usage notes ship verbatim beside the list, from its .odt, and
must agree with its PDF's text.

    python3 -I tools/make_wordlists.py [raw-dir]
"""
import json
import os
import re
import sys
import xml.etree.ElementTree as ET
import zipfile
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
# Isolated mode (-I) leaves the script's own directory off the path.
sys.path.insert(0, HERE)
import xlsx  # noqa: E402

# Relative to this script, so a git worktree writes into its own checkout.
OUT = os.path.join(HERE, "../SmallGame/Resources/Words/")
DEFAULT_RAW = os.path.join(HERE, "../art-src/wordlists")

CURRICULUM = "curriculum/english_curriculum_107.txt"
SCOWL = "scowl/scowl-2020.12.07"
# SCOWL files are ISO-8859-1; anything outside a-z is dropped anyway.
SCOWL_ENCODING = "iso-8859-1"
# Sizes searched for an -er word's -est sibling: wide enough to know the
# adjectives, short of the rare words a size-95 list carries.
SIBLING_SIZES = (10, 20, 35, 40, 50, 55, 60, 70)

# Not in SCOWL's own taboo lists (misc/), but not for a classroom game.
BLOCKLIST = {"ass", "bastard", "cum", "cums", "damn", "damned", "hell", "lust", "naked", "rape", "sex",
             "sexual", "sexy", "suicide"}
# Base words the inflection rule would take for inflections, found by spot check.
KEEP = {"herring", "liver", "shed"}


def curriculum_words(raw):
    """Tables 1 and 2 of appendix 5, in order: the 1,200 basic words, then the
    800 more. Entries are comma-separated under letter markers (`A-`), some
    with alternatives in parentheses — `bicycle (bike)`, `be (am, is, ...)` —
    which count as entries too. Table 3 repeats them by topic and is skipped."""
    with open(os.path.join(raw, CURRICULUM), encoding="utf-8") as f:
        lines = f.read().splitlines()
    first = next(i for i, line in enumerate(lines) if line.strip().startswith("表一"))
    third = next(i for i, line in enumerate(lines) if line.strip().startswith("表三"))
    body = []
    for line in lines[first:third]:
        text = line.strip()
        if not text or text.isdigit() or text.startswith("表"):
            continue  # blank, page number, table heading
        # A letter marker ends the previous letter's last entry, which has no comma.
        body.append(re.sub(r"^[A-Z]-\s*", ", ", text))
    text = " ".join(body)
    entries = []
    for inner in re.findall(r"\(([^)]*)\)", text):
        entries += re.split(r"[,/]", inner)
    entries += re.sub(r"\([^)]*\)", ",", text).split(",")
    words = []
    for entry in entries:
        entry = entry.strip()
        # Capitals are proper nouns (April, Taiwan) or abbreviations (TV);
        # dots, hyphens, apostrophes and spaces aren't single words; the
        # `(s)` of `shoe (s)` is a plural marker.
        if re.fullmatch(r"[a-z]{2,}", entry) and entry not in words:
            words.append(entry)
    return words


def scowl_words(raw, size):
    """SCOWL's US-spelling words added at `size` (each size file only lists
    what is new at that size), two or more lowercase a-z letters only: drops
    possessives, accented spellings and capitalized words."""
    words = []
    for category in ("english", "american"):
        path = os.path.join(raw, SCOWL, "final", f"{category}-words.{size}")
        with open(path, encoding=SCOWL_ENCODING) as f:
            words += [line.strip() for line in f if re.fullmatch(r"[a-z]{2,}", line.strip())]
    return sorted(set(words))


def taboo_words(raw):
    """SCOWL's own lists of slurs and swear words, plus ours."""
    words = set(BLOCKLIST)
    for name in ("offensive.1", "offensive.2", "profane.1", "profane.3"):
        with open(os.path.join(raw, SCOWL, "misc", name), encoding=SCOWL_ENCODING) as f:
            words |= {line.strip().lower() for line in f}
    return words


def inflection_bases(word):
    """(base, suffix) for each way `word` reads as a regular inflection."""
    for suffix in ("s", "es", "ed", "ing", "er", "est"):
        stem = word[: -len(suffix)]
        if not word.endswith(suffix) or len(stem) < 2:
            continue
        yield stem, suffix  # walks, boxes, walked, walking, taller
        if suffix != "s" and suffix != "es":
            yield stem + "e", suffix  # baked, making, larger
            if len(stem) >= 3 and stem[-1] == stem[-2]:
                yield stem[:-1], suffix  # stopped, running, bigger
        if suffix != "s" and suffix != "ing" and stem.endswith("i"):
            yield stem[:-1] + "y", suffix  # cries, cried, happier
        if suffix == "ing" and stem.endswith("y"):
            yield stem[:-1] + "ie", suffix  # lying


def is_inflection(word, known, siblings):
    """A regular inflection of a word in `known`. An -er/-est only counts with
    its comparative sibling (bigger/biggest): otherwise it's an agent noun or
    a word of its own (teacher, banner, better, modest)."""
    for base, suffix in inflection_bases(word):
        if base == word or base not in known:
            continue
        if suffix == "er" and word[:-2] + "est" not in siblings:
            continue
        if suffix == "est" and word[:-3] + "er" not in siblings:
            continue
        return True
    return False


def english(raw):
    """[(word, tier)], sorted by tier then word. The order is part of every
    level: the generator draws from the list in this order."""
    taboo = taboo_words(raw)
    tier1 = [w for w in curriculum_words(raw) if w not in taboo]
    size10, size20 = scowl_words(raw, 10), scowl_words(raw, 20)
    siblings = set()
    for size in SIBLING_SIZES:
        siblings |= set(scowl_words(raw, size))
    known = set(tier1) | set(size10) | set(size20)
    listed = set(tier1)
    tiers = [sorted(tier1)]
    for words in (size10, size20):
        tier = [w for w in words if w not in listed and w not in taboo
                and (w in KEEP or not is_inflection(w, known, siblings))]
        listed |= set(tier)
        tiers.append(tier)
    return [(word, number) for number, words in enumerate(tiers, start=1) for word in words]


def write_english(raw):
    entries = english(raw)
    with open(os.path.join(OUT, "words_en.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.writelines(f"{word}\t{tier}\n" for word, tier in entries)
    for tier in (1, 2, 3):
        words = [w for w, t in entries if t == tier]
        playable = sum(3 <= len(w) <= 7 for w in words)
        print(f"  tier {tier}: {len(words)} words, {playable} with 3-7 letters")
    print(f"  words_en.txt: {len(entries)} words")
    # The license asks for its notice with every copy: shipped verbatim.
    with open(os.path.join(raw, SCOWL, "Copyright"), encoding="ascii") as f:
        notice = f.read()
    with open(os.path.join(OUT, "credits_scowl.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write(notice)
    print("  credits_scowl.txt")


IDIOMS = "idioms/data/dict_idioms_2020_20260929.xlsx"
REVISED = "revised/data/dict_revised_2015_20260929.xlsx"
# Usage notes, as .odt (clean text) and as the PDF's text (the check).
NOTES = {"idioms": "idioms/idiomsdict_10409", "revised": "revised/reviseddict_10312"}
SAYINGS = os.path.join(HERE, "sayings_allowlist.txt")
SAYING_TAG = "（諺語）"
SAYING_LENGTHS = range(5, 10)
# Characters a saying may use: the dictionary's most frequent in headwords.
COMMON_CHARACTERS = 3000
# A definition showing a character Unicode lacks as a picture.
PICTURE = re.compile(r"&[^;\s]*\.(?:jpg|gif|png);")
ODT_TEXT = "{urn:oasis:names:tc:opendocument:xmlns:text:1.0}"
ODT_OFFICE = "{urn:oasis:names:tc:opendocument:xmlns:office:1.0}"


def is_han(character):
    """A CJK unified (or compatibility) ideograph of the BMP."""
    code = ord(character)
    return 0x4E00 <= code <= 0x9FFF or 0x3400 <= code <= 0x4DBF or 0xF900 <= code <= 0xFAFF


def unescape(text):
    """Excel's `_xHHHH_` escapes back to characters (the dictionaries store
    every line break as `_x000D_` before its LF), then CRLF to LF."""
    text = re.sub(r"_x([0-9A-Fa-f]{4})_", lambda m: chr(int(m.group(1), 16)), text)
    return text.replace("\r\n", "\n").replace("\r", "\n")


def table(raw, name):
    """The sheet's rows as dicts keyed by its header, every column present."""
    rows = xlsx.rows(os.path.join(raw, name))
    header = next(rows)
    for row in rows:
        yield dict(zip(header, row + [""] * (len(header) - len(row))))


def idioms(raw, skipped):
    """《成語典》's entries: (headword, tier, definition) in dictionary order."""
    entries = []
    for row in table(raw, IDIOMS):
        headword, definition = row["成語"], unescape(row["釋義"])
        if any(ord(c) > 0xFFFF for c in headword):
            skipped["idioms: character outside the BMP"] += 1
        elif not all(is_han(c) for c in headword):
            skipped["idioms: punctuation"] += 1
        elif PICTURE.search(definition):
            skipped["idioms: definition shows a picture"] += 1
        else:
            main = row["主條成語／非主條成語"] == "主條成語"
            entries.append((headword, 1 if main else 3, definition))
    return entries


def is_erhua(zhuyin):
    """A 兒化 reading: ㄦ joined to the syllable before it (ㄇㄠㄦ), not a
    syllable of its own (ㄦˊ, the 兒 of 兒孫)."""
    return any("ㄦ" in syllable and not syllable.lstrip("˙").startswith("ㄦ") for syllable in zhuyin.split())


def saying_candidates(raw, skipped):
    """《重編國語辭典修訂本》's sayings that pass the mechanical filter, by
    headword: (definition) in dictionary order. The allowlist is a hand
    review of exactly these."""
    rows = list(table(raw, REVISED))
    frequency = Counter(c for row in rows for c in row["字詞名"] if is_han(c))
    common = {c for c, _ in frequency.most_common(COMMON_CHARACTERS)}
    candidates = {}
    for row in rows:
        headword, definition = row["字詞名"], unescape(row["釋義"])
        if not definition.lstrip().startswith(SAYING_TAG):
            continue
        if len(headword) not in SAYING_LENGTHS or not all(is_han(c) for c in headword):
            skipped["sayings: length or punctuation"] += 1
        elif is_erhua(row["注音一式"]):
            skipped["sayings: 兒化"] += 1
        elif not all(c in common for c in headword):
            skipped["sayings: uncommon character"] += 1
        elif PICTURE.search(definition):
            skipped["sayings: definition shows a picture"] += 1
        elif headword in candidates:
            raise SystemExit(f"saying listed twice: {headword}")
        else:
            candidates[headword] = definition
    return candidates


def chinese(raw):
    """[(headword, source, tier, definition)], sorted by tier then headword:
    the order is part of every level, as with the English list."""
    skipped = Counter()
    entries = [(h, "idioms", tier, d) for h, tier, d in idioms(raw, skipped)]
    listed = {h for h, *_ in entries}
    candidates = saying_candidates(raw, skipped)
    with open(SAYINGS, encoding="utf-8") as f:
        allowed = [line.strip() for line in f if line.strip() and not line.startswith("#")]
    for headword in allowed:
        if headword not in candidates:
            raise SystemExit(f"{SAYINGS}: not a candidate saying: {headword}")
        if headword in listed:
            skipped["sayings: already an idiom"] += 1
        else:
            entries.append((headword, "revised", 2, candidates[headword]))
    print(f"  sayings: {len(candidates)} candidates, {len(allowed)} on the allowlist")
    for reason, count in sorted(skipped.items()):
        print(f"  skipped, {reason}: {count}")
    return sorted(entries, key=lambda e: (e[2], e[0]))


def odt_text(path):
    """An .odt's text, paragraph by paragraph, spaces and line breaks kept."""
    def flatten(node):
        text = node.text or ""
        for child in node:
            tag = child.tag.removeprefix(ODT_TEXT)
            if tag == "s":
                text += " " * int(child.get(ODT_TEXT + "c", "1"))
            elif tag == "tab":
                text += "\t"
            elif tag == "line-break":
                text += "\n"
            else:
                text += flatten(child)
            text += child.tail or ""
        return text

    root = ET.fromstring(zipfile.ZipFile(path).read("content.xml"))
    body = root.find(f"{ODT_OFFICE}body/{ODT_OFFICE}text")
    paragraphs = [flatten(p) for p in body.iter() if p.tag in (ODT_TEXT + "p", ODT_TEXT + "h")]
    return "\n".join(paragraphs).strip("\n") + "\n"


def write_chinese(raw):
    entries = chinese(raw)
    records = [{"headword": h, "source": s, "tier": t, "definition": d} for h, s, t, d in entries]
    with open(os.path.join(OUT, "idioms_zh.json"), "w", encoding="utf-8", newline="\n") as f:
        f.write("[\n" + ",\n".join(json.dumps(r, ensure_ascii=False) for r in records) + "\n]\n")
    for source, tier in sorted({(s, t) for _, s, t, _ in entries}):
        lengths = Counter(len(h) for h, s, t, _ in entries if (s, t) == (source, tier))
        print(f"  {source} tier {tier}: {sum(lengths.values())} entries, by length {dict(sorted(lengths.items()))}")
    print(f"  idioms_zh.json: {len(entries)} entries")
    # The license asks every copy to carry the usage notes in full.
    for name, notes in NOTES.items():
        text = odt_text(os.path.join(raw, notes + ".odt"))
        with open(os.path.join(raw, notes + ".txt"), encoding="utf-8") as f:
            pdf = f.read()
        if re.sub(r"\s", "", text) != re.sub(r"\s", "", pdf):
            raise SystemExit(f"{notes}.odt and the PDF's text differ")
        with open(os.path.join(OUT, f"credits_{name}.txt"), "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
        print(f"  credits_{name}.txt")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    raw_dir = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else DEFAULT_RAW)
    write_english(raw_dir)
    write_chinese(raw_dir)
