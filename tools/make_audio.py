"""Synthesize chiptune SFX for the app (all original, no licensing).

8-bit style square/triangle voices, 22.05kHz 16-bit mono WAVs written into
SmallGame/Resources/Audio/.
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
    print("wrote", name, f"{len(samples)/SR:.2f}s")


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def square(t, freq):
    return 1.0 if (t * freq) % 1 < 0.5 else -1.0


def triangle(t, freq):
    p = (t * freq) % 1
    return 4 * p - 1 if p < 0.5 else 3 - 4 * p


# Seeded where the removed placeholder BGM loop's hi-hats left the generator,
# so every committed SFX that uses noise stays byte-identical.
def noise(t, _freq, state=[831044105]):
    state[0] = (state[0] * 1103515245 + 12345) & 0x7FFFFFFF
    return state[0] / 0x3FFFFFFF - 1.0


def add_tone(buf, start, dur, freq, vol=0.2, wave_fn=square, attack=0.005, release=0.05):
    n0 = int(start * SR)
    n1 = min(len(buf), int((start + dur) * SR))
    for i in range(n0, n1):
        t = (i - n0) / SR
        env = min(1.0, t / attack) * min(1.0, (n1 - i) / SR / release)
        buf[i] += wave_fn(t, freq) * vol * env


def slide(buf, start, dur, f0, f1, vol=0.2):
    n0 = int(start * SR)
    n1 = min(len(buf), int((start + dur) * SR))
    phase = 0.0
    for i in range(n0, n1):
        p = (i - n0) / max(1, n1 - n0)
        freq = f0 + (f1 - f0) * p
        phase += freq / SR
        env = min(1.0, (i - n0) / (0.005 * SR)) * (1 - p)
        buf[i] += (1.0 if phase % 1 < 0.5 else -1.0) * vol * env


# --- SFX ---
sfx = [0.0] * int(0.25 * SR)
slide(sfx, 0, 0.12, 500, 950, vol=0.3)
write_wav("sfx_jump", sfx)

sfx = [0.0] * int(0.15 * SR)
add_tone(sfx, 0, 0.1, 130, vol=0.35, wave_fn=triangle, release=0.09)
write_wav("sfx_land", sfx)

sfx = [0.0] * int(0.4 * SR)
for i, n in enumerate((72, 76, 79, 84)):  # coin arpeggio
    add_tone(sfx, i * 0.07, 0.09, midi(n), vol=0.25)
write_wav("sfx_catch", sfx)

sfx = [0.0] * int(0.3 * SR)
slide(sfx, 0, 0.25, 400, 120, vol=0.3)
add_tone(sfx, 0, 0.12, 0, vol=0.12, wave_fn=noise)
write_wav("sfx_hurt", sfx)

sfx = [0.0] * int(0.2 * SR)
slide(sfx, 0, 0.15, 900, 300, vol=0.2)
write_wav("sfx_throw", sfx)

sfx = [0.0] * int(0.3 * SR)
slide(sfx, 0, 0.25, 300, 1400, vol=0.3)
write_wav("sfx_spring", sfx)

sfx = [0.0] * int(1.0 * SR)
for i, n in enumerate((67, 63, 60, 55)):  # sad descent
    add_tone(sfx, i * 0.22, 0.24, midi(n), vol=0.25, wave_fn=triangle, release=0.1)
write_wav("sfx_gameover", sfx)

sfx = [0.0] * int(0.7 * SR)
for i, n in enumerate((72, 76, 79, 84, 79, 84)):  # fanfare
    add_tone(sfx, i * 0.09, 0.12, midi(n), vol=0.22)
write_wav("sfx_frenzy", sfx)

# Last, like every new sound: noise() state carries over from the ones above.
sfx = [0.0] * int(0.5 * SR)
slide(sfx, 0, 0.3, 180, 40, vol=0.3)  # low thump
add_tone(sfx, 0, 0.45, 0, vol=0.3, wave_fn=noise, release=0.4)  # crackle
write_wav("sfx_boom", sfx)

sfx = [0.0] * int(0.45 * SR)
for i, f in enumerate((420, 470, 530, 600, 680, 760)):  # bubbles, rising as the tube fills
    add_tone(sfx, i * 0.06, 0.05, f, vol=0.2, wave_fn=triangle, attack=0.003, release=0.04)
add_tone(sfx, 0, 0.4, 0, vol=0.03, wave_fn=noise, release=0.2)  # trickle
write_wav("sfx_pour", sfx)

sfx = [0.0] * int(0.15 * SR)
add_tone(sfx, 0, 0.012, 0, vol=0.25, wave_fn=noise, release=0.01)  # click
slide(sfx, 0.005, 0.07, 350, 1100, vol=0.22)  # pop
write_wav("sfx_cork", sfx)

sfx = [0.0] * int(0.7 * SR)
for f in (587, 740, 880):  # a three-chime steam whistle: toot, toooot
    add_tone(sfx, 0, 0.12, f, vol=0.09, wave_fn=triangle, attack=0.02, release=0.04)
    add_tone(sfx, 0.18, 0.5, f, vol=0.09, wave_fn=triangle, attack=0.04, release=0.15)
add_tone(sfx, 0, 0.68, 0, vol=0.03, wave_fn=noise, release=0.2)  # steam
write_wav("sfx_whistle", sfx)

# Sweet Swap: a bubbly pop for each clear, a quick two-note flick for a swap.
sfx = [0.0] * int(0.16 * SR)
slide(sfx, 0, 0.06, 420, 1300, vol=0.16)  # pop
add_tone(sfx, 0.03, 0.1, 1560, vol=0.12, wave_fn=triangle, attack=0.002, release=0.09)  # sparkle
write_wav("sfx_pop", sfx)

sfx = [0.0] * int(0.14 * SR)
add_tone(sfx, 0, 0.1, 0, vol=0.05, wave_fn=noise, attack=0.02, release=0.08)  # swish
add_tone(sfx, 0, 0.05, 520, vol=0.1, wave_fn=triangle, attack=0.003, release=0.04)
add_tone(sfx, 0.05, 0.06, 780, vol=0.1, wave_fn=triangle, attack=0.003, release=0.05)
write_wav("sfx_swap", sfx)

sfx = [0.0] * int(0.25 * SR)
slide(sfx, 0, 0.08, 260, 780, vol=0.22)  # juicy squelch, rising
add_tone(sfx, 0.06, 0.15, midi(84), vol=0.18, wave_fn=triangle, attack=0.003, release=0.12)  # bright ping
write_wav("sfx_merge", sfx)

sfx = [0.0] * int(0.35 * SR)
add_tone(sfx, 0, 0.32, 0, vol=0.12, wave_fn=noise, attack=0.04, release=0.25)  # sneakers scuffing
slide(sfx, 0, 0.18, 260, 140, vol=0.08)
write_wav("sfx_slide", sfx)

sfx = [0.0] * int(0.2 * SR)
add_tone(sfx, 0, 0.1, midi(91), vol=0.16, wave_fn=triangle, attack=0.002, release=0.09)  # can on bottle
add_tone(sfx, 0.035, 0.15, midi(96), vol=0.13, wave_fn=triangle, attack=0.002, release=0.13)
write_wav("sfx_clink", sfx)


def scratch(t, freq):
    """Pencil lead on paper: noise with a grain `freq` times a second."""
    return noise(t, freq) * (0.6 + 0.4 * math.sin(2 * math.pi * freq * t))


# Box Battle: a pencil stroke for every line; writing ○ or ✕ in a won box is
# two quick strokes and a small bright ping.
sfx = [0.0] * int(0.16 * SR)
add_tone(sfx, 0, 0.14, 70, vol=0.13, wave_fn=scratch, attack=0.015, release=0.08)
write_wav("sfx_pencil", sfx)

sfx = [0.0] * int(0.3 * SR)
add_tone(sfx, 0, 0.06, 90, vol=0.12, wave_fn=scratch, attack=0.008, release=0.03)
add_tone(sfx, 0.08, 0.06, 90, vol=0.12, wave_fn=scratch, attack=0.008, release=0.03)
add_tone(sfx, 0.06, 0.2, midi(88), vol=0.13, wave_fn=triangle, attack=0.003, release=0.17)
write_wav("sfx_mark", sfx)

# Letter Cross: a vocabulary card set down, a word right (a two-note chime),
# a word wrong (a dull thud, no buzzer: a mistake is part of the puzzle).
sfx = [0.0] * int(0.09 * SR)
add_tone(sfx, 0, 0.05, 0, vol=0.16, wave_fn=noise, attack=0.002, release=0.04)  # paper
add_tone(sfx, 0, 0.04, 210, vol=0.14, wave_fn=triangle, attack=0.002, release=0.035)  # tap on the desk
write_wav("sfx_tile", sfx)

sfx = [0.0] * int(0.45 * SR)
add_tone(sfx, 0, 0.08, midi(84), vol=0.16, wave_fn=triangle, attack=0.003, release=0.06)
add_tone(sfx, 0.07, 0.36, midi(91), vol=0.16, wave_fn=triangle, attack=0.003, release=0.32)
add_tone(sfx, 0.07, 0.3, midi(103), vol=0.04, wave_fn=triangle, attack=0.003, release=0.28)  # shimmer
write_wav("sfx_right", sfx)

sfx = [0.0] * int(0.24 * SR)
slide(sfx, 0, 0.2, 170, 80, vol=0.2)
add_tone(sfx, 0, 0.12, 110, vol=0.18, wave_fn=triangle, attack=0.004, release=0.1)
add_tone(sfx, 0, 0.08, 0, vol=0.05, wave_fn=noise, attack=0.003, release=0.07)
write_wav("sfx_wrong", sfx)


def lowpass(buf, k):
    """One-pole low-pass: takes the hiss off white noise, for soft paper sounds."""
    out, y = [], 0.0
    for s in buf:
        y += k * (s - y)
        out.append(y)
    return out


def ding(t, freq):
    """A small coin: a bright ring plus an inharmonic partial that dies first."""
    return (math.exp(-t * 14) * math.sin(2 * math.pi * freq * t)
            + 0.4 * math.exp(-t * 30) * math.sin(2 * math.pi * freq * 2.76 * t))


# Lucky Doubles: envelopes brushing over the tablecloth on every swipe, a
# coin's ding for a merge, and a string of firecrackers for the gold envelope.
sfx = [0.0] * int(0.12 * SR)
add_tone(sfx, 0, 0.1, 0, vol=0.5, wave_fn=noise, attack=0.02, release=0.07)
write_wav("sfx_rustle", lowpass(sfx, 0.18))

sfx = [0.0] * int(0.32 * SR)
add_tone(sfx, 0, 0.3, midi(88), vol=0.16, wave_fn=ding, attack=0.002, release=0.1)
add_tone(sfx, 0.04, 0.26, midi(95), vol=0.1, wave_fn=ding, attack=0.002, release=0.1)
write_wav("sfx_coin", sfx)

sfx = [0.0] * int(1.4 * SR)
for i, at in enumerate((0.0, 0.1, 0.19, 0.33, 0.41, 0.54, 0.62, 0.76, 0.85, 0.97, 1.07, 1.19)):
    add_tone(sfx, at, 0.05, 0, vol=0.42 if i % 3 == 0 else 0.3, wave_fn=noise, attack=0.001, release=0.045)
    slide(sfx, at, 0.04, 220, 70, vol=0.16)  # the paper tube's thump under the crack
write_wav("sfx_firecracker", sfx)

# Number Place: a digit pencilled in, a quick scratch of graphite and the
# tap of the pencil on the clipboard.
sfx = [0.0] * int(0.1 * SR)
add_tone(sfx, 0, 0.04, 120, vol=0.12, wave_fn=scratch, attack=0.003, release=0.025)
add_tone(sfx, 0, 0.03, 260, vol=0.12, wave_fn=triangle, attack=0.002, release=0.025)
write_wav("sfx_digit", sfx)

# Five in a Row: a stone set down on the wooden board, a short bright clack.
sfx = [0.0] * int(0.12 * SR)
add_tone(sfx, 0, 0.012, 0, vol=0.22, wave_fn=noise, attack=0.001, release=0.01)  # contact
add_tone(sfx, 0, 0.09, 1850, vol=0.14, wave_fn=triangle, attack=0.001, release=0.085)  # stone
add_tone(sfx, 0, 0.06, 620, vol=0.12, wave_fn=triangle, attack=0.001, release=0.055)  # board
write_wav("sfx_stone", sfx)

# Island Tycoon: three dice rattled in a cup and tumbling onto the table, a
# cash drawer's "cha-ching" for money in, and a rubber stamp for a deed.
sfx = [0.0] * int(0.42 * SR)
for i, at in enumerate((0.0, 0.035, 0.06, 0.1, 0.13, 0.19, 0.24, 0.3, 0.34)):
    add_tone(sfx, at, 0.018, 0, vol=0.3 if i < 5 else 0.2, wave_fn=noise, attack=0.001, release=0.015)
    add_tone(sfx, at, 0.03, 900 + 170 * (i % 4), vol=0.08, wave_fn=triangle, attack=0.001, release=0.028)
write_wav("sfx_dice", sfx)

sfx = [0.0] * int(0.5 * SR)
add_tone(sfx, 0, 0.05, 0, vol=0.25, wave_fn=noise, attack=0.002, release=0.04)  # the drawer
add_tone(sfx, 0.06, 0.42, midi(84), vol=0.14, wave_fn=ding, attack=0.002, release=0.15)
add_tone(sfx, 0.13, 0.36, midi(91), vol=0.12, wave_fn=ding, attack=0.002, release=0.15)
write_wav("sfx_cash", sfx)

sfx = [0.0] * int(0.3 * SR)
slide(sfx, 0, 0.08, 180, 70, vol=0.3)  # the stamp coming down
add_tone(sfx, 0, 0.03, 0, vol=0.2, wave_fn=noise, attack=0.001, release=0.025)
add_tone(sfx, 0.1, 0.09, midi(79), vol=0.1, wave_fn=triangle, attack=0.003, release=0.06)
add_tone(sfx, 0.17, 0.12, midi(84), vol=0.1, wave_fn=triangle, attack=0.003, release=0.08)
write_wav("sfx_buy", sfx)


def camp_grain(t, _freq):
    """Hash noise from the time alone: Scout Camp's knocks need grit, and
    noise() would move the shared generator under every sound after these."""
    return (math.sin(t * 91234.567) * 43758.5453) % 1 * 2 - 1


def camp_knock(t, freq):
    """A hollow knock that dies in a few hundredths of a second."""
    return math.exp(-t * 60) * math.sin(2 * math.pi * freq * t)


# Scout Camp: an axe biting wood (a dull knock and a splinter), a pick on
# stone (a bright clack), a fruit plucked (a soft upward pop), building (three
# hammer taps and a chime), and a forest spirit's wobbly, more silly than
# scary, "woo".
sfx = [0.0] * int(0.18 * SR)
add_tone(sfx, 0, 0.12, 150, vol=0.5, wave_fn=camp_knock, attack=0.001, release=0.05)
add_tone(sfx, 0, 0.04, 0, vol=0.12, wave_fn=camp_grain, attack=0.001, release=0.035)
add_tone(sfx, 0.02, 0.1, 240, vol=0.25, wave_fn=camp_knock, attack=0.001, release=0.05)
write_wav("sfx_chop", sfx)

sfx = [0.0] * int(0.16 * SR)
add_tone(sfx, 0, 0.1, 1250, vol=0.2, wave_fn=camp_knock, attack=0.001, release=0.05)
add_tone(sfx, 0, 0.12, 820, vol=0.22, wave_fn=camp_knock, attack=0.001, release=0.06)
add_tone(sfx, 0, 0.025, 0, vol=0.1, wave_fn=camp_grain, attack=0.001, release=0.02)
write_wav("sfx_rock", sfx)

sfx = [0.0] * int(0.14 * SR)
slide(sfx, 0, 0.09, 420, 900, vol=0.12)
add_tone(sfx, 0.05, 0.08, midi(84), vol=0.1, wave_fn=triangle, attack=0.002, release=0.07)
write_wav("sfx_pick", sfx)

sfx = [0.0] * int(0.9 * SR)
for i, at in enumerate((0.0, 0.14, 0.28)):
    add_tone(sfx, at, 0.1, 200 + 30 * i, vol=0.45, wave_fn=camp_knock, attack=0.001, release=0.05)
    add_tone(sfx, at, 0.02, 0, vol=0.08, wave_fn=camp_grain, attack=0.001, release=0.015)
for i, note in enumerate((72, 76, 79, 84)):
    add_tone(sfx, 0.42 + i * 0.07, 0.4 - i * 0.04, midi(note), vol=0.12, wave_fn=triangle,
             attack=0.003, release=0.25)
write_wav("sfx_build", sfx)


def camp_woo(t, _freq):
    """A spirit's call: a sliding sine with a quick warble."""
    freq = 640 - 260 * min(1.0, t / 0.5) + 25 * math.sin(2 * math.pi * 9 * t)
    return math.sin(2 * math.pi * freq * t)


