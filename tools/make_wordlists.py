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

    python3 -I tools/make_wordlists.py [raw-dir]
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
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


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    write_english(os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else DEFAULT_RAW))
