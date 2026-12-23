"""Makes every sound effect and ambience loop in assets/audio/sfx and
assets/audio/ambience. Synthesized here, some layered with recordings from the
CC0 SFX Kit (fetch_packs.sh). Same output every run.

  python3 tools/audio/make_sfx.py            all of them
  python3 tools/audio/make_sfx.py hit_ step  only names starting with these
"""
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

from dsp import (RATE, band, crackle, decay, env, level, loop, mix, modal, noise, peak, pitch,
                 pluck, reverb, rng, seconds, sfx, sweep_filter, tone, trim, unit, voice, write)

SOUNDS = {}  # name -> (function, variants, loudness dB)


def sound(name, variants=1, loud=-16.0):
    def add(function):
        SOUNDS[name] = (function, variants, loud)
        return function
    return add


# --- Building blocks ---

# Struck things: (lowest and highest partial, how many, seconds the lowest rings,
# how fast higher ones quieten). Many uneven, quickly damped partials: heard as
# metal, stone or wood being struck. A few clear ones would be heard as a chime.
BLADE = (1.0, 9.0, 44, 0.075, 0.5)
PLATE = (0.7, 8.0, 44, 0.085, 0.7)
ROCK = (0.5, 11.0, 60, 0.024, 0.8)
WOOD = (0.6, 8.0, 48, 0.02, 0.9)
ICE = (1.0, 8.0, 60, 0.03, 0.3)


def ring(kind, base, length, seed):
    """Something struck. Never a clear note: see BLADE."""
    low, high, count, tau, tilt = kind
    r = rng(seed + 4000)
    ratios = low * (high / low) ** ((np.arange(count) + r.uniform(0, 1, count)) / count)
    return unit(modal(length, base, ratios, tau * (ratios / low) ** -0.45 * r.uniform(0.6, 1.2, count),
                      ratios ** -tilt * r.uniform(0.4, 1, count), seed))


def thud(freq, length=0.25, drop=0.45, tau=0.07):
    return tone(length, [freq, freq * drop, freq * drop * 0.9], tau)


def puff(length, seed, low, high, tau, attack=0.002):
    return unit(band(noise(length, seed), low, high)) * decay(length, tau, attack)


def whoosh(length, seed, freqs, peak_at=0.4, q=1.0, colour=0.6):
    x = sweep_filter(noise(length, seed, colour), freqs, q)
    n = np.linspace(0, 1, len(x))
    shape = np.where(n < peak_at, (n / peak_at) ** 2, ((1 - n) / (1 - peak_at)) ** 1.6)
    return unit(x * shape)


def flames(length, seed, freqs, peak_at=0.25, snaps=45):
    """A gout of fire: a low roar that flutters, with snaps on top."""
    roar = whoosh(length, seed, freqs, peak_at, 0.7, 1.0)
    flutter = band(rng(seed + 9).standard_normal(len(roar)), 5, 28)
    roar *= 1 + 0.45 * flutter / np.std(flutter) * 0.6
    body = env(crackle(length, snaps, seed + 5), [(0, 0.2), (length * peak_at, 1), (length, 0)])
    return mix((unit(roar), 1), (body, 0.5))


def breath(length, seed, freqs, peak_at=0.35):
    """A warm exhale: air with a little body, for life magic and heals."""
    air = whoosh(length, seed, freqs, peak_at, 1.6, 0.5)
    low = whoosh(length, seed + 3, [f * 0.4 for f in freqs], peak_at, 0.9, 1.0)
    return unit(mix((air, 0.7), (low, 0.8)))


def harp(notes, gap, length=1.6, seed=0, bright=0.45):
    return mix(*[(unit(pluck(f, length, seed + i, 0.4, bright)), 1, i * gap) for i, f in enumerate(notes)])


def hz(midi):
    return 440 * 2 ** ((midi - 69) / 12)


def grains(length, seed, count, low, high, size=(0.004, 0.02), spread=1.0):
    """Many tiny scrapes: grass, gravel, snow."""
    r = rng(seed)
    x = np.zeros(seconds(length + 0.05))
    for _ in range(count):
        n = seconds(r.uniform(*size))
        at = int(seconds(length) * r.beta(1.3, 2.6 * spread))
        g = r.standard_normal(n) * np.hanning(n) * r.uniform(0.2, 1)
        x[at:at + n] += g[:len(x) - at]
    return unit(band(x, low, high))


# --- Feet and body ---

@sound("step_dirt", 5, -20)
def step_dirt(i):
    return mix((thud(95 + 7 * i, 0.12, 0.6, 0.03), 0.8), (grains(0.12, i, 60, 300, 3200), 0.55),
               (puff(0.1, i + 50, 150, 900, 0.022), 0.6))


@sound("step_grass", 5, -21)
def step_grass(i):
    return mix((thud(85 + 6 * i, 0.11, 0.6, 0.028), 0.45), (grains(0.2, i + 10, 90, 1500, 8500, (0.006, 0.03)), 0.6),
               (puff(0.12, i + 60, 200, 1200, 0.03), 0.4))


@sound("step_stone", 5, -20)
def step_stone(i):
    return mix((ring(ROCK, 310 + 25 * i, 0.15, i), 0.35), (thud(120, 0.1, 0.6, 0.02), 0.6),
               (puff(0.05, i + 70, 900, 5200, 0.01), 0.7), (grains(0.1, i + 20, 22, 2000, 8000), 0.2))


@sound("step_snow", 5, -20)
def step_snow(i):
    crunch = grains(0.24, i + 30, 170, 700, 4200, (0.003, 0.012), 0.6)
    return mix((crunch, 0.9), (thud(75, 0.12, 0.7, 0.035), 0.4), (puff(0.2, i + 80, 2500, 7000, 0.05), 0.18))


@sound("step_water", 5, -19)
def step_water(i):
    splash = pitch(sfx("props-splash"), 0.95 + 0.09 * i)[:seconds(0.42)]
    drops = mix(*[(tone(0.05, [900 + 260 * k + 90 * i, 1500 + 300 * k], 0.012), 0.12, 0.09 + 0.05 * k) for k in range(3)])
    return env(mix((unit(splash), 0.8), (drops, 1), (puff(0.25, i + 90, 300, 2200, 0.06, 0.01), 0.35)), [(0, 1), (0.25, 1), (0.42, 0)])


@sound("jump", 3, -20)
def jump(i):
    return mix((whoosh(0.22, i, [500, 1500, 900], 0.35), 0.6), (unit(pitch(sfx("foley-fabric-slide"), 1.2 + 0.1 * i)), 0.5),
               (grains(0.1, i + 5, 30, 400, 3000), 0.25))


@sound("land", 3, -18)
def land(i):
    return mix((thud(88 + 6 * i, 0.22, 0.45, 0.06), 1), (unit(pitch(sfx("impact-medium-soft"), 0.9 + 0.08 * i)), 0.6),
               (grains(0.22, i + 40, 80, 300, 3500), 0.4), (unit(sfx("foley-fabric-touch")), 0.25))