sfx = [0.0] * int(0.6 * SR)
add_tone(sfx, 0, 0.55, 0, vol=0.22, wave_fn=camp_woo, attack=0.05, release=0.2)
add_tone(sfx, 0.02, 0.5, midi(81), vol=0.04, wave_fn=triangle, attack=0.05, release=0.3)
write_wav("sfx_spirit", sfx)

# Typhoon Escape: a soft slosh as the water rises each move, a bubbly bloop
# for each clear (Sweet Swap keeps its own pop), footsteps up a flight of
# stairs for a floor climbed, and a bucket of water thrown out the window.
sfx = [0.0] * int(0.4 * SR)
add_tone(sfx, 0, 0.36, 0, vol=0.5, wave_fn=noise, attack=0.06, release=0.25)
slide(sfx, 0, 0.3, 160, 90, vol=0.05)
write_wav("sfx_splash", lowpass(sfx, 0.08))

sfx = [0.0] * int(0.16 * SR)
for i in range(int(0.1 * SR)):  # a droplet: a sine sweeping up fast
    t = i / SR
    sfx[i] += 0.2 * math.sin(2 * math.pi * (300 * t + 4200 * t * t)) * (1 - t / 0.1)
add_tone(sfx, 0.05, 0.1, midi(86), vol=0.07, wave_fn=triangle, attack=0.002, release=0.09)
write_wav("sfx_pop2", sfx)

