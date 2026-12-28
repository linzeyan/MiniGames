"""Synthesize the looping BGM tracks (all original, no licensing).

One soft track for the menu plus a tighter, faster one per game, so each
screen has its own mood. Trash Truck Dash's track is our own arrangement of
Beethoven's Für Elise (public domain), the tune Taiwan's garbage trucks play;
the notes are written out here, nothing is sampled. SFX live in make_audio.py;
this script owns bgm_*.m4a only. Tracks are rendered to WAV, then encoded
to 48 kbps AAC with macOS afconvert (about a seventh of the WAV's size).

    python3 tools/make_music.py
"""
import math
import os
import struct
import subprocess
import tempfile
import wave

# Relative to this script, so a git worktree writes into its own checkout.
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../SmallGame/Resources/Audio/")
os.makedirs(OUT, exist_ok=True)
SR = 22050


def write_track(name, samples):
    clipped = [max(-1.0, min(1.0, s)) for s in samples]
    with tempfile.TemporaryDirectory() as tmp:
        wav = os.path.join(tmp, name + ".wav")
        with wave.open(wav, "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(SR)
            f.writeframes(b"".join(struct.pack("<h", int(s * 32767)) for s in clipped))
        subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "48000", wav, OUT + name + ".m4a"], check=True)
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


def dizi(t, freq):
    """A bamboo flute: a near-pure tone, a breathy edge, and vibrato that
    grows in as the note is held."""
    wobble = 0.006 * min(1.0, t * 3)
    phase = 2 * math.pi * freq * t + freq * wobble * (1 - math.cos(2 * math.pi * 5.5 * t)) / 5.5
    return (math.sin(phase) + 0.25 * math.sin(2 * phase) + 0.08 * math.sin(3 * phase)
            + 0.06 * noise(t, freq))


def drum(t, freq):
    """The big festival drum: a low boom whose pitch drops as it dies."""
    return math.sin(2 * math.pi * (freq * t + 40 * (1 - math.exp(-t * 30)) / 30)) * math.exp(-t * 9)


def gong(t, freq):
    """A small opera gong: its pitch bends up as it rings, the sound of the
    lion dance."""
    bend = 1 + 0.05 * min(t, 0.25)
    return (math.sin(2 * math.pi * freq * bend * t) * math.exp(-t * 3)
            + 0.3 * math.sin(2 * math.pi * freq * 1.48 * t) * math.exp(-t * 6))


# --- Envelopes: New Year on the pentatonic scale, a dizi tune over plucked
# bass, festival drum, cymbals and a small gong opening each four-bar phrase. ---
def envelopes():
    bpm, bars = 120, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [48, 48, 45, 43, 48, 50, 45, 48]  # C C Am G C Dm Am C, roots on the scale
    tune = [72, None, 74, 76, 79, None, 76, 74, 72, 74, 69, None, 67, None, None, None,
            69, None, 72, 74, 76, 79, 81, 79, 76, None, 74, None, 76, None, None, None,
            79, None, 81, 79, 76, None, 74, 76, 79, 81, 84, None, 81, 79, 76, None,
            74, None, 76, 79, 76, 74, 72, 69, 72, None, None, None, 67, 69, 72, None]
    for bar, root in enumerate(roots):
        for beat_index, offset in enumerate([0, 7, 12, 7]):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 0.9, root + offset - 12, vol=0.12,
                 wave_fn=pluck, attack=0.003, release=0.12)
        for step in range(8):
            note = tune[bar * 8 + step]
            if note is not None:
                tone(buf, (bar * 4 + step * 0.5) * beat, beat * 0.48, note, vol=0.11,
                     wave_fn=dizi, attack=0.03, release=0.08)
        # Boom on one, boom-boom on two-and and three, cymbals on two and four.
        for at, vol in ((0, 0.3), (1.5, 0.18), (2, 0.24), (3.5, 0.14)):
            tone(buf, (bar * 4 + at) * beat, beat * 0.5, 45, vol=vol, wave_fn=drum, attack=0.002, release=0.1)
        for beat_index in (1, 3):
            hit(buf, (bar * 4 + beat_index) * beat, 0.12, vol=0.07)
        if bar % 4 == 0:
            tone(buf, bar * 4 * beat, beat * 3.5, 67, vol=0.07, wave_fn=gong, attack=0.003, release=0.4)
    return buf


# --- Sudoku: homework after dinner. A slow upright piano in A minor, the left
# hand rolling each chord, a sparse tune over it, and the kitchen clock
# ticking on every beat. ---
def sudoku():
    bpm, bars = 84, 8
    buf, beat = make_buffer(bpm, bars)
    chords = [(45, [0, 7, 12, 15]), (41, [0, 7, 12, 16]), (48, [0, 7, 12, 16]), (43, [0, 7, 12, 16]),
              (50, [0, 7, 12, 15]), (45, [0, 7, 12, 15]), (41, [0, 7, 12, 16]), (40, [0, 7, 12, 16])]
    tune = [76, None, 72, None, 74, None, 76, None, 77, None, None, None, 76, None, 72, None,
            79, None, 76, None, 74, None, 72, None, 74, None, None, None, None, None, None, None,
            77, None, 76, None, 74, None, 72, None, 72, None, 71, None, 69, None, None, None,
            72, None, 74, None, 76, None, 77, None, 76, None, None, None, 74, None, 71, None]
    for bar, (root, shape) in enumerate(chords):
        for beat_index in range(4):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 1.6, root + shape[beat_index], vol=0.07,
                 wave_fn=piano, attack=0.004, release=0.3)
        for step in range(8):
            note = tune[bar * 8 + step]
            if note is not None:
                tone(buf, (bar * 4 + step * 0.5) * beat, beat * 1.8, note, vol=0.11,
                     wave_fn=piano, attack=0.004, release=0.4)
        for beat_index in range(4):
            # Tick, tock: a dry click a touch higher on the strong beats.
            start = (bar * 4 + beat_index) * beat
            hit(buf, start, 0.012, vol=0.03)
            tone(buf, start, 0.03, 96 if beat_index % 2 == 0 else 91, vol=0.025,
                 wave_fn=triangle, attack=0.001, release=0.025)
    return buf