@sound("roll", 3, -19)
def roll(i):
    return mix((whoosh(0.4, i, [350, 1100, 500], 0.3), 0.7), (unit(pitch(sfx("foley-fabric-slide"), 0.85 + 0.1 * i)), 0.7),
               (grains(0.4, i + 60, 130, 300, 3500, spread=0.5), 0.45), (thud(80, 0.2, 0.6, 0.05), 0.4, 0.12))


@sound("wing_flap", 4, -18)
def wing_flap(i):
    gust = whoosh(0.42, i, [180, 520, 260], 0.3, 0.7, 1.0)
    feathers = whoosh(0.35, i + 7, [1500, 3800, 1800], 0.3, 1.2)
    rustle = grains(0.3, i + 20, 60, 2000, 7500, (0.004, 0.016))
    return mix((gust, 1), (feathers, 0.25), (rustle, 0.2, 0.03), (thud(62, 0.2, 0.7, 0.05), 0.5, 0.07))


@sound("swap", 2, -21)
def swap(i):
    return mix((unit(pitch(sfx("foley-fabric-slide"), 1.1)), 0.5), (ring(BLADE, 1250 + 160 * i, 0.5, i), 0.12, 0.1),
               (unit(pitch(sfx("mechanical-latch-light"), 0.9 + 0.1 * i)), 0.5, 0.08))


# --- Swings and shots ---

@sound("swing_blade", 4, -19)
def swing_blade(i):
    return mix((whoosh(0.26 + 0.02 * i, i, [700, 2700 + 200 * i, 1200], 0.4, 1.4), 1),
               (whoosh(0.24, i + 30, [3000, 6500, 4000], 0.4, 2.5), 0.22), (unit(pitch(sfx("swish-soft"), 0.95 + 0.06 * i)), 0.35))


@sound("swing_heavy", 4, -17)
def swing_heavy(i):
    return mix((whoosh(0.48, i, [220, 950 + 70 * i, 380], 0.42, 1.0, 1.0), 1), (whoosh(0.4, i + 40, [900, 2600, 1100], 0.45, 1.6), 0.4),
               (unit(pitch(sfx("whoosh-medium-soft"), 0.8 + 0.05 * i)), 0.4))


@sound("swing_pole", 4, -19)
def swing_pole(i):
    return mix((whoosh(0.32, i, [450, 1700 + 120 * i, 600], 0.35, 2.2), 1), (tone(0.3, [120, 210, 130], 0.12), 0.08),
               (whoosh(0.28, i + 50, [2200, 4200, 2600], 0.35, 2.0), 0.2))


@sound("swing_quick", 4, -20)
def swing_quick(i):
    return mix((whoosh(0.17, i, [1300, 3900 + 300 * i, 2000], 0.4, 1.6), 1), (unit(pitch(sfx("swish-medium"), 1.15 + 0.08 * i)), 0.4))


@sound("bow", 3, -18)
def bow(i):
    string = band(pluck(98 + 6 * i, 0.4, i, 0.0, 0.5), 70, 3000)
    return mix((unit(string) * decay(0.4, 0.07), 0.9), (puff(0.05, i, 900, 5000, 0.01), 0.5),
               (whoosh(0.35, i + 60, [2500, 4600, 1800], 0.12, 2.0), 0.45), (ring(WOOD, 260, 0.2, i), 0.35))


@sound("crossbow", 3, -17)
def crossbow(i):
    return mix((unit(pitch(sfx("mechanical-latch-heavy"), 0.9 + 0.08 * i)), 0.7), (ring(WOOD, 190, 0.25, i), 0.7, 0.05),
               (unit(pluck(70 + 5 * i, 0.3, i, 0, 0.7)) * decay(0.3, 0.05), 0.7, 0.05),
               (whoosh(0.3, i + 60, [3000, 4800, 1800], 0.08, 2.0), 0.5, 0.05))


@sound("throw", 3, -20)
def throw(i):
    spins = mix(*[(whoosh(0.09, i * 5 + k, [1500, 4200, 1800], 0.5, 1.8), 1 - 0.2 * k, 0.075 * k) for k in range(4)])
    return mix((spins, 0.8), (ring(BLADE, 2100 + 150 * i, 0.3, i), 0.07))


@sound("fire_shot", 4, -17)
def fire_shot(i):
    return mix((flames(0.5, i, [350, 1500 + 150 * i, 500], 0.14), 1), (thud(130 + 10 * i, 0.2, 0.4, 0.05), 0.5),
               (whoosh(0.3, i + 70, [1800, 4000, 1500], 0.15), 0.3))


@sound("fire_cast", 3, -17)
def fire_cast(i):
    return mix((flames(0.9, i + 20, [180, 900 + 80 * i, 350], 0.3, 60), 1), (tone(0.8, [70, 110, 60], 0.35), 0.35))


@sound("life_cast", 3, -19)
def life_cast(i):
    return mix((breath(0.8, i + 80, [700, 1900 + 200 * i, 1100]), 1), (grains(0.5, i + 81, 70, 2500, 9000, (0.003, 0.012)), 0.18),
               (thud(120, 0.25, 0.7, 0.08), 0.35))


@sound("holy_swing", 3, -18)
def holy_swing(i):
    return mix((swing_pole(i), 1), (flames(0.4, i + 90, [700, 1700, 800], 0.3, 40), 0.4, 0.06))


@sound("beam_loop", 1, -22)
def beam_loop(_):
    n = noise(3.2, 3, 0.5)
    hum = sum(tone(3.2, f, phase=k) * g for k, (f, g) in enumerate([(110, 0.5), (165, 0.35), (220.7, 0.3), (331, 0.2), (440.9, 0.12)]))
    flutter = 1 + 0.2 * np.sin(2 * np.pi * 7 * np.arange(len(hum)) / RATE)
    return loop(mix((hum * flutter, 0.6), (band(n, 900, 5000), 0.5), (crackle(3.2, 40, 4), 0.2)), 0.7)


# --- Hits ---

@sound("hit_blade", 5, -15)
def hit_blade(i):
    cut = whoosh(0.12, i, [5500, 3000, 1400], 0.08, 1.2)
    return mix((unit(pitch(sfx("impact-medium-firm"), 0.85 + 0.07 * i)), 0.9), (cut, 0.6), (thud(140, 0.15, 0.5, 0.035), 0.7),
               (grains(0.13, i + 9, 50, 700, 4500, (0.003, 0.014)), 0.5), (ring(BLADE, 1500 + 130 * i, 0.3, i), 0.05))


@sound("hit_blunt", 5, -14)
def hit_blunt(i):
    return mix((unit(pitch(sfx("impact-heavy-firm"), 0.8 + 0.07 * i)), 1), (thud(92 + 5 * i, 0.3, 0.4, 0.08), 1),
               (ring(ROCK, 210 + 20 * i, 0.2, i), 0.4), (puff(0.08, i, 400, 2600, 0.02), 0.5))


