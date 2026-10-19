"""Synthesize the looping BGM tracks (all original, no licensing).

One soft track for the menu plus a tighter, faster one per game, so each
screen has its own mood. Trash Truck Dash's track is our own arrangement of
Beethoven's Für Elise (public domain), the tune Taiwan's garbage trucks play;
the notes are written out here, nothing is sampled. SFX live in make_audio.py;
this script owns bgm_*.wav only.

    python3 tools/make_music.py
"""
import math
import os
import struct
import wave

# Relative to this script, so a git worktree writes into its own checkout.
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../SmallGame/Resources/Audio/")
os.makedirs(OUT, exist_ok=True)
SR = 22050


def write_wav(name, samples):
    clipped = [max(-1.0, min(1.0, s)) for s in samples]
    with wave.open(OUT + name + ".wav", "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(b"".join(struct.pack("<h", int(s * 32767)) for s in clipped))
    print("wrote", name, f"{len(samples) / SR:.2f}s")


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def square(t, freq, duty=0.5):
    return 1.0 if (t * freq) % 1 < duty else -1.0


def triangle(t, freq):
    p = (t * freq) % 1
    return 4 * p - 1 if p < 0.5 else 3 - 4 * p


def noise(_t, _freq, state=[7919]):
    state[0] = (state[0] * 1103515245 + 12345) & 0x7FFFFFFF
    return state[0] / 0x3FFFFFFF - 1.0


def tone(buf, start, dur, note, vol=0.2, wave_fn=square, attack=0.01, release=0.06):
    """One note. Envelopes stay inside `dur` so the loop point never clicks."""
    n0 = int(start * SR)
    n1 = min(len(buf), int((start + dur) * SR))
    freq = midi(note)
    for i in range(n0, n1):
        t = (i - n0) / SR
        env = min(1.0, t / attack) * min(1.0, (n1 - i) / SR / release)
        buf[i] += wave_fn(t, freq) * vol * env


def hit(buf, start, dur, vol=0.12):
    n0 = int(start * SR)
    n1 = min(len(buf), int((start + dur) * SR))
    for i in range(n0, n1):
        env = 1.0 - (i - n0) / max(1, n1 - n0)
        buf[i] += noise(0, 0) * vol * env * env


def make_buffer(bpm, bars):
    beat = 60.0 / bpm
    return [0.0] * int(bars * 4 * beat * SR), beat


# --- Menu: slow, soft, no percussion. Triangle only, wide spacing. ---
def menu():
    bpm, bars = 72, 8
    buf, beat = make_buffer(bpm, bars)
    arp = [60, 64, 67, 72, 76, 72, 67, 64]
    for bar in range(bars):
        root = [48, 48, 53, 53, 55, 55, 53, 48][bar]
        tone(buf, bar * 4 * beat, 4 * beat, root, vol=0.10,
             wave_fn=triangle, attack=0.35, release=0.6)
        for step in range(8):
            note = arp[(bar + step) % len(arp)]
            tone(buf, (bar * 4 + step * 0.5) * beat, beat * 0.45, note,
                 vol=0.11, wave_fn=triangle, attack=0.06, release=0.18)
    return buf


# --- Tower: bright and climbing. ---
def tower():
    bpm, bars = 138, 8
    buf, beat = make_buffer(bpm, bars)
    run = [60, 62, 64, 67, 69, 72, 74, 76]
    for bar in range(bars):
        for step in range(8):
            note = run[step] + (0 if bar % 2 == 0 else 3)
            tone(buf, (bar * 4 + step * 0.5) * beat, beat * 0.4, note, vol=0.16)
        for beat_index in range(4):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 0.9, 36 + (bar % 2) * 3,
                 vol=0.14, wave_fn=triangle)
            hit(buf, (bar * 4 + beat_index + 0.5) * beat, 0.05, vol=0.07)
    return buf