def erhu(t, freq):
    """A bowed erhu: a reedy stack of harmonics and the wide, slow vibrato
    that blooms once a note has sounded a moment."""
    depth = 0.006 * min(1.0, t * 1.5)
    phase = 2 * math.pi * freq * t + freq * depth * (1 - math.cos(2 * math.pi * 5.5 * t)) / 5.5
    return (math.sin(phase) + 0.5 * math.sin(2 * phase) + 0.3 * math.sin(3 * phase)
            + 0.15 * math.sin(4 * phase)) / 1.6


def muyu(t, freq):
    """A wooden fish: a hollow knock, gone almost at once."""
    return math.exp(-t * 45) * (math.sin(2 * math.pi * freq * t) + 0.4 * math.sin(2 * math.pi * freq * 2.7 * t))


# --- Gomoku: a slow temple-square air, an erhu over plucked strings, the
# wooden fish keeping the beat. Original tune on the pentatonic scale. ---
def gomoku():
    bpm, bars = 72, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [45, 43, 50, 43, 48, 45, 50, 45]  # A G D G C A D A, all on the scale
    tune = [69, None, 72, 74, 76, None, 74, 72, 69, None, None, None, 67, 69, 72, None,
            74, None, 76, 79, 76, None, 74, 72, 74, None, None, None, None, None, None, None,
            76, None, 79, None, 81, 79, 76, 74, 72, None, 74, 72, 69, None, 67, None,
            69, None, 72, None, 74, 72, 69, 67, 69, None, None, None, None, None, None, None]
    step = beat / 2
    for index, note in enumerate(tune):
        if note is None:
            continue
        # Bowed legato: each note holds until the next one, or its bar's end.
        length = 1
        while index + length < len(tune) and tune[index + length] is None and (index + length) % 8 != 0:
            length += 1
        tone(buf, index * step, length * step, note, vol=0.14, wave_fn=erhu, attack=0.06, release=0.12)
    for bar, root in enumerate(roots):
        for beat_index, offset in enumerate([0, 7, 12, 7]):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 1.6, root + offset, vol=0.06,
                 wave_fn=zheng, attack=0.004, release=0.3)
        for beat_index in range(4):
            tone(buf, (bar * 4 + beat_index) * beat, 0.12, 79, vol=0.1 if beat_index == 0 else 0.05,
                 wave_fn=muyu, attack=0.001, release=0.05)
    return buf


def accordion(t, freq):
    """A musette accordion: two reeds a few cents apart beating against each
    other, each a bright stack of harmonics."""
    reeds = 0.0
    for detune in (1.0, 1.0035):
        phase = 2 * math.pi * freq * detune * t
        reeds += (math.sin(phase) + 0.5 * math.sin(2 * phase) + 0.33 * math.sin(3 * phase)
                  + 0.2 * math.sin(4 * phase) + 0.12 * math.sin(5 * phase))
    return reeds / 4.3


def guitar(t, freq):
    """A steel-string guitar: a quick fade, the brighter harmonics first."""
    return math.exp(-t * 4) * (math.sin(2 * math.pi * freq * t)
                               + 0.5 * math.sin(4 * math.pi * freq * t) * math.exp(-t * 3)
                               + 0.25 * math.sin(6 * math.pi * freq * t) * math.exp(-t * 6)
                               + 0.12 * math.sin(8 * math.pi * freq * t) * math.exp(-t * 9))


# --- Island: a road trip round the island, a jaunty accordion tune in D
# over a boom-chuck guitar. Original tune. ---
def island():
    bpm, bars = 124, 8
    buf, beat = make_buffer(bpm, bars)
    # D G A D, Bm G A D: roots for the boom, a voicing for the chuck.
    chords = [(50, [62, 66, 69]), (43, [62, 67, 71]), (45, [61, 64, 69]), (50, [62, 66, 69]),
              (47, [62, 66, 71]), (43, [62, 67, 71]), (45, [61, 64, 69]), (50, [62, 66, 69])]
    tune = [74, None, 78, 81, 78, None, 76, 74, 71, None, 74, 79, 78, 76, 74, None,
            73, None, 76, 81, 79, None, 78, 76, 78, None, 74, None, 69, None, None, None,
            71, 74, 78, None, 78, 79, 81, None, 83, None, 81, 79, 78, None, 76, None,
            76, 78, 79, None, 81, None, 73, None, 74, None, None, None, 69, None, 73, None]
    step = beat / 2
    for index, note in enumerate(tune):
        if note is None:
            continue
        # Held until the next note or its bar's end, as the bellows would.
        length = 1
        while index + length < len(tune) and tune[index + length] is None and (index + length) % 8 != 0:
            length += 1
        tone(buf, index * step, length * step * 0.92, note, vol=0.17, wave_fn=accordion, attack=0.015,
             release=0.06)
    for bar, (root, chord) in enumerate(chords):
        for beat_index in range(4):
            start = (bar * 4 + beat_index) * beat
            if beat_index % 2 == 0:
                # Boom: the root on one, the fifth on three.
                bass = root + (0 if beat_index == 0 else 7)
                tone(buf, start, beat * 0.9, bass, vol=0.15, wave_fn=guitar, attack=0.003, release=0.12)
            else:
                # Chuck: a quick down-strum of the chord.
                for offset, note in enumerate(chord):
                    tone(buf, start + offset * 0.01, beat * 0.45, note, vol=0.07, wave_fn=guitar,
                         attack=0.002, release=0.08)
        for eighth in range(8):
            hit(buf, (bar * 4 + eighth * 0.5) * beat, 0.02, vol=0.045 if eighth % 2 else 0.027)
    return buf


