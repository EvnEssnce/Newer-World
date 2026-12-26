"""Shared pieces of the sound generators: loading, filters, envelopes, synth
voices, reverb, levelling and writing Ogg Vorbis files. Mono sounds are 1-D
numpy arrays, stereo ones (n, 2), all at RATE."""
import os
import subprocess

import numpy as np
import soundfile as sf
from scipy import ndimage, signal

RATE = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "audio")
## Unpacked CC0 packs (fetch_packs.sh); override with NW_AUDIO_PACKS.
PACKS = os.environ.get("NW_AUDIO_PACKS", os.path.join(ROOT, "build", "audio_packs"))
_cache = {}


def rng(seed):
    return np.random.default_rng(seed)


def seconds(n):
    return int(round(n * RATE))


def load(path, stereo=False):
    """A pack file (path under PACKS) at RATE."""
    key = (path, stereo)
    if key not in _cache:
        x, rate = sf.read(os.path.join(PACKS, path), always_2d=True)
        if rate != RATE:
            x = signal.resample_poly(x, RATE // 300, rate // 300, axis=0)
        _cache[key] = (np.repeat(x, 2, axis=1) if x.shape[1] == 1 else x[:, :2]) if stereo else x.mean(axis=1)
    return _cache[key].copy()


def sfx(name):
    """A sound of the SFX Kit by its file name."""
    base = os.path.join(PACKS, "sfx-kit", "package", "sounds")
    for folder in sorted(os.listdir(base)):
        if os.path.exists(os.path.join(base, folder, name + ".flac")):
            return load(os.path.join("sfx-kit", "package", "sounds", folder, name + ".flac"))
    raise FileNotFoundError(name)


def pitch(x, factor):
    """Faster and higher (factor > 1) or slower and lower, like tape."""
    n = max(2, int(len(x) / factor))
    at = np.arange(n) * factor
    if x.ndim == 1:
        return ndimage.map_coordinates(x, [at], order=1, mode="constant")
    return np.stack([ndimage.map_coordinates(x[:, c], [at], order=1, mode="constant")
                     for c in range(x.shape[1])], axis=1)


def band(x, low=None, high=None, order=2):
    if low and high:
        sos = signal.butter(order, [low, high], "band", fs=RATE, output="sos")
    elif low:
        sos = signal.butter(order, low, "high", fs=RATE, output="sos")
    else:
        sos = signal.butter(order, high, "low", fs=RATE, output="sos")
    return signal.sosfilt(sos, x, axis=0)


def peak(x, freq, q):
    b, a = signal.iirpeak(freq, q, fs=RATE)
    return signal.lfilter(b, a, x, axis=0)


def sweep_filter(x, freqs, q=1.2):
    """A band pass whose centre follows `freqs` (Hz, spread over x). State variable filter."""
    f = np.interp(np.linspace(0, 1, len(x)), np.linspace(0, 1, len(freqs)), freqs)
    # Blocks of overlapping windows: near enough for whooshes, and quick.
    block, out = 1024, np.zeros(len(x) + 2048)
    window = np.hanning(block * 2)
    padded = np.concatenate([x, np.zeros(block * 2)])
    spectrum_f = np.fft.rfftfreq(block * 2, 1 / RATE)
    for start in range(0, len(x), block):
        centre = f[min(start + block // 2, len(x) - 1)]
        gain = 1 / np.sqrt(1 + (q * (spectrum_f / centre - centre / np.maximum(spectrum_f, 1))) ** 2)
        part = np.fft.irfft(np.fft.rfft(padded[start:start + block * 2] * window) * gain)
        out[start:start + block * 2] += part[:len(out) - start]
    return out[:len(x)]


def noise(length, seed, colour=0.0):
    """Noise of `length` s; colour 0 white, 1 pink, 2 brown."""
    n = seconds(length)
    spectrum = np.fft.rfft(rng(seed).standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / RATE)
    spectrum *= np.where(f > 20, np.maximum(f, 20) ** (-colour / 2), 0)
    x = np.fft.irfft(spectrum, n)
    return x / np.max(np.abs(x))


def env(x, points):
    """Multiplies by straight lines through [(seconds, gain), ...]."""
    t = np.arange(len(x)) / RATE
    g = np.interp(t, [p[0] for p in points], [p[1] for p in points])
    return x * (g if x.ndim == 1 else g[:, None])


def decay(length, tau, attack=0.002):
    t = np.arange(seconds(length)) / RATE
    return np.minimum(t / max(attack, 1e-5), 1) * np.exp(-t / tau)


def tone(length, freq, tau=None, phase=0.0):
    """A sine; freq may be a number or a list of Hz it glides through."""
    n = seconds(length)
    f = np.full(n, float(freq)) if np.isscalar(freq) else np.interp(
        np.linspace(0, 1, n), np.linspace(0, 1, len(freq)), freq)
    x = np.sin(2 * np.pi * np.cumsum(f) / RATE + phase)
    return x * decay(length, tau) if tau else x


def modal(length, base, ratios, taus, gains, seed=0, spread=0.004):
    """Struck metal, stone, wood or glass: a sum of decaying partials."""
    r = rng(seed)
    x = np.zeros(seconds(length))
    for ratio, tau, gain in zip(ratios, taus, gains):
        f = base * ratio * (1 + r.normal(0, spread))
        if f < RATE * 0.45:
            x += gain * tone(length, f, tau, r.uniform(0, 6.28))
    return x


def pluck(freq, length, seed=0, damp=0.5, bright=0.5):
    """A plucked string (Karplus-Strong), tuned with an all-pass."""
    n = seconds(length)
    period = RATE / freq
    whole = int(period - 0.5)
    burst = rng(seed).uniform(-1, 1, whole)
    burst = band(np.tile(burst, 3), high=min(400 + 9000 * bright, 18000))[whole:whole * 2]
    x = np.zeros(n)
    x[:whole] = burst
    frac = period - 0.5 - whole
    loss = 0.001 ** (1.0 / (freq * length * (1.5 - damp)))
    # y[n] = x[n] + loss * lowpass(y[n - whole - frac])
    a = np.zeros(whole + 3)
    a[0] = 1
    a[whole] -= loss * 0.5 * (1 - frac)
    a[whole + 1] -= loss * 0.5
    a[whole + 2] -= loss * 0.5 * frac
    return signal.lfilter([1], a, x)


def voice(length, pitches, formants, seed=0, breath=0.3, jitter=0.03, rough=0.0, tract=1.0):
    """A creature's throat: a buzzing source through vowel formants.
    formants: [(Hz, Q, gain), ...]; tract < 1 = a bigger body."""
    r = rng(seed)
    n = seconds(length)
    f = np.interp(np.linspace(0, 1, n), np.linspace(0, 1, len(pitches)), pitches)
    wobble = band(r.standard_normal(n), high=25)
    f *= 1 + jitter * wobble / max(1e-9, np.std(wobble))
    phase = np.cumsum(f) / RATE
    source = 2 * (phase % 1) - 1
    source = np.sign(source) * np.abs(source) ** 0.6
    if rough:
        growl = 0.5 + 0.5 * signal.square(2 * np.pi * np.cumsum(f * 0.27 + 18) / RATE)
        source *= 1 - rough * band(growl, high=300)
    source = source * (1 - breath) + breath * r.standard_normal(n) * 0.8
    x = np.zeros(n)
    for freq, q, gain in formants:
        x += gain * peak(source, freq * tract, q)
    return x / np.max(np.abs(x))


def crackle(length, per_second, seed, low=900, high=9000):
    """Fire's snaps: random short clicks."""
    r = rng(seed)
    x = np.zeros(seconds(length) + 2000)
    for _ in range(int(length * per_second)):
        at = r.integers(0, seconds(length))
        size = r.integers(40, 700)
        x[at:at + size] += (r.pareto(2.2) + 0.2) * r.standard_normal(size) * np.exp(
            -np.linspace(0, r.uniform(5, 9), size))
    x = band(x[:seconds(length)], low, high)
    return np.tanh(x / (np.std(x) * 12 + 1e-9))


def mix(*parts):
    """[(sound, gain, start seconds), ...] added together."""
    n = max(len(p[0]) + seconds(p[2] if len(p) > 2 else 0) for p in parts)
    stereo = any(p[0].ndim == 2 for p in parts)
    out = np.zeros((n, 2) if stereo else n)
    for p in parts:
        at = seconds(p[2]) if len(p) > 2 else 0
        x = p[0] if p[0].ndim == 2 or not stereo else np.repeat(p[0][:, None], 2, axis=1)
        out[at:at + len(x)] += x * p[1]
    return out


def unit(x):
    return x / max(1e-9, np.max(np.abs(x)))


_rooms = {}


def reverb(x, length=1.5, wet=0.2, high=5000, seed=1, pre=0.012):
    """A decaying-noise room. Keeps mono mono; the tail is added to the end."""
    key = (length, high, seed, x.ndim)
    if key not in _rooms:
        n = seconds(length)
        ir = rng(seed).standard_normal((n, 2) if x.ndim == 2 else n)
        t = np.arange(n) / n
        shape = 10 ** (-3 * t)
        ir = band(ir * (shape[:, None] if x.ndim == 2 else shape), 150, high)
        _rooms[key] = ir / np.sqrt(np.sum(ir ** 2, axis=0))
    tail = signal.fftconvolve(x, _rooms[key], axes=0)
    dry = np.zeros_like(tail)
    dry[:len(x)] = x
    late = seconds(pre)
    tail = np.concatenate([np.zeros_like(tail[:late]), tail])[:len(dry)]
    return dry + wet * tail


def trim(x, floor=0.0015, fade=0.02, lead=0.003):
    """Cuts silence off both ends, with a short fade out."""
    level = np.abs(x) if x.ndim == 1 else np.max(np.abs(x), axis=1)
    loud = np.nonzero(level > floor * np.max(level))[0]
    x = x[max(0, loud[0] - seconds(lead)):loud[-1] + 1].copy()
    n = min(len(x) // 3, seconds(fade))
    g = np.linspace(1, 0, n)
    x[-n:] *= g if x.ndim == 1 else g[:, None]
    n = min(len(x) // 8, 40)
    g = np.linspace(0, 1, n)
    x[:n] *= g if x.ndim == 1 else g[:, None]
    return x


def loop(x, cross=1.0):
    """Makes x repeat without a seam: its end crossfades into its start."""
    n = seconds(cross)
    fade = np.sqrt(np.linspace(0, 1, n))
    if x.ndim == 2:
        fade = fade[:, None]
    out = x[:-n].copy()
    out[:n] = x[:n] * fade + x[-n:] * fade[::-1]
    return out


def loudness(x):
    """The loudest 0.1 s, in dB (RMS, with the ear's dullness to bass)."""
    y = x if x.ndim == 1 else x.mean(axis=1)
    y = band(y, 120, 12000, 1)
    n = min(len(y), seconds(0.1))
    total = np.concatenate([[0], np.cumsum(y ** 2)])
    power = (total[n:] - total[:-n]) / n
    return 10 * np.log10(np.max(power) + 1e-12)


def level(x, target, ceiling=-1.5):
    """To `target` dB (loudness), soft-limited under `ceiling` dB."""
    x = x * 10 ** ((target - loudness(x)) / 20)
    top = 10 ** (ceiling / 20)
    knee = top * 0.6
    a = np.abs(x)
    over = a > knee
    x = x.copy()
    x[over] = np.sign(x[over]) * (knee + (top - knee) * np.tanh((a[over] - knee) / (top - knee)))
    return x


def write(name, x, quality=4):
    """assets/audio/<name>.ogg."""
    path = os.path.join(OUT, name + ".ogg")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    channels = 1 if x.ndim == 1 else 2
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(RATE), "-ac", str(channels),
                    "-i", "-", "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact",
                    "-c:a", "libvorbis", "-q:a", str(quality), path], input=data, check=True)