# --- Shaft: minor and falling, the mirror of tower. ---
def shaft():
    bpm, bars = 144, 8
    buf, beat = make_buffer(bpm, bars)
    fall = [76, 74, 72, 69, 67, 65, 64, 60]
    for bar in range(bars):
        for step in range(8):
            note = fall[step] - (0 if bar % 2 == 0 else 2)
            tone(buf, (bar * 4 + step * 0.5) * beat, beat * 0.38, note, vol=0.15)
        for beat_index in range(4):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 0.5, 33,
                 vol=0.15, wave_fn=triangle)
            hit(buf, (bar * 4 + beat_index) * beat, 0.06, vol=0.09)
    return buf


# --- Fishing: relaxed groove, still moves along. ---
def fishing():
    bpm, bars = 104, 8
    buf, beat = make_buffer(bpm, bars)
    melody = [67, 69, 72, 69, 67, 64, 62, 64]
    for bar in range(bars):
        for step in range(8):
            if step % 2 == 1 and bar % 2 == 0:
                continue  # leave air so it breathes
            note = melody[(step + bar) % len(melody)]
            tone(buf, (bar * 4 + step * 0.5) * beat, beat * 0.42, note,
                 vol=0.13, wave_fn=triangle, attack=0.02, release=0.12)
        for beat_index in (0, 2):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 0.8,
                 [43, 41, 40, 43][bar % 4], vol=0.13)
        hit(buf, (bar * 4 + 2) * beat, 0.05, vol=0.06)
    return buf


# --- Snowball: march, dense drums. ---
def snowball():
    bpm, bars = 150, 8
    buf, beat = make_buffer(bpm, bars)
    theme = [62, 62, 65, 67, 69, 67, 65, 62]
    for bar in range(bars):
        for step in range(8):
            note = theme[step] + (0 if bar % 4 < 2 else 5)
            tone(buf, (bar * 4 + step * 0.5) * beat, beat * 0.3, note,
                 vol=0.15, wave_fn=lambda t, f: square(t, f, 0.25))
        for beat_index in range(4):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 0.45, 38,
                 vol=0.16, wave_fn=triangle)
            if beat_index % 2 == 1:
                hit(buf, (bar * 4 + beat_index) * beat, 0.09, vol=0.13)
            hit(buf, (bar * 4 + beat_index + 0.5) * beat, 0.04, vol=0.05)
    return buf


# --- Defense: bouncy pentatonic schoolyard chant over an oom-pah bass. ---
def defense():
    bpm, bars = 120, 8
    buf, beat = make_buffer(bpm, bars)
    chant = [72, 69, 67, 69, 72, 74, 76, 74,
             72, 69, 67, 64, 67, 69, 67, None]
    for bar in range(bars):
        for step in range(8):
            note = chant[(bar % 2) * 8 + step]
            if note is not None:
                tone(buf, (bar * 4 + step * 0.5) * beat, beat * 0.35, note,
                     vol=0.13, wave_fn=lambda t, f: square(t, f, 0.25))
        root = [48, 48, 53, 55][bar % 4]
        for beat_index in range(4):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 0.4,
                 root + (0 if beat_index % 2 == 0 else 7), vol=0.15, wave_fn=triangle)
            hit(buf, (bar * 4 + beat_index + 0.5) * beat, 0.04, vol=0.05)
    return buf


# --- Swarm: fast minor arpeggios that never let up. ---
def swarm():
    bpm, bars = 160, 8
    buf, beat = make_buffer(bpm, bars)
    minor, major = [0, 3, 7, 12, 7, 3, 0, 3], [0, 4, 7, 12, 7, 4, 0, 4]
    chords = [(57, minor), (57, minor), (53, major), (55, major),
              (57, minor), (57, minor), (50, minor), (52, major)]
    for bar, (root, shape) in enumerate(chords):
        for step, offset in enumerate(shape):
            tone(buf, (bar * 4 + step * 0.5) * beat, beat * 0.4, root + offset,
                 vol=0.12, wave_fn=lambda t, f: square(t, f, 0.25))
            tone(buf, (bar * 4 + step * 0.5) * beat, beat * 0.4, root - 24,
                 vol=0.13, wave_fn=triangle)
        for beat_index in range(4):
            hit(buf, (bar * 4 + beat_index) * beat, 0.05 if beat_index % 2 == 0 else 0.09,
                vol=0.07 if beat_index % 2 == 0 else 0.12)
    return buf