def camp_guitar(t, freq):
    """A steel-string guitar picked with the thumb and fingers: the
    fundamental rings, the brighter partials die first."""
    return math.exp(-t * 3.5) * (math.sin(2 * math.pi * freq * t)
                                 + 0.5 * math.exp(-t * 4) * math.sin(4 * math.pi * freq * t)
                                 + 0.25 * math.exp(-t * 8) * math.sin(6 * math.pi * freq * t))


def camp_harmonica(t, freq):
    """A harmonica: a reedy stack of harmonics, a slow vibrato blooming in,
    and the player's hand tremolo."""
    depth = 0.005 * min(1.0, t * 2)
    phase = 2 * math.pi * freq * t + freq * depth * (1 - math.cos(2 * math.pi * 5 * t)) / 5
    reed = (math.sin(phase) + 0.6 * math.sin(2 * phase) + 0.4 * math.sin(3 * phase)
            + 0.2 * math.sin(4 * phase)) / 2.2
    return reed * (1 + 0.12 * math.sin(2 * math.pi * 6.5 * t))


def camp_soften(buf, k):
    """One-pole low-pass: the night version heard from inside the tent."""
    out, y = [], 0.0
    for s in buf:
        y += k * (s - y)
        out.append(y)
    return out


CAMP_CHORDS = [43, 48, 43, 50, 40, 48, 50, 43]  # G C G D Em C D G
CAMP_SHAPES = {43: [55, 59, 62], 48: [55, 60, 64], 50: [57, 62, 66], 40: [55, 59, 64]}
CAMP_TUNE = [67, None, 71, 74, 74, None, 72, 71, 72, None, 76, None, 74, 72, 71, None,
             71, None, 74, None, 79, None, 78, 76, 74, None, None, None, 69, 71, 72, None,
             71, None, 67, None, 71, 74, 76, None, 76, None, 74, 72, 72, None, 71, 69,
             69, None, 71, 72, 74, None, 66, None, 67, None, None, None, None, None, None, None]


# --- Camp: a campfire song, guitar picked under a harmonica, 96 BPM in G.
# Its night version is the same song slowed down and muffled. ---
def camp_song(bpm, harmonica_vol):
    buf, beat = make_buffer(bpm, 8)
    step = beat / 2
    for bar, root in enumerate(CAMP_CHORDS):
        shape = CAMP_SHAPES[root]
        # Thumb on the root and the fifth, fingers rolling the chord between.
        for at, note in ((0, root), (2, root + 7)):
            tone(buf, (bar * 4 + at) * beat, beat * 1.9, note, vol=0.12, wave_fn=camp_guitar,
                 attack=0.003, release=0.2)
        for at, note in zip((0.5, 1, 1.5, 2.5, 3, 3.5), shape * 2):
            tone(buf, (bar * 4 + at) * beat, beat * 1.2, note, vol=0.06, wave_fn=camp_guitar,
                 attack=0.003, release=0.2)
    for index, note in enumerate(CAMP_TUNE):
        if note is None:
            continue
        length = 1
        while index + length < len(CAMP_TUNE) and CAMP_TUNE[index + length] is None and (index + length) % 8 != 0:
            length += 1
        tone(buf, index * step, length * step * 0.95, note, vol=harmonica_vol, wave_fn=camp_harmonica,
             attack=0.03, release=0.1)
    return buf


def camp():
    return camp_song(96, 0.1)


def camp_night():
    return [s * 1.3 for s in camp_soften(camp_song(72, 0.07), 0.12)]


def strings(t, freq):
    """A bowed string section: a bright stack of harmonics, falling off like
    a sawtooth's, with a quick shallow vibrato."""
    phase = 2 * math.pi * freq * t + 0.004 * freq * (1 - math.cos(2 * math.pi * 6 * t)) / 6
    return sum(math.sin(k * phase) / k for k in range(1, 7)) / 1.6


# --- Flood: a typhoon night. Low strings driving eighths in D minor under a
# violin line that keeps climbing by half steps, a drum like distant thunder,
# and the rain on the window the whole way through. Original tune. ---
def flood():
    bpm, bars = 132, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [38, 38, 34, 33, 38, 43, 34, 33]  # Dm Dm Bb A Dm Gm Bb A
    figure = [0, 0, 12, 0, 7, 0, 12, 10]
    tune = [69, None, 70, None, 69, None, 67, 65, 64, None, None, None, 65, None, 67, None,
            69, None, 70, None, 72, None, 70, 69, 69, None, None, None, None, None, 68, None,
            74, None, 72, None, 70, None, 69, 67, 67, None, 70, None, 69, None, 67, 65,
            65, None, 67, None, 69, None, 70, None, 69, None, None, None, 68, None, 69, None]
    for bar, root in enumerate(roots):
        for step, offset in enumerate(figure):
            tone(buf, (bar * 4 + step * 0.5) * beat, beat * 0.32, root + offset, vol=0.08,
                 wave_fn=strings, attack=0.008, release=0.06)
        for at, vol in ((0, 0.22), (2.5, 0.12)):
            tone(buf, (bar * 4 + at) * beat, beat * 0.9, 38, vol=vol, wave_fn=drum, attack=0.002, release=0.2)
    step = beat / 2
    for index, note in enumerate(tune):
        if note is None:
            continue
        length = 1
        while index + length < len(tune) and tune[index + length] is None and (index + length) % 8 != 0:
            length += 1
        tone(buf, index * step, length * step, note, vol=0.09, wave_fn=strings, attack=0.05, release=0.1)
    # Rain: white noise through a one-pole low-pass, swelling with a slow gust.
    y = 0.0
    for i in range(len(buf)):
        y += 0.16 * (noise(0, 0) - y)
        gust = 0.75 + 0.25 * math.sin(2 * math.pi * i / len(buf) * 2)
        buf[i] += y * 0.11 * gust
    return buf