sfx = [0.0] * int(0.7 * SR)
for i, n in enumerate((60, 64, 67, 72, 76)):  # five steps up, brighter as they go
    add_tone(sfx, i * 0.09, 0.04, 0, vol=0.12, wave_fn=noise, attack=0.002, release=0.03)
    add_tone(sfx, i * 0.09, 0.12, midi(n), vol=0.15, wave_fn=triangle, attack=0.003, release=0.09)
add_tone(sfx, 0.45, 0.24, midi(84), vol=0.12, wave_fn=triangle, attack=0.003, release=0.2)
write_wav("sfx_climb", sfx)

sfx = [0.0] * int(0.55 * SR)
slide(sfx, 0, 0.12, 240, 520, vol=0.08)  # the bucket swung
add_tone(sfx, 0.08, 0.42, 0, vol=0.45, wave_fn=noise, attack=0.02, release=0.3)  # water thrown out
write_wav("sfx_bucket", lowpass(sfx, 0.14))

# Beetle Brigade: an eggshell cracking and the new beetle's chirp; a crunchy
# bite; a rising shimmer for an evolution.
sfx = [0.0] * int(0.18 * SR)
add_tone(sfx, 0, 0.018, 0, vol=0.22, wave_fn=noise, attack=0.001, release=0.015)  # crack
add_tone(sfx, 0.03, 0.012, 0, vol=0.16, wave_fn=noise, attack=0.001, release=0.01)
slide(sfx, 0.05, 0.08, 600, 1400, vol=0.14)  # chirp
write_wav("sfx_hatch", sfx)