# --- Raid: galloping octave bass under a heroic lead, airborne and urgent. ---
def raid():
    bpm, bars = 168, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [45, 45, 41, 43, 45, 45, 41, 40]  # Am Am F G Am Am F E
    lead = [69, None, 72, 74, 76, None, 74, 72, 74, None, 72, 69, 67, None, 69, None,
            69, None, 72, 74, 76, None, 74, 72, 74, None, 72, 69, 67, None, 69, None,
            81, None, 79, 76, 79, None, 76, 74, 76, None, 74, 72, 74, None, 76, None,
            77, None, 76, 72, 69, None, 72, 74, 71, None, 68, 71, 76, None, None, None]
    for bar, root in enumerate(roots):
        for step in range(8):
            start = (bar * 4 + step * 0.5) * beat
            tone(buf, start, beat * 0.4, root - 12 + (12 if step % 2 else 0),
                 vol=0.14, wave_fn=triangle)
            note = lead[bar * 8 + step]
            if note is not None:
                tone(buf, start, beat * 0.45, note, vol=0.12)
        for beat_index in range(4):
            hit(buf, (bar * 4 + beat_index) * beat, 0.04, vol=0.06)
            if beat_index % 2 == 1:
                hit(buf, (bar * 4 + beat_index) * beat, 0.1, vol=0.12)
    return buf


# --- Lab: unhurried music-box arpeggios to think over, a soft clock tick. ---
def lab():
    bpm, bars = 92, 8
    buf, beat = make_buffer(bpm, bars)
    chords = [(60, [0, 4, 7, 11]), (57, [0, 3, 7, 10]), (53, [0, 4, 7, 11]), (55, [0, 4, 7, 9]),
              (60, [0, 4, 7, 11]), (57, [0, 3, 7, 10]), (53, [0, 4, 7, 11]), (55, [0, 2, 7, 9])]
    pattern = [0, 1, 2, 3, 2, 1, 2, 3]
    for bar, (root, shape) in enumerate(chords):
        tone(buf, bar * 4 * beat, 4 * beat, root - 24, vol=0.11,
             wave_fn=triangle, attack=0.08, release=0.5)
        for step, pick in enumerate(pattern):
            tone(buf, (bar * 4 + step * 0.5) * beat, beat * 0.45, root + 12 + shape[pick],
                 vol=0.09, wave_fn=triangle, attack=0.01, release=0.2)
        for beat_index in (1, 3):
            hit(buf, (bar * 4 + beat_index) * beat, 0.02, vol=0.04)
    return buf


# --- Train: a steam engine chuffing on every eighth, oom-pah bass, and a
# whistle closing each four-bar phrase. ---
def train():
    bpm, bars = 120, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [43, 43, 48, 50, 43, 43, 48, 50]  # G G C D
    tune = [67, None, 71, 74, 76, 74, 71, None, 67, None, 71, 74, 79, None, 76, None,
            76, None, 72, 76, 79, 76, 72, None, 74, None, 78, 81, None, None, None, None]
    # Chuff-a-chuff-a: the engine's beat, strong on the downbeat.
    chuff = [0.11, 0.05, 0.08, 0.05]
    for bar, root in enumerate(roots):
        for step in range(8):
            start = (bar * 4 + step * 0.5) * beat
            hit(buf, start, 0.07 if step % 2 == 0 else 0.04, vol=chuff[step % 4])
            note = tune[(bar % 4) * 8 + step]
            if note is not None:
                tone(buf, start, beat * 0.4, note, vol=0.11, wave_fn=lambda t, f: square(t, f, 0.25))
        for beat_index in range(4):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 0.45,
                 root + (0 if beat_index % 2 == 0 else 7), vol=0.14, wave_fn=triangle)
        if bar % 4 == 3:
            for note in (79, 83):  # toot, toooot
                tone(buf, (bar * 4 + 2) * beat, beat * 0.35, note, vol=0.08,
                     wave_fn=triangle, attack=0.03)
                tone(buf, (bar * 4 + 2.5) * beat, beat * 1.4, note, vol=0.08,
                     wave_fn=triangle, attack=0.05, release=0.3)
    return buf