def cicada(t, freq):
    """A summer cicada: a high whine pulsing fast, with its own rasp in it."""
    pulse = 0.5 + 0.5 * math.sin(2 * math.pi * 38 * t)
    return pulse * (0.6 * math.sin(2 * math.pi * freq * t) + 0.4 * noise(t, freq))


# --- Beetles: a summer morning up the mountain. A bouncing xylophone tune over
# plucked bass and a shaker, cicadas swelling in and out behind it. ---
def beetles():
    bpm, bars = 112, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [48, 53, 48, 43, 48, 53, 43, 48]  # C F C G C F G C
    tune = [72, None, 76, 79, 76, None, 72, 74, 77, None, 76, 74, 72, None, None, None,
            76, 79, 81, 79, 76, None, 74, 72, 74, None, 71, 74, 79, None, None, None,
            72, None, 76, 79, 84, None, 81, 79, 77, 76, 74, None, 77, None, 81, None,
            79, None, 77, 74, 71, None, 74, 77, 76, None, 74, None, 72, None, None, None]
    for bar, root in enumerate(roots):
        for beat_index, offset in enumerate([0, 7, 12, 7]):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 0.8, root + offset - 12, vol=0.11,
                 wave_fn=pluck, attack=0.003, release=0.1)
        for step in range(8):
            start = (bar * 4 + step * 0.5) * beat
            note = tune[bar * 8 + step]
            if note is not None:
                tone(buf, start, beat * 0.7, note, vol=0.16, wave_fn=xylophone, attack=0.002, release=0.1)
            hit(buf, start + 0.005, 0.03, vol=0.03 if step % 2 == 0 else 0.018)  # after the loop point: no click
    # Two cicadas, one per four-bar phrase, each fading out before its phrase ends.
    for phrase in range(2):
        tone(buf, phrase * 16 * beat, 15 * beat, 103 - phrase * 2, vol=0.025, wave_fn=cicada,
             attack=1.6, release=2.2)
    return buf


def suona(t, freq):
    """A suona: a bright, nasal reed that scoops up into each note, with a
    quick vibrato and its loud upper harmonics squared off a little."""
    scoop = 1 - 0.03 * math.exp(-t * 40)
    depth = 0.004 * min(1.0, t * 4)
    phase = 2 * math.pi * freq * scoop * t + freq * depth * (1 - math.cos(2 * math.pi * 6.5 * t)) / 6.5
    raw = (math.sin(phase) + 0.8 * math.sin(2 * phase) + 0.65 * math.sin(3 * phase)
           + 0.45 * math.sin(4 * phase) + 0.3 * math.sin(5 * phase))
    return math.tanh(raw * 0.9) * 0.9


# --- Puppets: a beiguan gongs-and-drums tune for the temple-square glove
# puppet stage. A suona over plucked strings, the clapper drum knocking out the
# rhythm, the small gong on the off beats and the big gong opening each phrase.
# Original tune on the pentatonic scale. ---
def puppets():
    bpm, bars = 100, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [43, 43, 48, 50, 43, 45, 50, 43]  # G G C D G A D G, all on the scale
    tune = [67, None, 69, 71, 74, None, 71, 69, 67, 69, 71, None, 74, None, None, None,
            76, None, 74, 76, 79, None, 76, 74, 74, 71, 69, None, 67, None, None, None,
            79, None, 81, 79, 76, 74, 76, None, 74, None, 76, 74, 71, 69, 71, None,
            69, 71, 74, 76, 74, None, 71, 69, 67, None, None, None, 62, 64, 67, None]
    step = beat / 2
    for index, note in enumerate(tune):
        if note is None:
            continue
        length = 1
        while index + length < len(tune) and tune[index + length] is None and (index + length) % 8 != 0:
            length += 1
        tone(buf, index * step, length * step * 0.95, note, vol=0.1, wave_fn=suona, attack=0.02, release=0.06)
    for bar, root in enumerate(roots):
        for beat_index, offset in enumerate([0, 12, 7, 12]):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 0.8, root + offset - 12, vol=0.09,
                 wave_fn=pluck, attack=0.003, release=0.12)
        # The clapper drum: a dry high knock, busiest at the end of the bar.
        for at in (0, 1, 1.5, 2, 3, 3.25, 3.5, 3.75):
            tone(buf, (bar * 4 + at) * beat, 0.08, 86, vol=0.09 if at == 0 else 0.05,
                 wave_fn=muyu, attack=0.001, release=0.04)
        # Small gong on two and four, cymbals with the downbeats.
        for beat_index in (1, 3):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 0.9, 76, vol=0.05, wave_fn=gong,
                 attack=0.002, release=0.15)
        for beat_index in (0, 2):
            hit(buf, (bar * 4 + beat_index) * beat, 0.16, vol=0.05)
        tone(buf, bar * 4 * beat, beat * 0.5, 40, vol=0.2, wave_fn=drum, attack=0.002, release=0.1)
        if bar % 4 == 0:
            tone(buf, bar * 4 * beat, beat * 3.5, 50, vol=0.1, wave_fn=gong, attack=0.003, release=0.5)
    return buf