@sound("hit_pierce", 4, -16)
def hit_pierce(i):
    return mix((unit(pitch(sfx("impact-light-hard"), 0.8 + 0.08 * i)), 0.8), (thud(170 + 10 * i, 0.12, 0.5, 0.025), 0.8),
               (whoosh(0.1, i + 11, [4500, 2500, 1500], 0.1), 0.5), (ring(WOOD, 420 + 40 * i, 0.12, i), 0.2))


@sound("hit_fire", 4, -15)
def hit_fire(i):
    return mix((flames(0.55, i + 40, [900, 1300, 300], 0.06, 80), 1), (thud(105 + 8 * i, 0.25, 0.4, 0.07), 0.9),
               (unit(pitch(sfx("impact-medium-soft"), 0.9 + 0.06 * i)), 0.5))


@sound("hit_life", 3, -17)
def hit_life(i):
    return mix((breath(0.35, i, [1500, 1000, 600], 0.08), 0.8), (puff(0.15, i, 900, 4500, 0.035), 0.5), (thud(120, 0.18, 0.5, 0.05), 0.9),
               (unit(pitch(sfx("impact-medium-soft"), 1.0 + 0.06 * i)), 0.5))


@sound("hit_frost", 3, -16)
def hit_frost(i):
    return mix((ring(ICE, 1500 + 200 * i, 0.5, i), 0.4), (thud(120, 0.2, 0.5, 0.05), 0.8), (grains(0.35, i + 3, 60, 3000, 11000, (0.002, 0.008)), 0.5),
               (unit(pitch(sfx("impact-medium-hard"), 1.0 + 0.08 * i)), 0.6))


@sound("crit", 3, -13)
def crit(i):
    return mix((unit(pitch(sfx("impact-deep-hard"), 1.0 + 0.06 * i)), 1), (thud(75, 0.45, 0.4, 0.13), 1.1),
               (flames(0.6, i + 90, [1400, 2400, 500], 0.05, 90), 0.5), (ring(BLADE, 1050 + 60 * i, 0.7, i), 0.16))


@sound("hurt", 4, -15)
def hurt(i):
    return mix((unit(pitch(sfx("impact-heavy-soft"), 0.9 + 0.08 * i)), 1), (thud(80 + 5 * i, 0.3, 0.45, 0.09), 1), (unit(sfx("foley-fabric-touch")), 0.35),
               (puff(0.12, i, 500, 2400, 0.03), 0.4))


@sound("block", 5, -15)
def block(i):
    return mix((ring(PLATE, 370 + 35 * i, 0.7, i), 0.42), (ring(BLADE, 980 + 90 * i, 0.5, i + 7), 0.16), (thud(125, 0.2, 0.5, 0.05), 0.9),
               (unit(pitch(sfx("impact-medium-hard"), 0.85 + 0.05 * i)), 0.8), (puff(0.03, i, 2500, 9000, 0.006), 0.5))


@sound("guard_break", 2, -13)
def guard_break(i):
    shards = mix(*[(ring(PLATE, 500 + 260 * k + 50 * i, 0.5, i * 7 + k), 0.3, 0.03 + 0.045 * k) for k in range(5)])
    return mix((unit(sfx("cinematic-metal-big"))[:seconds(1.1)], 0.7), (thud(82, 0.45, 0.35, 0.13), 1), (unit(shards), 0.6),
               (unit(pitch(sfx("impact-heavy-hard"), 0.8)), 0.9))


@sound("parry", 3, -13)
def parry(i):
    return reverb(mix((ring(BLADE, 1150 + 110 * i, 0.5, i), 0.7), (ring(PLATE, 620 + 50 * i, 0.4, i + 3), 0.45), (puff(0.03, i, 3000, 11000, 0.006), 0.9),
                      (whoosh(0.3, i + 5, [2600, 5200, 3000], 0.15, 1.6), 0.3), (thud(170, 0.14, 0.5, 0.035), 0.7)), 0.5, 0.1, 8000)


@sound("evade", 2, -21)
def evade(i):
    return whoosh(0.3, i, [900, 3200, 1200], 0.35, 1.6)


@sound("absorb", 2, -18)
def absorb(i):
    return mix((unit(pitch(sfx("impact-medium-soft"), 0.85 + 0.08 * i)), 0.9), (breath(0.4, i, [500, 900, 400], 0.12), 0.6), (thud(130, 0.22, 0.6, 0.07), 0.8))


@sound("shielded", 2, -16)
def shielded(i):
    return reverb(mix((ring(ICE, 780 + 90 * i, 0.9, i), 0.6), (thud(110, 0.25, 0.6, 0.07), 0.8), (puff(0.05, i, 2000, 8000, 0.01), 0.5)), 1.0, 0.25)


@sound("heal", 3, -20)
def heal(i):
    return mix((breath(0.95, i + 3, [500, 1300 + 150 * i, 2100], 0.45), 1), (flames(0.8, i + 6, [300, 700, 500], 0.4, 18), 0.3))


# --- Death and rebirth ---

@sound("defeat", 1, -15)
def defeat(_):
    return reverb(mix((thud(58, 1.0, 0.5, 0.3), 1), (unit(sfx("cinematic-slam-big")), 0.5), (breath(1.7, 7, [900, 420, 200], 0.12), 0.7), (flames(1.6, 5, [900, 420, 150], 0.05, 25), 0.45)), 1.6, 0.22)


@sound("rebirth_burn", 1, -17)
def rebirth_burn(_):
    n = 5.0
    fire = env(flames(n, 8, [140, 260, 700, 1300], 0.93, 55), [(0, 0.25), (3.5, 0.7), (n, 1)])
    rise = sum(tone(n, [f, f * 1.0, f * 1.5]) * g for f, g in [(73.4, 0.6), (110, 0.4), (146.8, 0.35), (220, 0.18)])
    return mix((fire, 0.9), (env(rise, [(0, 0), (n * 0.8, 0.5), (n, 0.8)]), 0.35))


@sound("rebirth_rise", 1, -12)
def rebirth_rise(_):
    call = voice(1.5, [620, 1250, 1500, 1180, 900], [(1700, 3, 1), (2900, 5, 0.7), (4300, 6, 0.35)], 4, 0.18, 0.02)
    call = env(call, [(0, 0), (0.08, 1), (0.9, 0.8), (1.5, 0)])
    return reverb(mix((flames(1.6, 12, [500, 1500, 250], 0.06, 120), 1), (thud(60, 0.9, 0.4, 0.25), 1.2), (call, 0.28, 0.12),
                      (wing_flap(1), 0.8, 0.25), (wing_flap(2), 0.7, 0.6)), 2.4, 0.35)


@sound("respawn", 1, -18)
def respawn(_):
    return reverb(mix((breath(1.5, 6, [300, 1100, 700], 0.4), 1), (flames(1.3, 8, [250, 700, 300], 0.35, 28), 0.5), (wing_flap(0), 0.45, 0.5)), 1.2, 0.18)


# --- Abilities, wings and zones ---