sfx = [0.0] * int(0.1 * SR)
add_tone(sfx, 0, 0.04, 0, vol=0.2, wave_fn=noise, attack=0.001, release=0.035)  # crunch
add_tone(sfx, 0, 0.06, 150, vol=0.2, wave_fn=triangle, attack=0.001, release=0.05)  # snap of the jaws
write_wav("sfx_bite", sfx)

sfx = [0.0] * int(0.9 * SR)
for i, n in enumerate((72, 76, 79, 84, 88, 91)):
    add_tone(sfx, i * 0.07, 0.5, midi(n), vol=0.12, wave_fn=ding, attack=0.002, release=0.3)
add_tone(sfx, 0.42, 0.45, midi(96), vol=0.06, wave_fn=ding, attack=0.002, release=0.35)  # sparkle
write_wav("sfx_evolve", sfx)


def opera_gong(t, freq):
    """A small opera gong: struck, its pitch bends up as it rings."""
    bend = 1 + 0.06 * min(t, 0.3)
    return (math.sin(2 * math.pi * freq * bend * t) * math.exp(-t * 4)
            + 0.35 * math.sin(2 * math.pi * freq * 1.48 * t) * math.exp(-t * 8))


def wood(t, freq):
    """A dry wooden knock: the stage's clapper, gone almost at once."""
    return math.exp(-t * 60) * (math.sin(2 * math.pi * freq * t) + 0.5 * math.sin(2 * math.pi * freq * 2.4 * t))


# Puppet Stage: the opera gong that raises the curtain and greets a boss, a
# card slapped down on the stage boards, and a blow landing — the clapper's
# crack over a low thud.
sfx = [0.0] * int(1.2 * SR)
add_tone(sfx, 0, 1.15, midi(67), vol=0.32, wave_fn=opera_gong, attack=0.002, release=0.5)
add_tone(sfx, 0, 0.02, 0, vol=0.12, wave_fn=noise, attack=0.001, release=0.015)  # the beater
write_wav("sfx_gong", sfx)

sfx = [0.0] * int(0.1 * SR)
add_tone(sfx, 0, 0.05, 0, vol=0.3, wave_fn=noise, attack=0.002, release=0.04)
add_tone(sfx, 0, 0.05, 330, vol=0.12, wave_fn=triangle, attack=0.001, release=0.045)  # the boards
write_wav("sfx_card", lowpass(sfx, 0.3))

sfx = [0.0] * int(0.22 * SR)
add_tone(sfx, 0, 0.08, 1400, vol=0.28, wave_fn=wood, attack=0.001, release=0.07)
slide(sfx, 0, 0.14, 160, 60, vol=0.18)
add_tone(sfx, 0, 0.03, 0, vol=0.14, wave_fn=noise, attack=0.001, release=0.025)
write_wav("sfx_hit", sfx)

# Capsule Pals: two quick chomps; a soft plop; the toilet's swirl draining
# away; a queasy wobble sliding down when the pet falls ill.
sfx = [0.0] * int(0.3 * SR)
for at in (0, 0.14):
    add_tone(sfx, at, 0.05, 0, vol=0.18, wave_fn=noise, attack=0.001, release=0.04)
    add_tone(sfx, at, 0.07, 220, vol=0.14, wave_fn=triangle, attack=0.002, release=0.05)
write_wav("sfx_eat", lowpass(sfx, 0.35))

sfx = [0.0] * int(0.25 * SR)
slide(sfx, 0, 0.18, 260, 90, vol=0.16)
add_tone(sfx, 0.02, 0.1, 140, vol=0.18, wave_fn=triangle, attack=0.002, release=0.08)
write_wav("sfx_poop", lowpass(sfx, 0.25))

sfx = [0.0] * int(0.8 * SR)
add_tone(sfx, 0, 0.75, 0, vol=0.4, wave_fn=noise, attack=0.05, release=0.45)
slide(sfx, 0.05, 0.6, 180, 520, vol=0.06)
write_wav("sfx_flush", lowpass(sfx, 0.12))


def queasy(t, freq):
    """A square whose pitch wobbles, sagging as it goes."""
    bend = (1 - 0.25 * min(t / 0.6, 1)) * (1 + 0.04 * math.sin(2 * math.pi * 7 * t))
    return square(t * bend, freq)


sfx = [0.0] * int(0.7 * SR)
add_tone(sfx, 0, 0.32, midi(64), vol=0.14, wave_fn=queasy, attack=0.01, release=0.1)
add_tone(sfx, 0.3, 0.38, midi(59), vol=0.14, wave_fn=queasy, attack=0.01, release=0.2)
write_wav("sfx_sick", sfx)