# --- Sweets: a glockenspiel tune over a bouncing xylophone, candy-shop cheerful. ---
def bell(t, freq):
    # A struck metal bar: the fundamental plus a quickly fading inharmonic
    # partial at ~2.76x, which is what makes it ring like a glockenspiel.
    return (0.75 * math.sin(2 * math.pi * freq * t)
            + 0.25 * math.sin(2 * math.pi * freq * 2.76 * t) * math.exp(-t * 18))


def sweets():
    bpm, bars = 112, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [48, 45, 41, 43, 48, 45, 50, 43]  # C Am F G C Am Dm G
    thirds = [4, 3, 4, 4, 4, 3, 3, 4]
    tune = [79, None, 84, None, 83, 84, 79, None, 76, None, 81, None, 79, 81, 76, None,
            77, 79, 81, None, 84, None, 81, None, 79, None, 83, None, 86, None, None, None,
            79, None, 84, None, 83, 84, 88, None, 86, 84, 81, None, 79, None, 76, None,
            77, 81, 86, None, 84, 81, 77, None, 79, None, 83, 86, 84, None, None, None]
    for bar, root in enumerate(roots):
        for step in range(8):
            start = (bar * 4 + step * 0.5) * beat
            # Xylophone oom-pah: the root on the beat, a chord tone bouncing off it.
            if step % 2 == 0:
                tone(buf, start, beat * 0.3, root, vol=0.13, wave_fn=triangle, attack=0.003, release=0.12)
            else:
                tone(buf, start, beat * 0.25, root + 12 + (thirds[bar] if step % 4 == 1 else 7),
                     vol=0.08, wave_fn=triangle, attack=0.003, release=0.1)
            note = tune[bar * 8 + step]
            if note is not None:
                tone(buf, start, beat * 0.9, note, vol=0.1, wave_fn=bell, attack=0.003, release=beat * 0.85)
        for beat_index in (1, 3):
            hit(buf, (bar * 4 + beat_index) * beat, 0.03, vol=0.05)
    return buf


def pluck(t, freq):
    """A plucked string: dies away on its own, like a ukulele's nylon."""
    return triangle(t, freq) * 0.5 ** (t * 7)


# --- Fruit: a lazy island ukulele strum at the fruit stall, a marimba-ish tune on top. ---
def fruit():
    bpm, bars = 100, 8
    buf, beat = make_buffer(bpm, bars)
    chords = [[60, 64, 67, 72], [57, 60, 64, 69], [53, 57, 60, 65], [55, 59, 62, 67]] * 2  # C Am F G
    strum = [(0, 1), (1, 1), (1.5, -1), (2.5, -1), (3, 1), (3.5, -1)]  # down down-up, up down-up
    tune = [76, None, 79, None, 76, 74, 72, None, 72, None, 76, None, 74, 72, 69, None,
            69, None, 72, None, 74, None, 72, 69, 67, None, None, None, 71, None, 74, None,
            76, None, 79, None, 81, 79, 76, None, 79, None, 76, None, 74, 72, 69, None,
            72, None, 74, None, 76, None, 74, 72, 74, None, 71, None, 67, None, None, None]
    for bar, chord in enumerate(chords):
        tone(buf, bar * 4 * beat, 4 * beat, chord[0] - 24, vol=0.09,
             wave_fn=triangle, attack=0.02, release=0.4)
        for at, direction in strum:
            for index, note in enumerate(chord[::direction]):
                tone(buf, (bar * 4 + at) * beat + index * 0.012, beat * 0.9, note,
                     vol=0.05, wave_fn=pluck, attack=0.003, release=0.1)
        for step in range(8):
            note = tune[bar * 8 + step]
            if note is not None:
                tone(buf, (bar * 4 + step * 0.5) * beat, beat * 0.9, note + 12,
                     vol=0.1, wave_fn=pluck, attack=0.004, release=0.15)
    return buf