@sound("ability_dash", 3, -17)
def ability_dash(i):
    return mix((whoosh(0.5, i, [400, 1900 + 150 * i, 500], 0.25, 0.9, 0.8), 1), (unit(pitch(sfx("whoosh-fast-soft"), 0.8 + 0.07 * i)), 0.5), (grains(0.25, i, 50, 300, 3000), 0.3))


@sound("ability_spin", 2, -17)
def ability_spin(i):
    return mix(*[(whoosh(0.3, i * 9 + k, [500, 2100, 700], 0.45, 1.3, 0.8), 0.8, 0.17 * k) for k in range(3)])


@sound("ability_buff", 3, -18)
def ability_buff(i):
    return mix((flames(0.9, i + 60, [300, 1100 + 120 * i, 500], 0.25, 40), 1), (breath(0.8, i + 63, [350, 800, 450], 0.25), 0.6), (thud(90, 0.3, 0.6, 0.1), 0.8))


@sound("slam", 4, -13)
def slam(i):
    rubble = grains(0.8, i + 5, 150, 250, 3800, (0.004, 0.03), 0.8)
    return mix((unit(pitch(sfx("impact-deep-firm"), 0.75 + 0.06 * i)), 1), (thud(66 + 4 * i, 0.6, 0.4, 0.17), 1.3), (rubble, 0.5), (ring(ROCK, 130, 0.3, i), 0.5))


@sound("roar", 1, -14)
def roar(_):
    x = voice(1.4, [95, 150, 165, 120, 80], [(520, 3, 1), (1150, 4, 0.8), (2500, 5, 0.4)], 3, 0.35, 0.05, 0.5)
    return reverb(mix((np.tanh(3 * env(x, [(0, 0), (0.1, 1), (0.9, 0.9), (1.4, 0)])), 0.8), (thud(60, 0.8, 0.6, 0.3), 0.7)), 1.5, 0.25)


@sound("blink", 2, -17)
def blink(i):
    return mix((unit(whoosh(0.22, i, [800, 5200], 0.9, 1.4)), 0.7), (flames(0.45, i + 5, [1800, 1200, 400], 0.05, 70), 0.9, 0.2), (thud(140, 0.2, 0.4, 0.05), 0.6, 0.2))


@sound("shockwave", 2, -14)
def shockwave(i):
    return mix((thud(55, 0.9, 0.5, 0.28), 1.2), (whoosh(1.0, i, [900, 420, 160], 0.08, 0.7, 1), 0.9), (grains(1.0, i, 170, 200, 2800, (0.005, 0.03), 0.5), 0.5))


@sound("fire_burst", 3, -14)
def fire_burst(i):
    return mix((flames(1.1, i + 15, [700, 1200, 200], 0.06, 110), 1), (thud(68 + 5 * i, 0.6, 0.4, 0.17), 1.1), (unit(pitch(sfx("impact-deep-soft"), 0.9)), 0.6))


@sound("frost_burst", 2, -15)
def frost_burst(i):
    crack = mix(*[(ring(ICE, 700 * 1.22 ** k, 0.3, i * 9 + k), 0.6, 0.045 * k) for k in range(5)])
    return reverb(mix((unit(crack), 0.8), (thud(85, 0.4, 0.5, 0.11), 1), (grains(0.8, i, 200, 3000, 12000, (0.002, 0.01), 0.6), 0.6), (puff(0.8, i, 1500, 6000, 0.2), 0.3)), 0.7, 0.12, 9000)


@sound("zone_life", 2, -18)
def zone_life(i):
    return reverb(mix((breath(1.6, i + 11, [400, 1200, 1700, 900], 0.3), 1), (grains(1.4, i + 12, 110, 2500, 8000, (0.004, 0.016), 0.5), 0.15)), 1.0, 0.18)


@sound("zone_trap", 2, -19)
def zone_trap(i):
    return mix((unit(sfx("mechanical-ratchet-light")), 0.7), (unit(pitch(sfx("mechanical-latch-light"), 0.9 + 0.1 * i)), 0.8, 0.3))


@sound("trap_snap", 2, -14)
def trap_snap(i):
    return mix((env(unit(pitch(sfx("mechanical-latch-heavy"), 0.75)), [(0, 1), (0.05, 1), (0.16, 0)]), 0.8), (ring(BLADE, 900 + 90 * i, 0.3, i), 0.4, 0.03), (thud(130, 0.2, 0.5, 0.05), 0.8, 0.03))


@sound("zone_wall", 2, -15)
def zone_wall(i):
    return mix((ring(PLATE, 230 + 30 * i, 1.0, i), 0.45), (thud(75, 0.5, 0.5, 0.14), 1), (ring(PLATE, 310, 0.8, i + 4), 0.3, 0.09), (ring(PLATE, 275, 0.8, i + 8), 0.3, 0.17))


@sound("zone_smoke", 2, -19)
def zone_smoke(i):
    return mix((unit(pitch(sfx("appear-poof"), 0.75 + 0.1 * i)), 0.9), (puff(1.2, i, 300, 2600, 0.35, 0.03), 0.5))


@sound("zone_arrows", 1, -17)
def zone_arrows(_):
    r = rng(2)
    return mix(*[(mix((whoosh(0.22, k, [4200, 2600, 1500], 0.6, 2), 0.5), (hit_pierce(k % 4), 0.4, 0.17)), r.uniform(0.4, 1), k * 0.11 + r.uniform(0, 0.06)) for k in range(16)])


@sound("impact_wall", 4, -18)
def impact_wall(i):
    return mix((ring(ROCK, 420 + 60 * i, 0.15, i), 0.5), (unit(pitch(sfx("impact-light-firm"), 0.9 + 0.08 * i)), 0.8), (grains(0.18, i, 40, 800, 6000), 0.3))


# --- Creatures. Each has call (it noticed you), attack, hurt and death ---

@sound("husk_call", 3, -16)
def husk_call(i):
    x = voice(1.0, [70, 105 + 8 * i, 88, 60], [(430, 3, 1), (980, 4, 0.8), (2300, 5, 0.35)], i, 0.55, 0.06, 0.55, 0.95)
    return mix((env(x, [(0, 0), (0.12, 1), (0.6, 0.8), (1.0, 0)]), 1), (crackle(1.0, 26, i + 3), 0.3))


@sound("husk_attack", 3, -16)
def husk_attack(i):
    x = voice(0.55, [80, 150 + 10 * i, 95], [(560, 3, 1), (1250, 4, 0.8), (2600, 5, 0.4)], i + 10, 0.5, 0.05, 0.4)
    return mix((env(np.tanh(2 * x), [(0, 0), (0.05, 1), (0.3, 0.7), (0.55, 0)]), 1), (crackle(0.5, 40, i + 7), 0.25))


@sound("husk_hurt", 3, -17)
def husk_hurt(i):
    x = voice(0.32, [170 + 15 * i, 120, 80], [(650, 3, 1), (1500, 4, 0.7)], i + 20, 0.55, 0.06, 0.4)
    return env(x, [(0, 0), (0.02, 1), (0.15, 0.6), (0.32, 0)])