# After-School Quest: chalk tapping the blackboard on a hero's blow, a class
# leader's ultimate rising into a bright chord, and a two-note chime for loot.
sfx = [0.0] * int(0.08 * SR)
add_tone(sfx, 0, 0.025, 0, vol=0.2, wave_fn=noise, attack=0.001, release=0.02)
add_tone(sfx, 0, 0.03, 1900, vol=0.06, wave_fn=triangle, attack=0.001, release=0.025)  # the board
write_wav("sfx_chalk", lowpass(sfx, 0.45))

sfx = [0.0] * int(0.8 * SR)
slide(sfx, 0, 0.28, 380, 1500, vol=0.13)
for i, n in enumerate((79, 84, 88)):
    add_tone(sfx, 0.26 + i * 0.03, 0.5, midi(n), vol=0.11, wave_fn=ding, attack=0.002, release=0.3)
write_wav("sfx_ult", sfx)

sfx = [0.0] * int(0.5 * SR)
add_tone(sfx, 0, 0.3, midi(84), vol=0.16, wave_fn=ding, attack=0.002, release=0.2)
add_tone(sfx, 0.09, 0.4, midi(91), vol=0.16, wave_fn=ding, attack=0.002, release=0.3)
write_wav("sfx_loot", sfx)

# Light the Lanterns: a glass piece set down on stone, a quick glassy tick as
# it turns, a soft chime as a lantern lights, and a rising run of chimes when
# the whole alley glows. No noise(): nothing after it shifts.
sfx = [0.0] * int(0.16 * SR)
add_tone(sfx, 0, 0.06, 220, vol=0.22, wave_fn=triangle, attack=0.001, release=0.05)
add_tone(sfx, 0, 0.12, midi(91), vol=0.06, wave_fn=ding, attack=0.001, release=0.1)
write_wav("sfx_prism_place", sfx)

sfx = [0.0] * int(0.1 * SR)
add_tone(sfx, 0, 0.08, midi(96), vol=0.09, wave_fn=ding, attack=0.001, release=0.06)
write_wav("sfx_prism_turn", sfx)

sfx = [0.0] * int(0.7 * SR)
for i, n in enumerate((81, 88)):
    add_tone(sfx, i * 0.08, 0.6, midi(n), vol=0.13, wave_fn=ding, attack=0.002, release=0.4)
write_wav("sfx_prism_lit", sfx)

sfx = [0.0] * int(1.4 * SR)
for i, n in enumerate((69, 72, 76, 79, 81, 84, 88)):
    add_tone(sfx, i * 0.09, 0.8, midi(n), vol=0.11, wave_fn=ding, attack=0.002, release=0.5)
write_wav("sfx_prism_clear", sfx)

# Paddy Patrol: a goose's nasal honk, twice, wobbling as it goes; and the
# boar's snort, a breathy rush over a grunt sliding down.


def honk(t, freq):
    """A reedy square that wobbles a little, like a goose's nose."""
    return square(t * (1 + 0.03 * math.sin(2 * math.pi * 18 * t)), freq) * 0.6 + triangle(t, freq * 2) * 0.4


sfx = [0.0] * int(0.42 * SR)
for at, pitch in ((0, 392), (0.2, 349)):
    add_tone(sfx, at, 0.15, pitch, vol=0.16, wave_fn=honk, attack=0.01, release=0.06)
write_wav("sfx_honk", lowpass(sfx, 0.4))

sfx = [0.0] * int(0.5 * SR)
add_tone(sfx, 0, 0.35, 0, vol=0.22, wave_fn=noise, attack=0.02, release=0.2)
slide(sfx, 0.05, 0.35, 150, 70, vol=0.16)
write_wav("sfx_snort", lowpass(sfx, 0.18))

# Alley Whiskers: a soft, single tick-and-pop for each dried fish (heard many
# times a second, so short, quiet and with no pitch to chant), a rustle with a
# rising shimmer for the bonito flakes, a yelp sliding down as a dog is chased
# off, a wooden-bar fanfare for a cleared alley and a bright two-note ring for
# a life.
sfx = [0.0] * int(0.06 * SR)
add_tone(sfx, 0, 0.015, 0, vol=0.08, wave_fn=noise, attack=0.001, release=0.012)
add_tone(sfx, 0.004, 0.04, 1250, vol=0.12, wave_fn=triangle, attack=0.001, release=0.035)
write_wav("sfx_nibble", lowpass(sfx, 0.5))

sfx = [0.0] * int(0.6 * SR)
add_tone(sfx, 0, 0.25, 0, vol=0.16, wave_fn=noise, attack=0.01, release=0.2)
slide(sfx, 0.05, 0.4, 500, 1600, vol=0.08)
for i, n in enumerate((79, 83, 86)):
    add_tone(sfx, 0.2 + i * 0.07, 0.3, midi(n), vol=0.09, wave_fn=ding, attack=0.002, release=0.2)
write_wav("sfx_flakes", lowpass(sfx, 0.4))

sfx = [0.0] * int(0.35 * SR)
slide(sfx, 0, 0.3, 900, 260, vol=0.14)
add_tone(sfx, 0, 0.02, 0, vol=0.1, wave_fn=noise, attack=0.001, release=0.015)
write_wav("sfx_shoo", lowpass(sfx, 0.35))

sfx = [0.0] * int(1.0 * SR)
for i, n in enumerate((69, 72, 76, 81, 76, 81)):
    add_tone(sfx, i * 0.1, 0.35 if i < 5 else 0.6, midi(n), vol=0.18, wave_fn=wood, attack=0.001, release=0.2)
write_wav("sfx_alley_clear", sfx)

sfx = [0.0] * int(0.6 * SR)
add_tone(sfx, 0, 0.25, midi(81), vol=0.16, wave_fn=ding, attack=0.002, release=0.18)
add_tone(sfx, 0.12, 0.45, midi(88), vol=0.16, wave_fn=ding, attack=0.002, release=0.3)
write_wav("sfx_life", sfx)

# Masterpiece Jigsaw: a soft paper lift when a piece leaves the tray, a wooden
# click as it seats home, and a warm bell chord when the picture is done. No
# noise(): nothing after it shifts.
sfx = [0.0] * int(0.12 * SR)
add_tone(sfx, 0, 0.08, 660, vol=0.07, wave_fn=triangle, attack=0.01, release=0.06)
write_wav("sfx_gallery_pick", lowpass(sfx, 0.5))

