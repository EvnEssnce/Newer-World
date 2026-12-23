"""Composes and renders the music: assets/audio/music (pieces for the menu, the
town, each region, fights and bosses), the short stings in assets/audio/stings
and the characters' motifs in assets/audio/npc. Played by recorded instruments
from VSCO-2-CE and VCSL (CC0, fetch_packs.sh) and a plucked string made here.

Everything grows from one tune, the ember call (EMBER): a rising fifth that
circles and comes home. Same output every run.

  python3 tools/audio/make_music.py [names starting with these]
"""
import glob
import os
import re
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

from dsp import PACKS, RATE, band, level, load, pluck, reverb, rng, seconds, trim, unit, write

NAMES = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}
DORIAN, AEOLIAN, PHRYGIAN, MIXOLYDIAN, MAJOR = (
    [0, 2, 3, 5, 7, 9, 10], [0, 2, 3, 5, 7, 8, 10], [0, 1, 3, 5, 7, 8, 10], [0, 2, 4, 5, 7, 9, 10], [0, 2, 4, 5, 7, 9, 11])

## The ember call: (scale step from the key note, beats) over eight bars of four.
EMBER = [(0, 1.5), (4, .5), (3, 1), (4, 1), (6, 1.5), (3, .5), (4, 2), (2, 1), (3, 1), (4, 1), (0, 1), (1, 4),
         (0, 1.5), (4, .5), (3, 1), (4, 1), (7, 1.5), (6, .5), (4, 2), (3, 1), (2, 1), (1, 1), (-1, 1), (0, 4)]
## Its answer: falls where the call rises.
ANSWER = [(7, 2), (6, 1), (4, 1), (5, 1.5), (4, .5), (3, 2), (4, 2), (2, 1), (3, 1), (1, 4),
          (7, 2), (8, 1), (6, 1), (4, 1.5), (5, .5), (4, 2), (3, 1), (1, 1), (2, 1), (-1, 1), (0, 4)]

## Instrument -> (files, attack s, release s, stereo place 0-1). Several velocities: the loudest wins.
SETS = {
    "horn": ("VSCO-2-CE/Brass/F Horn/sus/*_v[12]_1.wav", 0.05, 0.35, 0.36),
    "horn_loud": ("VSCO-2-CE/Brass/F Horn/sus/*_v[123]_1.wav", 0.02, 0.25, 0.36),
    "trombone": ("VSCO-2-CE/Brass/Tenor Trombone/sus/*_v2_1.wav", 0.02, 0.25, 0.66),
    "tuba": ("VSCO-2-CE/Brass/Tuba/sus/*_v2_*.wav", 0.02, 0.25, 0.58),
    "cello": ("VSCO-2-CE/Strings/Cello Section/susvib/*_v1_1.wav", 0.16, 0.55, 0.64),
    "cello_loud": ("VSCO-2-CE/Strings/Cello Section/susvib/*_v3_1.wav", 0.06, 0.4, 0.64),
    "violin": ("VSCO-2-CE/Strings/Violin Section/susVib/*_v1.wav", 0.2, 0.6, 0.3),
    "violin_loud": ("VSCO-2-CE/Strings/Violin Section/susVib/*_v2.wav", 0.08, 0.45, 0.3),
    "spic": ("VSCO-2-CE/Strings/Cello Section/spic/*_v2_RR1.wav", 0.0, 0.2, 0.62),
    "spic2": ("VSCO-2-CE/Strings/Cello Section/spic/*_v2_RR2.wav", 0.0, 0.2, 0.62),
    "piano": ("VSCO-2-CE/Keys/Upright Piano/*.wav", 0.0, 0.5, 0.45),
}
ONCE = ("spic", "spic2", "piano")
_sets, _notes = {}, {}


def samples(name):
    if name not in _sets:
        found = {}
        for path in sorted(glob.glob(os.path.join(PACKS, "strings-*", "package", SETS[name][0]))):
            base = os.path.basename(path)
            if name == "piano":
                midi = 21 + 2 * int(base[-7:-4])
            else:
                m = re.search(r"_([A-G]#?)(\d)_", base)
                midi = NAMES[m.group(1)] + 12 * (int(m.group(2)) + 2)
            found[midi] = os.path.relpath(path, PACKS)
        _sets[name] = found
    return _sets[name]