@sound("husk_death", 2, -15)
def husk_death(i):
    x = voice(1.4, [135, 120, 78, 45, 35], [(480, 3, 1), (1000, 4, 0.7), (2200, 5, 0.3)], i + 30, 0.6, 0.08, 0.6, 0.9)
    ash = env(crackle(1.8, 60, i + 9), [(0, 0.2), (0.7, 1), (1.8, 0)])
    return mix((env(x, [(0, 0), (0.05, 1), (0.8, 0.5), (1.4, 0)]), 1), (ash, 0.5), (thud(75, 0.3, 0.5, 0.08), 0.7, 0.75))


def chitter(length, seed, rate, low, high):
    r = rng(seed)
    x = np.zeros(seconds(length + 0.05))
    t = 0.0
    while t < length:
        n = seconds(r.uniform(0.006, 0.014))
        x[seconds(t):seconds(t) + n] += r.standard_normal(n) * np.hanning(n) * r.uniform(0.5, 1)
        t += r.uniform(0.6, 1.4) / rate
    return unit(peak(band(x, low, high), (low + high) / 2, 2.5))


@sound("thorn_call", 3, -18)
def thorn_call(i):
    return mix((chitter(0.7, i, 38 + 5 * i, 1400, 4200), 1), (voice(0.6, [240, 330, 260], [(1400, 4, 1), (2700, 5, 0.7)], i, 0.5, 0.05, 0.6), 0.3), (ring(WOOD, 330, 0.2, i), 0.2))


@sound("thorn_attack", 3, -17)
def thorn_attack(i):
    return mix((env(voice(0.35, [300, 520 + 30 * i, 340], [(1600, 3, 1), (3000, 4, 0.8)], i + 5, 0.45, 0.05, 0.5), [(0, 0), (0.04, 1), (0.35, 0)]), 0.8), (whoosh(0.22, i, [1200, 4200, 1500], 0.4, 1.5), 0.6, 0.05),
               (chitter(0.25, i + 9, 60, 1800, 5000), 0.4))


@sound("thorn_hurt", 3, -18)
def thorn_hurt(i):
    return mix((env(voice(0.22, [620 + 40 * i, 430, 300], [(1800, 3, 1), (3300, 4, 0.6)], i + 15, 0.4, 0.05, 0.5), [(0, 0), (0.02, 1), (0.22, 0)]), 0.8), (ring(WOOD, 420 + 30 * i, 0.15, i), 0.6))


@sound("thorn_death", 2, -16)
def thorn_death(i):
    snaps = mix(*[(ring(WOOD, 260 + 70 * k, 0.15, i * 5 + k), 0.8, 0.11 * k) for k in range(6)])
    return mix((env(voice(0.9, [540, 420, 240, 150], [(1500, 3, 1), (2800, 4, 0.6)], i + 25, 0.5, 0.06, 0.6), [(0, 0), (0.03, 1), (0.9, 0)]), 0.8), (unit(snaps), 0.6), (grains(0.9, i, 160, 900, 6000, spread=0.5), 0.5, 0.2))


def whisper(length, seed, vowels):
    x = noise(length, seed, 0.3)
    out = sum(sweep_filter(x, list(track), 9) * g for track, g in vowels)
    syllables = 0.35 + 0.65 * np.clip(np.sin(2 * np.pi * 4.3 * np.arange(len(out)) / RATE + seed), 0, 1)
    return unit(out * syllables)


@sound("seer_call", 3, -18)
def seer_call(i):
    words = whisper(1.3, i, [((500, 900, 400, 700), 1), ((1500, 1100, 2200, 1300), 0.8), ((2800, 2600, 3200, 2700), 0.4)])
    drone = voice(1.3, [110, 116, 110], [(420, 5, 1), (850, 6, 0.6)], i, 0.15, 0.01)
    return reverb(env(mix((words, 0.9), (drone, 0.45)), [(0, 0), (0.2, 1), (1.0, 0.8), (1.3, 0)]), 1.6, 0.4)


@sound("seer_attack", 3, -16)
def seer_attack(i):
    word = env(voice(0.5, [150, 190 + 12 * i, 140], [(620, 5, 1), (1080, 6, 0.8), (2500, 6, 0.4)], i + 5, 0.3, 0.015), [(0, 0), (0.06, 1), (0.3, 0.8), (0.5, 0)])
    return reverb(mix((word, 0.7), (flames(0.8, i + 33, [250, 1100, 500], 0.5, 45), 0.8)), 1.2, 0.25)


@sound("seer_hurt", 3, -18)
def seer_hurt(i):
    return env(voice(0.35, [260 + 20 * i, 210, 160], [(750, 4, 1), (1300, 5, 0.8), (2700, 5, 0.4)], i + 15, 0.4, 0.03), [(0, 0), (0.02, 1), (0.35, 0)])


@sound("seer_death", 2, -16)
def seer_death(i):
    cry = env(voice(1.5, [300, 330, 240, 130], [(680, 4, 1), (1150, 5, 0.8), (2600, 5, 0.4)], i + 25, 0.35, 0.03), [(0, 0), (0.08, 1), (0.8, 0.6), (1.5, 0)])
    return reverb(mix((cry, 0.8), (flames(1.5, i + 44, [600, 1000, 180], 0.35, 60), 0.6)), 1.8, 0.35)


def grind(length, seed, centre):
    r = rng(seed)
    stick = np.abs(band(r.standard_normal(seconds(length)), 4, 24))
    return unit(band(noise(length, seed, 1.0), centre * 0.5, centre * 5) * (stick / np.max(stick)) ** 0.7)


@sound("crag_call", 2, -14)
def crag_call(i):
    x = voice(1.5, [42, 58, 50, 38], [(240, 3, 1), (560, 4, 0.8), (1300, 5, 0.3)], i, 0.4, 0.05, 0.6, 0.85)
    return mix((env(np.tanh(2 * x), [(0, 0), (0.2, 1), (1.0, 0.8), (1.5, 0)]), 1), (env(grind(1.4, i, 260), [(0, 0.2), (0.4, 1), (1.4, 0)]), 0.6))


@sound("crag_attack", 2, -15)
def crag_attack(i):
    x = voice(0.9, [46, 74, 60], [(300, 3, 1), (680, 4, 0.8), (1500, 5, 0.3)], i + 5, 0.4, 0.05, 0.5, 0.9)
    return mix((env(np.tanh(2 * x), [(0, 0), (0.15, 1), (0.6, 0.9), (0.9, 0)]), 1), (env(grind(0.9, i + 8, 380), [(0, 0.3), (0.6, 1), (0.9, 0)]), 0.7))


@sound("crag_hurt", 3, -16)
def crag_hurt(i):
    return mix((ring(ROCK, 190 + 25 * i, 0.3, i), 0.9), (grains(0.35, i, 70, 300, 4200, (0.004, 0.02)), 0.6), (thud(88, 0.2, 0.6, 0.05), 0.6))