# --- Capsule Pals: a little handheld-toy tune for the pet's room. A thin
# quarter-duty square lead, a triangle bass walking on the beats and a soft tick
# on the off beats; bright, small and patient, so it loops all day. ---
def pet():
    bpm, bars = 108, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [53, 50, 46, 48, 53, 50, 46, 48]  # F Dm Bb C, twice
    tune = [77, None, 81, 79, 77, None, 72, None, 74, 77, None, 74, 72, None, None, None,
            70, None, 74, 77, 79, None, 77, 74, 72, 74, 76, None, 79, None, None, None,
            77, None, 81, 84, 81, None, 79, 77, 74, None, 77, 81, 79, None, 77, None,
            74, 72, 70, None, 72, 74, 76, 79, 77, None, None, None, 72, None, None, None]
    step = beat / 2
    for index, note in enumerate(tune):
        if note is None:
            continue
        length = 1
        while index + length < len(tune) and tune[index + length] is None and (index + length) % 8 != 0:
            length += 1
        tone(buf, index * step, length * step * 0.9, note, vol=0.1,
             wave_fn=lambda t, f: square(t, f, 0.25), attack=0.005, release=0.05)
    for bar, root in enumerate(roots):
        for beat_index, offset in enumerate([0, 7, 12, 7]):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 0.7, root + offset - 12, vol=0.12,
                 wave_fn=triangle, attack=0.005, release=0.08)
            hit(buf, (bar * 4 + beat_index + 0.5) * beat, 0.03, vol=0.025)
    return buf


def brass(t, freq):
    """A small brass band horn: harmonics that open up as the breath swells
    in, rounded off so the band stays cheerful rather than blaring."""
    swell = min(1.0, t * 20)
    phase = 2 * math.pi * freq * t
    raw = sum(math.sin(k * phase) * (0.55 + 0.25 * swell) ** k for k in range(1, 7))
    return math.tanh(raw * 0.8) * 0.85


# --- Quest: an after-school adventure march through the night-time school.
# Horns carry an original tune in C over an oom-pah bass, a glockenspiel
# rings the downbeats an octave up, and a snare keeps the march. ---
def quest():
    bpm, bars = 120, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [48, 53, 43, 48, 45, 53, 43, 48]  # C F G C Am F G C
    thirds = [4, 4, 4, 4, 3, 4, 4, 4]
    tune = [67, None, 72, None, 74, 76, None, 72, 77, None, 76, 74, 72, None, 69, None,
            71, None, 74, None, 79, None, 77, 76, 74, None, 72, None, None, None, 67, None,
            69, None, 72, 76, 81, None, 79, 76, 77, None, 81, None, 79, 77, 76, 74,
            76, None, 74, None, 71, None, 74, None, 72, None, None, None, 67, None, 72, None]
    step = beat / 2
    for index, note in enumerate(tune):
        if note is None:
            continue
        length = 1
        while index + length < len(tune) and tune[index + length] is None and (index + length) % 8 != 0:
            length += 1
        tone(buf, index * step, length * step * 0.9, note, vol=0.09, wave_fn=brass, attack=0.02, release=0.06)
        if index % 4 == 0:
            tone(buf, index * step, step * 1.8, note + 12, vol=0.07, wave_fn=bell, attack=0.002, release=0.2)
    for bar, root in enumerate(roots):
        for beat_index in range(4):
            start = (bar * 4 + beat_index) * beat
            if beat_index % 2 == 0:
                tone(buf, start, beat * 0.7, root - 12 + (7 if beat_index == 2 else 0), vol=0.16,
                     wave_fn=triangle, attack=0.004, release=0.1)
                tone(buf, start, beat * 0.4, 36, vol=0.16, wave_fn=drum, attack=0.002, release=0.08)
            else:
                for offset in (thirds[bar], 7):
                    tone(buf, start, beat * 0.3, root + offset, vol=0.04, wave_fn=brass, attack=0.01,
                         release=0.05)
                hit(buf, start, 0.09, vol=0.07)
            hit(buf, start + step + 0.005, 0.025, vol=0.02)
    return buf



# --- Prism: Mid-Autumn night in the alley. A slow guzheng on the pentatonic
# scale over open fifths, a glockenspiel ringing the moon in at each bar's
# start. No drums and no noise: it's for thinking. ---
def prism():
    bpm, bars = 66, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [45, 43, 41, 43, 45, 43, 38, 45]  # Am G F G Am G Dm Am
    tune = [76, None, 79, None, 81, None, 79, 76, 74, None, 76, None, None, None, None, None,
            72, None, 74, 76, 79, None, 76, None, 74, None, None, None, None, None, None, None,
            76, None, 81, None, 84, None, 81, 79, 76, None, 79, None, None, None, None, None,
            74, None, 72, None, 69, None, 72, 74, 69, None, None, None, None, None, None, None]
    for bar, root in enumerate(roots):
        for beat_index, offset in enumerate([0, 7, 12, 7]):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 1.8, root + offset, vol=0.07,
                 wave_fn=zheng, attack=0.004, release=0.3)
        for step in range(8):
            note = tune[bar * 8 + step]
            if note is not None:
                tone(buf, (bar * 4 + step * 0.5) * beat, beat * 1.6, note, vol=0.11,
                     wave_fn=zheng, attack=0.003, release=0.3)
        tone(buf, bar * 4 * beat, beat * 2.5, root + 36, vol=0.045, wave_fn=bell, attack=0.002, release=0.6)
    return buf

