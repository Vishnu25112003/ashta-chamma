"""All sound of the game, made from maths (no samples, so no licences): plucked strings are
Karplus-Strong, drums, shells, wood and coins are sums of fading tones, the flute is a breathy sine.

Run:  blender --background --python art/source/build_audio.py -- <project>     (needs numpy and ffmpeg)
Writes audio/*.ogg.
"""
import os
import subprocess
import sys

import numpy as np

PROJECT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.getcwd()
OUT = os.path.join(PROJECT, "audio")
SR = 44100
rng = np.random.default_rng(8)
SA = 146.83                                                    # D3
SCALE = [1, 9 / 8, 5 / 4, 3 / 2, 15 / 8]                       # Hamsadhwani: Sa Re Ga Pa Ni


def note(n):
    """Scale step -> Hz; 0 = middle Sa, 5 = one octave up."""
    return SA * 2 * SCALE[n % 5] * 2.0 ** (n // 5)


def t_(sec):
    return np.arange(int(sec * SR)) / SR


def modes(sec, parts, attack=0.0005):
    """Struck object: parts = (Hz, decay seconds, level)."""
    t = t_(sec)
    s = sum(a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t / d) for f, d, a in parts)
    return s * np.minimum(1, t / attack)


def noise(sec, lo, hi, decay):
    n = int(sec * SR)
    f = np.fft.rfft(rng.normal(0, 1, n))
    hz = np.fft.rfftfreq(n, 1 / SR)
    f *= (hz > lo) & (hz < hi)
    s = np.fft.irfft(f, n)
    return s / (np.abs(s).max() + 1e-9) * np.exp(-t_(sec)[:n] / decay)


def pluck(freq, sec, bright=0.5, damp=0.996):
    """Karplus-Strong string, one period at a time."""
    p = SR / freq
    n = int(p)
    buf = rng.uniform(-1, 1, n)
    for _ in range(int((1 - bright) * 8)):
        buf = (buf + np.roll(buf, 1)) / 2
    buf -= buf.mean()
    out = []
    for _ in range(int(sec * freq) + 1):
        out.append(buf)
        buf = damp * (0.5 * buf + 0.5 * np.roll(buf, 1))
    s = np.concatenate(out)
    pos = np.arange(int(sec * SR)) * (n + 0.5) / p             # the filter adds half a sample: retune
    s = np.interp(pos, np.arange(len(s)), s, right=0.0)
    return s * np.minimum(1, (len(s) - np.arange(len(s))) / 2000)


def put(track, at, s, gain=1.0, pan=0.0):
    """Adds a mono sound at a time, wrapping round the end so that the loop has no seam."""
    i = (int(at * SR) + np.arange(len(s))) % track.shape[1]
    np.add.at(track[0], i, s * gain * np.sqrt((1 - pan) / 2) * 1.41)
    np.add.at(track[1], i, s * gain * np.sqrt((1 + pan) / 2) * 1.41)


def room(x, sec=1.6, wet=0.22, wrap=True):
    n = x.shape[-1]
    ir = np.zeros((2, max(n, int(sec * SR))))
    m = int(sec * SR)
    ir[:, :m] = rng.normal(0, 1, (2, m)) * np.exp(-np.arange(m) / SR / (sec / 5))
    ir = ir[:, :n] if wrap else ir
    ir /= np.sqrt((ir ** 2).sum(1, keepdims=True))
    size = n if wrap else n + ir.shape[1]
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[..., :n]
    hz_soft = np.fft.irfft(np.fft.rfft(y) / (1 + (np.fft.rfftfreq(n, 1 / SR) / 3500) ** 2), n)
    return x + wet * hz_soft


def save(x, name, peak, q=4):
    x = np.atleast_2d(x)
    x = np.tanh(x / np.abs(x).max() * 1.1) / np.tanh(1.1) * peak
    raw = (x.T * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", str(x.shape[0]), "-i", "-",
                    "-c:a", "libvorbis", "-q:a", str(q), os.path.join(OUT, name + ".ogg")], input=raw, check=True)
    print("AUDIO %s %.2fs rms %.3f" % (name, x.shape[1] / SR, np.sqrt((x ** 2).mean())))


# ---------------------------------------------------------------- instruments

def tanpura(freq, sec=5.0):
    s = pluck(freq, sec, 0.55, 0.9985) + 0.5 * pluck(freq * 1.002, sec, 0.8, 0.998)
    return s * np.minimum(1, t_(sec)[:len(s)] / 0.03)


def santoor(freq, sec=1.8):
    s = pluck(freq, sec, 0.9, 0.995) + 0.8 * pluck(freq * 1.0025, sec, 0.9, 0.995)
    s[:400] += noise(400 / SR, 2000, 9000, 0.002)[:400] * 0.4
    return s