@sound("crag_death", 2, -13)
def crag_death(i):
    r = rng(i)
    fall = mix(*[(mix((ring(ROCK, r.uniform(90, 260), 0.35, k), 0.8), (thud(r.uniform(55, 85), 0.35, 0.5, 0.09), 1)), r.uniform(0.4, 1), 0.35 + 0.13 * k + r.uniform(0, 0.08)) for k in range(10)])
    return mix((env(np.tanh(2 * voice(1.2, [62, 50, 32], [(260, 3, 1), (600, 4, 0.7)], i + 9, 0.45, 0.06, 0.6, 0.85)), [(0, 0), (0.1, 1), (1.2, 0)]), 0.8), (unit(fall), 1), (env(grind(2.0, i, 300), [(0, 0), (0.6, 1), (2.0, 0)]), 0.6))


@sound("warden_call", 2, -18)
def warden_call(i):
    return reverb(mix((voice(1.5, [66, 82 + 6 * i, 70], [(340, 5, 1), (700, 6, 0.7), (1600, 6, 0.3)], i, 0.35, 0.02), 0.6),
                      (whisper(1.4, i + 4, [((700, 500, 900), 1), ((1900, 2400, 1700), 0.7)]), 0.6), (grains(0.8, i, 90, 3500, 11000, (0.002, 0.008), 0.5), 0.2)), 1.4, 0.28)


@sound("warden_attack", 2, -17)
def warden_attack(i):
    word = env(voice(0.6, [90, 125 + 8 * i, 85], [(420, 5, 1), (900, 6, 0.8), (2100, 6, 0.4)], i + 5, 0.35, 0.02), [(0, 0), (0.08, 1), (0.35, 0.8), (0.6, 0)])
    return reverb(mix((word, 0.7), (swing_pole(i), 0.8, 0.1), (grains(0.5, i, 80, 3500, 11000, (0.002, 0.008)), 0.4)), 0.9, 0.18)


@sound("warden_hurt", 3, -18)
def warden_hurt(i):
    return mix((ring(ICE, 520 + 70 * i, 0.5, i), 0.6), (puff(0.12, i, 900, 4500, 0.03), 0.5), (thud(140, 0.12, 0.6, 0.03), 0.6))


@sound("warden_death", 1, -16)
def warden_death(i):
    cry = env(voice(1.7, [130, 145, 95, 55], [(400, 5, 1), (850, 6, 0.8), (1900, 6, 0.4)], 4, 0.45, 0.03), [(0, 0), (0.1, 1), (0.9, 0.6), (1.7, 0)])
    return reverb(mix((cry, 0.8), (frost_burst(1), 0.8, 0.55)), 1.6, 0.25)


@sound("boss_roar", 2, -11)
def boss_roar(i):
    x = voice(2.4, [48, 82, 95, 76, 40], [(330, 3, 1), (760, 4, 0.9), (1700, 5, 0.5), (3000, 6, 0.2)], i, 0.4, 0.06, 0.6, 0.8 + 0.1 * i)
    x = np.tanh(3 * env(x, [(0, 0), (0.25, 1), (1.6, 0.9), (2.4, 0)]))
    return reverb(mix((x, 1), (tone(2.2, [38, 52, 34], 0.9), 0.8), (flames(2.2, i, [200, 700, 200], 0.3, 60), 0.5)), 2.2, 0.3)


@sound("rime_roar", 1, -12)
def rime_roar(_):
    return reverb(mix((pitch(boss_roar(1), 0.9), 0.9), (unit(mix(*[(ring(ICE, 480 * 1.2 ** k, 0.3, k), 0.6, 0.13 * k) for k in range(7)])), 0.45)), 2.2, 0.25)


@sound("boss_shield_break", 1, -11)
def boss_shield_break(_):
    return reverb(mix((frost_burst(0), 1), (guard_break(0), 0.7), (unit(sfx("cinematic-slam-big")), 0.8)), 2.0, 0.3)


@sound("hart_call", 2, -17)
def hart_call(i):
    return env(voice(0.5, [420 + 30 * i, 300, 210], [(700, 3, 1), (1500, 4, 0.8)], i, 0.6, 0.03, 0.2), [(0, 0), (0.03, 1), (0.2, 0.7), (0.5, 0)])


@sound("hart_death", 1, -17)
def hart_death(i):
    x = voice(1.3, [240, 330, 290, 160], [(620, 3, 1), (1250, 4, 0.8), (2400, 5, 0.3)], 7, 0.35, 0.04, 0.3)
    return mix((env(x, [(0, 0), (0.1, 1), (0.7, 0.7), (1.3, 0)]), 1), (thud(80, 0.3, 0.5, 0.08), 0.8, 0.8))


@sound("dummy_hurt", 3, -17)
def dummy_hurt(i):
    return mix((ring(WOOD, 215 + 25 * i, 0.3, i), 1), (grains(0.2, i, 50, 900, 5000), 0.35), (thud(110, 0.12, 0.6, 0.03), 0.5))


# --- Gathering and the Forge ---

@sound("chop", 4, -16)
def chop(i):
    return mix((ring(WOOD, 175 + 14 * i, 0.35, i), 1), (unit(pitch(sfx("impact-medium-hard"), 0.8 + 0.06 * i)), 0.7), (thud(105, 0.15, 0.6, 0.04), 0.7), (grains(0.25, i, 30, 1200, 6500), 0.3, 0.03))


@sound("mine", 4, -16)
def mine(i):
    return mix((ring(BLADE, 1750 + 140 * i, 0.45, i), 0.22), (ring(ROCK, 330 + 30 * i, 0.2, i), 0.8), (unit(pitch(sfx("impact-light-hard"), 0.85 + 0.05 * i)), 0.7), (grains(0.35, i, 45, 900, 7000), 0.35, 0.04))


@sound("pick", 4, -20)
def pick(i):
    return mix((grains(0.35, i, 130, 1300, 8000, (0.005, 0.025), 0.7), 0.8), (unit(pitch(sfx("foley-paper-slide"), 0.8 + 0.08 * i)), 0.35), (ring(WOOD, 700 + 80 * i, 0.08, i), 0.35, 0.2))


@sound("node_wood", 1, -15)
def node_wood(_):
    creak = env(chitter(0.9, 4, 45, 300, 1300), [(0, 0.1), (0.9, 1)])
    return mix((creak, 0.6), (grains(1.2, 3, 260, 800, 7000, spread=0.5), 0.5, 0.6), (thud(62, 0.6, 0.5, 0.16), 1.2, 1.15), (ring(WOOD, 120, 0.4, 2), 0.9, 1.15))


@sound("node_ore", 1, -15)
def node_ore(_):
    return crag_death(1)[seconds(0.35):seconds(1.7)]


@sound("node_fiber", 1, -19)
def node_fiber(_):
    return mix((pick(1), 1), (pick(2), 0.8, 0.14))