# --- Dash: Für Elise on a garbage truck's music box, brisk, over a 3/8 beat. ---
def music_box(t, freq):
    """A plucked comb: bright partials dying away fast, like the truck's chime."""
    decay = math.exp(-6 * t)
    return decay * (math.sin(2 * math.pi * freq * t)
                    + 0.35 * math.sin(4 * math.pi * freq * t) * decay
                    + 0.15 * math.sin(6 * math.pi * freq * t) * decay)


# One bar of 3/8 is six sixteenths: (step, length in sixteenths, midi note).
ELISE_THEME = [
    [(0, 1, 76), (1, 1, 75), (2, 1, 76), (3, 1, 71), (4, 1, 74), (5, 1, 72)],
    [(0, 2, 69), (3, 1, 60), (4, 1, 64), (5, 1, 69)],
    [(0, 2, 71), (3, 1, 64), (4, 1, 68), (5, 1, 71)],
    [(0, 2, 72), (3, 1, 64), (4, 1, 76), (5, 1, 75)],
    [(0, 1, 76), (1, 1, 75), (2, 1, 76), (3, 1, 71), (4, 1, 74), (5, 1, 72)],
    [(0, 2, 69), (3, 1, 60), (4, 1, 64), (5, 1, 69)],
    [(0, 2, 71), (3, 1, 64), (4, 1, 72), (5, 1, 71)],
]
ELISE_TO_THEME = [(0, 2, 69), (4, 1, 76), (5, 1, 75)]  # first ending: back to the top
ELISE_TO_MIDDLE = [(0, 2, 69), (3, 1, 71), (4, 1, 72), (5, 1, 74)]  # second ending
ELISE_MIDDLE = [
    [(0, 3, 76), (3, 1, 67), (4, 1, 77), (5, 1, 76)],
    [(0, 3, 74), (3, 1, 65), (4, 1, 76), (5, 1, 74)],
    [(0, 3, 72), (3, 1, 64), (4, 1, 74), (5, 1, 72)],
    [(0, 2, 71), (3, 1, 64), (4, 1, 76)],
    [(1, 1, 76), (2, 1, 88), (5, 1, 75)],
    [(0, 1, 76), (3, 1, 75), (4, 1, 76), (5, 1, 75)],
]
# Left hand: a broken chord at the top of each bar, None where it rests.
ELISE_A, ELISE_E, ELISE_C, ELISE_G = (45, 52, 57), (40, 52, 56), (48, 55, 60), (43, 55, 59)
ELISE_THEME_BASS = [None, ELISE_A, ELISE_E, ELISE_A, None, ELISE_A, ELISE_E, ELISE_A]
ELISE_MIDDLE_BASS = [ELISE_C, ELISE_G, ELISE_A, ELISE_E, None, None]


def dash():
    step = 0.1  # a sixteenth: a bar of 3/8 every 0.6 s, brisk enough to run to
    theme_again = list(zip(ELISE_THEME + [ELISE_TO_THEME], ELISE_THEME_BASS))
    theme_on = list(zip(ELISE_THEME + [ELISE_TO_MIDDLE], ELISE_THEME_BASS))
    # A A B A; the last bar's pickup leads back into the first.
    bars = theme_again + theme_on + list(zip(ELISE_MIDDLE, ELISE_MIDDLE_BASS)) + theme_again
    buf = [0.0] * int(len(bars) * 6 * step * SR)
    for index, (bar, chord) in enumerate(bars):
        start = index * 6 * step
        for at, length, note in bar:
            tone(buf, start + at * step, length * step + 0.25, note, vol=0.16,
                 wave_fn=music_box, attack=0.003, release=0.08)
            tone(buf, start + at * step, length * step * 0.9, note + 12, vol=0.025,
                 wave_fn=lambda t, f: square(t, f, 0.125))
        if chord is not None:
            for offset, note in enumerate(chord):
                tone(buf, start + offset * step, (3 - offset) * step + 0.1, note, vol=0.1,
                     wave_fn=triangle, attack=0.005, release=0.08)
        # Drums: a thump on the downbeat, ticks on the other two eighths.
        tone(buf, start, 0.09, 33, vol=0.16, wave_fn=triangle, attack=0.002, release=0.07)
        for eighth in (1, 2):
            hit(buf, start + eighth * 2 * step, 0.03, vol=0.05)
        hit(buf, start + 4 * step, 0.07, vol=0.05 if index % 2 == 0 else 0.09)
    return buf