def flute(freqs, sec):
    """One breath gliding through the notes."""
    t = t_(sec)
    k = np.linspace(0, len(freqs) - 1e-6, len(t))
    f = np.array(freqs)[k.astype(int)]
    w = int(0.05 * SR)
    f = np.convolve(np.pad(f, w, mode="edge"), np.ones(w) / w, "same")[w:-w]
    f *= 1 + 0.006 * np.sin(2 * np.pi * 5.2 * t) * np.clip(t * 2 - 0.4, 0, 1)
    ph = 2 * np.pi * np.cumsum(f) / SR
    env = np.minimum(1, t / 0.09) * np.minimum(1, (sec - t) / 0.18)
    breath = noise(sec, 900, 5000, 99) * 0.05
    return (np.sin(ph) + 0.28 * np.sin(2 * ph) + 0.1 * np.sin(3 * ph) + breath) * env


def dha_low(f=88, sec=0.5):
    t = t_(sec)
    ph = 2 * np.pi * np.cumsum(f * (1 + 0.45 * np.exp(-t / 0.05) + 0.12 * np.clip(t - 0.08, 0, 0.12) / 0.12)) / SR
    return np.sin(ph) * np.exp(-t / 0.16) * np.minimum(1, t / 0.002)


def na(f=SA * 2):
    return modes(0.4, [(f, 0.07, 0.7), (f * 2.0, 0.1, 0.8), (f * 3.01, 0.06, 0.5), (f * 4.03, 0.03, 0.25)]) + 0.0


def ke():
    return noise(0.08, 300, 3500, 0.012)


def shell(size=1.0):
    k = rng.uniform(0.9, 1.12) / size
    return modes(0.12, [(1850 * k, 0.012, 1), (3150 * k, 0.010, 0.8), (4700 * k, 0.007, 0.5), (6900 * k, 0.004, 0.3)]) \
        + 0.5 * noise(0.12, 1500, 9000, 0.004)


def wood(k=1.0):
    return modes(0.16, [(410 * k, 0.03, 1), (980 * k, 0.018, 0.6), (1730 * k, 0.01, 0.35)]) + 0.25 * noise(0.16, 500, 4000, 0.004)


def coin(k=1.0):
    return modes(0.7, [(3120 * k, 0.16, 1), (4870 * k, 0.13, 0.7), (7230 * k, 0.09, 0.5), (9400 * k, 0.05, 0.3)])


def bell(f, sec=1.8):
    return modes(sec, [(f, 0.6, 1), (f * 2.0, 0.45, 0.55), (f * 3.01, 0.3, 0.3), (f * 4.2, 0.18, 0.2), (f * 5.4, 0.1, 0.12)], 0.002)


# ---------------------------------------------------------------- music

TUNE_A = [0, 2, 3, 4, 3, 2, 1, None, 1, 2, 3, 5, 4, 3, 2, None]
TUNE_B = [5, 7, 6, 5, 4, 3, 4, 5, 3, 2, 1, 2, 0, None, 0, None]