sfx = [0.0] * int(0.16 * SR)
add_tone(sfx, 0, 0.05, 1400, vol=0.16, wave_fn=wood, attack=0.001, release=0.04)
add_tone(sfx, 0.01, 0.12, midi(84), vol=0.05, wave_fn=ding, attack=0.001, release=0.1)
write_wav("sfx_gallery_snap", sfx)

sfx = [0.0] * int(1.8 * SR)
for i, n in enumerate((67, 71, 74, 79, 83)):
    add_tone(sfx, i * 0.12, 1.2, midi(n), vol=0.1, wave_fn=ding, attack=0.002, release=0.8)
add_tone(sfx, 0.6, 1.1, midi(55), vol=0.12, wave_fn=triangle, attack=0.02, release=0.8)
write_wav("sfx_gallery_done", sfx)

# Marble Pyramid: a glass marble clicking into a wooden dimple, a light glass
# tick as a string turns or is picked, and marbles rattling down into place
# before a bright chime run when the board is full. No noise(): nothing after
# it shifts.
sfx = [0.0] * int(0.18 * SR)
add_tone(sfx, 0, 0.05, 180, vol=0.2, wave_fn=triangle, attack=0.001, release=0.045)
add_tone(sfx, 0.004, 0.1, midi(93), vol=0.08, wave_fn=ding, attack=0.001, release=0.08)
add_tone(sfx, 0.05, 0.08, midi(98), vol=0.04, wave_fn=ding, attack=0.001, release=0.06)
write_wav("sfx_marbles_place", sfx)

sfx = [0.0] * int(0.09 * SR)
add_tone(sfx, 0, 0.07, midi(100), vol=0.07, wave_fn=ding, attack=0.001, release=0.05)
write_wav("sfx_marbles_turn", sfx)

sfx = [0.0] * int(1.6 * SR)
for i in range(6):
    add_tone(sfx, i * 0.05, 0.08, midi(96 - i), vol=0.06, wave_fn=ding, attack=0.001, release=0.06)
for i, n in enumerate((72, 76, 79, 84, 88, 91)):
    add_tone(sfx, 0.36 + i * 0.08, 0.9, midi(n), vol=0.11, wave_fn=ding, attack=0.002, release=0.55)
write_wav("sfx_marbles_clear", sfx)

# Coaster Builder: a block clicking onto its magnet, a soft tick for choosing or
# swapping, a station bell and clattering start, a slipping slide down into a
# soft thud, and a trumpet-and-chime fanfare. No noise(): the clatter and thud
# use a local deterministic generator, so nothing after it shifts.
def rails_rattle(seed=12345):
    state = [seed]

    def fn(t, _freq):
        state[0] = (state[0] * 1664525 + 1013904223) & 0xFFFFFFFF
        return state[0] / 0x7FFFFFFF - 1.0
    return fn


sfx = [0.0] * int(0.16 * SR)
add_tone(sfx, 0, 0.04, 220, vol=0.2, wave_fn=triangle, attack=0.001, release=0.035)
add_tone(sfx, 0, 0.03, 1500, vol=0.12, wave_fn=wood, attack=0.001, release=0.025)
add_tone(sfx, 0.03, 0.09, midi(88), vol=0.04, wave_fn=ding, attack=0.001, release=0.07)
write_wav("sfx_rails_place", sfx)

sfx = [0.0] * int(0.1 * SR)
add_tone(sfx, 0, 0.07, midi(79), vol=0.1, wave_fn=triangle, attack=0.001, release=0.05)
write_wav("sfx_rails_turn", sfx)

sfx = [0.0] * int(1.0 * SR)
for i in range(3):
    add_tone(sfx, i * 0.11, 0.3, midi(88), vol=0.1, wave_fn=ding, attack=0.002, release=0.22)
    add_tone(sfx, i * 0.11, 0.3, midi(95), vol=0.04, wave_fn=ding, attack=0.002, release=0.22)
rattle = rails_rattle()
for i in range(10):
    add_tone(sfx, 0.4 + i * 0.055, 0.025, 0, vol=0.05 + i * 0.004, wave_fn=rattle, attack=0.001, release=0.02)
    add_tone(sfx, 0.4 + i * 0.055, 0.04, 150 + i * 6, vol=0.08, wave_fn=triangle, attack=0.001, release=0.03)
write_wav("sfx_rails_go", lowpass(sfx, 0.7))

sfx = [0.0] * int(0.8 * SR)
slide(sfx, 0, 0.45, 520, 150, vol=0.1)
add_tone(sfx, 0, 0.45, 260, vol=0.04, wave_fn=triangle, attack=0.02, release=0.2)
add_tone(sfx, 0.46, 0.2, 90, vol=0.25, wave_fn=triangle, attack=0.002, release=0.18)
rattle = rails_rattle(777)
add_tone(sfx, 0.46, 0.08, 0, vol=0.08, wave_fn=rattle, attack=0.001, release=0.06)
write_wav("sfx_rails_derail", lowpass(sfx, 0.4))

sfx = [0.0] * int(1.5 * SR)
for i, n in enumerate((72, 76, 79)):
    add_tone(sfx, i * 0.1, 0.18, midi(n), vol=0.1, wave_fn=square, attack=0.005, release=0.06)
add_tone(sfx, 0.3, 0.6, midi(84), vol=0.1, wave_fn=square, attack=0.005, release=0.3)
for i, n in enumerate((84, 88, 91, 96)):
    add_tone(sfx, 0.34 + i * 0.1, 1.0, midi(n), vol=0.09, wave_fn=ding, attack=0.002, release=0.6)
write_wav("sfx_rails_clear", lowpass(sfx, 0.8))

# Magnet Ball: a soft rising hum while a magnet grows, a ceramic clack as it
# lands and a pop when it's taken up, the launcher's spring, a desk bell, a
# straw's whoop, the clink of the ball sticking, a soft thud for a miss and a
# xylophone run into a bell for the cup. No noise(), so nothing after it shifts.
def magnets_spring(t, freq):
    return math.exp(-t * 9) * math.sin(2 * math.pi * freq * t + 3 * math.sin(2 * math.pi * 22 * t))