# --- Paddy: a busy afternoon in the fields with trouble coming down the
# paths. A minor pentatonic on a reedy square lead, a triangle bass walking
# A F G E, woodblock off-beats and a kick that pushes a little. ---
def paddy():
    bpm, bars = 126, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [45, 41, 43, 40, 45, 41, 43, 45]  # Am F G Em, Am F G Am
    tune = [69, None, 72, 74, 76, None, 74, 72, 69, None, 67, None, 69, None, None, None,
            72, None, 74, 76, 79, None, 76, 74, 76, None, 74, 72, 74, None, None, None,
            81, None, 79, 76, 79, None, 76, 74, 72, None, 74, 76, 74, None, 72, None,
            69, 72, 74, None, 76, 74, 72, None, 69, None, None, None, 64, None, None, None]
    step = beat / 2
    for index, note in enumerate(tune):
        if note is None:
            continue
        length = 1
        while index + length < len(tune) and tune[index + length] is None and (index + length) % 8 != 0:
            length += 1
        tone(buf, index * step, length * step * 0.85, note, vol=0.09,
             wave_fn=lambda t, f: square(t, f, 0.3), attack=0.005, release=0.05)
    for bar, root in enumerate(roots):
        for beat_index, offset in enumerate([0, 12, 7, 12]):
            start = (bar * 4 + beat_index) * beat
            tone(buf, start, beat * 0.6, root - 12 + offset, vol=0.13, wave_fn=triangle, attack=0.004, release=0.08)
            if beat_index % 2 == 0:
                tone(buf, start, beat * 0.35, 36, vol=0.14, wave_fn=drum, attack=0.002, release=0.08)
            hit(buf, start + step, 0.03, vol=0.04)
    return buf


# --- Alley Whiskers: a sly, bouncy tune for a cat sneaking through the old
# alley, with the glove-puppet stage's knock-and-gong patter underneath: a
# plucked lead hopping on the pentatonic scale, a xylophone answering, the
# wooden clapper on the off beats and a small gong closing each phrase. ---
def alley():
    bpm, bars = 132, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [45, 45, 50, 52, 45, 48, 52, 45]  # A A D E A C E A
    tune = [69, None, 72, 69, 76, None, 74, 72, 69, None, 67, None, 64, None, None, None,
            67, 69, 72, None, 74, 72, 69, None, 72, None, 74, 76, 79, None, None, None,
            81, None, 79, 76, 74, None, 76, 74, 72, 69, None, 72, 74, None, 72, None,
            69, 72, 74, 76, 79, None, 76, 74, 72, None, 69, None, 69, None, None, None]
    step = beat / 2
    for index, note in enumerate(tune):
        if note is None:
            continue
        tone(buf, index * step, step * 0.8, note, vol=0.13, wave_fn=pluck, attack=0.003, release=0.05)
        if index % 8 == 4:
            tone(buf, index * step, step * 0.9, note + 12, vol=0.06, wave_fn=xylophone, attack=0.002,
                 release=0.08)
    for bar, root in enumerate(roots):
        for beat_index in range(4):
            start = (bar * 4 + beat_index) * beat
            tone(buf, start, beat * 0.45, root - 12 + (7 if beat_index % 2 else 0), vol=0.14,
                 wave_fn=triangle, attack=0.004, release=0.08)
            tone(buf, start + step, 0.07, 84, vol=0.06, wave_fn=muyu, attack=0.001, release=0.04)
        if bar % 2 == 1:
            tone(buf, (bar * 4 + 3) * beat, beat * 0.9, 74, vol=0.06, wave_fn=gong, attack=0.002,
                 release=0.2)
        tone(buf, bar * 4 * beat, beat * 0.4, 38, vol=0.16, wave_fn=drum, attack=0.002, release=0.08)
    return buf

# --- Gallery: an hour in a quiet museum room. A slow minuet in G on a soft
# piano, a plucked bass on the beat and a held string chord under each bar;
# nothing percussive, so a long puzzle never wears on the ear. Original tune. ---
def gallery():
    bpm, bars = 112, 8
    buf, beat = make_buffer(bpm, bars)
    beat = beat * 4 / 3  # three slower beats fill each four-beat bar: a minuet at 84
    roots = [43, 48, 50, 43, 52, 48, 50, 43]  # G C D G Em C D G
    tune = [74, None, 71, 72, 74, 67, 76, None, 72, 74, 76, 79, 78, None, 74, 76, 78, 72,
            71, None, None, 67, None, None, 71, 72, 74, 71, 67, 71, 72, None, 76, 74, 72, 76,
            74, 72, 71, 69, 72, 66, 67, None, None, None, None, None]
    step = beat / 2
    for bar, root in enumerate(roots):
        start = bar * 3 * beat
        tone(buf, start, beat * 2.9, root + 12, vol=0.035, wave_fn=strings, attack=0.3, release=0.5)
        tone(buf, start, beat * 2.9, root + 19, vol=0.025, wave_fn=strings, attack=0.3, release=0.5)
        for beat_index in range(3):
            tone(buf, start + beat_index * beat, beat * 0.8, root - 12 if beat_index == 0 else root,
                 vol=0.1, wave_fn=pluck, attack=0.003, release=0.2)
    for index, note in enumerate(tune):
        if note is None:
            continue
        length = 1
        while index + length < len(tune) and tune[index + length] is None and (index + length) % 6 != 0:
            length += 1
        tone(buf, index * step, length * step * 0.95, note, vol=0.16, wave_fn=piano, attack=0.004, release=0.3)
    return buf


# New tracks go last: noise() carries state across tracks, so inserting one
# earlier would change every track after it.
for track_name, builder in [("bgm_menu", menu), ("bgm_tower", tower),
                            ("bgm_shaft", shaft), ("bgm_fishing", fishing),
                            ("bgm_snowball", snowball), ("bgm_defense", defense),
                            ("bgm_swarm", swarm), ("bgm_raid", raid), ("bgm_lab", lab),
                            ("bgm_train", train), ("bgm_sweets", sweets), ("bgm_fruit", fruit),
                            ("bgm_dash", dash), ("bgm_boxes", boxes), ("bgm_words", words),
                            ("bgm_idioms", idioms), ("bgm_envelopes", envelopes),
                            ("bgm_sudoku", sudoku), ("bgm_gomoku", gomoku),
                            ("bgm_island", island), ("bgm_camp", camp), ("bgm_camp_night", camp_night),
                            ("bgm_flood", flood),
                            ("bgm_beetles", beetles),
                            ("bgm_puppets", puppets),
                            ("bgm_pet", pet),
                            ("bgm_quest", quest),
                            ("bgm_prism", prism),
                            ("bgm_paddy", paddy),
                            ("bgm_alley", alley),
                            ("bgm_gallery", gallery)]:
    write_track(track_name, builder())