def xylophone(t, freq):
    """A struck wooden bar: dry and over fast, its tuned overtone at three
    times the pitch dying first."""
    return math.exp(-t * 12) * (math.sin(2 * math.pi * freq * t)
                                + 0.3 * math.sin(6 * math.pi * freq * t) * math.exp(-t * 30))


def piano(t, freq):
    """A soft upright: a few harmonics, the upper ones fading before the root."""
    return math.exp(-t * 3) * (math.sin(2 * math.pi * freq * t)
                               + 0.35 * math.sin(4 * math.pi * freq * t) * math.exp(-t * 4)
                               + 0.12 * math.sin(6 * math.pi * freq * t) * math.exp(-t * 7))


# --- Boxes: recess on a xylophone over a bouncing piano. The tune opens on
# the Westminster Quarters (public domain), the bell that ends every class
# in Taiwan, then skips off into the break. ---
def boxes():
    bpm, bars = 108, 8
    buf, beat = make_buffer(bpm, bars)
    chords = [(48, [64, 67, 72]), (45, [64, 69, 72]), (41, [65, 69, 72]), (43, [62, 67, 71])] * 2  # C Am F G
    tune = [76, None, 72, None, 74, None, 67, None, 67, None, 74, None, 76, None, 72, None,
            77, 76, 74, 72, 74, None, 69, None, 71, 72, 74, None, 79, None, None, None,
            76, 79, 76, 72, 74, 76, 72, None, 69, 72, 76, None, 74, 72, 69, None,
            77, None, 76, 74, 72, None, 74, 76, 74, None, 71, None, 67, 71, 74, None]
    for bar, (root, chord) in enumerate(chords):
        # Left hand: the root on one, its fifth on three, the chord answering
        # on two and four.
        for beat_index in range(4):
            start = (bar * 4 + beat_index) * beat
            notes = [root + (0 if beat_index == 0 else 7)] if beat_index % 2 == 0 else chord
            for note in notes:
                tone(buf, start, beat * 0.9, note, vol=0.09, wave_fn=piano, attack=0.004, release=0.15)
        for step in range(8):
            start = (bar * 4 + step * 0.5) * beat
            note = tune[bar * 8 + step]
            if note is not None:
                tone(buf, start, beat * 0.8, note, vol=0.17, wave_fn=xylophone, attack=0.002, release=0.1)
            hit(buf, start, 0.025, vol=0.035 if step % 2 == 0 else 0.02)  # a shaker keeping the eighths
    return buf