@sound("skin", 3, -20)
def skin(i):
    return mix((unit(pitch(sfx("foley-fabric-slide"), 0.7 + 0.1 * i)), 0.8), (whoosh(0.2, i, [2500, 5000, 3000], 0.3, 2), 0.3))


@sound("anvil", 4, -15)
def anvil(i):
    return reverb(mix((ring(BLADE, 1080 + 45 * i, 1.0, i), 0.42), (ring(PLATE, 640 + 30 * i, 0.6, i), 0.3), (puff(0.02, i, 2500, 10000, 0.005), 0.7), (thud(150, 0.12, 0.6, 0.03), 0.7)), 0.6, 0.12, 7000)


@sound("craft_done", 1, -16)
def craft_done(_):
    quench = env(puff(1.1, 3, 2200, 9500, 0.35, 0.02), [(0, 1), (1.1, 0)])
    return reverb(mix((anvil(2), 0.8), (quench, 0.7, 0.18)), 0.6, 0.1)


@sound("salvage", 1, -18)
def salvage(_):
    return mix((ring(PLATE, 520, 0.4, 1), 0.4), (ring(PLATE, 760, 0.35, 2), 0.35, 0.09), (ring(PLATE, 430, 0.4, 3), 0.4, 0.2), (unit(sfx("mechanical-latch-heavy")), 0.6), (grains(0.4, 1, 50, 800, 6000), 0.3, 0.05))


# --- Menus ---

@sound("ui_hover", 1, -27)
def ui_hover(_):
    return mix((ring(WOOD, 900, 0.06, 1), 0.5), (unit(sfx("click-hover-soft")), 0.5))


@sound("ui_click", 2, -21)
def ui_click(i):
    return mix((ring(WOOD, 520 + 60 * i, 0.12, i), 0.8), (unit(sfx("click-tap-medium")), 0.6))


@sound("ui_open", 1, -21)
def ui_open(_):
    return mix((unit(sfx("foley-paper-slide")), 0.45), (whoosh(0.3, 2, [700, 2200, 1500], 0.4), 0.4))


@sound("ui_close", 1, -22)
def ui_close(_):
    return mix((unit(pitch(sfx("foley-paper-slide"), 0.85)), 0.45), (whoosh(0.25, 3, [1800, 900, 500], 0.25), 0.4))


@sound("ui_error", 1, -20)
def ui_error(_):
    return mix((ring(WOOD, 170, 0.18, 3), 1), (ring(WOOD, 150, 0.18, 4), 0.8, 0.09), (thud(95, 0.15, 0.7, 0.04), 0.6), (thud(85, 0.15, 0.7, 0.04), 0.5, 0.09))


@sound("ui_notice", 1, -22)
def ui_notice(_):
    return mix((unit(sfx("foley-paper-touch")), 0.7), (ring(WOOD, 480, 0.12, 5), 0.7), (ring(WOOD, 620, 0.12, 6), 0.6, 0.1))


@sound("pickup", 3, -20)
def pickup(i):
    return mix((unit(pitch(sfx("foley-fabric-touch"), 1.0 + 0.1 * i)), 0.6), (ring(WOOD, 420, 0.1, i), 0.4))


@sound("equip", 2, -18)
def equip(i):
    return mix((unit(sfx("foley-fabric-slide")), 0.6), (ring(PLATE, 640 + 60 * i, 0.4, i), 0.28, 0.14), (unit(sfx("mechanical-latch-light")), 0.6, 0.13))


@sound("loot_common", 1, -21)
def loot_common(_):
    return mix((unit(sfx("foley-fabric-touch")), 0.7), (ring(WOOD, 300, 0.15, 1), 0.5), (ring(PLATE, 900, 0.3, 1), 0.12, 0.05))


@sound("loot_rare", 1, -19)
def loot_rare(_):
    return mix((loot_common(0), 0.9), (flames(0.6, 21, [500, 1500, 700], 0.2, 45), 0.6, 0.04), (unit(sfx("money-coin-stack")), 0.35, 0.05))


@sound("loot_epic", 1, -17)
def loot_epic(_):
    return reverb(mix((loot_common(0), 0.8), (flames(1.0, 23, [400, 1700, 500], 0.2, 70), 0.9, 0.04), (thud(80, 0.4, 0.5, 0.12), 0.8, 0.04), (wing_flap(1), 0.4, 0.2)), 0.8, 0.15)


@sound("loot_legendary", 1, -14)
def loot_legendary(_):
    call = env(voice(1.0, [800, 1400, 1250, 950], [(1800, 3, 1), (3000, 5, 0.6)], 9, 0.2, 0.02), [(0, 0), (0.08, 1), (1.0, 0)])
    return reverb(mix((loot_epic(0), 0.7), (flames(1.6, 5, [400, 1600, 400], 0.15, 90), 1), (call, 0.25, 0.3), (thud(62, 0.8, 0.5, 0.22), 1), (wing_flap(2), 0.6, 0.35)), 1.6, 0.25)


# --- Dialogue, quests and levels ---

@sound("dialogue_line", 4, -24)
def dialogue_line(i):
    return unit(pitch(sfx("foley-paper-touch"), 0.9 + 0.07 * i))


@sound("quest_accept", 1, -18)
def quest_accept(_):
    return reverb(mix((unit(sfx("writing-pen-tick")), 0.6), (unit(harp([hz(50), hz(57)], 0.12, 1.0, 3, 0.25)), 0.8, 0.1)), 0.8, 0.15)


@sound("quest_step", 1, -20)
def quest_step(_):
    return mix((unit(sfx("writing-pen-tick")), 0.6), (unit(harp([hz(57)], 0, 0.8, 5, 0.25)), 0.7, 0.06))


@sound("level_up_skill", 1, -18)
def level_up_skill(_):
    return reverb(mix((unit(harp([hz(n) for n in (55, 62, 67)], 0.09, 1.0, 7, 0.25)), 0.9), (flames(0.7, 27, [400, 1200, 500], 0.25, 35), 0.4)), 0.7, 0.15)


@sound("trade_done", 1, -18)
def trade_done(_):
    return mix((unit(sfx("money-coin-stack")), 0.9), (unit(sfx("foley-fabric-touch")), 0.5, 0.12))


@sound("invite", 1, -19)
def invite(_):
    return reverb(unit(harp([hz(57), hz(62)], 0.16, 1.0, 8, 0.25)), 0.8, 0.18)


@sound("recall_loop", 1, -21)
def recall_loop(_):
    n = 6.0
    pad = sum(tone(n, hz(m) * d, phase=m) * g for m, g in [(50, 0.5), (57, 0.4), (62, 0.35), (69, 0.2)] for d in (0.998, 1.002))
    return loop(mix((pad, 0.4), (flames(n, 4, [260, 420, 300, 420], 0.5, 22), 0.5), (band(noise(n, 5), 2500, 7000), 0.05)), 1.0)