# --- Marbles: an evening in the corner shop. A music box turning over a
# slow waltz-like sway in F, a soft triangle bass, and a xylophone tapping
# like marbles in a jar at each phrase end. No drums and no noise: it's for
# thinking, and nothing after it shifts. ---
def marbles():
    bpm, bars = 84, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [41, 45, 46, 41, 38, 46, 48, 41]  # F Am Bb F Dm Bb C F
    tune = [77, None, 81, None, 84, None, 81, 79, 77, None, 76, None, 77, None, None, None,
            74, None, 77, 79, 81, None, 79, None, 77, None, 72, None, 74, None, None, None,
            77, None, 81, 84, 86, None, 84, 81, 79, None, 82, None, 81, None, 79, None,
            77, 79, 81, None, 79, None, 76, None, 77, None, None, None, None, None, None, None]
    step = beat / 2
    for index, note in enumerate(tune):
        if note is not None:
            tone(buf, index * step, step * 1.6, note, vol=0.1, wave_fn=music_box, attack=0.003, release=0.2)
    for bar, root in enumerate(roots):
        for beat_index, offset in enumerate([0, 7, 12, 7]):
            tone(buf, (bar * 4 + beat_index) * beat, beat * 0.9, root + offset - 12, vol=0.1,
                 wave_fn=triangle, attack=0.01, release=0.15)
        if bar % 2 == 1:
            for tap in range(3):
                tone(buf, (bar * 4 + 3 + tap / 3) * beat, beat * 0.25, 96 - tap * 3, vol=0.035,
                     wave_fn=xylophone, attack=0.001, release=0.05)
    return buf


write_track("bgm_marbles", marbles())


# --- Coaster Builder: a sunny amusement park. A calliope-like square lead over
# an oom-pah bass in C, 124 BPM. No drums and no noise: it's for puzzling, and
# nothing after it shifts. ---
def rails():
    bpm, bars = 124, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [48, 48, 53, 48, 55, 53, 48, 55]  # C C F C G F C G
    chords = [(0, 4, 7), (0, 4, 7), (0, 4, 7), (0, 4, 7), (0, 4, 7), (0, 4, 7), (0, 4, 7), (0, 4, 7)]
    tune = [79, None, 76, 79, 84, None, 83, 84, 81, None, 77, 81, 84, None, None, None,
            79, 79, 76, 79, 84, 86, 84, 83, 79, None, 74, 79, 83, None, None, None,
            81, None, 84, 81, 77, 81, 84, 81, 79, None, 83, 79, 76, 79, 83, 79,
            77, 79, 81, 83, 84, None, 79, None, 72, None, None, None, None, None, None, None]
    step = beat / 2
    for index, note in enumerate(tune):
        if note is not None:
            length = 1
            while index + length < len(tune) and tune[index + length] is None and (index + length) % 8 != 0:
                length += 1
            tone(buf, index * step, length * step * 0.9, note, vol=0.07,
                 wave_fn=lambda t, f: square(t, f, 0.35), attack=0.006, release=0.05)
    for bar, root in enumerate(roots):
        for beat_index in range(4):
            start = (bar * 4 + beat_index) * beat
            if beat_index % 2 == 0:
                tone(buf, start, beat * 0.7, root - 12 + (7 if beat_index == 2 else 0), vol=0.12,
                     wave_fn=triangle, attack=0.008, release=0.08)
            else:
                for offset in chords[bar]:
                    tone(buf, start, beat * 0.45, root + offset, vol=0.03,
                         wave_fn=triangle, attack=0.005, release=0.06)
    return buf


write_track("bgm_rails", rails())


# --- Magnet Ball: science class on a sunny afternoon. A curious marimba-like
# xylophone tune in D with a raised fourth for wonder, a plucked bass walking
# D G A D, and a soft triangle pad. 100 BPM, no drums and no noise: it's for
# puzzling, and nothing after it shifts. ---
def magnets():
    bpm, bars = 100, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [50, 55, 50, 57, 50, 55, 52, 57]  # D G D A D G Em A
    tune = [74, None, 78, 81, 80, None, 78, None, 76, None, 79, None, 78, None, None, None,
            74, 76, 78, None, 81, None, 83, 81, 80, None, 76, None, 81, None, None, None,
            86, None, 83, 81, 80, None, 81, 83, 79, None, 76, None, 78, None, 76, None,
            74, None, 76, 78, 80, None, 81, None, 74, None, None, None, None, None, None, None]
    step = beat / 2
    for index, note in enumerate(tune):
        if note is not None:
            tone(buf, index * step, step * 1.5, note, vol=0.12, wave_fn=xylophone, attack=0.002, release=0.12)
    for bar, root in enumerate(roots):
        start = bar * 4 * beat
        tone(buf, start, beat * 3.9, root + 12, vol=0.03, wave_fn=triangle, attack=0.25, release=0.4)
        tone(buf, start, beat * 3.9, root + 16 if bar % 4 != 3 else root + 15, vol=0.02, wave_fn=triangle,
             attack=0.25, release=0.4)
        for beat_index, offset in enumerate([0, 7, 12, 7]):
            tone(buf, start + beat_index * beat, beat * 0.8, root - 12 + offset, vol=0.11, wave_fn=pluck,
                 attack=0.003, release=0.15)
    return buf