def music(name, bpm, busy):
    beat = 60 / bpm
    beats = 64
    n = int(beats * beat * SR)
    strings, tune, drums = np.zeros((2, n)), np.zeros((2, n)), np.zeros((2, n))
    for k in range(beats // 2):                                 # tanpura: Pa, Sa, Sa, low Sa
        f = [SA * 0.75, SA, SA, SA / 2][k % 4]
        put(strings, k * 2 * beat, tanpura(f), 0.32, [-0.4, 0.2, 0.4, -0.1][k % 4])
    step = beat / 2 if busy else beat
    for bar in range(int(beats * beat / (16 * step))):
        line = TUNE_A if bar % 2 == 0 else TUNE_B
        for i, x in enumerate(line):
            if x is None or (not busy and (i % 4 == 3 or bar % 4 == 3)):
                continue
            at = (bar * 16 + i) * step + rng.uniform(0, 0.012)
            put(tune, at, santoor(note(x)), 0.34 * (1.0 if i % 4 == 0 else 0.72), rng.uniform(-0.3, 0.3))
            if busy and i % 8 == 6:                            # quick grace strokes
                for g in range(3):
                    put(tune, at + g * beat / 8, santoor(note(x), 0.8), 0.14, 0.2)
    phrases = [([3, 4, 5], 0), ([5, 4, 3, 2], 8), ([2, 3, 2, 1], 16), ([1, 0], 24)]
    for start in ([32] if busy else [16, 48]):                  # the flute answers later in the loop
        for ns, b in phrases:
            if start + b < beats:
                put(tune, (start + b) * beat, flute([note(x) for x in ns], (5 if busy else 6) * beat), 0.17 if busy else 0.08, 0.1)
    for b in range(beats):                                      # keherwa: dha ge na ti / na ke dhin na
        if busy:
            put(drums, b * beat, dha_low(), [0.75, 0.0, 0.5, 0.3][b % 4])
            put(drums, b * beat, na(), [0.30, 0.34, 0.14, 0.34][b % 4], 0.25)
            put(drums, (b + 0.5) * beat, [na(), ke(), na(), ke()][b % 4], 0.16, 0.25)
            if b % 8 == 7:
                for g in range(4):
                    put(drums, (b + 0.5 + g / 8) * beat, na(SA * 2), 0.1 + 0.05 * g, 0.25)
        elif b % 4 in (0, 2):
            put(drums, b * beat, dha_low(80), 0.36 if b % 4 == 0 else 0.2)
            put(drums, (b + 1) * beat, na(), 0.1, 0.25)
    save(room(strings + tune * 1.1, 2.4, 0.4) + room(drums, 0.9, 0.12), name, 0.8, 3)


# ---------------------------------------------------------------- effects

def line(sec, hits):
    x = np.zeros((2, int(sec * SR)))
    for at, s, g in hits:
        s = s[:x.shape[1] - int(at * SR)]
        put(x, at, s, g, rng.uniform(-0.25, 0.25))
    return x


def effects():
    save(line(0.12, [(0, wood(1.9), 1)]), "tap", 0.35)
    save(line(0.62, [(i * 0.052 + rng.uniform(0, 0.02), shell(rng.uniform(0.9, 1.2)), rng.uniform(0.4, 1)) for i in range(11)]), "shake", 0.5)
    save(line(0.5, [(0, dha_low(120, 0.2), 0.5), (0, shell(1.1), 1), (0.05, shell(), 0.8), (0.09, shell(0.95), 0.9), (0.16, shell(1.05), 0.6),
                    (0.22, shell(), 0.25), (0.27, shell(), 0.15)]), "land", 0.75)
    save(line(0.18, [(0, wood(), 1)]), "step", 0.6)
    save(room(line(1.0, [(0, wood(0.7), 1), (0, dha_low(100, 0.4), 1), (0.09, na(), 0.7), (0.18, na(), 0.8), (0.27, dha_low(75), 1), (0.27, na(), 0.6)]), 0.7, 0.2, False), "cut", 0.85)
    save(room(line(2.0, [(i * 0.09, bell(note(5 + x)), 0.7) for i, x in enumerate([0, 2, 3, 5])]), 1.5, 0.3, False), "home", 0.7)
    save(room(line(1.4, [(i * 0.055, santoor(note(x), 1.0), 0.6) for i, x in enumerate([0, 1, 2, 3, 4, 5, 7])]), 1.2, 0.3, False), "bonus", 0.6)
    save(room(line(1.0, [(0, bell(note(5), 0.9), 0.8), (0.12, bell(note(8), 0.85), 0.6)]), 0.9, 0.2, False), "turn", 0.45)
    save(line(0.1, [(0, wood(2.6), 1)]), "tick", 0.4)
    save(room(line(1.3, [(0, na(SA), 0.8), (0.18, na(SA * 0.94), 0.8), (0.4, dha_low(70, 0.8), 1.2), (0.4, pluck(SA * 0.75, 0.9, 0.4), 0.7)]), 1.0, 0.2, False), "bad", 0.65)
    save(line(0.95, [(i * 0.07 + rng.uniform(0, 0.02), coin(rng.uniform(0.92, 1.1)), rng.uniform(0.4, 0.8)) for i in range(6)]), "coin", 0.5)
    fan = [(i * 0.14, santoor(note(x), 1.4), 0.6) for i, x in enumerate([0, 2, 3, 5, 3, 5, 7])]
    fan += [(i * 0.14, na(), 0.5) for i in range(8)] + [(i * 0.28, dha_low(), 0.9) for i in range(5)]
    fan += [(1.12, bell(note(5 + x), 1.8), 0.6) for x in (0, 2, 3, 5)] + [(1.12, flute([note(5), note(7), note(5)], 1.6), 0.4)]
    save(room(line(3.2, fan), 1.8, 0.35, False), "win", 0.85)
    save(room(line(2.4, [(0, flute([note(3), note(2), note(1), note(0)], 2.0), 0.6), (0, tanpura(SA, 2.3), 0.5), (1.5, dha_low(70, 0.7), 0.7)]), 1.6, 0.35, False), "lose", 0.6)
    save(room(line(2.2, [(i * 0.08, bell(note(x), 1.2), 0.6) for i, x in enumerate([0, 2, 3, 5, 7, 8, 10])] + [(0.6, coin(), 0.4), (0.7, coin(1.08), 0.4)]), 1.6, 0.3, False), "levelup", 0.75)


os.makedirs(OUT, exist_ok=True)
effects()
music("music_menu", 96, True)
music("music_match", 72, False)
print("AUDIO DONE")