@sound("recall_arrive", 1, -16)
def recall_arrive(_):
    return reverb(mix((blink(1), 0.8), (wing_flap(0), 0.9, 0.2), (breath(1.0, 31, [900, 1500, 500], 0.2), 0.5, 0.1)), 1.2, 0.2)


# --- Ambience ---

def wind(length, seed, freqs, gust=0.12, depth=0.6, q=1.5):
    x = sweep_filter(noise(length, seed, 0.9), freqs, q)
    slow = band(rng(seed + 1).standard_normal(seconds(length)), high=gust)
    slow = slow / np.max(np.abs(slow))
    return unit(x * (1 + depth * slow))


def bird(seed):
    r = rng(seed)
    kind = r.integers(0, 4)
    parts, t = [], 0.0
    base = r.uniform(2300, 4300)
    for _ in range(r.integers(2, 7)):
        n = r.uniform(0.05, 0.16)
        glide = [[1, 1.35, 1.1], [1.3, 1, 0.92], [1, 1.02, 1], [1, 1.5, 0.9]][kind]
        note = tone(n, [base * g for g in glide])
        parts.append((note * np.hanning(len(note)), r.uniform(0.6, 1), t))
        t += n + r.uniform(0.03, 0.12)
    return mix(*parts)


def scatter(length, seed, count, make, gain):
    """count sounds at random times and places across a stereo bed."""
    r = rng(seed)
    out = np.zeros((seconds(length), 2))
    for k in range(count):
        x = make(seed * 100 + k)
        at = r.integers(0, max(1, len(out) - len(x)))
        pan, far = r.uniform(0, 1), r.uniform(0.25, 1)
        x = band(x, high=2500 + 9000 * far) * far * gain
        n = min(len(x), len(out) - at)
        out[at:at + n, 0] += x[:n] * np.cos(pan * np.pi / 2)
        out[at:at + n, 1] += x[:n] * np.sin(pan * np.pi / 2)
    return out


def wide(make, seed):
    return np.stack([make(seed), make(seed + 500)], axis=1)


@sound("amb_ashvale", 1, -24)
def amb_ashvale(_):
    n = 48
    bed = wide(lambda s: wind(n, s, [420, 520, 380, 600, 420], 0.1, 0.5), 1)
    leaves = wide(lambda s: wind(n, s + 9, [3200, 4200, 3000, 3600, 3200], 0.15, 0.8), 2)
    birds = reverb(scatter(n, 3, 26, bird, 0.16), 1.6, 0.5, 6000)[:seconds(n)]
    return loop(mix((bed, 0.6), (leaves, 0.13), (birds, 1)), 3)


@sound("amb_coldmarch", 1, -23)
def amb_coldmarch(_):
    n = 48
    low = wide(lambda s: wind(n, s, [260, 420, 300, 520, 260], 0.09, 0.8, 2.0), 11)
    howl = wide(lambda s: wind(n, s, [620, 900, 560, 1050, 620], 0.12, 0.95, 14), 21)
    return loop(mix((low, 0.8), (howl, 0.22)), 3)


def cricket(seed):
    r = rng(seed)
    f = r.uniform(3900, 5200)
    return mix(*[(tone(0.018, f) * np.hanning(seconds(0.018)), 1, 0.032 * k + 0.25 * g) for g in range(r.integers(2, 6)) for k in range(4)])


@sound("amb_sunfall", 1, -24)
def amb_sunfall(_):
    n = 48
    wheat = wide(lambda s: wind(n, s, [2400, 3600, 2200, 3100, 2400], 0.14, 0.9, 0.8), 31)
    bed = wide(lambda s: wind(n, s, [320, 430, 300, 480, 320], 0.08, 0.5), 41)
    return loop(mix((bed, 0.6), (wheat, 0.28), (scatter(n, 7, 34, cricket, 0.06), 1), (reverb(scatter(n, 8, 8, bird, 0.12), 1.6, 0.6)[:seconds(n)], 1)), 3)


@sound("fire_loop", 1, -21)
def fire_loop(_):
    n = 9
    roar = band(noise(n, 5, 1.2), 60, 500)
    flutter = band(rng(6).standard_normal(len(roar)), 2, 14)
    return loop(mix((unit(roar * (1 + 0.5 * flutter / np.std(flutter) * 0.5)), 0.5), (crackle(n, 14, 7, 700, 8000), 0.7), (band(noise(n, 8), 1500, 6000), 0.05)), 1.5)


@sound("forge_loop", 1, -21)
def forge_loop(_):
    n = 9
    breath = 0.5 + 0.5 * np.sin(2 * np.pi * np.arange(seconds(n)) / RATE / 3.0)
    roar = band(noise(n, 15, 1.2), 50, 700) * (0.5 + breath)
    return loop(mix((unit(roar), 0.8), (crackle(n, 9, 17, 700, 8000), 0.5)), 1.5)


@sound("stream_loop", 1, -22)
def stream_loop(_):
    """Running water: soft bands of noise, each swelling on its own. No single
    bubbles: with a pitch of their own they are heard as frogs."""
    n, parts = 14, []
    for k, (low, high, gain, rate) in enumerate([(180, 520, 0.5, 1.2), (420, 1100, 0.55, 2.5), (900, 2300, 0.4, 4.0), (2000, 5200, 0.16, 6.0)]):
        swell = band(rng(60 + k).standard_normal(seconds(n)), high=rate)
        parts.append((unit(band(noise(n, 50 + k, 0.8), low, high)) * (1 + 0.28 * swell / np.std(swell)).clip(0.2, 2), gain))
    return loop(mix(*parts), 2)


@sound("lake_loop", 1, -25)
def lake_loop(_):
    n, r = 16, rng(4)
    x = [(band(noise(n, 35, 1.0), 150, 1600), 0.12)]
    for k in range(9):
        lap = whoosh(1.6, k, [350, 900, 400], 0.4, 0.8)
        x.append((lap, r.uniform(0.2, 0.5), k * 1.6 + r.uniform(0, 0.6)))
    return loop(mix(*x), 1.5)


## Big throats lose their hiss: Hz above which these are dulled.
DULL = {"husk": 5200, "crag": 3800, "boss_roar": 4200, "rime_roar": 6000, "roar": 4200}


def make(job):
    name, i = job
    function, variants, loud = SOUNDS[name]
    looped = name.endswith("_loop") or name.startswith("amb_")
    x = function(i)
    for start, high in DULL.items():
        if name.startswith(start):
            x = band(x, high=high)
    x = x if looped else trim(x)
    file = ("ambience/" if looped else "sfx/") + (name if variants == 1 else "%s_%d" % (name, i + 1))
    x = level(x, loud)
    write(file, x, 3 if name.startswith("amb_") else 4)
    return file, len(x) / RATE


if __name__ == "__main__":
    wanted = tuple(sys.argv[1:]) or ("",)
    jobs = [(n, i) for n in SOUNDS if n.startswith(wanted) for i in range(SOUNDS[n][1])]
    with ProcessPoolExecutor() as pool:
        for file, length in pool.map(make, jobs):
            print("%-34s %6.2f s" % (file, length))