write_track("bgm_magnets", magnets())


# --- Rooftop Run: a windy afternoon dash across the rooftops. A bright square
# lead in D over a driving octave bass and a tight kick and hat, 150 BPM,
# I-V-vi-IV. Its hat uses a local generator, not noise(), so nothing after it
# shifts. Original tune. ---
def rooftop_hat(seed=4242):
    state = [seed]

    def fn(_t, _freq):
        state[0] = (state[0] * 1664525 + 1013904223) & 0xFFFFFFFF
        return state[0] / 0x7FFFFFFF - 1.0
    return fn


def rooftop():
    bpm, bars = 150, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [38, 45, 47, 43, 38, 45, 47, 43]  # D A Bm G D A Bm G
    tune = [74, None, 78, 81, 83, 81, 78, None, 76, None, 79, 81, 83, None, 81, None,
            83, None, 86, 83, 81, None, 78, 81, 79, None, 78, 76, 74, None, None, None,
            74, 76, 78, None, 81, None, 83, 86, 85, None, 83, 81, 79, None, 81, None,
            83, 81, 78, None, 76, 78, 74, None, 79, None, 78, 76, 74, None, None, None]
    step = beat / 2
    for index, note in enumerate(tune):
        if note is None:
            continue
        length = 1
        while index + length < len(tune) and tune[index + length] is None and length < 3:
            length += 1
        tone(buf, index * step, length * step * 0.85, note, vol=0.075,
             wave_fn=lambda t, f: square(t, f, 0.25), attack=0.004, release=0.04)
    hat = rooftop_hat()
    for bar, root in enumerate(roots):
        for eighth in range(8):
            start = (bar * 8 + eighth) * step
            tone(buf, start, step * 0.7, root - 12 + (12 if eighth % 2 else 0), vol=0.12,
                 wave_fn=triangle, attack=0.003, release=0.04)
            tone(buf, start, 0.03, 0, vol=0.03, wave_fn=hat, attack=0.001, release=0.025)
        for beat_index in (0, 2):
            start = (bar * 4 + beat_index) * beat
            for i in range(int(0.09 * SR)):
                t = i / SR
                index = int(start * SR) + i
                if index < len(buf):
                    buf[index] += math.sin(2 * math.pi * (110 - 600 * t) * t) * 0.22 * (1 - t / 0.09)
    return buf


write_track("bgm_rooftop", rooftop())


# --- Chain Reaction: a sunny science room. A dry xylophone tune over a plucked
# bass in D, 112 BPM, with a soft clock tick on each beat. No noise: nothing
# after it shifts. ---
def machine():
    bpm, bars = 112, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [50, 50, 55, 57, 50, 53, 55, 57]  # D D G A D F G A
    tune = [74, None, 77, 79, 81, None, 79, 77, 74, None, None, 72, 74, None, None, None,
            79, None, 81, 83, 86, None, 83, 81, 81, None, 79, None, 76, None, None, None,
            74, 77, 79, 81, 84, None, 81, 79, 77, None, 81, None, 84, None, 81, 77,
            79, None, 83, 86, 88, None, 86, 83, 81, None, None, None, 73, None, 76, None]
    step = beat / 2
    for index, note in enumerate(tune):
        if note is not None:
            tone(buf, index * step, step * 1.6, note, vol=0.16, wave_fn=xylophone, attack=0.002, release=0.08)
    for bar, root in enumerate(roots):
        for beat_index in range(4):
            start = (bar * 4 + beat_index) * beat
            bass = root - 12 + (7 if beat_index == 2 else 0)
            if beat_index % 2 == 0:
                tone(buf, start, beat * 0.9, bass, vol=0.22, wave_fn=pluck, attack=0.004, release=0.1)
            tone(buf, start, 0.03, 96, vol=0.012, wave_fn=square, attack=0.001, release=0.02)
    return buf


write_track("bgm_machine", machine())


# --- Pipe Fixer: a sunny afternoon on the rooftop with a job to finish. A
# plucked lead hopping round C major at 112 BPM over a walking triangle bass,
# xylophone drops answering like water off a tap, the wooden fish on the off
# beats. No noise: nothing after it shifts. ---
def pipes():
    bpm, bars = 112, 8
    buf, beat = make_buffer(bpm, bars)
    roots = [48, 45, 41, 43, 48, 45, 41, 43]  # C Am F G
    walk = [0, 4, 7, 9]
    tune = [72, None, 76, 79, 81, None, 79, 76, 74, None, 72, None, 76, None, None, None,
            77, None, 76, 74, 72, None, 74, 76, 79, None, 76, None, 74, None, None, None,
            72, None, 76, 79, 84, None, 81, 79, 77, None, 76, 74, 76, None, 72, None,
            74, 76, 77, None, 79, None, 74, None, 72, None, None, None, None, None, None, None]
    step = beat / 2
    for index, note in enumerate(tune):
        if note is None:
            continue
        tone(buf, index * step, step * 0.85, note, vol=0.12, wave_fn=pluck, attack=0.003, release=0.06)
    for bar, root in enumerate(roots):
        for beat_index, offset in enumerate(walk):
            start = (bar * 4 + beat_index) * beat
            tone(buf, start, beat * 0.7, root - 12 + offset, vol=0.13, wave_fn=triangle, attack=0.005,
                 release=0.08)
            tone(buf, start + step, 0.07, 79, vol=0.05, wave_fn=muyu, attack=0.001, release=0.04)
        for drop in range(2):
            tone(buf, (bar * 4 + 1.5 + drop * 2) * beat, beat * 0.3, root + 36 - drop * 5, vol=0.05,
                 wave_fn=xylophone, attack=0.001, release=0.06)
    return buf


write_track("bgm_pipes", pipes())