def played(name, midi, length):
    """One note of an instrument, `length` s held, at unit level."""
    key = (name, midi, round(length, 2))
    if key in _notes:
        return _notes[key]
    if name == "harp":
        x = pluck(440 * 2 ** ((midi - 69) / 12), 3.2, midi, 0.6, 0.42)
        x = np.repeat(unit(x)[:, None], 2, axis=1) * 0.8
        place, release = 0.56, 0.0
    else:
        _pattern, attack, release, place = SETS[name]
        notes = samples(name)
        nearest = min(notes, key=lambda m: (abs(m - midi), m))
        x = trim(load(notes[nearest], stereo=True), 0.01, 0.01)
        factor = 2 ** ((midi - nearest) / 12)
        at = np.arange(int(len(x) / factor)) * factor
        x = np.stack([np.interp(at, np.arange(len(x)), x[:, c]) for c in (0, 1)], axis=1)
        n = seconds(length + release)
        if name not in ONCE:
            # Held past the recording: its middle again, crossfaded.
            fade = seconds(0.35)
            body = x[int(len(x) * 0.25):int(len(x) * 0.8)]
            x = x[:int(len(x) * 0.8)]
            g = np.sqrt(np.linspace(0, 1, fade))[:, None]
            while len(x) < n and len(body) > 2 * fade:
                x = np.concatenate([x[:-fade], x[-fade:] * g[::-1] + body[:fade] * g, body[fade:]])
        x = x[:n].copy()
        x /= np.sqrt(np.mean(x[:seconds(1.0)] ** 2)) * 5 + 1e-9
        shape = np.ones(len(x))
        a = min(seconds(attack), len(x) // 2)
        if a:
            shape[:a] = np.sin(np.linspace(0, np.pi / 2, a)) ** 2
        r = min(seconds(release), len(x) // 2)
        shape[-r:] *= np.cos(np.linspace(0, np.pi / 2, r)) ** 2
        x *= shape[:, None]
    x = x * np.array([np.cos(place * np.pi / 2), np.sin(place * np.pi / 2)]) * 1.3
    _notes[key] = x
    return x


def drum(kind):
    base = "strings-2/package/VSCO-2-CE/"
    path = {"boom": "VSCO 1 Percussion/drums/bass/bdrum_fff_1.wav", "boom2": "VSCO 1 Percussion/drums/bass/bdrum_fff_2.wav",
            "soft": "VSCO 1 Percussion/drums/bass/bdrum_mp_1.wav", "hit": "VSCO 1 Percussion/drums/bass/bdrum_ff_1.wav",
            "timp_a": "Percussion/Timpani/Timpani1_Hit_v3_rr1_Sum.wav", "timp_b": "Percussion/Timpani/Timpani3_Hit_v3_rr1_Sum.wav",
            "timp_c": "Percussion/Timpani/Timpani5_Hit_v3_rr1_Sum.wav"}.get(kind)
    if path:
        return unit(trim(load(base + path, stereo=True), 0.004))[:seconds(2.5)]
    wood = "strings-1/package/VCSL/Idiophones/Struck Idiophones/"
    path = {"stick": "Claves/Claves1_Hit_v2_rr1_Mid.wav", "block": "Woodblock/wood_click_f_rr1.wav"}[kind]
    return unit(trim(load(wood + path, stereo=True), 0.01))


class Score:
    """Notes on a bar line. Starts and lengths in beats."""

    def __init__(self, bpm, key, scale, bars, seed=0):
        self.beat = 60.0 / bpm
        self.key, self.scale, self.bars = key, scale, bars
        self.r = rng(seed)
        self.out = np.zeros((seconds(bars * 4 * self.beat + 9), 2))

    def step(self, degree, octave=0):
        return self.key + 12 * (octave + degree // 7) + self.scale[degree % 7]

    def add(self, x, start, gain):
        at = max(0, seconds(start * self.beat))
        n = min(len(x), len(self.out) - at)
        self.out[at:at + n] += x[:n] * gain

    def note(self, name, midi, start, length, gain):
        start += self.r.normal(0, 0.008) / self.beat
        self.add(played(name, int(midi), length * self.beat), start, gain * self.r.uniform(0.9, 1.05))

    def hit(self, kind, start, gain):
        self.add(drum(kind), start + self.r.normal(0, 0.004) / self.beat, gain * self.r.uniform(0.88, 1.05))

    def tune(self, name, notes, bar, gain, octave=0, held=1.0):
        t = bar * 4
        for degree, beats in notes:
            if degree is not None:
                self.note(name, self.step(degree, octave), t, beats * held, gain)
            t += beats

    def chord(self, degree, centre, count=3):
        """The triad on a scale step, voiced as close as it gets to `centre`."""
        tones = [self.step(degree + k) % 12 for k in (0, 2, 4)]
        near = sorted((m for m in range(centre - 14, centre + 15) if m % 12 in tones), key=lambda m: abs(m - centre))
        return sorted(near[:count])

    def pad(self, name, chords, bar, gain, centre=60, count=3, bars_each=1):
        for i, degree in enumerate(chords):
            for m in self.chord(degree, centre, count):
                self.note(name, m, (bar + i * bars_each) * 4, bars_each * 4, gain)

    def bass(self, name, chords, bar, gain, octave=-1, bars_each=1, low=26):
        for i, degree in enumerate(chords):
            m = self.step(degree, octave)
            while m - 12 >= low and m > low + 14:
                m -= 12
            self.note(name, m, (bar + i * bars_each) * 4, bars_each * 4, gain)

    def arp(self, name, chords, bar, gain, pattern, centre=62, division=0.5):
        """pattern: which of the chord's five nearest notes, one per `division` beat; None rests."""
        for i, degree in enumerate(chords):
            notes = self.chord(degree, centre, 5)
            for k in range(int(4 / division)):
                p = pattern[k % len(pattern)]
                if p is not None:
                    accent = 1.0 if k % int(2 / division) == 0 else 0.75
                    self.note(name, notes[p], (bar + i) * 4 + k * division, division * 2, gain * accent)

    def render(self, looped, room=2.2, wet=0.3):
        x = reverb(self.out, room, wet, 5500, 3, 0.02)
        x = band(x, low=32)
        end = seconds(self.bars * 4 * self.beat)
        if looped:
            # What rings past the last bar rings into the first.
            out = x[:end].copy()
            tail = x[end:]
            out[:len(tail)] += tail[:len(out)]
            return out
        return trim(x, 0.002, 2.0)


CALL_CHORDS = [0, 2, 5, 6, 0, 2, 6, 0]
ANSWER_CHORDS = [0, 3, 5, 6, 2, 4, 3, 0]


def menu():
    s = Score(66, 62, AEOLIAN, 33, 1)
    s.arp("piano", [0, 5, 2, 6], 0, 0.32, [0, 2, 3, 4, 3, 2, 3, 2])
    s.pad("cello", [0, 5, 2, 6], 0, 0.16, 53)
    s.tune("horn", EMBER, 4, 0.5)
    s.arp("piano", CALL_CHORDS, 4, 0.24, [0, 2, 3, 4, 3, 2, 3, 2])
    s.pad("cello", CALL_CHORDS, 4, 0.2, 53)
    s.bass("cello", CALL_CHORDS, 4, 0.26)
    s.tune("violin_loud", ANSWER, 12, 0.42, 0)
    s.pad("violin", ANSWER_CHORDS, 12, 0.13, 66)
    s.pad("horn", ANSWER_CHORDS, 12, 0.13, 57)
    s.bass("cello_loud", ANSWER_CHORDS, 12, 0.3)
    s.arp("harp", ANSWER_CHORDS, 12, 0.2, [0, 1, 2, 3, 4, 3, 2, 1])
    for b in (11.5, 19.5):
        s.hit("soft", b * 4, 0.3)
    s.tune("horn_loud", EMBER, 20, 0.5)
    s.tune("violin_loud", EMBER, 20, 0.36, 1)
    s.pad("trombone", CALL_CHORDS, 20, 0.14, 55)
    s.pad("violin", CALL_CHORDS, 20, 0.14, 69)
    s.bass("cello_loud", CALL_CHORDS, 20, 0.34)
    s.bass("tuba", CALL_CHORDS, 20, 0.22)
    s.arp("harp", CALL_CHORDS, 20, 0.22, [0, 1, 2, 3, 4, 3, 2, 1])
    for b in range(20, 28):
        s.hit("timp_a" if b % 2 == 0 else "timp_b", b * 4, 0.22)
        s.hit("boom", b * 4, 0.24)
    s.arp("piano", [0, 5, 2, 6], 28, 0.26, [0, 2, 3, 4, 3, 2, 3, 2])
    s.pad("cello", [0, 5, 2, 6], 28, 0.18, 53)
    s.tune("horn", EMBER[:4], 28, 0.3)
    s.note("piano", 38, 128, 4, 0.5)
    s.note("piano", 62, 128, 4, 0.35)
    s.pad("cello", [0], 32, 0.16, 53)
    return s.render(False)


def town():
    s = Score(84, 62, MIXOLYDIAN, 37, 2)
    call, answer = [0, 4, 5, 6, 0, 4, 6, 0], [0, 3, 5, 6, 3, 4, 6, 0]
    strum = [0, 2, 3, 2, 4, 2, 3, 2]
    s.arp("harp", [0, 6, 3, 0], 0, 0.42, strum, 60)
    for bar, chords, tune, lead in ((4, call, EMBER, "piano"), (12, answer, ANSWER, "violin"), (20, call, EMBER, "horn")):
        s.arp("harp", chords, bar, 0.34, strum, 60)
        s.bass("cello", chords, bar, 0.26)
        if lead == "piano":
            s.tune("piano", tune, bar, 0.5, 1)
        elif lead == "violin":
            s.tune("violin", tune, bar, 0.36, 0)
            s.pad("cello", chords, bar, 0.12, 57)
        else:
            s.tune("horn", tune, bar, 0.4, 0)
            s.tune("piano", tune, bar, 0.26, 1)
            s.pad("violin", chords, bar, 0.12, 69)
        for b in range(8):
            s.hit("soft", (bar + b) * 4, 0.12)
            s.hit("block", (bar + b) * 4 + 2, 0.035)
            s.hit("block", (bar + b) * 4 + 3.5, 0.02)
    s.arp("harp", answer, 28, 0.36, strum, 60)
    s.tune("piano", ANSWER, 28, 0.32, 0)
    s.pad("cello", answer, 28, 0.14, 55)
    s.note("harp", 50, 144, 4, 0.5)
    s.note("harp", 62, 144.25, 4, 0.4)
    s.note("harp", 69, 144.5, 4, 0.36)
    return s.render(False, 1.8, 0.26)


def ashvale():
    s = Score(72, 62, DORIAN, 41, 3)
    s.pad("cello", [0, 0, 6, 0], 0, 0.18, 52)
    s.pad("violin", [0, 0, 6, 0], 0, 0.1, 69, 2)
    s.tune("horn", EMBER[:12], 2, 0.34)
    s.arp("harp", CALL_CHORDS[:4] + [0, 3, 6, 0], 6, 0.34, [0, 2, 4, 3, 1, 2, 3, None])
    s.pad("cello", CALL_CHORDS[:4] + [0, 3, 6, 0], 6, 0.18, 53)
    s.tune("violin", [(None, 8)] + ANSWER[:10], 6, 0.3)
    s.tune("piano", EMBER, 14, 0.42, 1)
    s.arp("harp", CALL_CHORDS, 14, 0.24, [0, None, 2, None, 3, None, 4, 2])
    s.pad("violin", CALL_CHORDS, 14, 0.13, 66)
    s.bass("cello", CALL_CHORDS, 14, 0.26)
    s.tune("horn", ANSWER, 22, 0.42)
    s.pad("cello", ANSWER_CHORDS, 22, 0.2, 55)
    s.pad("violin", ANSWER_CHORDS, 22, 0.13, 70)
    s.bass("cello", ANSWER_CHORDS, 22, 0.24)
    s.arp("harp", ANSWER_CHORDS, 22, 0.26, [0, 2, 4, 3, 1, 2, 3, 2])
    s.pad("cello", [5, 6, 3, 0], 30, 0.18, 53, 3, 2)
    s.arp("piano", [5, 5, 6, 6, 3, 3, 0, 0], 30, 0.26, [0, None, 2, None, 4, None, 3, None])
    s.tune("violin", EMBER[:4] + [(4, 12)], 34, 0.24, 1)
    s.pad("cello", [0], 38, 0.16, 50, 3, 2)
    s.note("harp", 50, 160, 4, 0.36)
    s.note("harp", 62, 160.5, 4, 0.3)
    return s.render(False, 2.6, 0.36)


def coldmarch():
    s = Score(56, 57, AEOLIAN, 31, 4)
    s.pad("violin", [0, 0], 0, 0.14, 76, 2, 2)
    s.bass("cello", [0, 5, 0], 0, 0.2, -1, 2)
    slow = [(4, 3), (None, 1), (7, 2), (6, 2), (3, 3), (None, 1), (4, 4), (2, 3), (None, 1), (5, 2), (4, 2), (1, 3), (None, 1), (0, 4)]
    s.tune("piano", slow, 4, 0.5, 1)
    s.pad("violin", [0, 5, 3, 4], 4, 0.12, 74, 2, 2)
    s.bass("cello", [0, 5, 3, 4], 4, 0.24, -1, 2)
    s.tune("cello_loud", EMBER, 12, 0.34, 0)
    s.pad("violin", [0, 2, 5, 6, 0, 2, 4, 0], 12, 0.13, 71)
    s.bass("cello", [0, 2, 5, 6, 0, 2, 4, 0], 12, 0.24)
    for k in range(16):
        s.note("piano", [88, 83, 81, 76, 84, 81][k % 6], 48.5 + k * 2, 2, 0.1)
    s.tune("horn", ANSWER[:10] + [(0, 6)], 20, 0.3)
    s.pad("cello", [0, 3, 5, 4, 0, 0], 20, 0.18, 52)
    s.pad("violin", [0, 3, 5, 4, 0, 0], 20, 0.1, 76, 2)
    s.tune("piano", slow[:7], 26, 0.36, 1)
    s.pad("violin", [5, 0], 26, 0.1, 76, 2, 2)
    s.note("piano", 45, 120, 4, 0.4)
    s.note("piano", 33, 120, 4, 0.4)
    for b in (4, 12, 20):
        s.hit("soft", b * 4, 0.3)
    return s.render(False, 3.4, 0.45)


def sunfall():
    s = Score(96, 67, MIXOLYDIAN, 45, 5)
    call, answer = [0, 4, 3, 6, 0, 4, 6, 0], [0, 3, 5, 6, 3, 4, 6, 0]
    roll = [0, 2, 3, 4, 3, 2, 1, 2]
    s.arp("harp", [0, 0, 6, 0], 0, 0.4, roll, 62)
    s.pad("cello", [0, 6], 0, 0.14, 55, 3, 2)
    s.arp("harp", call, 4, 0.32, roll, 62)
    s.bass("cello", call, 4, 0.26)
    s.tune("violin", EMBER, 4, 0.34)
    s.arp("harp", answer, 12, 0.3, roll, 62)
    s.pad("horn", answer, 12, 0.13, 59)
    s.bass("cello", answer, 12, 0.26)
    s.tune("piano", ANSWER, 12, 0.46, 0)
    s.pad("cello", [5, 3, 1, 4], 20, 0.2, 55, 3, 2)
    s.pad("violin", [5, 3, 1, 4], 20, 0.13, 71, 3, 2)
    s.arp("piano", [5, 5, 3, 3, 1, 1, 4, 4], 20, 0.24, [0, None, 2, 3, None, 4, 3, None], 64)
    s.tune("horn", [(4, 3), (2, 1), (5, 4), (3, 3), (1, 1), (4, 4), (2, 3), (1, 1), (3, 4), (1, 8)], 20, 0.32, -1)
    s.tune("violin_loud", EMBER, 28, 0.36)
    s.tune("horn", EMBER, 28, 0.3, -1)
    s.pad("cello", call, 28, 0.17, 57)
    s.bass("cello_loud", call, 28, 0.26)
    s.arp("harp", call, 28, 0.32, roll, 62)
    for b in range(28, 36):
        s.hit("soft", b * 4, 0.2)
        s.hit("soft", b * 4 + 2.5, 0.1)
    s.arp("harp", answer, 36, 0.32, roll, 62)
    s.pad("cello", answer, 36, 0.14, 55)
    s.note("harp", 55, 176, 4, 0.4)
    s.note("harp", 67, 176.25, 4, 0.36)
    s.note("harp", 71, 176.5, 4, 0.3)
    return s.render(False, 2.0, 0.3)


def ostinato(s, chords, bar, gain, pattern):
    """The spiccato cellos' drive: pattern of (root 0 / fifth 1 / octave 2 / above 3 / rest None) in eighths."""
    for i, degree in enumerate(chords):
        root = s.step(degree, -1)
        while root > 47:
            root -= 12
        while root < 36:
            root += 12
        notes = [root, root + 7, root + 12, s.step(degree + 1, 0) % 12 + 48]
        for k, p in enumerate(pattern):
            if p is not None:
                loud = 1.0 if k in (0, 3, 6) else 0.68
                s.note("spic" if k % 2 == 0 else "spic2", notes[p], (bar + i) * 4 + k * 0.5, 0.5, gain * loud)


def drums(s, first, bars, gain, busy=True):
    for b in range(first, first + bars):
        s.hit("boom", b * 4, gain)
        s.hit("boom2", b * 4 + 1.5, gain * 0.62)
        s.hit("hit", b * 4 + 3, gain * 0.7)
        if busy:
            for k in (0.5, 1, 2, 2.5, 3.5):
                s.hit("timp_c" if k in (1, 2.5) else "soft", b * 4 + k, gain * 0.34)
            s.hit("stick", b * 4 + 2, gain * 0.12)
        if b % 4 == 3:
            for k in range(4):
                s.hit("timp_a", b * 4 + 3 + k * 0.25, gain * (0.3 + 0.1 * k))


def battle():
    s = Score(126, 62, AEOLIAN, 32, 6)
    drive = [0, 0, 2, 0, 1, 0, 3, 1]
    a = [0, 0, 5, 6, 0, 0, 3, 4]
    ostinato(s, a, 0, 0.55, drive)
    drums(s, 0, 8, 0.4, False)
    s.pad("trombone", a, 0, 0.1, 50)
    ostinato(s, CALL_CHORDS, 8, 0.5, drive)
    drums(s, 8, 8, 0.42)
    s.tune("horn_loud", EMBER, 8, 0.5)
    s.pad("violin", CALL_CHORDS, 8, 0.12, 69)
    ostinato(s, ANSWER_CHORDS, 16, 0.5, drive)
    drums(s, 16, 8, 0.42)
    s.tune("violin_loud", ANSWER, 16, 0.44)
    s.pad("trombone", ANSWER_CHORDS, 16, 0.14, 53)
    s.bass("tuba", ANSWER_CHORDS, 16, 0.2)
    ostinato(s, [5, 5, 6, 6, 3, 3, 4, 4], 24, 0.52, [0, None, 0, 2, None, 0, 1, 0])
    drums(s, 24, 8, 0.38, False)
    s.pad("cello_loud", [5, 6, 3, 4], 24, 0.17, 57, 3, 2)
    s.tune("horn", [(4, 6), (5, 2), (6, 8), (3, 6), (5, 2), (4, 8)], 24, 0.36)
    return s.render(True, 1.6, 0.22)


def boss():
    s = Score(138, 60, PHRYGIAN, 40, 7)
    drive = [0, 0, 0, 3, 0, 0, 2, 1]
    a = [0, 0, 1, 0, 0, 0, 5, 1]
    ostinato(s, a, 0, 0.6, drive)
    drums(s, 0, 8, 0.46)
    s.bass("tuba", a, 0, 0.26)
    s.tune("trombone", [(0, 3), (1, 1), (0, 4), (3, 3), (1, 1), (0, 4), (0, 3), (1, 1), (4, 4), (5, 4), (1, 4)], 0, 0.36, -1)
    call = [0, 2, 5, 1, 0, 2, 1, 0]
    ostinato(s, call, 8, 0.52, drive)
    drums(s, 8, 8, 0.46)
    s.tune("horn_loud", EMBER, 8, 0.52)
    s.tune("trombone", EMBER, 8, 0.24, -1)
    s.pad("violin_loud", call, 8, 0.12, 72)
    s.bass("tuba", call, 8, 0.2)
    ostinato(s, [5, 5, 3, 3, 1, 1, 0, 0], 16, 0.44, [0, None, 0, 2, None, 0, 1, 0])
    drums(s, 16, 8, 0.36, False)
    s.pad("cello_loud", [5, 3, 1, 0], 16, 0.18, 55, 3, 2)
    s.tune("violin_loud", [(7, 6), (8, 2), (5, 8), (8, 4), (7, 4), (4, 8)], 16, 0.36)
    ostinato(s, ANSWER_CHORDS, 24, 0.52, drive)
    drums(s, 24, 8, 0.46)
    s.tune("violin_loud", ANSWER, 24, 0.42)
    s.tune("horn_loud", ANSWER, 24, 0.3)
    s.pad("trombone", ANSWER_CHORDS, 24, 0.17, 52)
    s.bass("tuba", ANSWER_CHORDS, 24, 0.24)
    ostinato(s, [0, 1, 0, 1, 5, 6, 1, 1], 32, 0.6, drive)
    drums(s, 32, 8, 0.48)
    s.pad("trombone", [0, 1, 0, 1, 5, 6, 1, 1], 32, 0.2, 50)
    s.pad("horn_loud", [0, 1, 0, 1, 5, 6, 1, 1], 32, 0.16, 60)
    s.bass("tuba", [0, 1, 0, 1, 5, 6, 1, 1], 32, 0.26)
    return s.render(True, 1.8, 0.24)


# --- Stings: over the music, a few seconds each ---

def sting(bpm, scale, seed, room=2.2, key=62):
    return Score(bpm, key, scale, 3, seed), room


def sting_level_up():
    s, room = sting(100, MAJOR, 11)
    for k, d in enumerate([0, 2, 4, 7, 9, 11]):
        s.note("harp", s.step(d), k * 0.25, 2, 0.42)
    s.tune("horn_loud", [(0, .75), (4, .75), (7, 3.5)], 0, 0.44)
    s.pad("trombone", [0], 0.375, 0.16, 57)
    s.pad("violin_loud", [0], 0.375, 0.2, 74)
    s.bass("cello_loud", [0], 0.375, 0.3)
    s.hit("boom", 1.5, 0.4)
    s.hit("timp_a", 1.5, 0.35)
    return s.render(False, room, 0.34)


def sting_quest_complete():
    s, room = sting(92, MAJOR, 12)
    s.tune("horn", [(0, .75), (4, .25), (3, .5), (4, .5), (7, 3)], 0, 0.44)
    s.arp("harp", [3], 0, 0.3, [0, 1, 2, 3], 64, 0.5)
    s.pad("violin", [0], 0.5, 0.2, 73)
    s.pad("cello", [0], 0.5, 0.24, 54)
    s.note("harp", 74, 2, 2, 0.4)
    s.note("harp", 81, 2.25, 2, 0.3)
    s.hit("soft", 2, 0.4)
    return s.render(False, room, 0.34)


def sting_mastery_up():
    s, room = sting(110, DORIAN, 13)
    s.tune("trombone", [(0, .5), (4, 2)], 0, 0.3)
    s.tune("horn", [(4, .5), (7, 2)], 0, 0.3)
    for k, d in enumerate([4, 7, 9, 11]):
        s.note("harp", s.step(d), 0.5 + k * 0.2, 2, 0.36)
    s.hit("hit", 0.5, 0.35)
    return s.render(False, room, 0.3)


def region(scale, key, seed, name):
    s, room = sting(72, scale, seed, 3.0, key)
    if name == "ashvale":
        s.tune("horn", EMBER[:4] + [(4, 2)], 0, 0.44)
        s.pad("cello", [0], 0, 0.2, 53, 3, 2)
        s.note("harp", 62, 4, 2, 0.3)
    elif name == "coldmarch":
        s.pad("violin", [0], 0, 0.18, 79, 3, 2)
        for k, m in enumerate([88, 83, 81, 76]):
            s.note("piano", m, 1 + k * 0.75, 2, 0.24)
        s.bass("cello", [0], 0, 0.28, -1, 2)
        s.hit("soft", 0, 0.4)
    else:
        for k, d in enumerate([0, 4, 7, 9, 11, 9]):
            s.note("harp", s.step(d, -1), k * 0.5, 2, 0.42)
        s.tune("violin", [(None, 1), (4, 1), (6, 1), (4, 4)], 0, 0.3)
        s.pad("cello", [0], 0, 0.2, 55, 3, 2)
    return s.render(False, room, 0.42)


def sting_region_ashvale():
    return region(DORIAN, 62, 14, "ashvale")


def sting_region_coldmarch():
    return region(AEOLIAN, 57, 15, "coldmarch")


def sting_region_sunfall_vale():
    return region(MIXOLYDIAN, 67, 16, "sunfall")


def sting_boss_down():
    s, room = sting(84, MAJOR, 17, 2.8)
    s.tune("horn_loud", [(0, .75), (4, .25), (3, .5), (4, .5), (6, .75), (3, .25), (4, 1), (7, 5)], 0, 0.46)
    s.tune("trombone", [(0, 2), (3, 2), (0, 5)], 0, 0.24, -1)
    s.pad("violin_loud", [0], 1, 0.22, 74, 3, 1)
    s.bass("tuba", [0], 1, 0.28)
    for b in (0, 2, 4):
        s.hit("boom", b, 0.45)
        s.hit("timp_a", b, 0.35)
    for k in range(8):
        s.hit("timp_b", 3 + k * 0.125, 0.1 + 0.03 * k)
    return s.render(False, room, 0.34)


def npc(instrument, notes, bpm=88, scale=DORIAN, key=62, octave=0, under=None, gain=0.5):
    """A character's few notes, heard as their conversation opens."""
    s = Score(bpm, key, scale, 2, len(notes))
    s.tune(instrument, notes, 0, gain, octave)
    if under:
        s.pad(under, [0], 0, 0.14, 53 if under != "violin" else 71)
    return s.render(False, 1.8, 0.3)


CAST = {
    # Maera Dawnplume, keeper of the plaza's brazier: the ember call itself, warm.
    "maera": lambda: npc("harp", EMBER[:4] + [(4, 1)], 92, MAJOR, 62, 0, "cello"),
    # Tovin Coalhand, smith: short, square, low.
    "tovin": lambda: npc("spic", [(0, .5), (0, .5), (4, 1), (3, .5), (0, 1)], 100, DORIAN, 50, 0, None, 0.75),
    # Sergeant Corra Flintwing: a watch horn.
    "corra": lambda: npc("horn", [(0, .75), (0, .25), (4, 2)], 96, MAJOR, 62),
    # Archivist Oren Quillsong: a wondering piano, left open.
    "oren": lambda: npc("piano", [(4, .5), (3, .5), (6, 1), (5, .5), (1, 1.5)], 84, DORIAN, 62, 1),
    # Hesta Furrowell: a gentle country tune.
    "hesta": lambda: npc("harp", [(4, .5), (2, .5), (1, .5), (2, .5), (0, 1.5)], 88, MAJOR, 67),
    # Captain Sela Rimebright: thin cold strings and one horn note.
    "sela": lambda: npc("horn", [(None, .5), (0, 1), (2, .5), (4, 1.5)], 76, AEOLIAN, 57, 0, "violin"),
    # Hollis Brightbrand, of the signal fire: rising, then spent.
    "hollis": lambda: npc("cello_loud", [(0, .5), (2, .5), (4, 1), (3, 1.5)], 84, AEOLIAN, 57),
    # Tamsin Fordwell: skips like stones on the ford.
    "tamsin": lambda: npc("harp", [(0, .5), (2, .25), (4, .75), (7, .5), (4, 1)], 112, MIXOLYDIAN, 67),
    # Elder Wyn Haybright: old, slow, kind.
    "wyn": lambda: npc("piano", [(2, 1), (1, .5), (0, .5), (-3, 2)], 72, MAJOR, 67, 0, "cello"),
    # Anyone without a motif of their own.
    "default": lambda: npc("harp", [(0, .5), (4, 1.5)], 88, DORIAN, 62),
}

PIECES = {"music/" + f.__name__: (f, -15.0, 5) for f in (menu, town, ashvale, coldmarch, sunfall, battle, boss)}
PIECES.update({"stings/" + f.__name__[6:]: (f, -14.0, 5) for f in (
    sting_level_up, sting_quest_complete, sting_mastery_up, sting_boss_down,
    sting_region_ashvale, sting_region_coldmarch, sting_region_sunfall_vale)})
PIECES.update({"npc/" + n: (f, -19.0, 4) for n, f in CAST.items()})


def make(name):
    function, loud, quality = PIECES[name]
    x = level(function(), loud)
    write(name, x, quality)
    return name, len(x) / RATE


if __name__ == "__main__":
    wanted = tuple(sys.argv[1:]) or ("",)
    with ProcessPoolExecutor() as pool:
        for name, length in pool.map(make, [n for n in PIECES if n.startswith(wanted)]):
            print("%-28s %6.2f s" % (name, length), flush=True)