# --- Words: an easy-going classroom piano, broken chords under a simple tune. ---
def words():
    bpm, bars = 92, 8
    buf, beat = make_buffer(bpm, bars)
    chords = [(48, [0, 7, 12, 16]), (45, [0, 7, 12, 15]), (41, [0, 7, 12, 16]), (43, [0, 7, 11, 14]),
              (48, [0, 7, 12, 16]), (45, [0, 7, 12, 15]), (50, [0, 7, 12, 15]), (43, [0, 7, 11, 17])]
    pattern = [0, 2, 1, 3, 2, 1, 3, 2]  # C G C' E' C' G ... rolling eighths
    tune = [76, None, 79, None, 77, 76, 74, None, 72, None, 76, None, 74, 72, 71, None,
            69, None, 72, None, 74, None, 72, 69, 67, None, None, None, 71, None, 74, None,
            76, None, 79, None, 81, 79, 76, None, 72, None, 76, None, 74, None, 72, None,
            74, None, 72, None, 71, None, 67, 71, 72, None, None, None, None, None, None, None]
    for bar, (root, shape) in enumerate(chords):
        for step, pick in enumerate(pattern):
            tone(buf, (bar * 4 + step * 0.5) * beat, beat * 0.95, root + shape[pick], vol=0.07,
                 wave_fn=piano, attack=0.004, release=0.2)
        for step in range(8):
            note = tune[bar * 8 + step]
            if note is not None:
                tone(buf, (bar * 4 + step * 0.5) * beat, beat * 1.4, note, vol=0.12,
                     wave_fn=piano, attack=0.004, release=0.3)
    return buf


def zheng(t, freq):
    """A plucked guzheng string: bright at the pluck, its upper partials dying
    first, and the slow press-vibrato a player's left hand gives a held note."""
    wobble = 0.004 * min(1.0, t * 2)
    phase = 2 * math.pi * freq * t + freq * wobble * (1 - math.cos(2 * math.pi * 5 * t)) / 5
    return math.exp(-t * 2.5) * (math.sin(phase) + 0.5 * math.sin(2 * phase) * math.exp(-t * 6)
                                 + 0.25 * math.sin(3 * phase) * math.exp(-t * 12))


# --- Idioms: an unhurried guzheng on the pentatonic scale, a rising sweep of
# the strings closing each four-bar phrase. No drums: it's for thinking. ---
def idioms():
    bpm, bars = 80, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [48, 45, 50, 43, 48, 45, 50, 48]  # C Am Dm G C Am Dm C, all on the scale's own notes
    tune = [76, None, 79, 81, 79, None, 76, 74, 72, None, 74, None, 76, None, None, None,
            69, None, 72, 74, 76, None, 74, 72, 74, None, None, None, None, None, None, None,
            76, None, 79, None, 81, 84, 81, 79, 76, None, 74, 76, 72, None, None, None,
            69, None, 72, None, 74, 76, 74, 72, 72, None, None, None, None, None, None, None]
    sweep = [60, 62, 64, 67, 69, 72, 74, 76, 79, 81, 84]
    for bar, root in enumerate(roots):
        # Left hand: root, fifth, octave, fifth — the open strings rolling under the tune.
        for beat_index, offset in enumerate([0, 7, 12, 7]):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 1.8, root + offset, vol=0.08,
                 wave_fn=zheng, attack=0.004, release=0.3)
        for step in range(8):
            note = tune[bar * 8 + step]
            if note is not None:
                tone(buf, (bar * 4 + step * 0.5) * beat, beat * 1.5, note, vol=0.13,
                     wave_fn=zheng, attack=0.003, release=0.3)
        if bar % 4 == 3:
            # The sweep fills the phrase's held last note; it rings out
            # before the bar ends, so the loop point stays silent.
            for index, note in enumerate(sweep):
                start = (bar * 4 + 2) * beat + index * 0.045
                tone(buf, start, min(1.2, (bar + 1) * 4 * beat - start), note, vol=0.06,
                     wave_fn=zheng, attack=0.002, release=0.4)
    return buf


# New tracks go last: noise() carries state across tracks, so inserting one
# earlier would change every track after it.
for track_name, builder in [("bgm_menu", menu), ("bgm_tower", tower),
                            ("bgm_shaft", shaft), ("bgm_fishing", fishing),
                            ("bgm_snowball", snowball), ("bgm_defense", defense),
                            ("bgm_swarm", swarm), ("bgm_raid", raid), ("bgm_lab", lab),
                            ("bgm_train", train), ("bgm_sweets", sweets), ("bgm_fruit", fruit),
                            ("bgm_dash", dash), ("bgm_boxes", boxes), ("bgm_words", words),
                            ("bgm_idioms", idioms)]:
    write_wav(track_name, builder())