sfx = [0.0] * int(0.4 * SR)
add_tone(sfx, 0, 0.38, midi(57), vol=0.06, wave_fn=triangle, attack=0.08, release=0.2)
add_tone(sfx, 0.06, 0.32, midi(64), vol=0.04, wave_fn=triangle, attack=0.1, release=0.2)
write_wav("sfx_magnets_grow", sfx)

sfx = [0.0] * int(0.16 * SR)
add_tone(sfx, 0, 0.05, 180, vol=0.22, wave_fn=triangle, attack=0.001, release=0.045)
add_tone(sfx, 0, 0.03, 1900, vol=0.1, wave_fn=wood, attack=0.001, release=0.025)
add_tone(sfx, 0.02, 0.12, midi(91), vol=0.035, wave_fn=ding, attack=0.001, release=0.1)
write_wav("sfx_magnets_place", sfx)

sfx = [0.0] * int(0.12 * SR)
slide(sfx, 0, 0.09, 700, 320, vol=0.1)
write_wav("sfx_magnets_remove", lowpass(sfx, 0.5))

sfx = [0.0] * int(0.5 * SR)
add_tone(sfx, 0, 0.45, 150, vol=0.3, wave_fn=magnets_spring, attack=0.002, release=0.3)
add_tone(sfx, 0, 0.03, 1400, vol=0.08, wave_fn=wood, attack=0.001, release=0.025)
write_wav("sfx_magnets_launch", lowpass(sfx, 0.6))

sfx = [0.0] * int(0.9 * SR)
add_tone(sfx, 0, 0.85, midi(93), vol=0.12, wave_fn=ding, attack=0.001, release=0.6)
add_tone(sfx, 0.08, 0.75, midi(100), vol=0.06, wave_fn=ding, attack=0.001, release=0.5)
write_wav("sfx_magnets_bell", sfx)

sfx = [0.0] * int(0.4 * SR)
slide(sfx, 0, 0.18, 260, 820, vol=0.12)
slide(sfx, 0.16, 0.2, 820, 480, vol=0.1)
write_wav("sfx_magnets_straw", lowpass(sfx, 0.35))

sfx = [0.0] * int(0.5 * SR)
add_tone(sfx, 0, 0.45, midi(96), vol=0.1, wave_fn=ding, attack=0.001, release=0.35)
add_tone(sfx, 0, 0.04, 2400, vol=0.1, wave_fn=wood, attack=0.001, release=0.03)
add_tone(sfx, 0.07, 0.3, midi(99), vol=0.04, wave_fn=ding, attack=0.001, release=0.25)
write_wav("sfx_magnets_stick", sfx)

sfx = [0.0] * int(0.45 * SR)
slide(sfx, 0, 0.2, 260, 110, vol=0.06)
add_tone(sfx, 0.02, 0.3, 85, vol=0.28, wave_fn=triangle, attack=0.003, release=0.25)
write_wav("sfx_magnets_miss", lowpass(sfx, 0.3))

sfx = [0.0] * int(1.6 * SR)
for i, n in enumerate((72, 76, 79, 84, 88)):
    add_tone(sfx, i * 0.07, 0.25, midi(n), vol=0.1, wave_fn=wood, attack=0.001, release=0.2)
    add_tone(sfx, i * 0.07, 0.25, midi(n), vol=0.05, wave_fn=triangle, attack=0.002, release=0.15)
for n in (84, 91, 96):
    add_tone(sfx, 0.4, 1.1, midi(n), vol=0.08, wave_fn=ding, attack=0.002, release=0.8)
write_wav("sfx_magnets_clear", lowpass(sfx, 0.8))

# Rooftop Run: a kick off a wall (thump and a rising whoosh), a clatter of
# knocked-over rooftop junk, a falling whistle into the alley, and pigeons
# flapping off. No noise(): local deterministic generators, so nothing after
# them shifts.
def rooftop_grit(seed):
    state = [seed]

    def fn(_t, _freq):
        state[0] = (state[0] * 1664525 + 1013904223) & 0xFFFFFFFF
        return state[0] / 0x7FFFFFFF - 1.0
    return fn


sfx = [0.0] * int(0.3 * SR)
add_tone(sfx, 0, 0.06, 140, vol=0.3, wave_fn=triangle, attack=0.001, release=0.05)
slide(sfx, 0.02, 0.16, 380, 900, vol=0.12)
write_wav("sfx_kick", sfx)

sfx = [0.0] * int(0.45 * SR)
grit = rooftop_grit(9001)
for i, f in enumerate((620, 470, 830, 540)):
    add_tone(sfx, i * 0.06, 0.12, f, vol=0.1, wave_fn=square, attack=0.001, release=0.1)
    add_tone(sfx, i * 0.06, 0.05, 0, vol=0.12, wave_fn=grit, attack=0.001, release=0.04)
add_tone(sfx, 0, 0.12, 95, vol=0.3, wave_fn=triangle, attack=0.001, release=0.1)
write_wav("sfx_clang", lowpass(sfx, 0.6))

sfx = [0.0] * int(1.0 * SR)
slide(sfx, 0, 0.9, 1400, 260, vol=0.12)
write_wav("sfx_fall", lowpass(sfx, 0.5))

sfx = [0.0] * int(0.7 * SR)
grit = rooftop_grit(77)
for i in range(9):
    add_tone(sfx, i * 0.065, 0.04, 0, vol=0.16 - i * 0.012, wave_fn=grit, attack=0.004, release=0.03)
write_wav("sfx_flutter", lowpass(sfx, 0.25))

# Chain Reaction: a part pegged onto the board, a soft tick for turning or
# lifting, a glassy two-note start, a steel ball's clink, a spring's boing,
# three domino clacks, a glass-tube swoosh, a beaker chime and a gentle
# falling miss. No noise(): nothing after it shifts.
sfx = [0.0] * int(0.14 * SR)
add_tone(sfx, 0, 0.03, 1800, vol=0.14, wave_fn=wood, attack=0.001, release=0.025)
add_tone(sfx, 0, 0.06, 260, vol=0.16, wave_fn=triangle, attack=0.001, release=0.05)
write_wav("sfx_machine_place", sfx)

sfx = [0.0] * int(0.08 * SR)
add_tone(sfx, 0, 0.05, midi(86), vol=0.08, wave_fn=triangle, attack=0.001, release=0.04)
write_wav("sfx_machine_turn", sfx)

sfx = [0.0] * int(0.7 * SR)
add_tone(sfx, 0, 0.4, midi(84), vol=0.1, wave_fn=ding, attack=0.002, release=0.3)
add_tone(sfx, 0.12, 0.5, midi(91), vol=0.1, wave_fn=ding, attack=0.002, release=0.4)
write_wav("sfx_machine_go", sfx)

sfx = [0.0] * int(0.12 * SR)
add_tone(sfx, 0, 0.09, midi(100), vol=0.08, wave_fn=ding, attack=0.001, release=0.08)
add_tone(sfx, 0, 0.03, 420, vol=0.1, wave_fn=triangle, attack=0.001, release=0.025)
write_wav("sfx_machine_bump", sfx)

sfx = [0.0] * int(0.3 * SR)
slide(sfx, 0, 0.22, 180, 620, vol=0.12)
add_tone(sfx, 0, 0.04, 140, vol=0.15, wave_fn=triangle, attack=0.001, release=0.03)
write_wav("sfx_machine_spring", lowpass(sfx, 0.6))

sfx = [0.0] * int(0.42 * SR)
for i in range(3):
    add_tone(sfx, i * 0.12, 0.03, 1500 - i * 120, vol=0.15, wave_fn=wood, attack=0.001, release=0.025)
    add_tone(sfx, i * 0.12, 0.05, 200 - i * 15, vol=0.1, wave_fn=triangle, attack=0.001, release=0.04)
write_wav("sfx_machine_domino", sfx)

sfx = [0.0] * int(0.35 * SR)
slide(sfx, 0, 0.3, 1100, 380, vol=0.06)
add_tone(sfx, 0, 0.25, midi(98), vol=0.04, wave_fn=ding, attack=0.002, release=0.2)
write_wav("sfx_machine_tube", lowpass(sfx, 0.5))

sfx = [0.0] * int(1.6 * SR)
for i, n in enumerate((84, 88, 91, 96, 100)):
    add_tone(sfx, i * 0.09, 1.0, midi(n), vol=0.09, wave_fn=ding, attack=0.002, release=0.7)
for n in (72, 76, 79):
    add_tone(sfx, 0.45, 0.7, midi(n), vol=0.05, wave_fn=triangle, attack=0.01, release=0.4)
write_wav("sfx_machine_clear", sfx)

sfx = [0.0] * int(0.6 * SR)
add_tone(sfx, 0, 0.2, midi(76), vol=0.1, wave_fn=triangle, attack=0.004, release=0.12)
add_tone(sfx, 0.2, 0.35, midi(71), vol=0.1, wave_fn=triangle, attack=0.004, release=0.25)
write_wav("sfx_machine_miss", sfx)

# Pipe Fixer: a plastic pipe clicking a quarter turn, a pipe set down on the
# tiles, the gate's wheel opening with a rising gush, a soft gulp as a pipe
# fills, a two-drop chime as a tap runs, a splash when water spills out, and
# a run of drops for a finished job. No noise(): the gush and splash use a
# local deterministic generator, so nothing after them shifts.
def pipes_hiss(seed=4242):
    state = [seed]

    def fn(t, _freq):
        state[0] = (state[0] * 1664525 + 1013904223) & 0xFFFFFFFF
        return state[0] / 0x7FFFFFFF - 1.0
    return fn


sfx = [0.0] * int(0.1 * SR)
add_tone(sfx, 0, 0.03, 900, vol=0.12, wave_fn=wood, attack=0.001, release=0.025)
add_tone(sfx, 0.012, 0.05, 260, vol=0.12, wave_fn=triangle, attack=0.001, release=0.04)
write_wav("sfx_pipes_turn", sfx)

sfx = [0.0] * int(0.16 * SR)
add_tone(sfx, 0, 0.06, 170, vol=0.24, wave_fn=triangle, attack=0.001, release=0.05)
add_tone(sfx, 0, 0.04, 1100, vol=0.1, wave_fn=wood, attack=0.001, release=0.03)
write_wav("sfx_pipes_place", sfx)

sfx = [0.0] * int(0.9 * SR)
for i in range(3):
    add_tone(sfx, i * 0.08, 0.05, 520 - i * 60, vol=0.1, wave_fn=wood, attack=0.001, release=0.04)
hiss = pipes_hiss()
add_tone(sfx, 0.25, 0.6, 0, vol=0.12, wave_fn=hiss, attack=0.15, release=0.3)
slide(sfx, 0.25, 0.5, 180, 420, vol=0.06)
write_wav("sfx_pipes_valve", lowpass(sfx, 0.25))

sfx = [0.0] * int(0.14 * SR)
slide(sfx, 0, 0.1, 300, 520, vol=0.07)
write_wav("sfx_pipes_fill", lowpass(sfx, 0.3))

sfx = [0.0] * int(0.5 * SR)
add_tone(sfx, 0, 0.25, midi(84), vol=0.12, wave_fn=ding, attack=0.002, release=0.18)
add_tone(sfx, 0.1, 0.35, midi(91), vol=0.1, wave_fn=ding, attack=0.002, release=0.25)
write_wav("sfx_pipes_tap", sfx)

sfx = [0.0] * int(0.7 * SR)
hiss = pipes_hiss(99)
add_tone(sfx, 0, 0.5, 0, vol=0.22, wave_fn=hiss, attack=0.005, release=0.4)
slide(sfx, 0, 0.3, 700, 200, vol=0.08)
write_wav("sfx_pipes_leak", lowpass(sfx, 0.35))

sfx = [0.0] * int(1.4 * SR)
for i, n in enumerate((72, 76, 79, 84, 88, 91)):
    add_tone(sfx, i * 0.08, 0.7, midi(n), vol=0.11, wave_fn=ding, attack=0.002, release=0.45)
add_tone(sfx, 0.48, 0.8, midi(60), vol=0.12, wave_fn=triangle, attack=0.02, release=0.5)
write_wav("sfx_pipes_clear", sfx)
