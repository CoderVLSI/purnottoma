#!/usr/bin/env python3
"""Synthesise all music, effects and ambience of the game (original, offline, seeded).

    pip install numpy scipy
    python3 tools/make_audio.py              # everything
    python3 tools/make_audio.py title hit    # only these
    python3 tools/make_audio.py --list
    python3 tools/make_audio.py --stems DIR title   # also write lead/backing stems, for checking the mix

Music goes to assets/audio/music, effects and amb_* loops to assets/audio/sfx. Needs ffmpeg with libvorbis.
Loops are rendered into a circular buffer (notes, filters and reverb all wrap round), so the end runs into the start.
"""
import json, os, subprocess, sys, time, zlib
for _v in ("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS"):
    os.environ.setdefault(_v, "1")
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from scipy import fft as sf
from scipy.ndimage import maximum_filter1d, uniform_filter1d

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio")
TAU = 2 * np.pi
F = np.float32
STEMS = None

# ------------------------------------------------------------------ basics
def tt(dur):
    return np.arange(max(1, int(dur * SR)), dtype=np.float64) / SR

def seed_of(name):
    return zlib.crc32(name.encode())

def filt(x, curve):
    """Zero-phase (circular) filter; curve maps an array of Hz to gain."""
    n = x.shape[-1]
    return sf.irfft(sf.rfft(x) * curve(sf.rfftfreq(n, 1 / SR)).astype(F), n)

def lp(fc, order=2):
    return lambda f: 1 / np.sqrt(1 + (f / fc) ** (2 * order))

def hp(fc, order=2):
    return lambda f: 1 / np.sqrt(1 + (fc / np.maximum(f, 1e-3)) ** (2 * order))

def bp(lo, hi, order=2):
    return lambda f: hp(lo, order)(f) * lp(hi, order)(f)

def peaks(ps, floor=0.0):
    """Sum of resonances (centre Hz, bandwidth Hz, gain)."""
    return lambda f: floor + sum(g / np.sqrt(1 + ((f - c) / (b / 2)) ** 2) for c, b, g in ps)

def mul(*cs):
    def go(f):
        y = 1.0
        for c in cs:
            y = y * c(f)
        return y
    return go

def edges(x, a=0.002, r=0.01):
    """Click-free start and end."""
    x = np.array(x, dtype=np.float64)
    na, nr = max(1, int(a * SR)), max(1, int(r * SR))
    x[:na] *= np.linspace(0, 1, na)
    x[-nr:] *= np.linspace(1, 0, nr) ** 2
    return x

def smooth(u):
    u = np.clip(u, 0, 1)
    return u * u * (3 - 2 * u)

def env(t, pts):
    """Smooth breakpoint envelope [(time, value), ...]."""
    ts, vs = zip(*pts)
    i = np.clip(np.searchsorted(ts, t, side="right") - 1, 0, len(ts) - 2)
    ts, vs = np.array(ts, float), np.array(vs, float)
    return vs[i] + (vs[i + 1] - vs[i]) * smooth((t - ts[i]) / np.maximum(ts[i + 1] - ts[i], 1e-9))

def osc_saw(f, n, ph):
    """Band-limited (polyBLEP) saw, f is an array or a number."""
    dt = np.broadcast_to(np.asarray(f, np.float64) / SR, (n,))
    p = (ph + np.cumsum(dt)) % 1.0
    y = 2 * p - 1
    a = p < dt
    u = p[a] / dt[a]
    y[a] -= u + u - u * u - 1
    b = p > 1 - dt
    u = (p[b] - 1) / dt[b]
    y[b] -= u * u + u + u + 1
    return y

def noise_band(rng, n, fc, bw):
    """Noise in a band of width bw (Hz) whose centre fc (Hz, array or number) may move."""
    m = int(2 ** np.ceil(np.log2(n + 1)))
    a, b = (filt(rng.standard_normal(m).astype(F), lp(bw / 2, 2))[:n] for _ in range(2))
    k = np.sqrt(SR / bw) * 0.5
    ph = TAU * np.cumsum(np.broadcast_to(np.asarray(fc, np.float64), (n,))) / SR
    return k * (a * np.cos(ph) - b * np.sin(ph))

def white(rng, n, curve):
    m = int(2 ** np.ceil(np.log2(n + 1)))
    y = filt(rng.standard_normal(m).astype(F), curve)[:n]
    return y / (y.std() + 1e-9)

# ------------------------------------------------------------------ pitch (just intonation, Indian note names)
RATIO = {"S": 1, "r": 16/15, "R": 9/8, "g": 6/5, "G": 5/4, "m": 4/3, "M": 45/32, "P": 3/2,
         "d": 8/5, "D": 5/3, "n": 9/5, "N": 15/8}

def pitch(tok):
    """S R G ... with ' for the octave above and , for the octave below."""
    return RATIO[tok[0]] * 2.0 ** (tok.count("'") - tok.count(","))

def parse(s):
    """'^G:1.5 -:1' -> [(ratio or None, beats, grace)]; '|' is only for reading."""
    out = []
    for w in s.replace("|", " ").split():
        n, b = w.split(":")
        g = n.startswith("^")
        n = n.lstrip("^")
        out.append((None if n == "-" else pitch(n), float(b), g))
    return out

# ------------------------------------------------------------------ instruments (mono arrays)
class Voices:
    """Instrument library with its own random stream and a cache of struck notes."""
    def __init__(self, rng):
        self.rng, self.cache = rng, {}

    def _c(self, key, make):
        k = key + (int(self.rng.integers(3)),)          # three takes of each note, for life
        if k not in self.cache:
            self.cache[k] = np.asarray(make(), F)
        return self.cache[k]

    def partials(self, f, dur, amps, decays, ratios, bloom=None, attack=0.002):
        t = tt(dur)
        y = np.zeros(len(t))
        for k, (a, d, r) in enumerate(zip(amps, decays, ratios)):
            if f * r > 15000 or a < 1e-4:
                continue
            m = min(len(t), int(d * 7 * SR))
            e = np.exp(-t[:m] / d)
            if bloom is not None:
                e = e * (0.35 + 0.65 * smooth(t[:m] / max(bloom[k], 1e-3)))
            y[:m] += a * e * np.sin(TAU * f * r * t[:m] + self.rng.uniform(0, TAU))
        return edges(y, attack, min(0.3, dur / 3))

    def tanpura(self, f):
        """Long string whose upper harmonics bloom one after another (jawari buzz)."""
        def make():
            k = np.arange(1, 33)
            amp = k ** -0.75 * (0.55 + 0.45 * np.cos(k * 0.9)) ** 2 + 0.25 / k
            amp *= 1 / (1 + (k * f / 2600) ** 3)
            stiff = k * np.sqrt(1 + 2e-5 * k * k)
            return self.partials(f * 2 ** (self.rng.normal(0, 1.2) / 1200), 5.5, amp, 2.6 / (1 + 0.05 * k), stiff,
                                 bloom=0.05 + 0.045 * k, attack=0.012)
        return self._c(("tan", round(f, 2)), make)

    def santoor(self, f, dur=2.6):
        def make():
            y = 0
            for c in (-3, 2.5):
                k = np.arange(1, 13)
                amp = k ** -1.15 * np.abs(np.sin(k * np.pi * 0.13)) * 1.8 / (1 + (k * f / 5000) ** 2)
                y = y + self.partials(f * 2 ** (c / 1200), dur, amp, 1.1 / (1 + 0.35 * k), k * np.sqrt(1 + 1.2e-4 * k * k))
            n = int(0.012 * SR)
            y[:n] += 0.10 * white(self.rng, n, bp(900, 4500)) * np.linspace(1, 0, n) ** 2
            return y
        return self._c(("san", round(f, 2)), make)

    def sitar(self, f, dur=3.0):
        def make():
            k = np.arange(1, 25)
            amp = k ** -0.8 * np.abs(np.sin(k * np.pi * 0.09)) * 2 / (1 + (k * f / 3600) ** 2)
            return self.partials(f, dur, amp, 1.4 / (1 + 0.09 * k), k * np.sqrt(1 + 3e-5 * k * k), bloom=0.012 * k)
        return self._c(("sit", round(f, 2)), make)

    def harp(self, f, dur=2.8):
        def make():
            k = np.arange(1, 9)
            return self.partials(f, dur, k ** -1.9, 1.3 / (1 + 0.6 * k) * (300 / f) ** 0.25, k * 1.0, attack=0.004)
        return self._c(("harp", round(f, 2)), make)

    def bell(self, f, dur=6.0):
        def make():
            r = np.array([0.5, 1, 1.002, 1.5, 2, 2.004, 2.51, 3.01, 4.07, 5.33, 6.7])
            a = np.array([.35, .8, .5, .22, .55, .3, .22, .2, .12, .06, .03])
            d = np.array([3.2, 2.4, 2.4, 1.4, 1.5, 1.5, .9, .7, .4, .25, .15]) * dur / 6
            return self.partials(f, dur, a, d, r)
        return self._c(("bell", round(f, 2), dur), make)

    def manjira(self):
        def make():
            r = np.array([1, 1.013, 1.47, 2.09, 2.56])
            return self.partials(2350, 0.9, [.6, .5, .3, .2, .1], [.28, .3, .16, .1, .06], r)
        return self._c(("manj",), make)

    def shaker(self):
        def make():
            t = tt(0.09)
            return white(self.rng, len(t), bp(3500, 7500)) * np.exp(-t / 0.02) * smooth(t / 0.01) * 0.3
        return self._c(("shk",), make)

    # --- drums
    def tabla(self, stroke, f):
        """na/tin: ringing treble drum tuned to f; ge: bass drum with the pitch rise; ke: closed slap."""
        def make():
            if stroke == "ge":
                t = tt(0.75)
                fr = 78 + 34 * smooth(t / 0.22) * np.exp(-t / 0.6) + 60 * np.exp(-t / 0.012)
                y = np.sin(TAU * np.cumsum(fr) / SR) * np.exp(-t / 0.26)
                y += 0.25 * np.sin(2 * TAU * np.cumsum(fr) / SR) * np.exp(-t / 0.1)
                return edges(y * 1.1, 0.001, 0.1)
            if stroke == "ke":
                t = tt(0.12)
                return edges(0.7 * white(self.rng, len(t), bp(350, 2600)) * np.exp(-t / 0.018) * 0.6, 0.001, 0.03)
            d = np.array([.30, .24, .16, .10, .07]) * (1 if stroke == "tin" else 0.6)
            a = [.9, .45, .35, .16, .08] if stroke == "tin" else [.45, .7, .55, .25, .12]
            y = self.partials(f, 0.9, a, d, [1, 2.0, 3.01, 4.02, 5.03], attack=0.0008)
            n = int(0.01 * SR)
            y[:n] += 0.35 * white(self.rng, n, bp(800, 5000)) * np.linspace(1, 0, n) ** 2
            return y * 0.8
        return self._c(("tab", stroke, round(f, 1)), make)

    def dhol(self, f=62, dur=1.1, hard=1.0):
        """Big skin drum (dhol, taiko): falling fundamental, skin modes, stick slap."""
        def make():
            t = tt(dur)
            ph = TAU * np.cumsum(f * (1 + 0.9 * np.exp(-t / 0.03) + 0.12 * np.exp(-t / 0.2))) / SR
            y = np.sin(ph) * np.exp(-t / (dur * 0.26))
            for r, a, d in ((1.59, .4, .13), (2.14, .28, .09), (2.65, .18, .07), (3.5, .1, .05)):
                y += a * np.sin(ph * r + self.rng.uniform(0, 6)) * np.exp(-t / (d * dur))
            y += 0.55 * hard * white(self.rng, len(t), bp(180, 2200)) * np.exp(-t / 0.016)
            return edges(np.tanh(y * 1.3), 0.0008, 0.2)
        return self._c(("dhol", round(f, 1), dur, hard), make)

    def rim(self):
        def make():
            t = tt(0.16)
            y = 0.8 * white(self.rng, len(t), bp(700, 3800)) * np.exp(-t / 0.014) * 0.5
            return edges(y + 0.6 * np.sin(TAU * 410 * t) * np.exp(-t / 0.03), 0.0008, 0.05)
        return self._c(("rim",), make)

    def swell(self, dur, up=True):
        """Cymbal-like wash that grows (or fades)."""
        t = tt(dur)
        y = white(self.rng, len(t), bp(1800, 6000, 1)) * 0.25
        return edges(y * ((t / dur) ** 2.5 if up else np.exp(-4 * t / dur)), 0.004, 0.06 if up else 0.3)

    # --- sustained
    def ensemble(self, f, dur, att, rel, voices=5, det=9, vib=0.003):
        """List of (saw voice, pan), to be coloured by the bus filter (strings, choir)."""
        t = tt(dur + rel)
        e = smooth(t / att) * smooth((dur + rel - t) / rel)
        out = []
        for i in range(voices):
            c = (i / (voices - 1) - 0.5) * 2 * det + self.rng.normal(0, 1) if voices > 1 else 0
            v = 1 + vib * np.sin(TAU * self.rng.uniform(4.6, 5.8) * t + self.rng.uniform(0, 6)) * smooth(t / 0.8)
            am = 1 + 0.12 * np.sin(TAU * self.rng.uniform(.3, .9) * t + self.rng.uniform(0, 6))
            y = osc_saw(f * 2 ** (c / 1200) * v, len(t), self.rng.uniform())
            out.append(((y * e * am / voices ** 0.5).astype(F), (i % 2 * 2 - 1) * self.rng.uniform(.25, .9)))
        return out

    def line(self, notes, base, beat, scale, glide=0.075, vib=17, attack=0.07, dip=0.35, legato=0.0):
        """Pitch and loudness curves of a sung line -> list of (start s, f0[], amp[])."""
        phrases, cur, pos = [], [], 0.0
        for r, b, g in notes:
            if r is None:
                if cur: phrases.append(cur)
                cur = []
            else:
                cur.append((pos * beat, b * beat, r * base, g))
            pos += b
        if cur: phrases.append(cur)
        res = []
        for ph in phrases:
            t0 = ph[0][0]
            L = ph[-1][0] + ph[-1][1] - t0
            t = tt(L + 0.18)
            lf = np.full(len(t), np.log2(ph[0][2]))
            depth, amp = np.zeros(len(t)), np.ones(len(t))
            for i, (s, d, f, g) in enumerate(ph):
                s -= t0
                x = np.log2(f)
                if i:
                    w = min(glide * self.rng.uniform(.8, 1.3), d * 0.6)
                    lf += (x - np.log2(ph[i - 1][2])) * smooth((t - s + w * 0.6) / w)
                    amp *= 1 - dip * np.exp(-((t - s) / 0.022) ** 2)
                if g:                                   # kan: brief touch of the scale note above
                    up = min(v for v in scale if v > x + 0.01)
                    lf += (up - x) * smooth((t - s + 0.02) / 0.03) * (1 - smooth((t - s - 0.06) / 0.05))
                on = smooth((t - s - 0.22) / 0.35) * smooth((s + d - t) / 0.08)
                depth += on * vib * min(1, d / 1.2)
                amp *= 1 + 0.16 * np.sin(np.pi * np.clip((t - s) / d, 0, 1)) * min(1, d)
            rate = 5.1 + 0.25 * np.sin(TAU * 0.13 * t + self.rng.uniform(0, 6))
            lf += depth / 1200 * np.sin(TAU * np.cumsum(rate) / SR)
            amp *= smooth(t / attack) * smooth((L + 0.18 - t) / 0.24)
            res.append((t0, 2 ** lf, amp))
        return res

    def flute(self, f0, amp):
        n = len(f0)
        ph = TAU * np.cumsum(f0) / SR
        y = np.sin(ph) + .34 * amp * np.sin(2 * ph + .4) + .15 * amp ** 2 * np.sin(3 * ph + 1) + .05 * amp ** 2 * np.sin(4 * ph)
        br = white(self.rng, n, lp(260, 1))
        br2 = white(self.rng, n, lp(500, 1))
        air = white(self.rng, n, bp(1500, 5000, 1))
        t = np.arange(n) / SR
        chiff = 1 + 3 * np.exp(-t / 0.05)
        return ((y + (.055 * br * np.sin(ph) + .05 * br2 * np.sin(2 * ph) + .014 * air) * chiff) * amp).astype(F)

    def bowed(self, f0, amp, voices=4):
        y = 0
        for i in range(voices):
            c = 2 ** (((i - (voices - 1) / 2) * 5) / 1200)
            y = y + osc_saw(f0 * c, len(f0), self.rng.uniform())
        return (y * amp / voices ** 0.5).astype(F)

    # --- the instruments of the six shores
    def zither(self, f, dur=3.4, rise=0, vib=0):
        """Long silk string. rise: pressed up from so many cents below; vib: the left hand rocks it (cents)."""
        def make():
            t = tt(dur)
            c = -rise * (1 - smooth((t - .07) / .17)) + vib * np.sin(TAU * 4.9 * t) * smooth((t - .28) / .4) * np.exp(-t / 1.4)
            ph = TAU * np.cumsum(f * 2 ** (c / 1200)) / SR
            y = np.zeros(len(t))
            for k in range(1, 19):
                if k * f > 13000: break
                a = k ** -1.05 * abs(np.sin(k * np.pi * .115)) * 2.2 / (1 + (k * f / 3800) ** 2)
                y += a * np.exp(-t * (1 + .17 * k) / 1.5) * np.sin(k * np.sqrt(1 + 4e-5 * k * k) * ph + self.rng.uniform(0, TAU))
            n = int(.010 * SR)
            y[:n] += .07 * white(self.rng, n, bp(900, 4500)) * np.linspace(1, 0, n) ** 2
            return edges(y, .002, .4)
        return self._c(("zit", round(f, 2), dur, round(rise), vib), make)

    def lyre(self, f, dur=2.4):
        """Gut strings on a wooden bowl: round and rather short."""
        def make():
            k = np.arange(1, 13)
            amp = k ** -1.35 * np.abs(np.sin(k * np.pi * .21)) * 1.6 / (1 + (k * f / 4600) ** 2)
            return self.partials(f, dur, amp, 1.05 / (1 + .38 * k) * (300 / f) ** .3, k * np.sqrt(1 + 6e-5 * k * k), attack=.003)
        return self._c(("lyr", round(f, 2)), make)

    def kora(self, f, dur=2.2):
        """One string of the 21: thumb on nylon-like line, a calabash that answers at once."""
        def make():
            k = np.arange(1, 17)
            amp = k ** -1.05 * np.abs(np.sin(k * np.pi * .16)) * 1.9 / (1 + (k * f / 3600) ** 2)
            y = self.partials(f, dur, amp, 1.0 / (1 + .24 * k) * (300 / f) ** .35, k * 1.0, attack=.0015)
            n = int(.03 * SR)
            y[:n] += .16 * white(self.rng, n, bp(180, 900)) * np.exp(-np.arange(n) / SR / .008)
            return y
        return self._c(("kor", round(f, 2)), make)

    def balafon(self, f):
        """Wooden bar over a gourd whose thin skin buzzes for a moment."""
        def make():
            r = np.array([1, 1.004, 2.01, 2.98, 4.02, 5.4, 6.03])
            a = np.array([.85, .25, .26, .24, .13, .08, .06]) / (1 + (r * f / 4200) ** 2)
            d = np.array([.34, .30, .13, .09, .08, .04, .06]) * (300 / f) ** .4
            y = self.partials(f, 1.3, a, d, r, attack=.0012)
            n = int(.014 * SR)
            y[:n] += .16 * white(self.rng, n, bp(500, 2600)) * np.linspace(1, 0, n) ** 2
            return y
        return self._c(("bal", round(f, 2)), make)

    def wood(self, f):
        """Rosewood bar, soft stick."""
        def make():
            d = np.array([.55, .14, .05]) * (240 / f) ** .5
            return self.partials(f, 1.8, np.array([1, .34, .09]), d, np.array([1, 3.93, 9.2]), attack=.002)
        return self._c(("woo", round(f, 2)), make)

    def log(self, f):
        """Hollow log with two tongues."""
        def make():
            t = tt(.6)
            y = np.sin(TAU * f * t) * np.exp(-t / .13) + .30 * np.sin(TAU * 2.71 * f * t + 1) * np.exp(-t / .045)
            return edges(y + .30 * white(self.rng, len(t), bp(280, 1500)) * np.exp(-t / .010), .0012, .1)
        return self._c(("log", round(f, 2)), make)

    def frame(self, stroke):
        """Wide frame drum: dum in the middle of the skin, tek at the rim."""
        def make():
            if stroke == "dum":
                t = tt(1.2)
                ph = TAU * np.cumsum(70 * (1 + .22 * np.exp(-t / .05))) / SR
                y = np.sin(ph) * np.exp(-t / .30) + .32 * np.sin(1.59 * ph + 1) * np.exp(-t / .12) + .16 * np.sin(2.3 * ph) * np.exp(-t / .07)
                return edges(y + .16 * white(self.rng, len(t), bp(120, 900)) * np.exp(-t / .02), .003, .25)
            t = tt(.3)
            y = .5 * np.sin(TAU * 236 * t) * np.exp(-t / .06) + .3 * np.sin(TAU * 402 * t + 1) * np.exp(-t / .04)
            return edges(y + .22 * white(self.rng, len(t), bp(700, 3200)) * np.exp(-t / .016), .0012, .08)
        return self._c(("fra", stroke), make)

    def shells(self):
        """A string of dry shells, shaken once."""
        def make():
            y = np.zeros(int(.26 * SR))
            for _ in range(11):
                i = int(min(.17, abs(self.rng.normal(0, .055))) * SR)
                t = tt(.05)
                f = self.rng.uniform(1700, 4300)
                y[i:i + len(t)] += self.rng.uniform(.3, 1) * np.sin(TAU * f * t) * np.exp(-t / self.rng.uniform(.004, .011))
            return edges(y * .22, .001, .02)
        return self._c(("she",), make)

    def oar(self, dur=1.5):
        """The blade goes in and the water runs along it."""
        def make():
            t = tt(dur)
            e = smooth(t / .22) * np.exp(-np.maximum(t - .22, 0) / .38)
            return edges(noise_band(self.rng, len(t), 420 + 520 * smooth(t / .5), 520) * e * .5
                         + white(self.rng, len(t), bp(1300, 4200, 1)) * e ** 2 * .07, .02, .3)
        return self._c(("oar",), make)

    def reed(self, f0, amp):
        """Cane pipe with a single reed: hollow, odd harmonics first, a nose at 850 Hz."""
        ph = TAU * np.cumsum(f0) / SR + .02 * np.cumsum(white(self.rng, len(f0), lp(9, 1))) * TAU / SR * 30
        y = 0
        for k in range(1, 13):
            fk = f0 * k
            a = k ** -.8 * (1 if k % 2 else .42) * (.35 + 1 / (1 + ((fk - 850) / 420) ** 2)) / (1 + (fk / 3300) ** 4)
            y = y + a * amp ** (1 + .10 * k) * np.sin(k * ph + k * k * .7)
        air = white(self.rng, len(f0), bp(1200, 4200, 1))
        return ((.85 * y + .010 * air * amp)).astype(F)

    def clay(self, f0, amp):
        """Clay flute: almost a pure tone, and much breath round it."""
        ph = TAU * np.cumsum(f0) / SR
        t = np.arange(len(f0)) / SR
        w = white(self.rng, len(f0), lp(140, 1))
        y = np.sin(ph) + .20 * amp * np.sin(2 * ph + .5) + .11 * amp ** 2 * np.sin(3 * ph)
        br = .10 * w * np.cos(ph) + .016 * white(self.rng, len(f0), bp(700, 3600, 1))
        return ((y + br * (1 + 2.5 * np.exp(-t / .06))) * amp).astype(F)

    def hair(self, f0, amp):
        """Bowed lyre with horsehair strings: one voice, a grain of rosin."""
        g = 1 + .10 * white(self.rng, len(f0), lp(28, 1))
        return (self.bowed(f0, amp, 2) * g).astype(F)

    # --- the instruments of the mountain city
    def horn(self, f0, amp):
        """Long horn of wood and brass: dark when soft, brazen when loud; the lips find each note from a little below."""
        n = len(f0)
        t = np.arange(n) / SR
        f = f0 * 2 ** (-.07 * np.exp(-t / .055) + .0016 * white(self.rng, n, lp(7, 1)))
        ph = TAU * np.cumsum(f) / SR
        fc = 260 + 1250 * np.clip(amp, 0, 1.2) ** 2
        y = 0
        for k in range(1, 22):
            fk = f * k
            y = y + k ** -.35 / (1 + (fk / fc) ** 2.6) * (.6 + .9 / (1 + ((fk - 520) / 260) ** 2)) * np.sin(k * ph + .6 * k)
        air = white(self.rng, n, bp(300, 1500, 1))
        return ((y * (1 + .03 * white(self.rng, n, lp(18, 1))) + air * (.02 + .10 * np.exp(-t / .07))) * amp).astype(F)

    def lute(self, f, dur=2.0):
        """Long-necked lute: two gut strings to the note, a skin belly, a quick plectrum."""
        def make():
            y = 0
            for c, g in ((-4, 1), (4, .8)):
                k = np.arange(1, 20)
                amp = g * k ** -.95 * np.abs(np.sin(k * np.pi * .14)) * 1.5 / (1 + (k * f / 3100) ** 2)
                y = y + self.partials(f * 2 ** (c / 1200), dur, amp, .75 / (1 + .20 * k) * (300 / f) ** .3, k * np.sqrt(1 + 5e-5 * k * k), attack=.0015)
            n = int(.05 * SR)
            u = np.arange(n) / SR
            y[:n] += .22 * np.sin(TAU * 205 * u) * np.exp(-u / .014) + .13 * white(self.rng, n, bp(500, 3200)) * np.exp(-u / .005)
            return y
        return self._c(("lut", round(f, 2)), make)

    def jingle(self):
        """A strap of small round bells, shaken once."""
        def make():
            y = np.zeros(int(.42 * SR))
            for _ in range(9):
                i = int(min(.1, abs(self.rng.normal(0, .016))) * SR)
                t = tt(.3)
                f = self.rng.uniform(2300, 4700)
                y[i:i + len(t)] += self.rng.uniform(.3, 1) * (np.sin(TAU * f * t) + .4 * np.sin(TAU * f * 1.52 * t)) * np.exp(-t / self.rng.uniform(.03, .09))
            return edges(y * .2, .001, .05)
        return self._c(("jin",), make)

# ------------------------------------------------------------------ mixing
STRINGS = mul(lp(2300, 1), lp(5200, 2), hp(90, 1), peaks([(290, 160, .5), (520, 260, .4), (1150, 700, .45)], .75))
AAH = mul(peaks([(680, 170, 1), (1120, 220, .62), (2750, 420, .22), (3500, 600, .1)], .03), lp(4800, 2), hp(110, 1))
OOH = mul(peaks([(340, 140, 1), (820, 200, .4), (2500, 420, .06)], .02), lp(3800, 2), hp(90, 1))
LOW = mul(lp(700, 1), lp(2600, 2), peaks([(260, 200, .7), (560, 300, .5)], .5))
HAIR = mul(lp(2700, 1), lp(4800, 2), hp(90, 1), peaks([(400, 200, .7), (820, 300, .55), (1650, 500, .35)], .55))
FLAT = None

class Mix:
    """Buses in one buffer that is circular for loops. bus -> (filter, gain, reverb send, is lead)."""
    BUS = {"tan": (hp(110, 1), 1, .25), "flute": (FLAT, 1, .42), "lead": (STRINGS, 1, .35), "strings": (STRINGS, 1, .4),
           "aah": (AAH, 1, .6), "ooh": (OOH, 1, .6), "low": (LOW, 1, .35), "pluck": (FLAT, 1, .38),
           "bell": (FLAT, 1, .55), "hair": (HAIR, 1, .4), "drum": (FLAT, 1, .16), "tabla": (FLAT, 1, .2), "big": (FLAT, 1, .3),
           "horn": (FLAT, 1, .55), "far": (bp(170, 1500, 1), .16, 2.0)}     # far: the other side of the valley, 8 dB under the near one

    def __init__(self, dur, loop, rng, rt=3.0):
        self.N, self.loop, self.rng, self.rt = int(round(dur * SR)), loop, rng, rt
        self.b = {}

    def add(self, bus, y, t, gain=1.0, pan=0.0):
        b = self.b.setdefault(bus, np.zeros((2, self.N), F))
        i = int(round(t * SR))
        if self.loop:
            i %= self.N
        elif i < 0:
            y, i = y[-i:], 0
        th = (np.clip(pan, -1, 1) + 1) * np.pi / 4
        g = (gain * np.cos(th) * 1.414, gain * np.sin(th) * 1.414)
        while len(y):
            m = min(len(y), self.N - i)
            for c in (0, 1):
                b[c, i:i + m] += y[:m] * F(g[c])
            y, i = y[m:], 0
            if not self.loop:
                break

    def pads(self, bus, f, t, dur, gain, att=.3, rel=.6, **k):
        for y, p in V(self).ensemble(f, dur, att, rel, **k):
            self.add(bus, y, t, gain, p)

    def ir(self):
        n = int(self.rt * 1.2 * SR)
        t = np.arange(n) / SR
        out = []
        for c in (0, 1):
            w = self.rng.standard_normal(n).astype(F)
            y = 0
            for lo, hi, k in ((60, 350, 1.0), (350, 1800, .95), (1800, 5500, .5)):
                y = y + filt(w, bp(lo, hi)) * np.exp(-6.9 * t / (self.rt * k))
            y *= smooth(t / 0.03)
            y = np.concatenate([np.zeros(int(.018 * SR)), y])
            for _ in range(7):
                y[int(self.rng.uniform(.012, .08) * SR)] += self.rng.choice([-1, 1]) * 2.2
            out.append(y / np.sqrt((y ** 2).sum()))
        return np.array(out, F)

    def render(self, gains, name):
        n = self.N if self.loop else self.N + int(self.rt * 1.3 * SR)
        n = n if self.loop else sf.next_fast_len(n)
        fr = sf.rfftfreq(n, 1 / SR)
        H = sf.rfft(self.ir(), n)
        tot, lead = 0, 0
        for k, b in self.b.items():
            curve, g, send = self.BUS[k]
            X = sf.rfft(b, n) * F(g * gains.get(k, 1))
            if curve is not None:
                X *= curve(fr).astype(F)
            X = X * (1 + send * H)
            tot = tot + X
            if k in ("flute", "lead"):
                lead = lead + X
        master = (hp(32, 2)(fr) * (1 + .75 * fr ** 2 / (fr ** 2 + 2600 ** 2)) * lp(9500, 2)(fr)).astype(F)
        out = sf.irfft(tot * master, n)[:, :self.N]
        if STEMS and not np.isscalar(lead):
            l = sf.irfft(lead * master, n)[:, :self.N]
            np.savez(os.path.join(STEMS, name + ".npz"), lead=l, back=out - l)
        return out

def V(m):
    if not hasattr(m, "v"):
        m.v = Voices(m.rng)
    return m.v

def lufs(x):
    """Integrated loudness (BS.1770) of (channels, n)."""
    x = np.atleast_2d(x)
    n = x.shape[1]
    z = np.exp(-1j * TAU * sf.rfftfreq(n, 1 / SR) / 48000)
    H = (1.53512485958697 - 2.69169618940638 * z + 1.19839281085285 * z * z) / (1 - 1.69065929318241 * z + .73248077421585 * z * z)
    H = H * (1 - 2 * z + z * z) / (1 - 1.99004745483398 * z + .99007225036621 * z * z)
    p = (sf.irfft(sf.rfft(x) * H, n) ** 2).sum(0)
    w, h = int(.4 * SR), int(.1 * SR)
    c = np.concatenate([[0], np.cumsum(p, dtype=np.float64)])
    s = np.arange(0, max(1, n - w), h)
    b = (c[np.minimum(s + w, n)] - c[s]) / w + 1e-12
    L = lambda v: -0.691 + 10 * np.log10(v)
    b = b[L(b) > -70]
    if not len(b): return -99
    return float(L(b[L(b) > L(b.mean()) - 10].mean()))

def limit(x, ceil, loop):
    """Look-ahead limiter shared by both channels."""
    mode = "wrap" if loop else "nearest"
    w = int(.006 * SR) | 1
    pk = maximum_filter1d(np.abs(x).max(0), w * 2 + 1, mode=mode)
    g = np.minimum(1, ceil / np.maximum(pk, 1e-9))
    return x * uniform_filter1d(uniform_filter1d(g, w, mode=mode), w, mode=mode)

def master(x, target, loop, ceil=0.72):
    for _ in range(2):
        x = limit(x * 10 ** ((target - lufs(x)) / 20), ceil, loop)
    return x

# ------------------------------------------------------------------ arranging helpers
CH = {"I": "S G P", "II": "R M D", "iii": "G P N", "IV": "m D S'", "V": "P N R'", "vi": "D, S G",
      "i": "S g P", "iv": "m d S'", "bIII": "g P n", "v": "P n R'", "bVI": "d, S g", "bVII": "n, R m",
      "S5": "S P S'", "bII": "r m d", "IVm": "m d S'", "Vs": "P S' R'",
      "V5": "P, R P", "II4": "R P D"}

class Song:
    def __init__(self, name, sa, bpm, bars, per, loop=True, scale="SRGMPDN", tail=0, rt=3.0):
        self.rng = np.random.default_rng(seed_of(name))
        self.name, self.sa, self.beat, self.per = name, sa, 60 / bpm, per
        if loop:                                       # bend the tempo by a hair so that the length suits the FFT
            self.beat = sf.next_fast_len(int(bars * per * self.beat * SR)) / SR / (bars * per)
        self.m = Mix(bars * per * self.beat + tail, loop, self.rng, rt)
        self.v = V(self.m)
        self.scale = sorted(np.log2(RATIO[c]) + o for c in scale for o in range(-3, 4))
        self.bars = bars

    def at(self, bar, beat=0.0):
        return (bar * self.per + beat) * self.beat

    def hum(self, s=.006):
        return self.rng.normal(0, s)

    def drone(self, strings="P, S S S,", step=1.0, gain=.16, bars=None):
        """Tanpura cycle: one string every `step` beats."""
        st = [pitch(s) * self.sa for s in strings.split()]
        for i in range(int((bars or self.bars) * self.per / step)):
            self.m.add("tan", self.v.tanpura(st[i % len(st)]), i * step * self.beat + self.hum(), gain, (-.35, .3, -.1, .1)[i % 4])

    def melody(self, bar, notes, kind="flute", oct=1, gain=.3, pan=0.0, **k):
        base = np.log2(self.sa * 2.0 ** oct)
        sc = [s + base for s in self.scale]
        if kind != "flute":
            k = {"glide": .06, "vib": 13, "attack": .09, "dip": .2, **k}
        for t0, f0, a in self.v.line(parse(notes), self.sa * 2.0 ** oct, self.beat, sc, **k):
            y = self.v.flute(f0, a) if kind == "flute" else self.v.bowed(f0, a)
            self.m.add("flute" if kind == "flute" else ("low" if kind == "low" else "lead"), y, self.at(bar) + t0, gain, pan)

    def chords(self, bar, names, bus="strings", gain=.05, oct=0, span=1, bass=None, **k):
        for i, c in enumerate(names.split()):
            if c == "-":
                continue
            t, d = self.at(bar + i * span), self.per * self.beat * span
            for s in CH[c].split():
                self.m.pads(bus, pitch(s) * self.sa * 2.0 ** oct, t - .06, d, gain, **k)
            if bass:
                r = pitch(CH[c].split()[0]) * self.sa
                while r > self.sa * .75: r /= 2
                self.m.pads("low", r, t - .03, d, bass, att=.12, rel=.35, voices=3, det=5)

    def sing(self, bar, notes, bus="aah", n=4, oct=1, gain=.1, late=.02, **k):
        """A few people singing one tune together: each a little late, a little off, in his own place."""
        k = {"glide": .10, "vib": 16, "attack": .10, "dip": .3, **k}
        for i in range(n):
            f = self.sa * 2.0 ** (oct + self.rng.normal(0, 5) / 1200)
            d, pan = abs(self.rng.normal(0, late)), (2 * i / (n - 1) - 1) * .75 if n > 1 else 0
            for t0, f0, a in self.v.line(parse(notes), f, self.beat, [s + np.log2(f) for s in self.scale], **k):
                self.m.add(bus, self.v.bowed(f0, a, 2), self.at(bar) + t0 + d, gain / n ** .5, pan)

    def arp(self, bar, names, pat, step=.5, inst="santoor", gain=.12, oct=1, swing=0.0):
        """Broken chords; pat indexes chord tones, going up an octave every three."""
        for i, c in enumerate(names.split()):
            tones = [pitch(s) for s in CH[c].split()]
            for j in range(int(round(self.per / step))):
                p = pat[j % len(pat)]
                if p is None: continue
                f = tones[p % 3] * 2.0 ** (p // 3) * self.sa * 2.0 ** oct
                g = gain * (1.15 if j % 2 == 0 else .8) * self.rng.uniform(.8, 1.1)
                t = self.at(bar + i, j * step + (swing * step if j % 2 else 0)) + self.hum()
                self.m.add("pluck", getattr(self.v, inst)(f), t, g, .55 * np.sin(j * 1.7 + i))

    def beats(self, bar, n, pat, step=.5, gain=.3, bus="tabla", skip=()):
        """Drum pattern; one word per step: dha dhin na tin ge ke . D(big) d(mid) r(rim) c(cymbal bells) s(shaker), + joins."""
        w = pat.replace("|", " ").split()
        hi = self.sa * (2 if self.sa < 180 else 1)
        lib = {"na": [("na", 1)], "tin": [("tin", 1)], "ge": [("ge", 1)], "ke": [("ke", .7)],
               "dha": [("na", 1), ("ge", 1)], "dhin": [("tin", 1), ("ge", .9)]}
        for b in range(n):
            if b in skip: continue
            for j in range(int(round(self.per / step))):
                for q in w[(b * int(round(self.per / step)) + j) % len(w)].split("+"):
                    if q == ".": continue
                    acc = q.endswith("!")
                    q = q.rstrip("!")
                    t = self.at(bar + b, j * step) + self.hum(.004)
                    g = gain * self.rng.uniform(.82, 1.05) * (1.3 if acc else 1)
                    if q in lib:
                        for st, a in lib[q]:
                            self.m.add(bus, self.v.tabla(st, hi), t, g * a, -.25 if st == "ge" else .22)
                    elif q == "D": self.m.add("big", self.v.dhol(56, 1.5), t, g * 1.5, 0)
                    elif q == "d": self.m.add("drum", self.v.dhol(88, .8), t, g, -.35)
                    elif q == "t": self.m.add("drum", self.v.dhol(132, .5), t, g * .8, .4)
                    elif q == "r": self.m.add("drum", self.v.rim(), t, g * .7, .45)
                    elif q == "c": self.m.add("tabla", self.v.manjira(), t, g * .35, .5)
                    elif q == "s": self.m.add("tabla", self.v.shaker(), t, g * .8, -.5)

    def bell(self, bar, beat, note, gain=.1, oct=1, pan=0.0, dur=6.0):
        self.m.add("bell", self.v.bell(pitch(note) * self.sa * 2.0 ** oct, dur), self.at(bar, beat), gain, pan)

    def play(self, bar, notes, inst, bus="flute", oct=1, gain=.25, pan=0.0, **k):
        """A tune on any blown or bowed voice of the library."""
        f = self.sa * 2.0 ** oct
        for t0, f0, a in self.v.line(parse(notes), f, self.beat, [x + np.log2(f) for x in self.scale], **k):
            self.m.add(bus, getattr(self.v, inst)(f0, a), self.at(bar) + t0, gain, pan)

    def pick(self, bar, notes, inst, oct=1, gain=.15, pan=0.0, bend=False):
        """A tune on struck or plucked strings or bars. ^ is a touch of the note above, or a bend from the note below."""
        p = 0.0
        for r, b, g in parse(notes):
            if r is not None:
                f, t, x = r * self.sa * 2.0 ** oct, self.at(bar, p) + self.hum(), np.log2(r)
                a = gain * self.rng.uniform(.88, 1.08)
                if bend:
                    rise = 1200 * (x - max(v for v in self.scale if v < x - .01)) if g else 0
                    y = self.v.zither(f, 3.4, rise, 13 if b >= 1.5 else 0)
                else:
                    y = getattr(self.v, inst)(f)
                    if g:
                        up = 2.0 ** min(v for v in self.scale if v > x + .01) * self.sa * 2.0 ** oct
                        self.m.add("pluck", getattr(self.v, inst)(up), t - .07, a * .45, pan)
                self.m.add("pluck", y, t, a, pan)
            p += b

    def knock(self, bar, n, pat, lib, step=.5, gain=.2, bus="drum"):
        """Pattern of named sounds: lib maps a word to (array maker, gain, pan). The pattern runs on over the bars."""
        w, k = pat.replace("|", " ").split(), int(round(self.per / step))
        for j in range(n * k):
            for q in w[j % len(w)].split("+"):
                if q != ".":
                    make, g, pan = lib[q.rstrip("!")]
                    self.m.add(bus, np.asarray(make(), F), self.at(bar, j * step) + self.hum(.005),
                               gain * g * self.rng.uniform(.8, 1.06) * (1.35 if q[-1] == "!" else 1), pan)

    def bass(self, bar, names, inst="harp", beats=(0,), gain=.12, top=.8):
        """Roots on a low string."""
        for i, c in enumerate(names.split()):
            r = pitch(CH[c].split()[0]) * self.sa
            while r > self.sa * top: r /= 2
            for j, q in enumerate(beats):
                self.m.add("pluck", getattr(self.v, inst)(r * (1.5 if j % 2 else 1)), self.at(bar + i, q) + self.hum(), gain * (.7 if j % 2 else 1), -.1)

    def gliss(self, bar, beat, notes, dur, inst="santoor", gain=.1, oct=1):
        ns = notes.split()
        for i, n in enumerate(ns):
            self.m.add("pluck", getattr(self.v, inst)(pitch(n) * self.sa * 2.0 ** oct), self.at(bar, beat) + dur * i / len(ns),
                       gain * (.5 + .5 * i / len(ns)), -.6 + 1.2 * i / len(ns))

    def swell(self, bar, dur, gain=.12):
        self.m.add("big", self.v.swell(dur).astype(F), self.at(bar) - dur, gain, .2)
        self.m.add("big", self.v.swell(2.2, False).astype(F), self.at(bar), gain * .8, -.2)

    def done(self, target=-18.0, lead=.6, big=1.0):
        gains = {"flute": lead, "lead": lead, "big": big}
        x = master(self.m.render(gains, self.name), target, self.m.loop)
        if not self.m.loop:
            n = int(1.5 * SR)
            x[:, -n:] *= np.linspace(1, 0, n) ** 2
            x[:, :200] *= np.linspace(0, 1, 200)
        return x

# ------------------------------------------------------------------ the music (all tunes are original)
THEME_A = """N,:1 R:1 ^G:2 | G:1 M:.5 G:.5 R:2 | N,:1 R:1 G:1 M:1 | ^P:3 -:1 |
             M:.5 P:.5 ^D:2 P:1 | M:1 G:1 R:2 | G:1.5 M:.5 R:1 N,:1 | S:3 -:1"""
THEME_A_CH = "I V I iii vi II V I"
THEME_B = """G:1 M:1 D:1 N:1 | ^S':3 N:1 | D:1 N:.5 D:.5 P:2 | M:.5 P:.5 M:.5 G:.5 ^G:2 |
             G:1 M:1 N:1 R':1 | S':2 N:1 D:1 | P:1.5 M:.5 G:1 R:1 | S:3 -:1"""
THEME_B_CH = "I vi iii I V vi V I"

def title():
    s = Song("title", 146.83, 66, 20, 4, rt=3.6)
    s.drone(gain=.15)
    s.chords(0, "I II V I", "ooh", .05, att=.9, rel=1.2, bass=.05)
    s.chords(4, THEME_A_CH, "ooh", .035, att=.6, rel=.9)
    s.chords(4, THEME_A_CH, "strings", .022, att=.5, rel=.8, bass=.06)
    s.chords(12, THEME_B_CH, "aah", .05, att=.35, rel=.8)
    s.chords(12, THEME_B_CH, "strings", .034, att=.25, rel=.7, bass=.09)
    s.gliss(0, 0, "S G P N R' G' P' S''", 1.2, gain=.07)
    s.gliss(2, 0, "P, N, R G P N R'", 1.0, gain=.07)
    s.melody(4, THEME_A, "flute", 1, .30)
    s.melody(12, THEME_B, "lead", 1, .17)
    s.melody(12, THEME_B, "flute", 1, .24, .15)
    s.arp(8, "vi II V I", (0, 1, 2, 3, 4, 3, 2, 1), gain=.07)
    s.arp(12, THEME_B_CH, (0, 1, 2, 3, 4, 5, 4, 2), gain=.08)
    s.beats(8, 4, "dha . na . tin . na ke", gain=.16)
    s.beats(12, 8, "D+dha . na dhin D+dha na tin na", gain=.24)
    s.beats(19, 1, ". . . . d d t+d D", gain=.28)
    for b, n in ((0, "S"), (2, "P,"), (4, "S"), (8, "P,"), (12, "S'"), (16, "S'"), (18, "P")):
        s.bell(b, 0, n, .11, pan=.3 if b % 4 else -.3)
    s.swell(12, 3.5, .10)
    return s.done()

def vaikuntha():
    s = Song("vaikuntha", 130.81, 60, 18, 4, scale="SRGPD", rt=4.6)
    ch = "I vi I V IV I vi I IV V I vi IV V I IV V I"
    s.drone("P, S S S,", 1.5, .11, )
    s.chords(0, ch, "ooh", .055, att=1.4, rel=1.8, bass=.035)
    s.chords(0, ch, "strings", .014, oct=1, att=1.6, rel=1.8)
    s.arp(0, ch, (0, 2, 3, 4, 5, 4, 3, 2), gain=.075, swing=.06)
    s.arp(8, "IV V", (5, 4, 3, 2, 4, 3, 2, 1), step=.5, inst="harp", gain=.09)
    s.melody(0, "G:3 R:1 | S:2 D,:2 | S:1 R:1 ^G:2 | P:3 -:1 | ^D:3 P:1 | G:2 R:2 | G:1 R:1 S:1 D,:1 | S:3 -:1",
             "flute", 1, .24, glide=.16, attack=.13, vib=13)
    s.melody(10, "P:2 D:2 | ^S':3 -:1 | R':1 S':1 D:2 | P:3 -:1 | G:1 P:1 D:1 S':1 | ^D:2 P:2 | G:2 R:2 | S:3 -:1",
             "flute", 1, .24, glide=.16, attack=.13, vib=13)
    for b in range(0, 18, 2):
        s.bell(b, 0 if b % 4 else 2, ("S'", "P", "G'", "R'", "S'")[b // 2 % 5], .055, 1, (-.6, .6)[b // 2 % 2], 7)
    return s.done()

def earth():
    s = Song("earth", 196.0, 80, 32, 3, scale="SRgmPDn", rt=2.6)
    A = "P:2 m:.5 g:.5 | R:2 S:1 | R:1 g:1 m:1 | ^P:3 | D:1 n:1 D:1 | P:2 m:1 | g:1 m:.5 g:.5 R:1 | S:2.5 -:.5"
    B = "m:1 P:1 n:1 | ^S':3 | n:1 S':.5 R':.5 S':1 | n:1 D:1 P:1 | ^g:1.5 m:.5 P:1 | D:1 P:1 m:1 | g:1 R:1 n,:1 | S:2.5 -:.5"
    ca, cb = "i bVII bVII i IV i v i", "bVII IV bVII v bIII IV v i"
    s.drone("P, S S S,", 1.5, .10)
    al = "i bVII IV i " + ca + " " + cb + " i bIII IV v " + ca
    s.chords(0, al, "strings", .022, att=.5, rel=.8, bass=.045)
    s.chords(12, cb + " i bIII IV v", "ooh", .03, att=.6, rel=.8)
    s.arp(0, al, (0, 2, 3, 4, 3, 2), gain=.085, oct=0)
    s.gliss(3, 1, "P, n, S g m P", .9, "sitar", .07)
    s.melody(4, A, "flute", 1, .28, glide=.10)
    s.melody(12, B, "flute", 1, .28, glide=.10)
    s.melody(20, "S:1 g:.5 m:.5 P:1 | n:1 P:1 m:.5 g:.5 | D:1.5 P:.5 m:1 | R:2 -:1", "lead", 0, .13)
    s.melody(24, A, "flute", 1, .28, glide=.10)
    s.melody(24, A, "lead", 0, .07)
    s.beats(4, 16, "dha . dhin na . na | tin . na dha dhin na", gain=.17)
    s.beats(24, 8, "dha . dhin na ke na | tin . na dha dhin na", gain=.18)
    s.beats(4, 28, "s . . s . .", gain=.10)
    for b, n in ((0, "S"), (12, "P"), (20, "S"), (24, "P")):
        s.bell(b, 0, n, .05, 1, .4)
    return s.done()

def kingdom():
    s = Song("kingdom", 196.0, 92, 28, 4, scale="SRGMPDn", rt=2.4)
    A = """S:.5 R:.5 G:1 ^P:1.5 M:.5 | G:.5 M:.5 G:.5 R:.5 S:2 | R:.5 G:.5 M:1 D:1 P:1 | ^G:3 -:1 |
           P:.5 D:.5 S':1 n:1 D:1 | P:1.5 M:.5 G:1 R:1 | S:.5 R:.5 G:.5 M:.5 R:1 n,:1 | S:3 -:1"""
    B = """^S':1.5 R':.5 S':1 n:1 | D:1 P:1 M:1 G:1 | M:.5 P:.5 D:1 n:1 S':1 | ^D:3 -:1 |
           n:1 D:.5 P:.5 D:1 M:1 | P:1 G:1 R:1 G:1 | M:.5 G:.5 R:.5 S:.5 R:1 n,:1 | S:3 -:1"""
    ca, cb = "I I IV I vi IV bVII I", "IV I IV vi bVII I bVII I"
    al = "I IV I bVII " + ca + " " + cb + " " + ca
    s.drone("P, S S S,", 1, .07)
    s.chords(0, al, "strings", .018, att=.4, rel=.7, bass=.045)
    s.arp(0, al, (0, 2, 3, 4, 3, 2, 3, 1), gain=.085, oct=0)
    s.melody(4, A, "flute", 1, .27, glide=.06)
    s.melody(12, B, "flute", 1, .27, glide=.06)
    s.melody(20, A, "lead", 1, .10)
    s.melody(20, A, "flute", 1, .24, .2, glide=.06)
    s.gliss(3, 2, "S R G M P n S' R'", 1.0, "santoor", .08)
    s.gliss(11, 2, "S G P n S' G'", .9, "sitar", .06)
    s.beats(2, 26, "dha . na dhin . na tin na dha . na dhin . ke na na", step=.25, gain=.15)
    s.beats(4, 24, "s . c . s . c .", gain=.09)
    return s.done()

def river():            # Nadipura by day: three beats that rock like a ferry
    s = Song("river", 185.0, 84, 36, 3, scale="SRGMPDn", rt=2.8)
    A = """G:1 P:1.5 D:.5 | ^S':2 D:1 | P:.5 D:.5 P:1 G:1 | ^R:3 | G:1 P:1 G:1 | R:.5 G:.5 R:1 S:1 | D,:1 S:1 R:1 | S:2.5 -:.5"""
    B = """^S':2 R':1 | G':1 R':1 S':1 | D:1.5 S':.5 D:1 | ^P:3 | D:1 S':1 D:1 | P:1 G:1 R:1 | G:.5 R:.5 S:1 D,:1 | S:2.5 -:.5"""
    ca, cb = "I vi IV V I vi IV I", "vi IV bVII V IV I bVII I"
    al = "I IV I V " + ca + " " + cb + " " + ca + " " + ca
    s.drone("P, S S S,", 1.5, .07)
    s.chords(0, al, "strings", .018, att=.6, rel=.9, bass=.045)
    s.arp(0, al, (0, 2, 4, 3, 4, 2), gain=.085, oct=0)
    s.arp(12, cb, (5, 4, 2, 3, 2, 1), gain=.05, inst="harp", oct=1)
    s.melody(4, A, "flute", 1, .27, glide=.12, attack=.07)
    s.melody(12, B, "flute", 1, .27, glide=.12, attack=.07)
    s.melody(20, A, "lead", 1, .10)
    s.melody(20, A, "flute", 1, .22, .2, glide=.12)
    s.melody(28, A, "flute", 1, .26, glide=.12, attack=.07)
    s.chords(28, ca, "ooh", .030, att=.7, rel=.9)
    s.gliss(3, 1, "S R G P D S'", 1.1, "santoor", .07)
    s.gliss(11, 1, "S' D P G R S", 1.1, "santoor", .06)
    s.beats(4, 32, "dha . na dhin . na", gain=.15)
    s.beats(12, 24, "s . . s . s", gain=.07)
    for b, n in ((0, "S"), (12, "P"), (20, "S"), (28, "P")):
        s.bell(b, 0, n, .05, 1, .4)
    return s.done()

def boats():            # the Night of Small Boats: hardly a drum, for nobody rows
    s = Song("boats", 146.83, 66, 24, 4, scale="SRGMPDN", rt=4.4)
    A = """P:1.5 G:.5 R:1 S:1 | ^R:3 G:1 | P:1.5 D:.5 P:1 G:1 | ^R:4 | G:1 P:1 D:1 ^S':1 | N:1 D:1 P:2 | G:1.5 R:.5 S:1 D,:1 | S:3 -:1"""
    B = """^S':2 N:1 D:1 | P:1 D:1 ^S':2 | R':1.5 S':.5 N:1 D:1 | ^P:4 | D:1 P:1 G:1 P:1 | G:1 R:1 S:2 | R:1 G:1 R:1 D,:1 | S:3 -:1"""
    ca, cb = "I V IV V I vi IV I", "vi IV V I IV I V I"
    al = ca + " " + cb + " " + ca
    s.drone("P, S S S,", 1.5, .10)
    s.chords(0, al, "ooh", .045, att=1.1, rel=1.6, bass=.035)
    s.chords(8, cb + " " + ca, "strings", .016, oct=1, att=1.2, rel=1.6)
    s.arp(0, al, (0, 2, 3, 5, 4, 3, 2, 3), gain=.075, swing=.04)
    s.arp(8, cb, (5, 4, 3, 2, 4, 3, 2, 1), step=.5, inst="harp", gain=.07)
    s.melody(0, A, "flute", 1, .25, glide=.16, attack=.12, vib=12)
    s.melody(8, B, "flute", 1, .25, glide=.16, attack=.12, vib=12)
    s.melody(16, A, "lead", 0, .10)
    s.melody(16, A, "flute", 1, .22, .2, glide=.16, attack=.12, vib=12)
    s.beats(8, 16, "D . . . s . . . d . . . s . . .", step=.25, gain=.08)
    for b in range(0, 24, 2):
        s.bell(b, (0, 2, 1)[b // 2 % 3], ("S'", "P", "G'", "R'", "D")[b // 2 % 5], .055, 1, (-.6, .5, .1)[b // 2 % 3], 6)
    return s.done()

def festival():
    s = Song("festival", 174.61, 126, 32, 4, scale="SRGMPDn", rt=1.8)
    A = """S:.5 S:.5 G:.5 M:.5 P:1 P:1 | D:.5 P:.5 M:.5 G:.5 M:2 | R:.5 R:.5 G:.5 M:.5 G:1 R:1 | S:1 G:1 ^P:2 |
           S':.5 S':.5 n:.5 D:.5 P:1 D:1 | n:.5 D:.5 P:.5 M:.5 G:2 | M:.5 G:.5 R:.5 G:.5 M:.5 G:.5 R:1 | S:3 -:1"""
    B = """^S':1 S':.5 R':.5 G':1 R':1 | S':.5 n:.5 D:.5 n:.5 S':2 | n:1 n:.5 S':.5 R':1 S':1 | n:.5 D:.5 P:1 D:2 |
           ^G':1 R':.5 S':.5 R':1 n:1 | S':.5 n:.5 D:1 P:2 | M:.5 P:.5 D:.5 P:.5 M:.5 G:.5 R:1 | S:3 -:1"""
    ca, cb = "I IV bVII I I IV bVII I", "I IV bVII IV I IV bVII I"
    al = ca + " " + ca + " " + cb + " " + ca
    s.drone("P, S S S,", 1, .06)
    s.chords(0, al, "strings", .022, att=.12, rel=.3, bass=.05)
    s.chords(16, cb + " " + ca, "aah", .040, att=.15, rel=.4)
    s.arp(0, al, (0, 2, 4, 2, 3, 4, 5, 3), gain=.10, oct=0)
    s.melody(4, A.split("|")[0] + "|" + "|".join(A.split("|")[1:4]), "flute", 1, .28, glide=.04, attack=.03)
    s.melody(8, A, "flute", 1, .30, glide=.04, attack=.03)
    s.melody(16, B, "lead", 1, .15)
    s.melody(16, B, "flute", 1, .26, .2, glide=.04, attack=.03)
    s.melody(24, A, "lead", 1, .17)
    s.melody(24, A, "flute", 1, .27, -.2, glide=.04, attack=.03)
    s.beats(0, 32, "D . . d . . d . D . d . . . d .", step=.25, gain=.24, skip=(15, 31))
    s.beats(0, 32, "dha . na ke dhin . na na dha ke na na tin . na ke", step=.25, gain=.17)
    s.beats(4, 28, "c . c s c . c s", gain=.13)
    for b in (15, 31):
        s.beats(b, 1, "D . d d D . d d t t d d t+D t+d t+D d+D", step=.25, gain=.28)
    for b in (0, 8, 16, 24):
        s.bell(b, 0, "S", .06, 1, .3, 4)
    s.gliss(7, 2, "S R G M P D n S'", .9, "santoor", .10)
    s.gliss(23, 2, "S' n D P M G R S", .9, "santoor", .09)
    return s.done(-17.0)

def fields():           # Dhanyapura by day: raga Durga, two slow steps to the bar, one calls and the others answer
    s = Song("fields", 164.81, 228, 56, 6, scale="SRmPD", rt=2.2)
    A = """P:2 m:1 P:2 D:1 | ^S':3 D:3 | P:2 D:1 P:2 m:1 | R:5 -:1 | m:2 P:1 D:2 P:1 | ^S':3 R':3 | D:2 P:1 m:2 R:1 | S:5 -:1"""
    B = """^S':3 S':2 R':1 | D:2 S':1 D:3 | m:2 P:1 D:2 m:1 | P:5 -:1 | R':2 R':1 S':2 D:1 | ^S':3 P:3 | D:2 P:1 m:2 R:1 | S:5 -:1"""
    C = """D,:2 S:1 S:2 R:1 | m:2 P:1 D:3 | P:2 m:1 R:2 m:1 | R:5 -:1 | D,:2 S:1 S:2 R:1 | m:2 P:1 D:3 | S':2 D:1 P:2 m:1 | P:5 -:1"""
    low_a = "S:2 R:1 S:2 S:1 | P,:5 -:1", "m:2 R:1 S:2 D,:1 | P,:5 -:1"      # a second voice under the answers
    low_b = "D,:2 S:1 m:2 S:1 | R:5 -:1", low_a[1]
    ca, cb, cc = "I IV I V IV Vs IV I", "I vi IV V Vs I IV I", "vi IV V V vi IV I V"
    al = " ".join(["I I IV I", ca, ca, cb, cc, ca, cb, "IV I IV I"])
    part = lambda x, i: "|".join(x.split("|")[i:i + 2])
    def round_of(bar, x, low, crowd, second=False):
        for i in (0, 4):
            s.melody(bar + i, part(x, i), "flute", 1, .29, glide=.07, attack=.05)
            s.sing(bar + i + 2, part(x, i + 2), "aah", crowd, 1, .36)
            s.melody(bar + i + 2, part(x, i + 2), "lead", 1, .13, .2)
            if second:
                s.sing(bar + i + 2, low[i // 4], "ooh", 3, 1, .22)
    s.drone("P, S S S,", 3, .065)
    s.chords(0, al, "strings", .016, att=.35, rel=.6, bass=.035)
    s.arp(0, al, (0, 3, 2, 1, 3, 2), step=1, inst="sitar", gain=.06, oct=0)
    for b, c in enumerate(al.split()):                  # the feet of the ox: root, then fifth
        r = pitch(CH[c].split()[0]) * s.sa
        while r > s.sa * .8: r /= 2
        for q, f in ((0, r), (3, r * 1.5 if c != "Vs" else r * 2)):
            s.m.add("pluck", s.v.harp(f), s.at(b, q) + s.hum(), .13 if q == 0 else .09, -.1)
    round_of(4, A, low_a, 3)
    round_of(12, A, low_a, 5, True)
    round_of(20, B, low_b, 5, True)
    for i in (0, 4):                                    # the men at the plough begin, the flute replies
        s.sing(28 + i, part(C, i), "low", 3, 1, .27)
        s.sing(28 + i, part(C, i), "ooh", 3, 1, .27)
        s.melody(30 + i, part(C, i + 2), "flute", 1, .27, glide=.08, attack=.05)
    round_of(36, A, low_a, 5, True)
    round_of(44, B, low_b, 6, True)
    s.melody(44, B, "flute", 1, .12, -.3, glide=.07, attack=.05)
    s.sing(52, "D:2 P:1 m:2 R:1 | S:5 -:1", "ooh", 4, 1, .24)
    s.melody(54, "D:2 P:1 m:2 R:1 | S:5 -:1", "flute", 1, .20, .2, glide=.08)
    s.gliss(3, 3, "S R m P D S'", .8, "santoor", .06)
    s.gliss(35, 3, "S R m P D S'", .8, "santoor", .06)
    s.beats(0, 56, "D . . d . .", step=1, gain=.12)
    s.beats(4, 24, "dha . na ge . na | dha . na dhin na ke", step=1, gain=.15)
    s.beats(36, 18, "dha . na ge . na | dha . na dhin na ke", step=1, gain=.16)
    s.beats(12, 40, ". . r . . s", step=1, gain=.09)
    for b in range(0, 56):                              # the bell at the ox's neck, not quite in time
        for q in (0, 3):
            if (b * 2 + q // 3) % 5 != 3:
                s.m.add("bell", s.v.bell(s.sa * (4.5 if q else 4), 1.1), s.at(b, q) + .05 + abs(s.hum(.02)), .022, .55)
    return s.done()

def table():            # the Long Table at night: raga Desh in seven slow beats; every few bars more people sit down
    s = Song("table", 116.54, 94, 20, 7, scale="SRGmPDnN", rt=3.8)
    A = """G:2 R:1 G:1 m:1 P:2 | D:2 m:1 P:2 G:2 | R:1 m:1 P:1 n:1 D:1 P:2 | D:1 m:1 G:1 ^R:3 -:1"""
    A2 = """G:2 R:1 G:1 m:1 P:2 | ^S':2 n:1 D:2 m:2 | P:1 D:1 m:1 G:2 R:2 | R:1 G:1 N,:1 S:3 -:1"""
    B = """m:1 P:1 N:1 ^S':4 | R':2 S':1 n:1 D:1 P:2 | m:1 P:1 D:1 ^S':2 D:2 | P:2 m:1 G:1 m:1 R:2"""
    lowA2 = "S:2 N,:1 S:1 R:1 G:2 | G:2 P:1 m:2 S:2 | G:1 m:1 R:1 S:2 N,:2 | N,:1 S:1 P,:1 G,:3 -:1"
    lowB = "D,:1 S:1 R:1 G:4 | P:2 m:1 R:1 m:1 R:2 | S:1 R:1 m:1 D:2 m:2 | G:2 R:1 S:1 R:1 N,:2"
    ca, ca2 = "I:7 IV:3 I:4 v:7 IV:3 V:4", "I:7 vi:3 IV:4 I:5 V:2 V:3 I:4"
    cb = "IV:3 vi:4 v:7 IV:7 I:5 V:2"
    al = " ".join(["I:7 IV:3 I:4", ca, ca2, cb, ca2, "IV:3 I:4 I:7"])
    spans, p = [], 0.0
    for w in al.split():
        c, d = w.split(":"); spans.append((p, float(d), c)); p += float(d)
    def seat(bus, first, last, gain, oct=1, **k):       # a group of voices or strings between two bars
        for q, d, c in spans:
            if first * 7 <= q < last * 7:
                for n in CH[c].split():
                    s.m.pads(bus, pitch(n) * s.sa * 2.0 ** oct, s.at(0, q) - .06, d * s.beat, gain, **k)
    s.drone("P, S S S,", 1.75, .11)
    seat("ooh", 0, 20, .030, att=.9, rel=1.2)
    seat("strings", 6, 20, .013, att=.8, rel=1.1)
    seat("aah", 10, 18, .026, att=.5, rel=1.0)
    for q, d, c in spans:
        r = pitch(CH[c].split()[0]) * s.sa
        while r > s.sa * .95: r /= 2
        for f, g in ((r, .040), (r * 2, .022)):
            s.m.pads("low", f, s.at(0, q) - .03, d * s.beat, g, att=.2, rel=.5, voices=3, det=5)
        ns = [pitch(n) for n in CH[c].split()]
        full = 10 <= q / 7 < 18
        for j in range(int(d * 2)):                     # harp all through; santoor joins when the table is full
            k = (0, 2, 3, 4, 5, 4, 3, 2)[j % 8]
            f, t = ns[k % 3] * 2.0 ** (k // 3) * s.sa, s.at(0, q + j / 2) + s.hum()
            s.m.add("pluck", s.v.harp(f * 2), t, (.15 if j % 2 == 0 else .10) * s.rng.uniform(.85, 1.1), .5 * np.sin(j * 1.7))
            if full and j % 2 == 0:
                s.m.add("pluck", s.v.santoor(f * 4), t, .035, -.5 * np.sin(j * 1.7))
    k = dict(glide=.13, attack=.10, vib=14)
    s.melody(2, A, "flute", 1, .28, **k)                # one, alone
    s.melody(6, A2, "flute", 1, .26, **k)
    s.sing(6, A2, "ooh", 2, 1, .12, **k)                # two more
    s.melody(10, B, "lead", 1, .12)
    s.melody(10, B, "flute", 1, .20, .2, **k)
    s.sing(10, B, "aah", 4, 1, .24, .03, **k)           # a family
    s.sing(10, lowB, "ooh", 3, 1, .16, .03, **k)
    s.sing(14, A2, "aah", 8, 1, .44, .03, **k)          # the whole street
    s.sing(14, A2, "ooh", 4, 0, .17, .03, **k)
    s.sing(14, lowA2, "ooh", 5, 1, .20, .03, **k)
    s.melody(14, A2, "lead", 1, .13)
    s.melody(14, A2, "flute", 2, .11, .25, **k)
    s.melody(18, "D:1 m:1 R:1 S:3 -:1", "flute", 1, .20, **k)
    rup = "tin . tin . na . dhin . na . dhin . na ."
    s.beats(6, 4, "D . . . . . d . . . d . . .", gain=.07)
    s.beats(10, 4, rup, gain=.12)
    s.beats(14, 4, "tin . tin . na ke dhin . na . dhin . na na", gain=.15)
    s.beats(14, 4, "D . . . . . D . . . d . . .", gain=.10)
    s.beats(10, 8, "s . . . s . c . s . c . s .", gain=.08)
    s.gliss(9, 5, "S R m P N S'", 1.1, "harp", .09)
    s.gliss(13, 5, "P, S R m P N S' R'", 1.2, "santoor", .05)
    for b, q, n in ((0, 0, "S'"), (0, 5, "P"), (1, 3, "G'"), (4, 5, "P"), (6, 0, "S'"), (9, 3, "S'"), (12, 5, "D"), (14, 0, "S'"), (17, 3, "G'"), (19, 0, "S'"), (19, 5, "P")):
        s.bell(b, q, n, .045, 1, (-.6, .5, .1)[(b + q) % 3], 6)
    return s.done()

# --- Animishapura, the city that does not blink
CH.update({"I7": "S P N", "ii": "R m D"})

def wing(v, dur=1.3):
    """One slow stroke of a great wing: air pressed down, then let go."""
    t = tt(dur)
    e = smooth(t / (.32 * dur)) * smooth((dur - t) / (.6 * dur)) ** 1.5
    return edges(noise_band(v.rng, len(t), 190 + 330 * np.sin(np.pi * t / dur) ** 2, 260) * e * .6
                 + white(v.rng, len(t), bp(900, 3000, 1)) * e ** 2 * .05, .02, .2)

def animisha():         # Animishapura by day: raga Amritavarshini, whose lines rest on every note but the home note; the watch walks in threes under slow fours
    s = Song("animisha", 207.65, 58, 18, 4, scale="SGMPN", rt=5.0)
    A = """N:3 P:1 | M:1 G:3 | G:1 P:1 N:2 | ^M:3 -:1 | N:3 S':1 | N:1 ^P:3 | M:1 P:1 G:1 N,:1 | ^G:3 -:1"""
    B = """G:2 P:1 D:1 | S':1 ^D:3 | P:1 m:1 G:1 R:1 | ^P:3 -:1 | G:2 P:1 N:1 | ^S':2 N:2 | D:1 M:1 G:1 R:1 | N,:3 -:1"""
    lowB = "S:2 G:2 | m:4 | R:2 S:1 N,:1 | R:3 -:1 | N,:2 G:2 | G:2 S:2 | R:2 D,:2 | P,:3 -:1"
    ca, cb = "I7 vi iii II iii I7 V I7", "I IV II4 V iii vi II V"
    al = "I7 II " + ca + " " + cb
    s.drone("P, S N, S", 2, .075)
    s.chords(0, al, "ooh", .034, att=1.5, rel=2.0, bass=.026)
    s.chords(0, al, "aah", .010, oct=1, att=1.8, rel=2.2)
    s.chords(0, "I7 II " + ca, "ooh", .018, oct=1, att=1.6, rel=2.0)
    s.chords(10, cb, "strings", .012, att=1.3, rel=1.8)
    s.arp(0, al, (0, None, 2, None, 4, None, 5, 3), inst="harp", gain=.075)
    s.arp(10, cb, (None, 3, None, 5, None, 4, None, 2), inst="santoor", gain=.035)
    for i in range(24):                                 # the watch: two quiet steps every three beats, on the fifth, never on the home note
        for q, g in ((0, .15), (.5, .09)):
            s.m.add("pluck", s.v.wood(s.sa * .75), s.at(0, i * 3 + q) + s.hum(.004), g, -.15)
        s.m.add("pluck", s.v.harp(s.sa * 3), s.at(0, i * 3) + s.hum(.004), .035, .35)
    s.pick(2, A, "santoor", 1, .25, -.1)
    p = 0.0
    for r, b, _ in parse(A):                            # a bell answers under each long note
        if r and b >= 2:
            s.m.add("bell", s.v.bell(r * s.sa * 2, 7), s.at(2, p), .105, .25)
        p += b
    k = dict(glide=.18, attack=.16, vib=11)
    s.melody(6, "|".join(A.split("|")[4:]), "flute", 1, .19, .15, **k)
    s.sing(10, B, "aah", 4, 1, .13, .03, **k)
    s.sing(10, B, "ooh", 3, 1, .10, .03, **k)
    s.sing(10, lowB, "ooh", 4, 0, .13, .03, **k)
    s.melody(10, B, "flute", 1, .19, .2, **k)
    s.gliss(1, 2, "S G M P N S' G' M'", 1.6, "harp", .06)
    s.gliss(9, 2, "M' G' S' N P M G", 1.6, "harp", .045)
    for b in range(0, 18, 2):
        s.bell(b, (0, 1, 2)[b // 2 % 3], ("N", "P", "M'", "G'")[b // 2 % 4], .050, 1, (-.6, .6)[b // 2 % 2], 8)
    return s.done()

def blink():            # the festival of the One Blink, at night: raga Bihag, steps of three, three and two; once, all is still for the space of a blink
    s = Song("blink", 155.56, 236, 32, 8, scale="SRGmPDN", rt=2.4)
    A = """G:3 m:3 P:2 | N:2 P:1 ^N:3 S':2 | N:3 D:1 P:2 M:1 P:1 | G:3 m:1 G:4 | S:2 G:1 m:3 P:2 | ^S':3 N:3 P:2 | m:2 G:1 R:3 N,:2 | S:6 -:2"""
    B = """^S':3 G':3 R':2 | S':2 N:1 ^S':5 | N:3 G:3 N:2 | ^P:6 -:2 | G':2 R':1 S':3 N:2 | P:2 M:1 P:3 G:2 | m:1 P:1 G:1 m:1 R:2 N,:2 | S:6 -:2"""
    lowA = """S:3 R:3 G:2 | G:3 G:3 G:2 | R:3 R:1 R:4 | S:3 R:1 S:4 | D,:3 S:3 S:2 | G:3 G:3 G:2 | R:3 N,:3 P,:2 | S:6 -:2"""
    ca, cb = "I iii V I vi iii V I", "I IV iii V vi iii V I"
    al = "I I " + ca + " " + cb + " IV iii ii V " + ca + " I I"
    now = al.split()
    s.drone("P, S S S,", 2, .055)
    for a, n in ((0, 18), (22, 10)):
        s.chords(a, " ".join(now[a:a + n]), "strings", .017, att=.18, rel=.4, bass=.040)
        s.arp(a, " ".join(now[a:a + n]), (0, 3, 2, 4, 3, 2, 5, 4), step=1, inst="sitar", gain=.075, oct=0)
        s.beats(a, n, "dha . na dhin . na tin ke | dha . na dhin na na tin na", step=1, gain=.17)
        s.beats(a, n, "D . . d . . d .", step=1, gain=.11)
    s.beats(2, 16, "c . s c . s c s", step=1, gain=.12)
    s.beats(22, 8, "c s s c s s c s", step=1, gain=.14)
    s.beats(10, 8, ". . r . . r . r", step=1, gain=.08)
    s.beats(22, 8, ". . r . . r . r", step=1, gain=.09)
    k = dict(glide=.05, attack=.035)
    s.pick(2, A, "santoor", 1, .17, -.2)
    s.pick(2, A, "sitar", 1, .10, .25)
    s.melody(6, "|".join(A.split("|")[4:]), "flute", 1, .27, .1, **k)
    s.melody(10, B, "lead", 1, .14)
    s.melody(10, B, "flute", 1, .24, .2, **k)
    s.arp(10, cb, (None, 4, 5, None, 4, 5, 3, 4), step=1, inst="santoor", gain=.05)
    s.chords(18, "IV iii ii", "ooh", .050, att=.5, rel=1.0, bass=.030)        # the dancers stand; the voices come down one step at a time
    s.sing(18, "^S':5 D:3 | N:5 P:3 | D:4 m:4", "aah", 5, 1, .26, .03)
    s.sing(18, "m:8 | G:8 | R:8", "ooh", 4, 1, .18, .03)
    for q, n in ((0, "D"), (8, "N"), (16, "D")):
        s.bell(18, q, n, .055, 1, (-.4, .4)[q // 8 % 2], 5)
    s.bell(21, 0, "P", .075, 2, 0, 4)                                          # the blink itself: one small bell, nothing else
    s.beats(21, 1, ". . . . . . ge ge", step=1, gain=.13)
    s.sing(22, A, "aah", 7, 1, .32)
    s.sing(22, lowA, "ooh", 5, 1, .20)
    s.melody(22, A, "lead", 1, .12)
    s.melody(22, A, "flute", 1, .21, -.2, **k)
    s.pick(22, A, "santoor", 2, .07, .3)
    s.pick(30, "S':2 N:1 P:3 m:2 | G:2 m:1 G:3 -:2", "santoor", 1, .16, .1)
    s.gliss(1, 4, "S G m P N S' G' P'", .8, "santoor", .08)
    s.gliss(17, 4, "S' N P m G S", .8, "santoor", .06)
    for b, n in ((0, "S'"), (2, "S'"), (10, "S'"), (22, "S'"), (26, "D"), (30, "S'")):
        s.bell(b, 0, n, .045, 1, .35, 4)
    return s.done()

def flight():           # over the city on a swan: each leap of the tune is wider than the last; one wing beat to every two bars
    s = Song("flight", 138.59, 132, 26, 6, scale="SRGmPDN", rt=4.0)
    A = """S:2 P:4 | D:1 P:1 m:1 ^P:3 | S:2 D:4 | S':1 N:1 D:1 ^P:3 | m:2 S':4 | R':2 S':1 D:3 | P:1 D:1 m:2 R:2 | ^P:5 -:1"""
    B = """G':4 R':1 S':1 | N:2 ^P:4 | D:2 S':2 G':2 | ^R':5 -:1 | m':3 G':1 R':2 | S':2 D:1 ^S':3 | R':2 N:2 R':2 | S':5 -:1"""
    lowA = """S:6 | m:3 D,:3 | D,:2 S:4 | G:3 G:3 | D,:2 m:4 | m:3 R:3 | R:4 D,:2 | R:5 -:1"""
    lowB = """P:6 | G:6 | G:4 S':2 | P:5 -:1 | D:6 | G:3 D:3 | P:4 P:2 | G:5 -:1"""
    ca, cb = "I IV vi iii IV ii ii V", "I iii vi V ii vi V I"
    al = "I IV " + ca + " " + cb + " " + ca
    s.drone("P, S S S,", 3, .045)
    s.chords(0, al, "strings", .022, att=.9, rel=1.3, bass=.048)
    s.chords(10, cb + " " + ca, "aah", .030, att=.8, rel=1.2)
    s.chords(0, "I IV", "ooh", .045, att=1.0, rel=1.3)
    s.chords(2, ca, "ooh", .024, att=1.0, rel=1.3)
    s.chords(18, ca, "strings", .012, oct=1, att=.7, rel=1.2)
    s.arp(0, al, (0, 1, 2, 3, 4, 5, 6, 5, 4, 3, 2, 1), inst="harp", gain=.095, oct=0)      # up and over
    s.arp(18, ca, (3, 4, 5, 6, 7, 8), step=1, inst="santoor", gain=.045, oct=0)
    k = dict(glide=.16, attack=.10, vib=16)
    s.melody(2, A, "flute", 1, .28, **k)
    s.melody(10, B, "lead", 1, .15, glide=.12)
    s.melody(10, B, "flute", 1, .22, .2, **k)
    s.sing(10, lowB, "ooh", 4, 1, .15, .03)
    s.sing(18, A, "aah", 7, 1, .30, .03, **k)
    s.sing(18, lowA, "ooh", 5, 1, .20, .03, **k)
    s.melody(18, A, "lead", 1, .14, glide=.12)
    s.melody(18, A, "flute", 2, .17, -.2, **k)
    for b in range(0, 26, 2):
        full = b >= 10
        s.m.add("drum", wing(s.v).astype(F), s.at(b) - .35, .16, -.45)
        s.m.add("drum", wing(s.v).astype(F), s.at(b) - .30, .16, .45)
        s.m.add("big", s.v.dhol(54, 1.8, .15), s.at(b), .20 if full else .12, 0)
        if full: s.m.add("big", s.v.dhol(54, 1.8, .15), s.at(b + 1, 3), .10, 0)
    x = np.arange(s.m.N) / s.m.N * TAU
    air = lambda p: np.clip(.5 + .3 * np.sin(3 * x + p) + .2 * np.sin(7 * x + 2 * p), .05, None) ** 1.4
    loop_noise(s.m, bp(350, 1500, 1), (air(0), air(.7)), gain=.032)
    loop_noise(s.m, bp(1800, 5200, 1), (air(1.5), air(2.3)), gain=.022)
    s.gliss(1, 3, "P, S R G P D S' R'", 1.2, "harp", .09)
    s.gliss(9, 3, "R G P D S' R' G' P'", 1.2, "harp", .09)
    s.gliss(17, 3, "S G P S' R' G' P' S''", 1.2, "harp", .09)
    s.swell(10, 3.2, .045)
    s.swell(18, 3.5, .06)
    for b, n in ((0, "S'"), (2, "S'"), (10, "G'"), (18, "S'"), (22, "m")):
        s.bell(b, 0, n, .045, 1, .4)
    return s.done()

# --- Shikharapura, the city that answers
def across(s, bar, notes, inst, gain, later=4.0, oct=1, pan=.7, times=2, **k):
    """What the mountain gives back: the same notes from the far side, `later` beats behind and softer, and once more, fainter still."""
    for i in range(1, times + 1):
        at, g, p = bar + i * later / s.per, gain * .5 ** (i - 1), pan * (1 if i % 2 else -.6)
        if inst == "lute":
            q = 0.0
            for r, b, _ in parse(notes):
                if r is not None:
                    s.m.add("far", s.v.lute(r * s.sa * 2.0 ** oct), s.at(at, q) + s.hum(), g, p)
                q += b
        else:
            s.play(at, notes, inst, "far", oct, g, p, **k)

LIPS = dict(glide=.05, attack=.16, vib=5, dip=.25)      # how a long horn is blown

def dhvani():           # Shikharapura by day: five open notes at walking pace; every call holds its last note until the mountain has said it again
    s = Song("dhvani", 123.47, 84, 28, 4, scale="SRmPn", rt=4.4)
    A = ["S:.5 m:.5 P:1 ^n:5 -:1", "S':.5 n:.5 P:.5 n:.5 ^m:5 -:1", "P:.5 n:.5 R':1 ^S':5 -:1", "n:.5 P:.5 m:.5 R:.5 n,:1 R:1 S:3 -:1"]
    B = ["S':1 ^m':3 R':1 n:2 -:1", "R':1 ^S':3 P:1 m:2 -:1", "R:1 m:1 n:2 ^P:3 -:1", "m':1 R':1 S':.5 n:.5 P:1 ^S':3 -:1"]
    low = "m:4 | R:3 n,:1 | S:4 | m:3 R:1 | R:2 m:2 | R:3 -:1 | n,:2 R:2 | S:3 -:1"
    ca, cb = "S5 bVII v IV v IV bVII S5", "IV bVII S5 IV bVII v bVII S5"
    al = "S5 S5 IV S5 " + ca + " " + cb + " " + ca
    s.drone("P, S S S,", 1.5, .050)
    s.chords(0, al, "strings", .034, att=.8, rel=1.2, bass=.075)
    s.chords(12, cb + " " + ca, "ooh", .045, att=.8, rel=1.2)
    s.arp(2, "IV S5 " + ca, (0, None, 2, 1, None, 2, 3, 1), inst="lute", gain=.045, oct=0)
    s.arp(12, cb + " " + ca, (0, 2, 3, 2, 1, 2, 4, 3), inst="lute", gain=.045, oct=0)
    s.bass(2, "IV S5 " + ca + " " + cb + " " + ca, "lute", (0, 2.5), .085)
    call = "P,:.5 S:1.5 ^P:3 -:1"                       # the great horn, and the mountain
    s.play(0, call, "horn", "horn", 1, .085, -.25, **LIPS)
    across(s, 0, call, "horn", .095, 5, **LIPS)
    k = dict(glide=.10, attack=.08, vib=13)
    for i, x in enumerate(A):
        s.pick(4 + 2 * i, x, "lute", 1, .26, -.2)
        across(s, 4 + 2 * i, x, "lute", .28)
        s.play(20 + 2 * i, x, "flute", oct=2, gain=.17, pan=-.2, **k)
        s.play(20 + 2 * i, x, "hair", "hair", 1, .13, -.1, **k)
        s.pick(20 + 2 * i, x, "lute", 1, .15, -.3)
        across(s, 20 + 2 * i, x, "flute", .15, 4, 2, **k)
    s.play(8, "S:4 | R:3 n,:1 | n,:2 R:2 | S:3 -:1", "hair", "hair", 0, .11, .1, **k)
    for i, x in enumerate(B):
        s.play(12 + 2 * i, x, "horn", "horn", 1, .070, -.25, **LIPS)
        across(s, 12 + 2 * i, x, "horn", .080, 4, times=1, **LIPS)
    s.play(12, low, "hair", "hair", 0, .11, .1, **k)
    s.sing(20, "S:2 P:2 | m:3 R:1 | P:4 | m:3 -:1 | R:2 P:2 | m:3 S:1 | n,:2 R:2 | S:3 -:1", "ooh", 5, 1, .11, .03)
    lib = {"D": (lambda: s.v.frame("dum"), 1.4, 0), "t": (lambda: s.v.frame("tek"), .6, .35), "s": (s.v.shaker, .5, -.5)}
    s.knock(2, 24, "D . . t . . t . D . t . . . t .", lib, .5, .42)
    s.knock(12, 14, ". s . s . s . s", lib, .5, .26)
    s.gliss(3, 3, "P, S R m P n", .7, "lute", .08)
    s.gliss(19, 3, "S R m P n S' R'", .8, "santoor", .05)
    for b, n in ((0, "S'"), (4, "P"), (12, "S'"), (16, "n"), (20, "S'"), (26, "R'")):
        s.bell(b, 0, n, .035, 1, .4)
    return s.done()

def answers():          # the Night of Answers: one horn, nothing, then the mountain; after that nobody can stand still. Steps of three, two and two
    s = Song("answers", 123.47, 250, 48, 7, scale="SRGmPDn", rt=2.6)
    A = """S:2 R:1 m:2 P:2 | n:2 P:1 ^m:4 | R:1 m:1 P:1 n:2 D:2 | S':2 n:1 ^P:4 | S':2 n:1 D:2 P:2 | m:1 P:1 D:1 ^P:2 m:2 | G:2 m:1 R:2 n,:2 | S:3 S:2 S:1 -:1"""
    B = """^S':3 S':2 R':2 | G':2 R':1 ^S':4 | n:2 S':1 n:2 D:2 | ^P:6 -:1 | R':3 R':2 G':2 | R':2 n:1 ^S':4 | D:1 n:1 D:1 P:2 m:2 | G:2 R:1 S:3 -:1"""
    lowA = """S:3 S:2 R:2 | R:3 R:4 | n,:3 R:2 R:2 | G:3 S:4 | m:3 m:2 m:2 | D,:3 S:2 S:2 | n,:3 n,:2 P,:2 | S:3 S:2 S:1 -:1"""
    lowB = """G:3 G:2 S:2 | P:3 G:4 | R:3 R:2 m:2 | G:6 -:1 | m:3 m:2 m:2 | m:3 m:4 | m:3 S:2 R:2 | n,:3 S:3 -:1"""
    ca, cb = "I bVII bVII I IV IV bVII I", "I I bVII I bVII IV IV I"
    call = "P,:1 S:3 ^P:7 -:3"
    s.play(0, call, "horn", "horn", 1, .160, -.2, **LIPS)
    s.play(3, call, "horn", "far", 1, .190, .75, **LIPS)
    al = " ".join([ca, ca, cb, ca, ca])                 # bars 6 to 45
    s.chords(6, al, "strings", .036, att=.12, rel=.3, bass=.085)
    s.arp(6, al, (0, 2, 3, 0, 4, 1, 3), step=1, inst="lute", gain=.050, oct=0)
    s.pick(6, A, "lute", 1, .24, -.2)
    k = dict(glide=.05, attack=.035, vib=12)
    s.play(10, "|".join(A.split("|")[4:]), "reed", gain=.30, pan=.15, **k)
    s.sing(14, A, "aah", 6, 1, .30)
    s.pick(14, A, "lute", 1, .18, -.2)
    s.play(14, A, "reed", gain=.24, pan=.15, **k)
    for i, x in enumerate(B.split("|")):                # this side sings a bar, the other side sings the next
        s.sing(22 + i, x, "aah", 4 if i % 2 == 0 else 7, 1, .30)
        s.sing(22 + i, lowB.split("|")[i], "ooh", 3 if i % 2 == 0 else 5, 1, .18)
    s.play(22, B, "hair", "hair", 1, .13, -.2, **k)
    s.pick(22, B, "santoor", 1, .10, .3)
    # the horns of both slopes throw a call to and fro over the running lute
    run = "S':1 n:1 P:1 n:1 S':1 P:1 m:1 | m:1 P:1 m:1 R:1 m:1 R:1 n,:1 | R:1 m:1 P:1 n:1 S':1 n:1 R':1 | S':1 n:1 P:1 G:1 P:1 G:1 S:1"
    s.pick(30, run + " | " + run, "lute", 1, .15, -.1)
    lips = {**LIPS, "attack": .06}
    for b, x in ((30, "S:3 ^P:4"), (32, "m:3 ^n:4"), (34, "S:3 ^S':4"), (36, "R:3 P:2 ^S':2")):
        s.play(b, x, "horn", "horn", 1, .120, -.45, **lips)
        s.play(b + 1, x, "horn", "far", 1, .170, .8, **lips)
        s.sing(b + 1, "S':3 S':2 -:2", "aah", 6, 1, .20, .015)
    s.sing(38, A, "aah", 8, 1, .34)
    s.sing(38, lowA, "ooh", 5, 1, .22)
    s.play(38, A, "reed", gain=.19, pan=.2, **k)
    s.play(38, A, "flute", oct=2, gain=.13, pan=-.25, **k)
    s.pick(38, A, "lute", 1, .16, -.2)
    lib = {"D": (lambda: s.v.frame("dum"), 1.4, 0), "t": (lambda: s.v.frame("tek"), .6, .35), "F": (lambda: s.v.dhol(66, .8, .8), 1.0, 0),      # F: a street of feet
           "f": (lambda: s.v.dhol(92, .6, .8), .6, -.3), "j": (s.v.jingle, .5, .5), "k": (s.v.rim, .5, -.4)}
    s.knock(5, 1, ". . . t . t t", lib, 1, .18)
    s.knock(6, 40, "D . t D . t . | D . t D t D t", lib, 1, .30)
    s.knock(10, 36, "F . . F . F . | F . . F . f f", lib, 1, .27)
    s.knock(14, 32, "j . j j . j .", lib, 1, .22)
    s.knock(30, 8, "k . k k k k k", lib, 1, .11)
    s.knock(37, 1, ". . . F! f F! f", lib, 1, .18)
    s.knock(46, 1, "F!+D! . . . . . .", lib, 1, .24)     # the last stamp; it rings over the hills into the next call
    s.chords(46, "S5", "strings", .020, att=.03, rel=1.6, bass=.05)
    s.gliss(13, 3, "S R m P n S' R'", .8, "lute", .09)
    s.gliss(37, 3, "S G P n S' G' P'", .8, "santoor", .07)
    for b in (6, 14, 22, 30, 38, 46):
        s.bell(b, 0, "S'", .045, 1, .3, 4)
    return s.done()

def sledge():           # down the mountain on two runners: every line tumbles and is up again; once the ground is gone and there is only wind
    s = Song("sledge", 185.0, 160, 40, 4, scale="SRGmPDN", rt=1.8)
    A = """S':.5 D:.25 P:.25 G:.5 P:.5 D:.5 P:.25 G:.25 ^R:1 | R':.5 S':.25 D:.25 P:.5 D:.5 S':.5 D:.25 P:.25 ^G:1 |
           G':.5 R':.25 S':.25 D:.5 S':.5 R':.5 S':.25 D:.25 ^P:1 | D:.5 S':.5 D:.5 R':.5 S':.5 G':.5 ^R':1 |
           P':.5 G':.25 R':.25 S':.5 R':.5 G':.5 R':.25 S':.25 ^D:1 | m':.5 R':.25 S':.25 D:.5 S':.5 R':.5 S':.25 D:.25 ^P:1 |
           D:.25 P:.25 G:.5 P:.25 G:.25 R:.5 G:.25 R:.25 S:.5 R:.5 N,:.5 | S:.5 S:.5 G:.5 G:.5 ^S':1 -:1"""
    B = """^P':3 G':1 | R':1.5 G':.5 ^S':2 | m':3 R':1 | S':1.5 R':.5 ^N:2 | D:1 S':1 ^m':2 | G':1.5 R':.5 S':1 G':1 | R':1 D:1 N:1 R':1 | S':3 -:1"""
    lowB = "G':3 S':1 | N:2 G:2 | D:3 m:1 | P:4 | m:2 D:2 | P:2 G:2 | m:2 P:2 | G:3 -:1"
    ca, cb = "I vi I V vi IV V I", "I vi IV V IV I V I"
    al = "I IV " + ca + " " + ca + " " + cb
    s.chords(0, al, "strings", .034, att=.10, rel=.3, bass=.075)
    s.chords(30, ca + " IV V", "strings", .036, att=.10, rel=.3, bass=.080)
    s.chords(18, cb, "aah", .042, att=.25, rel=.5)
    s.arp(0, al, (0, 2, 3, 2, 4, 2, 3, 1), step=.25, inst="lute", gain=.034, oct=0)
    s.arp(30, ca + " IV V", (0, 2, 3, 2, 4, 2, 3, 1), step=.25, inst="lute", gain=.036, oct=0)
    s.arp(18, cb, (6, 5, 4, 3, 5, 4, 3, 2), step=.25, inst="santoor", gain=.040, oct=0)
    k = dict(glide=.03, attack=.02, vib=10, dip=.45)
    s.pick(2, A, "lute", 1, .20, -.2)
    s.play(2, A, "hair", "hair", 1, .15, .2, **k)
    s.play(10, A, "hair", "hair", 1, .19, .1, **k)
    s.pick(10, A, "santoor", 1, .15, -.3)
    s.play(18, B, "hair", "hair", 1, .15, -.1, glide=.08, attack=.04)
    s.play(18, B, "flute", gain=.24, pan=.15, glide=.08, attack=.04)
    s.sing(18, lowB, "ooh", 4, 0, .12)
    call, lips = "P,:.5 S:1 ^P:3.5 -:3", {**LIPS, "attack": .07}        # in the air: a horn, and the mountain laughs back
    s.play(26, call, "horn", "horn", 1, .130, -.3, **lips)
    across(s, 26, call, "horn", .20, 6, times=1, **lips)
    s.gliss(26, 0, "P'' G'' S'' P' G' R' S' P", 2.2, "santoor", .07)
    s.gliss(29, 0, "S R G P D S' R' G' P' S''", 1.3, "lute", .12)
    s.pick(30, A, "lute", 1, .20, -.2)
    s.play(30, A, "hair", "hair", 1, .19, .1, **k)
    s.pick(30, A, "santoor", 2, .06, .35)
    s.play(30, A, "flute", oct=1, gain=.24, pan=.2, **k)
    s.pick(38, "D:.25 S':.25 m':.25 S':.25 D:.25 m:.25 D:.25 S':.25 m':.5 R':.5 D:.5 m:.5 | N:.25 R':.25 P':.25 R':.25 N:.25 P:.25 N:.25 R':.25 P':.5 m':.5 R':.5 N:.5", "santoor", 1, .16, -.1)
    lib = {"D": (lambda: s.v.frame("dum"), 1.3, 0), "d": (lambda: s.v.frame("dum"), .7, -.1), "t": (lambda: s.v.frame("tek"), .7, .3),
           "j": (s.v.jingle, .9, .45), "i": (s.v.jingle, .45, -.45)}
    for b, n in ((0, 26), (30, 10)):
        s.knock(b, n, "D . t t D . t t D . t t d t D t", lib, .25, .26)     # the gallop
        s.knock(b, n, "j . i . j . i i", lib, .25, .19)
    s.knock(29, 1, ". . . . . . . . d . d . D t D t", lib, .25, .19)
    x = np.arange(s.m.N) / s.m.N * TAU
    air = lambda p: np.clip(.55 + .25 * np.sin(5 * x + p) + .2 * np.sin(13 * x + 2 * p), .1, None) ** 1.3 * (1 + 1.3 * np.exp(-((x / TAU * 40 - 27.6) / 1.3) ** 2))
    loop_noise(s.m, bp(400, 1700, 1), (air(0), air(.8)), gain=.045)
    loop_noise(s.m, bp(2000, 6000, 1), (air(1.4), air(2.4)), gain=.026)
    for b, p in ((1.5, -.7), (5.5, .7), (9.5, -.7), (13.5, .7), (17.5, -.6), (21.5, .7), (25.6, 0), (33.5, -.7), (37.5, .7)):       # bends: something rushes by
        t = tt(1.1)
        y = noise_band(s.rng, len(t), 500 + 1500 * np.sin(np.pi * t / 1.1) ** 2, 700) * np.sin(np.pi * t / 1.1) ** 2
        s.m.add("drum", y.astype(F), s.at(b) - .2, .10, p)
    for b, n in ((2, "S'"), (6, "D"), (10, "S'"), (18, "P"), (22, "m'"), (26, "S'"), (30, "S'"), (34, "D")):
        s.bell(b, 0, n, .045, 1, .4, 3)
    s.swell(30, 1.6, .06)
    return s.done()

# --- the six shores and the way to them
def shore_ke():         # Kemaru, the Black Earth: harp, cane pipe and a slow frame drum; major third, soft sixth and seventh
    s = Song("shore_ke", 146.83, 66, 16, 4, scale="SRGmPdn", rt=3.2)
    A = "G:1.5 m:.5 P:2 | ^d:1 P:.5 m:.5 G:1 R:1 | G:.5 m:.5 P:1 n:1 d:1 | ^P:3 -:1"
    A2 = "G:1.5 m:.5 P:2 | ^n:1 S':1 d:1 P:1 | m:.5 P:.5 m:.5 G:.5 R:1 n,:1 | S:3 -:1"
    B = "^S':1.5 n:.5 d:1 n:1 | P:3 m:.5 G:.5 | m:1 ^d:1.5 P:.5 m:1 | ^R:3 -:1"
    al = "I IVm I IVm v I I IVm bVII I IVm I IVm v bVII I"
    s.chords(0, al, "strings", .017, att=.8, rel=1.1, bass=.035)
    s.chords(6, "I IVm bVII I IVm I IVm v", "ooh", .030, att=.8, rel=1.1)
    s.arp(0, al, (0, 2, 3, 4, 5, 4, 3, 2), inst="harp", gain=.15, oct=0)
    s.arp(6, "I IVm bVII I IVm I IVm v", (None, 4, None, 5, None, 3, None, 4), inst="lyre", gain=.12, oct=1)
    s.bass(0, al, "harp", (0, 2.5), .17)
    k = dict(glide=.11, attack=.06, vib=15, dip=.25)
    s.pick(0, "S':1 n:.5 d:.5 P:2 | m:.5 P:.5 d:1 m:2", "harp", 1, .17, .2)
    s.play(2, A, "reed", gain=.30, **k)
    s.play(6, A2, "reed", gain=.30, **k)
    s.pick(6, A2, "harp", 2, .10, .3)
    s.play(10, B, "reed", gain=.29, **k)
    s.play(10, "d:2 S':2 | G:3 -:1 | S:1 m:1 G:1 S:1 | n,:3 -:1", "flute", oct=1, gain=.12, pan=-.3, **k)
    s.pick(14, "m:.5 G:.5 R:1 n,:1 R:1 | G:1 R:.5 n,:.5 S:2", "harp", 1, .20, .2)
    lib = {"D": (lambda: s.v.frame("dum"), 1.5, 0), "t": (lambda: s.v.frame("tek"), .7, .35), "s": (s.v.shaker, .5, -.5)}
    s.knock(0, 16, "D . . t . . D . . t . . t . s .", lib, .5, .20)
    s.knock(6, 8, ". . s . . . s . . . s . . t s .", lib, .5, .14)
    s.gliss(1, 3, "P, n, R m P n R' m'", 1.0, "harp", .08)
    s.gliss(13, 3, "n' P' m' R' n P m R", 1.1, "harp", .07)
    for b, n in ((0, "S"), (6, "S'"), (10, "m"), (14, "n")):
        s.bell(b, 0, n, .035, 1, .4)
    return s.done()

def shore_yu():         # Yunshui, the Cloud Water Town: zither with bent notes, bamboo flute, five notes and much air
    s = Song("shore_yu", 174.61, 68, 18, 4, scale="SRGPD", rt=3.8)
    A = "G:1.5 R:.5 D,:2 | S:1 R:.5 P:.5 ^G:2 | D:1.5 P:.5 G:1 R:1 | ^P:3 -:1"
    A2 = "G:1.5 R:.5 D,:2 | S:1 R:.5 P:.5 ^D:2 | ^S':1 D:.5 P:.5 G:1 R:1 | S:3 -:1"
    B = "S':1.5 R':.5 ^G':2 | R':.5 S':.5 D:1 ^P:2 | D:.5 S':.5 R':1 D:1 P:1 | ^R:3 -:1"
    ca, ca2, cb = "vi I II4 V5", "vi I II4 I", "I vi II4 V5"
    al = "I II4 " + " ".join([ca, ca2, cb, ca2])
    s.chords(0, al, "ooh", .020, att=1.2, rel=1.7, bass=.026)
    s.chords(6, " ".join([ca2, cb, ca2]), "strings", .015, att=1.1, rel=1.6)
    s.bass(0, al, "zither", (0,), .17)
    s.arp(0, "I II4", (0, 2, 3, 4, 5, 4, 3, None), inst="zither", gain=.10)
    s.arp(2, ca, (None, None, 1, 2, 3, None, 2, None), inst="zither", gain=.075, oct=0)
    s.arp(6, ca2 + " " + cb, (None, 2, 3, 4, None, 5, 4, 3), inst="zither", gain=.085)
    s.arp(14, ca2, (0, 2, 3, None, 4, None, 5, None), inst="harp", gain=.08)
    k = dict(glide=.13, attack=.08, vib=20)
    s.pick(2, A, "zither", 1, .24, -.15, bend=True)
    s.play(6, A2, "flute", gain=.27, **k)
    s.play(10, B, "flute", gain=.25, **k)
    s.pick(10, "G:2 S':2 | D:2 P:2 | R:1 P:1 D:1 P:1 | P,:4", "zither", 1, .14, -.3, bend=True)
    s.play(14, A2, "flute", gain=.25, pan=.15, **k)
    s.pick(14, A2, "zither", 1, .15, -.25, bend=True)
    s.gliss(1, 2.6, "S R G P D S' R' G' P' D'", .95, "zither", .06)
    s.gliss(5, 2.5, "S'' D' P' G' R' S' D P G R", 1.15, "zither", .06)
    s.gliss(13, 2.6, "P, D, S R G P D S' R'", .95, "zither", .07)
    lib = {"w": (lambda: s.v.wood(s.sa * 4), .5, .5), "v": (lambda: s.v.wood(s.sa * 3), .5, -.5), "d": (lambda: s.v.frame("dum"), .9, 0)}
    s.knock(2, 16, "d . . . . . w . . . v . . . . . | d . . . v . . . . . . . w . w .", lib, .5, .11)
    for b, q, n in ((0, 0, "S'"), (4, 2, "D"), (6, 0, "P"), (10, 0, "G'"), (12, 2, "R'"), (14, 0, "S'"), (17, 2, "P")):
        s.bell(b, q, n, .035, 1, (-.5, .5, .1)[b % 3])
    return s.done()

def shore_le():         # Leukanthe, the White Isle: lyre in fives (three and two), double pipe, dorian
    s = Song("shore_le", 164.81, 100, 20, 5, scale="SRgmPDn", rt=2.8)
    A = "S:2 R:1 g:2 | m:2 g:1 R:2 | P:2 m:1 g:1 m:1 | ^R:4 -:1"
    A2 = "S:2 R:1 g:2 | ^P:2 D:1 P:2 | m:1 g:1 R:1 g:1 R:1 | S:4 -:1"
    B = "^S':3 n:1 D:1 | P:2 D:1 m:2 | g:1 m:1 P:1 ^D:2 | P:4 -:1"
    B2 = "^n:3 D:1 P:1 | m:2 P:1 g:2 | R:1 g:1 m:1 R:1 n,:1 | S:4 -:1"
    ca, ca2, cb, cb2 = "i bVII bIII v", "i i bVII i", "IV i IV v", "bIII bIII bVII i"
    al = "i IV " + " ".join([ca, ca2, cb, cb2]) + " IV i"
    s.chords(0, al, "strings", .016, att=.6, rel=.9, bass=.033)
    s.chords(10, cb + " " + cb2, "aah", .026, att=.6, rel=1.0)
    s.arp(0, al, (0, 2, 3, 4, 2, 5, 4, 3, 2, 1), inst="lyre", gain=.15, oct=0)
    s.arp(10, cb + " " + cb2, (3, None, None, 4, None, None, 5, None, 4, None), inst="lyre", gain=.10)
    s.bass(0, al, "lyre", (0, 3), .20)
    k = dict(glide=.07, attack=.045, vib=12, dip=.3)
    s.pick(0, "S':2 n:1 P:2 | D:2 n:1 D:1 m:1", "lyre", 1, .17, .2)
    s.play(2, A, "reed", gain=.29, pan=.12, **k)                       # the right pipe has the tune,
    s.play(2, "S:5 | n,:5 | g:3 S:2 | P,:4 -:1", "reed", gain=.12, pan=-.3, **k)       # the left one holds it up
    s.play(6, A2, "reed", gain=.29, pan=.12, **k)
    s.play(6, "S:3 S:2 | g:3 g:2 | R:3 n,:2 | S:4 -:1", "reed", gain=.12, pan=-.3, **k)
    s.pick(6, A2, "lyre", 1, .13, .35)
    s.play(10, B, "flute", gain=.28, **k)
    s.play(10, "D:3 P:2 | g:3 S:2 | S:2 g:1 m:2 | n,:4 -:1", "reed", gain=.11, pan=-.3, **k)
    s.play(14, B2, "reed", gain=.29, pan=.12, **k)
    s.play(14, "g:3 m:2 | g:3 S:2 | n,:3 P,:2 | S:4 -:1", "reed", gain=.12, pan=-.3, **k)
    s.sing(14, B2, "ooh", 4, 1, .15)
    s.pick(18, "D:1 S':1 D:1 P:1 m:1 | g:1 m:1 R:1 S:2", "lyre", 1, .17, .2)
    lib = {"D": (lambda: s.v.frame("dum"), 1.3, 0), "t": (lambda: s.v.frame("tek"), .55, .35), "c": (s.v.manjira, .22, .5), "s": (s.v.shaker, .6, -.4)}
    s.knock(2, 16, "D . . . t . D . t .", lib, .5, .15)
    s.knock(6, 12, "c . s . s . c . s .", lib, .5, .13)
    s.gliss(9, 3, "S R g m P D n S'", .9, "lyre", .08)
    s.gliss(17, 3, "S' n D P m g R S", .9, "lyre", .07)
    for b, n in ((0, "S'"), (10, "S'"), (14, "n")):
        s.bell(b, 0, n, .03, 1, -.4)
    return s.done()

def shore_dj():         # Djolimara, the City of Clay: twelve quick steps; kora thumbs and fingers, two balafons between them
    s = Song("shore_dj", 174.61, 320, 26, 12, scale="SRGmPDN", rt=1.9)
    A = "P:3 D:1 P:2 ^G:4 R:2 | G:3 P:3 ^R:5 -:1 | D:3 S':1 D:2 P:4 G:2 | R:3 G:3 S:5 -:1"
    B = "^S':3 R':1 S':2 D:4 P:2 | D:3 S':3 ^P:5 -:1 | m:3 G:1 m:2 D:4 P:2 | G:3 R:3 S:5 -:1"
    ca, cb = "I V IV I", "vi I IV I"
    al = " ".join(["I IV", "I IV", ca, ca, cb, ca, cb, "IV I"])
    s.chords(0, al, "strings", .012, att=.4, rel=.7, bass=.028)
    for b, c in enumerate(al.split()):
        ns = [pitch(n) * s.sa for n in CH[c].split()]
        r = ns[0] if ns[0] <= s.sa * 1.01 else ns[0] / 2
        hand = lambda pat, inst, gain, pan: [s.m.add("pluck", getattr(s.v, inst)(f), s.at(b, q) + s.hum(.004), gain * a * s.rng.uniform(.85, 1.08), pan)
                                             for q, f, a in pat]
        hand([(0, r / 2, 1.2), (5, r, .8), (6, r * .75, 1), (9, r, .8)], "kora", .19, -.2)                                      # left thumb
        hand([(2, ns[1], .9), (4, ns[2], .8), (8, ns[1], .9), (11, ns[2], .8)] if b % 2 == 0 else
             [(1, ns[2], .8), (3, ns[1], .9), (7, ns[2], .8), (10, ns[1], .9)], "kora", .17, .1)                                # right thumb
        hand([(3, ns[0] * 2, .8), (7, ns[2], .6), (10, ns[1] * 2, .7)], "kora", .13, .35)                                       # finger
        if b >= 2:
            hand([(0, ns[0], 1), (2, ns[2], .7), (3, ns[1], .9), (6, ns[0], 1), (8, ns[2], .7), (9, ns[1], .9)], "balafon", .085, -.55)
        if b >= 4:
            hand([(1, ns[1] * 2, .8), (4, ns[0] * 2, .9), (7, ns[1] * 2, .8), (10, ns[2], .9), (11, ns[0] * 2, .6)], "balafon", .060, .6)
    s.pick(4, A, "kora", 1, .23)
    s.pick(8, A, "balafon", 1, .20, .15)
    s.play(8, A, "flute", gain=.24, glide=.08, attack=.05)
    s.pick(12, B, "kora", 1, .23)
    s.sing(12, B, "aah", 4, 1, .28)
    run = "S'':1 N':1 D':1 P':1 D':1 P':1 G':1 R':1 G':1 R':1 S':1 D:1 | P:2 D:1 S':3 R':5 -:1"        # the kora player lets his fingers run
    s.pick(16, run, "kora", 1, .23, .1)
    s.pick(18, "P':1 m':1 G':1 R':1 S':1 D:1 S':1 D:1 P:1 m:1 P:1 G:1 | R:1 G:1 P:1 G:3 S:5 -:1", "kora", 1, .23, .1)
    s.sing(17, "-:6 G:3 R:3", "ooh", 3, 1, .18)
    s.sing(19, "R:3 G:3 S:5 -:1", "ooh", 3, 1, .18)
    s.sing(20, B, "aah", 6, 1, .30)
    s.sing(20, "G:6 S:4 S:2 | m:3 D:3 G:5 -:1 | D,:6 m:4 S:2 | S:3 N,:3 S:5 -:1", "ooh", 4, 1, .20)
    s.play(20, B, "flute", gain=.18, pan=.2, glide=.08, attack=.05)
    s.pick(20, B, "balafon", 1, .13, .15)
    s.pick(24, "D:2 P:1 m:3 G:2 R:1 D,:3 | S:6 -:6", "kora", 1, .19)
    cal = {"D": (lambda: s.v.frame("dum"), 1.4, 0), "k": (s.v.rim, .5, .4), "s": (s.v.shells, .8, -.5)}
    s.knock(2, 24, "D . . k . . D . k . . .", cal, 1, .13)
    s.knock(8, 16, "s . s s . s s . s s . s", cal, 1, .10)
    return s.done()

def shore_at():         # Atlanco, the Lake of Gardens: clay flutes in pairs, log drum, shells, wooden bars; three against two
    s = Song("shore_at", 146.83, 190, 32, 6, scale="SgmPn", rt=3.0)
    A = "S:2 g:1 m:3 | P:2 m:1 ^g:3 | m:1 P:1 n:1 P:3 | m:5 -:1 | S:2 g:1 m:3 | P:2 n:1 ^S':3 | n:1 P:1 m:1 g:2 n,:1 | S:5 -:1"
    Al = "S:3 S:3 | g:3 S:3 | g:2 m:1 g:3 | n,:5 -:1 | S:3 S:3 | g:2 P:1 g:3 | m:1 g:1 n,:1 S:2 P,:1 | S:5 -:1"
    B = "^S':3 n:1 P:2 | n:3 P:3 | m:1 P:1 n:1 S':2 n:1 | ^P:5 -:1 | g':2 S':1 n:3 | S':2 n:1 P:3 | m:1 g:1 m:1 P:2 g:1 | S:5 -:1"
    ca, cb = "i bIII bIII bVII i bIII bVII i", "i bIII bVII v bIII i bVII i"
    al = "i i bIII bVII " + " ".join([ca, cb, ca]) + " bIII bVII i i"
    s.chords(0, al, "strings", .015, att=.7, rel=1.0, bass=.033)
    s.chords(12, cb, "ooh", .028, att=.6, rel=1.0)
    s.arp(0, al, (0, 2, 3, 4, 3, 2), step=1, inst="wood", gain=.20, oct=0)               # one player in twos,
    s.arp(2, "bIII bVII " + " ".join([ca, cb, ca]) + " bIII bVII i", (3, None, 5, None, 4, None), step=1, inst="wood", gain=.11, oct=2)      # one in threes
    s.bass(0, al, "wood", (0, 3), .20, .85)
    k = dict(glide=.08, attack=.05, vib=11, dip=.35)
    s.play(4, A, "clay", gain=.30, **k)
    s.play(12, B, "clay", gain=.28, **k)
    s.pick(12, B, "wood", 1, .11, -.35)
    s.play(20, A, "clay", gain=.25, pan=.3, **k)
    s.play(20, Al, "clay", gain=.16, pan=-.35, **k)
    s.sing(20, Al, "ooh", 5, 1, .12)
    s.play(28, "P:3 m:3 | n,:2 g:1 m:3 | g:2 n,:1 S:3 | -:6", "clay", gain=.22, pan=.2, **k)
    lib = {"L": (lambda: s.v.log(s.sa * .75), 1.2, -.15), "H": (lambda: s.v.log(s.sa), .9, .2), "D": (lambda: s.v.frame("dum"), 1.3, 0),
           "s": (s.v.shells, 1, .5), "z": (s.v.shells, .7, -.5)}
    s.knock(0, 32, "L . H L H . | L . H . H .", lib, 1, .19)
    s.knock(4, 24, "D . . . . . | D . . D . .", lib, 1, .14)
    s.knock(2, 28, "s . z . s . | s . . z . z", lib, 1, .15)
    s.gliss(11, 3, "S g m P n S' g'", .8, "wood", .08)
    s.gliss(19, 3, "g' S' n P m g S", .8, "wood", .08)
    for b, n in ((0, "S'"), (12, "S'"), (20, "g'"), (28, "g")):
        s.bell(b, 0, n, .028, 1, .4)
    return s.done()

def shore_hr():         # Hrafnvik, the Winter Fjord: bowed lyre over its own open strings, low voices, a wooden flute; frost outside, fire within
    s = Song("shore_hr", 110.0, 72, 24, 3, scale="SRgmPdn", rt=3.6)
    A = "S:1 R:.5 g:.5 R:1 | ^P:2 m:1 | g:1 R:.5 g:.5 S:1 | n,:2 -:1 | S:1 R:.5 g:.5 m:1 | ^P:2 n:1 | m:1 g:.5 R:.5 n,:1 | S:2.5 -:.5"
    B = "^S':2 n:1 | d:1 P:2 | m:1 P:.5 d:.5 P:1 | ^g:2 -:1 | g:1 m:.5 P:.5 d:1 | P:2 m:1 | g:1 R:1 n,:1 | S:2.5 -:.5"
    low = "S:2 S:1 | g:2 S:1 | g:1 S:2 | P,:2 -:1 | S:2 S:1 | g:2 g:1 | n,:2 P,:1 | S:2.5 -:.5"
    ca, cb = "i bIII i bVII i bIII bVII i", "i v iv bIII bVI v bVII i"
    al = ca + " " + cb + " " + ca
    s.chords(0, al, "strings", .014, att=1.0, rel=1.4, bass=.036, oct=1)
    for b in range(0, 24):                              # open strings: the bow turns with every bar
        for f, g, p in ((1, .050, -.3), (1.5, .034, .3)):
            s.m.pads("hair", f * s.sa, s.at(b) - .10, 3 * s.beat, g, att=.35, rel=.45, voices=2, det=3, vib=.0015)
    s.arp(0, al, (0, 2, 3, 4, 3, 2), inst="lyre", gain=.18, oct=1)          # the fire
    s.bass(0, al, "lyre", (0,), .20, 1.05)
    k = dict(glide=.09, attack=.10, vib=9, dip=.3)
    s.play(0, A, "hair", "hair", 1, .19, .1, **k)
    s.play(8, B, "flute", gain=.27, **k)
    s.sing(8, "S:3 | d,:1 P,:2 | m,:2 P,:1 | g:2 -:1 | g:2 d,:1 | P,:3 | n,:2 n,:1 | S:2.5 -:.5", "low", 4, 1, .20, .03, **k)
    s.sing(8, "S:3 | d,:1 P,:2 | m,:2 P,:1 | g:2 -:1 | g:2 d,:1 | P,:3 | n,:2 n,:1 | S:2.5 -:.5", "ooh", 4, 1, .18, .03, **k)
    s.sing(16, A, "low", 5, 1, .15, .03, **k)
    s.sing(16, A, "ooh", 5, 1, .18, .03, **k)
    s.sing(16, low, "low", 3, 0, .17, .03, **k)
    s.play(16, A, "hair", "hair", 1, .075, .3, **k)
    s.play(16, A, "flute", oct=2, gain=.16, pan=-.2, **k)
    lib = {"D": (lambda: s.v.frame("dum"), 1.4, 0), "t": (lambda: s.v.frame("tek"), .5, .3)}
    s.knock(4, 20, "D . . . t . | D . . . . .", lib, .5, .14)
    for b, q, n in ((0, 0, "S'"), (3, 1, "R'"), (7, 1, "P"), (8, 0, "S'"), (11, 1, "g'"), (15, 1, "P"), (16, 0, "S'"), (19, 1, "R'"), (23, 1, "g'")):
        s.bell(b, q, n, .030, 2, (-.6, .5, .1)[b % 3], 5)
    return s.done()

def voyage():           # the open sea: the river's three beats and its first four notes, now with an oar stroke to the bar and a wider sky
    s = Song("voyage", 185.0, 84, 28, 3, scale="SRGmPDn", rt=3.4)
    A = "G:1 P:1.5 D:.5 | ^S':3 | R':1 S':1 D:1 | ^P:3 | G:1 P:1.5 D:.5 | ^S':2 R':1 | G':1 R':.5 S':.5 D:1 | S':2.5 -:.5"
    B = "m:1 D:1 S':1 | ^R':2 S':1 | D:1 S':.5 D:.5 P:1 | ^G:3 | m:1 D:1 S':1 | ^G':2 R':1 | S':1 D:1 P:1 | R':2.5 -:.5"
    lowA = "S:1 G:2 | m:3 | D:2 m:1 | R:3 | S:1 G:2 | G:2 D:1 | S':1 m:2 | G:2.5 -:.5"
    ca, cb = "I IV vi V I vi IV I", "IV V vi I IV vi IV V"
    al = "I I IV V " + " ".join([ca, cb, ca])
    s.drone("P, S S S,", 1.5, .055)
    s.chords(0, al, "strings", .020, att=.6, rel=.9, bass=.048)
    s.chords(12, cb, "ooh", .032, att=.7, rel=1.0)
    s.chords(20, ca, "aah", .030, att=.5, rel=.9)
    s.arp(0, al, (0, 2, 3, 4, 5, 4), gain=.09, oct=0)
    s.arp(12, cb + " " + ca, (5, 4, 3, 2, 3, 4), gain=.06, inst="harp")
    k = dict(glide=.12, attack=.07)
    s.melody(4, A, "flute", 1, .26, **k)
    s.melody(12, B, "lead", 1, .12)
    s.melody(12, B, "flute", 1, .21, .2, **k)
    s.sing(20, A, "aah", 6, 1, .19, .025)
    s.sing(20, lowA, "ooh", 4, 1, .13, .025)
    s.melody(20, A, "lead", 1, .11)
    s.melody(20, A, "flute", 1, .18, .2, **k)
    lib = {"O": (s.v.oar, .9, -.35), "o": (s.v.oar, .8, .35), "L": (lambda: s.v.log(s.sa * .5), .55, .3), "D": (lambda: s.v.dhol(62, 1.3, .3), 1.2, 0),
           "t": (lambda: s.v.frame("tek"), .4, -.3), "s": (s.v.shaker, .6, .5)}
    s.knock(0, 28, "D . . . L . | D . . . L t", lib, .5, .15)         # pull ... and lift
    s.knock(0, 28, "O . . . . . | o . . . . .", lib, .5, .11)
    s.knock(12, 16, "s . . s . s", lib, .5, .11)
    s.gliss(3, 1, "P, D, R G P D R'", 1.1, "santoor", .06)
    s.gliss(19, 1, "R G P D R' G' P'", 1.1, "santoor", .06)
    s.swell(20, 3.0, .05)
    for b, n in ((0, "S"), (4, "S'"), (12, "m"), (20, "S'")):
        s.bell(b, 0, n, .045, 1, .4)
    return s.done()

def svarga():
    s = Song("svarga", 164.81, 96, 28, 4, scale="SRGPN", rt=3.6)
    A = "S:1 R:.5 G:.5 ^P:2 | N:1 P:1 G:2 | R:.5 G:.5 P:1 N:1 S':1 | ^R':3 -:1 | R':.5 S':.5 N:1 P:2 | G:1 P:1 R:2 | G:.5 R:.5 N,:1 R:1 G:1 | S:3 -:1"
    B = "P:1 N:1 ^R':2 | S':1.5 N:.5 P:2 | G:1 P:1 N:1 S':1 | ^R':3 -:1 | G':2 R':1 S':1 | N:1.5 R':.5 P:2 | G:1 R:1 G:.5 P:.5 R:1 | S:3 -:1"
    ca, cb = "I iii I V iii V V I", "V vi iii V vi V IV I"
    al = "I IV I V " + ca + " " + cb + " " + ca
    s.drone("P, S S S,", 2, .07)
    s.chords(0, al, "aah", .032, oct=1, att=.6, rel=.9)
    s.chords(0, al, "strings", .017, oct=0, att=.4, rel=.8, bass=.04)
    s.arp(0, al, (0, 1, 2, 3, 4, 5, 4, 3, 2, 3, 4, 5, 6, 5, 4, 2), step=.25, inst="harp", gain=.085)
    s.melody(4, A, "flute", 1, .24)
    s.melody(12, B, "flute", 1, .24)
    s.melody(20, A, "lead", 1, .12)
    s.melody(20, A, "flute", 1, .20, .2)
    s.beats(4, 24, "c . s . c . s s", gain=.15)
    s.beats(12, 16, "dha . na na tin . na ke", gain=.12)
    for b in range(0, 28, 2):
        s.bell(b, 0, ("S'", "P", "R'", "N")[b // 2 % 4], .06, 1, (-.5, .5)[b // 2 % 2], 4)
        s.bell(b + 1, 2, ("G'", "S'", "P'", "R'")[b // 2 % 4], .035, 1, (.6, -.6)[b // 2 % 2], 3)
    s.gliss(3, 2, "S R G P N S' R' G' P' N'", 1.1, "harp", .10)
    s.gliss(19, 2, "S R G P N S' R' G' P' N'", 1.1, "harp", .10)
    return s.done()

def battle():
    s = Song("battle", 146.83, 132, 36, 4, scale="SRgmPdN", rt=2.0)
    A = """S:1 g:.5 m:.5 ^P:2 | d:.5 P:.5 m:.5 g:.5 m:2 | g:1 m:.5 g:.5 R:1 N,:1 | S:1 R:.5 g:.5 R:2 |
           S:1 g:.5 m:.5 P:1 S':1 | N:.5 S':.5 N:.5 d:.5 ^P:2 | m:.5 P:.5 d:.5 P:.5 m:.5 g:.5 R:1 | S:3 -:1"""
    B = """^S':2 R':.5 S':.5 N:1 | d:2 P:2 | m:1 P:1 d:1 N:1 | S':3 -:1 |
           g':1 R':.5 S':.5 R':1 N:1 | S':1 d:1 P:2 | m:.5 g:.5 m:.5 P:.5 d:1 N:1 | S':3 -:1"""
    ca, cb = "i iv V V i V iv i", "i bVI iv i V bVI V i"
    al = "i i bVI V " + ca + " " + ca + " " + cb + " " + ca
    # galloping low strings
    for b, c in enumerate(al.split()):
        r = pitch(CH[c].split()[0])
        while r >= .99: r /= 2
        r2 = 2 * r if c != "V" else r
        for j, x in enumerate((r, None, r, r, r2, None, r, r, r, None, r, r, r2, r, r * 1.5, r2)):
            if x is None: continue
            t = tt(.13)
            y = s.v.bowed(np.full(len(t), x * 2 * s.sa), edges(np.exp(-t / .09), .004, .04), 3)
            s.m.add("strings", y, s.at(b, j * .25), .17 * (1.3 if j % 4 == 0 else .9), .5 * (-1) ** j)
    s.chords(0, al, "low", .05, oct=-1, att=.08, rel=.2, voices=3)
    s.chords(12, ca + " " + cb + " " + ca, "strings", .030, att=.12, rel=.3)
    s.chords(20, cb + " " + ca, "aah", .055, att=.15, rel=.4)
    s.melody(4, A, "flute", 1, .36, glide=.05, attack=.04)
    s.melody(12, A, "lead", 1, .22)
    s.melody(12, A, "flute", 1, .22, .2, glide=.05, attack=.04)
    s.melody(20, B, "flute", 1, .30, glide=.05, attack=.04)
    s.melody(20, B, "lead", 1, .17)
    s.melody(28, A, "lead", 1, .24)
    s.melody(28, A, "lead", 0, .16)
    s.melody(28, A, "flute", 1, .26, .2, glide=.05, attack=.04)
    s.beats(0, 36, "D . . d . . D . d . D . d . t t", step=.25, gain=.30, bus="tabla", skip=(3, 11, 19, 27, 35))
    s.beats(4, 32, "dha ke na na dhin ke na na tin ke na na dha dhin na ke", step=.25, gain=.17)
    s.beats(4, 32, ". . r . . . r . . . r . . r r .", step=.25, gain=.18)
    s.beats(12, 24, "c . s . c . s . c . s . c s c s", step=.25, gain=.13)
    for b in (3, 11, 19, 27, 35):
        s.beats(b, 1, "D . d d D . d d t t d d t+D t+d t+D d+D", step=.25, gain=.32)
    for b in (0, 4, 12, 20, 28):
        s.swell(b, 1.8, .13)
        s.bell(b, 0, "S", .08, 1, .3, 4)
    return s.done(-17.0, .58, .8)

def boss():
    s = Song("boss", 130.81, 84, 24, 4, scale="SrGmPdN", rt=3.2)
    T = """S:2 r:1 S:1 | G:1.5 m:.5 r:2 | S:1 r:1 G:1 m:1 | P:3 -:1 |
           d:2 P:1 m:1 | G:1 m:1 r:2 | G:.5 m:.5 P:.5 m:.5 G:1 r:1 | S:3.5 -:.5"""
    ct = "S5 bII S5 S5 IVm bII IVm S5"
    al = "S5 bII S5 bII " + ct + " S5 bII S5 bII " + ct
    s.drone("S, S, r, S,", 1, .13)
    s.chords(0, al, "low", .075, oct=-1, att=.25, rel=.5, voices=4)
    s.chords(0, al, "ooh", .075, oct=-1, att=.5, rel=.7)
    s.chords(16, ct, "aah", .055, oct=0, att=.2, rel=.6)
    s.chords(4, ct, "strings", .02, oct=0, att=.4, rel=.5)
    s.melody(4, T, "lead", 0, .26)
    s.melody(4, T, "low", -1, .22)
    s.melody(12, "^S':2 N:1 d:1 | P:1 d:.5 P:.5 m:2 | G:1 m:1 d:1 N:1 | ^r':3 -:1", "flute", 1, .25, glide=.14, vib=26)
    s.melody(16, T, "lead", 1, .20)
    s.melody(16, T, "lead", 0, .20)
    s.melody(16, T, "low", -1, .24)
    s.beats(0, 24, "D! . . D . . D . . . D . d d D . | D! . . D . . D . . D . . d t d t", step=.25, gain=.34, skip=(15,))
    s.beats(15, 1, "D . D . d d D . d d t t D! d D! D!", step=.25, gain=.36)
    s.beats(4, 20, "ge . ke ke na . ke . ge ke . ke na ke na ke", step=.25, gain=.15)
    # restless low string figure
    for b in range(4, 24):
        for j, n in enumerate("S, S, r, S, S, G, r, S,".split()):
            t = tt(.24)
            s.m.add("strings", s.v.bowed(np.full(len(t), pitch(n) * s.sa), edges(np.exp(-t / .16), .006, .06), 3),
                    s.at(b, j * .5), .10, .4 * (-1) ** j)
    for b in (0, 4, 8, 12, 16, 20):
        s.bell(b, 0, "S,", .16, 0, -.2, 7)
        s.bell(b, 0, "r,", .05, 1, .3, 5)
    for b in (0, 4, 16):
        s.swell(b, 2.6, .14)
    return s.done(-17.0, 1.0, .8)

def awakening():
    s = Song("awakening", 146.83, 60, 13, 1, loop=False, tail=5.0, rt=4.2)
    m, v = s.m, s.v
    for i in range(12):
        m.add("tan", v.tanpura(s.sa * (0.75, 1, 1, .5)[i % 4]), i * .75, .10 + .008 * i, (-.3, .3)[i % 2])
    # IV - V - I, growing; the last chord is the light breaking
    for c, t, d, g in (("IV", .0, 3.4, .030), ("II", 3.4, 2.8, .040), ("V", 6.2, 2.9, .055), ("I", 9.1, 6.0, .085)):
        for n in CH[c].split():
            f = pitch(n) * s.sa
            a = 1.6 if t == 0 else (.12 if c == "I" else .7)
            m.pads("ooh", f, t, d, g * (.5 if c == "I" else 1.1), att=a, rel=1.2)
            m.pads("aah", f, t, d, g * (.2, .5, .9, 1.3)[("IV", "II", "V", "I").index(c)], att=a, rel=1.6)
            m.pads("strings", f, t, d, g * .55, att=a, rel=1.6)
            if c == "I":
                m.pads("aah", 2 * f, t, d - .5, g * .8, att=.25, rel=2.0)
                m.pads("strings", 2 * f, t, d - .5, g * .4, att=.2, rel=2.0)
        r = pitch(CH[c].split()[0]) * s.sa / 2
        m.pads("low", r if r < 130 else r / 2, t, d, g * 1.1, att=.3, rel=1.0, voices=3)
    s.melody(1, "P,:1.2 S:1.2 | R:1 M:1 D:.9 | N:1.4 R':1.6 | S':4.6", "flute", 1, .24, glide=.14)
    s.gliss(7, 1.1, "S G P N S' G' P' N' S'' G''", 1.0, "harp", .11, 0)
    s.gliss(9, .1, "S' G' P' S'' G'' P'' G'' S'' P' S'' G'' P''", 3.2, "santoor", .07, 0)
    for i in range(22):                                # drum roll into the peak
        m.add("big", v.dhol(56, 1.5), 9.1 - 3.2 * (1 - (i / 22) ** 1.15), .05 + .012 * i, 0)
    m.add("big", v.dhol(48, 2.0), 9.1, .7)
    m.add("big", v.swell(3.6).astype(F), 9.1 - 3.6, .22)
    m.add("big", v.swell(3.0, False).astype(F), 9.1, .16)
    for t, n, g in ((0, "S", .06), (3.4, "R", .07), (6.2, "P", .08), (9.1, "S'", .2), (9.1, "P", .13), (9.6, "G'", .10), (10.6, "P'", .08), (12, "S''", .06)):
        m.add("bell", v.bell(pitch(n) * s.sa * 2, 6), t, g, s.rng.uniform(-.5, .5))
    return s.done(-17.0)

def ending():
    s = Song("ending", 146.83, 84, 19, 4, loop=False, tail=5.7, rt=3.8)
    s.drone(gain=.12, bars=18)
    s.chords(0, THEME_B_CH, "aah", .065, att=.2, rel=.8)
    s.chords(0, THEME_B_CH, "strings", .042, att=.15, rel=.7, bass=.10)
    s.melody(0, THEME_B, "lead", 1, .20)
    s.melody(0, THEME_B, "flute", 1, .25, .15)
    s.arp(0, THEME_B_CH, (0, 1, 2, 3, 4, 5, 4, 2), gain=.09)
    s.beats(0, 8, "D+dha! . na dhin D+dha na d+tin na+d", gain=.26, skip=(7,))
    s.beats(7, 1, "D+dha . . . tin . na .", gain=.18)
    s.beats(0, 7, "c . c . c . c c", gain=.14)
    # the same land, at peace
    s.chords(8, THEME_A_CH, "ooh", .05, att=.7, rel=1.2, bass=.05)
    s.chords(8, THEME_A_CH, "strings", .018, att=.7, rel=1.2)
    s.arp(8, THEME_A_CH, (0, 2, 3, 4, 5, 4, 3, 2), inst="harp", gain=.12)
    s.melody(8, THEME_A, "flute", 1, .28, glide=.11)
    s.beats(8, 7, "dha . . na . . tin .", gain=.10)
    for bus, g in (("aah", .05), ("ooh", .05), ("strings", .03)):
        for n in "S, P, S G P S'".split():
            s.m.pads(bus, pitch(n) * s.sa, s.at(16), 9.5, g, att=1.2, rel=4)
    s.melody(16, "P:1 D:1 N:1 R':1 | ^S':7", "flute", 1, .22, glide=.14)
    s.gliss(17, 0, "S G P S' G' P' S'' G''", 1.8, "santoor", .09)
    for b, n in ((0, "S'"), (2, "P"), (4, "R'"), (6, "P"), (8, "S"), (12, "D"), (16, "P"), (17, "S'"), (18, "G'")):
        s.bell(b, 0, n, .12, pan=.35 if b % 4 else -.35)
    s.m.add("big", s.v.dhol(50, 2.0), 0, .6)
    s.m.add("big", s.v.swell(2.6, False).astype(F), 0, .14)
    s.m.add("big", s.v.dhol(50, 2.0), s.at(17), .25)
    return s.done(-17.5)

MUSIC = dict(title=title, vaikuntha=vaikuntha, earth=earth, svarga=svarga, kingdom=kingdom, festival=festival, river=river, boats=boats, fields=fields, table=table,
             shore_ke=shore_ke, shore_yu=shore_yu, shore_le=shore_le, shore_dj=shore_dj, shore_at=shore_at, shore_hr=shore_hr, voyage=voyage, battle=battle, boss=boss,
             animisha=animisha, blink=blink, flight=flight, dhvani=dhvani, answers=answers, sledge=sledge,
             awakening=awakening, ending=ending)
ONCE = {"awakening", "ending"}

# ------------------------------------------------------------------ sound effects (mono)
class Fx:
    """A short sound built from layers; every layer starts at a time in seconds."""
    def __init__(self, name, dur):
        self.rng = np.random.default_rng(seed_of(name))
        self.v, self.d = Voices(self.rng), dur
        self.y = np.zeros(int(dur * SR))

    def add(self, y, t=0.0, g=1.0):
        i = int(t * SR)
        m = min(len(y), len(self.y) - i)
        if m > 0:
            self.y[i:i + m] += g * np.asarray(y[:m], float)
        return self

    def whoosh(self, t, dur, f0, f1, g=1, bw=.7, peak=.4, f2=None):
        """Moving band of noise, f0 -> f1 (-> f2) Hz."""
        x = tt(dur)
        fc = np.exp(np.interp(x / dur, [0, peak, 1], np.log([f0, f1 if f2 else (f0 * f1) ** .5, f2 or f1])))
        e = np.interp(x / dur, [0, peak, 1], [0, 1, 0]) ** 1.5
        return self.add(edges(noise_band(self.rng, len(x), fc, bw * (f0 * f1) ** .5) * e, .002, .01), t, g * .8)

    def burst(self, t, dur, lo, hi, g=1, tau=.05):
        x = tt(dur)
        return self.add(edges(white(self.rng, len(x), bp(lo, hi)) * np.exp(-x / tau), .0008, dur / 4), t, g * .4)

    def tone(self, t, dur, f0, f1=None, g=1, tau=None, harm=(1,), att=.002, curve=1.0, vib=0, vr=6):
        """Gliding tone f0 -> f1 with harmonics."""
        x = tt(dur)
        f = f0 * ((f1 or f0) / f0) ** ((x / dur) ** curve) * (1 + vib * np.sin(TAU * vr * x))
        ph = TAU * np.cumsum(f) / SR
        y = sum(a * np.sin((k + 1) * ph) for k, a in enumerate(harm))
        e = np.exp(-x / tau) if tau else smooth(1 - x / dur)
        return self.add(edges(y * e, att, min(.05, dur / 4)), t, g)

    def boom(self, t, f=55, dur=1.0, g=1):
        return self.add(self.v.dhol(f, dur), t, g)

    def bell(self, t, f, g=1, dur=2.5):
        return self.add(self.v.bell(f, dur), t, g)

    def choir(self, t, dur, fs, g=1, att=.1, rel=.5, vowel=None):
        y = 0
        for f in fs:
            for a, _ in self.v.ensemble(f, dur, att, rel, voices=4):
                y = y + a
        return self.add(filt(y, vowel or AAH) * 1.6, t, g)

    def grains(self, t, dur, n, make, g=1, power=1.0):
        """n little sounds scattered over dur; make(rng, u) gives each."""
        for u in np.sort(self.rng.random(n)) ** power:
            self.add(make(self.rng, u), t + u * dur, g * self.rng.uniform(.4, 1))
        return self

    def crackle(self, t, dur, n, g=1):
        def one(r, u):
            x = tt(r.uniform(.004, .02))
            return edges(white(r, len(x), bp(500, 4500)) * np.exp(-x / .003), .0005, .002) * .5
        return self.grains(t, dur, n, one, g)

    def bubbles(self, t, dur, n, lo=350, hi=1400, g=1):
        def one(r, u):
            x = tt(r.uniform(.03, .09)); f = r.uniform(lo, hi)
            return edges(np.sin(TAU * np.cumsum(f * (1 + 6 * x)) / SR) * np.exp(-x / .025), .002, .01) * .4
        return self.grains(t, dur, n, one, g)

    def spark(self, t, dur, n, notes, base, g=1, power=1.0, up=False):
        """Glittering bells/harp drawn from a set of notes."""
        ns = [pitch(q) * base for q in notes.split()]
        def one(r, u):
            f = ns[min(len(ns) - 1, int(u * len(ns)))] if up else ns[r.integers(len(ns))]
            x = tt(.7)
            return edges((np.sin(TAU * f * x) + .3 * np.sin(TAU * 2.76 * f * x) * np.exp(-x / .05)) * np.exp(-x / .16), .001, .1) * .3
        return self.grains(t, dur, n, one, g, power)

    def out(self, wet=.2, rt=1.2, tone=9000, drive=0):
        y = self.y
        if drive:
            y = np.tanh(y * drive / (np.abs(y).max() + 1e-9))
        if wet:
            n = sf.next_fast_len(len(y) + int(rt * SR), True)
            t = tt(rt)
            ir = filt(self.rng.standard_normal(len(t)), bp(150, 4500)) * np.exp(-6.9 * t / rt) * smooth(t / .008)
            ir /= np.sqrt((ir ** 2).sum())
            y = (sf.irfft(sf.rfft(y, n) * (1 + wet * sf.rfft(ir, n)), n))[:len(y)]
        y = filt(np.concatenate([y, np.zeros(2048)]), mul(lp(tone, 2), hp(35, 1)))[:len(y)]
        # crisp start: drop silence in front, then a very short fade
        i = np.argmax(np.abs(y) > .02 * np.abs(y).max())
        y = edges(y[max(0, i - 30):], .0007, min(.12, self.d / 4))
        return y * (10 ** (-3 / 20) / np.abs(y).max())

SA = 293.66
SFX = {}
def fx(dur, **k):
    def deco(fn):
        name = fn.__name__
        def go():
            s = Fx(name, dur)
            fn(s)
            return s.out(**k)
        SFX[name] = go
        return fn
    return deco

@fx(.75, wet=.25)
def ring_throw(s):
    s.whoosh(0, .5, 700, 2600, 1, peak=.15, f2=900); s.tone(0, .6, 880, 1320, .25, .2, (1, .4, .2), vib=.03, vr=18); s.bell(0, 1174, .25, 1)
@fx(.6, wet=.2)
def ring_hit(s):
    s.bell(0, 1174, .7, 1.2); s.bell(0, 1761, .35, .8); s.burst(0, .08, 900, 5000, 1.2, .012); s.boom(0, 110, .3, .6)
@fx(.32, wet=.1)
def swing(s):
    s.whoosh(0, .28, 500, 2100, 1.2, peak=.35, f2=700); s.whoosh(0, .22, 250, 600, .6)
@fx(.35, wet=.12, drive=1.6)
def hit(s):
    s.boom(0, 95, .35, 1); s.burst(0, .1, 400, 3500, 1.4, .02); s.tone(0, .12, 420, 160, .5, .04)
@fx(.5, wet=.2, drive=1.4)
def hurt(s):
    s.boom(0, 70, .5, 1); s.tone(0, .4, 330, 175, .5, .15, (1, .6, .4, .2)); s.burst(0, .12, 250, 1800, 1, .03)
@fx(.42, wet=.15)
def dodge(s):
    s.whoosh(0, .36, 350, 1500, 1, peak=.25, f2=500); s.whoosh(.03, .3, 1500, 3500, .35, peak=.3, f2=1800)
@fx(.35, wet=.12)
def jump(s):
    s.whoosh(0, .28, 300, 1300, .8, peak=.5); s.tone(0, .22, 200, 430, .35, .1, (1, .3)); s.burst(0, .05, 150, 900, .6, .015)
@fx(.4, wet=.15)
def land(s):
    s.boom(0, 72, .4, 1); s.burst(0, .16, 120, 1200, .9, .035); s.crackle(.02, .15, 10, .4)
@fx(1.5, wet=.5, rt=1.8)
def foe_dissolve(s):
    s.whoosh(0, 1.1, 350, 2400, .7, peak=.2); s.tone(0, .5, 140, 60, .5, .2)
    s.spark(.1, 1.0, 26, "S G P N S' R' G' P' S''", SA * 2, .8, .8, True); s.choir(.1, .7, (SA, SA * 1.25, SA * 1.5), .35, .3, .5)
@fx(1.3, wet=.35, drive=1.3)
def foe_spawn(s):
    s.tone(0, 1.1, 58, 98, .8, .7, (1, .6, .5, .3, .2), vib=.04, vr=11); s.whoosh(0, 1.1, 180, 700, 1, peak=.7); s.crackle(.1, .9, 45, .8); s.burst(0, .2, 150, 900, .8, .05)
@fx(2.3, wet=.4, rt=1.8, drive=2.2)
def boss_roar(s):
    x = tt(2.0); e = env(x, [(0, .5), (.12, 1), (.9, .85), (2.0, 0)])
    f = env(x, [(0, 62), (.35, 98), (1.0, 84), (2.0, 46)]) * (1 + .05 * white(s.rng, len(x), lp(18, 2)))
    y = sum(osc_saw(f * d, len(x), s.rng.uniform()) for d in (1, 1.012, .5, 1.49))
    y = y * (1 + .6 * np.clip(white(s.rng, len(x), lp(55, 2)), -1.5, 1.5)) + 1.4 * white(s.rng, len(x), bp(120, 1500))
    s.add(edges(filt(y, mul(peaks([(230, 160, 1), (520, 220, .9), (1050, 350, .5)], .06), lp(2800))) * e, .004, .2)); s.boom(0, 45, 1.2, .7)
@fx(1.8, wet=.35, rt=1.6, drive=1.8)
def boss_slam(s):
    s.boom(0, 40, 1.7, 1.4); s.boom(.01, 62, 1.0, .8); s.burst(0, .5, 90, 2500, 1.6, .09); s.crackle(.06, .8, 70, .9); s.burst(.05, 1.1, 60, 500, .8, .35)
@fx(1.6, wet=.35, rt=1.6)
def heart_hurt(s):
    for t, g in ((0, 1), (.5, .8)):
        s.bell(t, 440, g, 2.4); s.bell(t, 440 * 16 / 15, g * .55, 2.0); s.boom(t, 70, .5, .7 * g)
@fx(2.4, wet=.45, rt=2.0)
def wave_start(s):
    for t, d, f in ((0, .55, SA / 2), (.5, 1.7, SA * .75)):
        x = tt(d); e = env(x, [(0, 0), (.05, 1), (d * .6, .9), (d, 0)])
        y = sum(osc_saw(f * c * (1 + .02 * np.exp(-x / .04) * -1 + .003 * np.sin(TAU * 5 * x)), len(x), s.rng.uniform()) for c in (1, 1.004, .996))
        s.add(filt(y * e, mul(lp(900, 1), lp(3200, 2), peaks([(450, 300, .8)], .6))), t, .5)
        s.boom(t, 60, 1.0, .9)
@fx(3.0, wet=.5, rt=2.2)
def wave_clear(s):
    for i, n in enumerate("S G P S' G'".split()): s.bell(i * .085, pitch(n) * SA * 2, .6 - .06 * i, 4.5)
    s.choir(0, 1.4, (SA, SA * 1.25, SA * 1.5), .45, .15, 1.0)
@fx(1.5, wet=.5, rt=1.8)
def form_change(s):
    s.whoosh(0, 1.0, 300, 3000, .9, peak=.4, f2=900); s.bell(0, SA * 2, .6, 2); s.whoosh(0, .3, 600, 2400, .7, peak=.1); s.spark(0, .8, 24, "S R G P N S' R' G' P' S''", SA * 2, .9, 1, True); s.bell(.45, SA * 4, .5, 2); s.choir(.1, .7, (SA, SA * 1.5, SA * 2), .5, .3, .5); s.burst(0, .1, 600, 3000, .3, .03)
@fx(3.2, wet=.55, rt=2.4)
def awaken(s):
    s.boom(0, 52, 1.4, 1); s.bell(0, SA * 2, 1, 5); s.bell(0, SA * 3, .6, 4); s.bell(.12, SA * 4, .5, 4)
    s.choir(0, 1.9, (SA, SA * 1.25, SA * 1.5, SA * 2, SA * 2.5), .9, .06, 1.1); s.spark(.05, 1.6, 26, "S' G' P' S'' G'' P''", SA, .5); s.whoosh(0, 1.2, 600, 3500, .35, peak=.1)
@fx(1.4, wet=.45, rt=1.6)
def heal(s):
    for i, n in enumerate("S G P S'".split()): s.add(s.v.harp(pitch(n) * SA * 2), i * .1, .6); s.add(s.v.flute(np.full(int(.5 * SR), pitch(n) * SA), edges(np.ones(int(.5 * SR)), .06, .3)), i * .1, .25)
    s.spark(.3, .8, 12, "G' P' S''", SA * 2, .4)
@fx(.14, wet=0)
def ui_move(s):
    s.add(s.v.harp(SA * 3, .5), 0, 1); s.burst(0, .02, 900, 4000, .25, .004)
@fx(.55, wet=.25)
def ui_select(s):
    s.add(s.v.santoor(SA * 2, 1.0), 0, .8); s.add(s.v.santoor(SA * 3, 1.0), .07, .9); s.bell(.07, SA * 4, .3, 1.2)
@fx(3.4, wet=.45, rt=2.2)
def gate_open(s):
    x = tt(2.2); s.add(edges(white(s.rng, len(x), bp(50, 420)) * (.6 + .4 * white(s.rng, len(x), lp(14))) * env(x, [(0, .4), (.3, 1), (1.7, .8), (2.2, 0)]), .004, .1), 0, .35)
    s.boom(0, 48, 1.4, 1); s.tone(.1, 1.9, 92, 118, .22, None, (1, .7, .5, .4, .2), vib=.02, vr=7); s.boom(2.0, 44, 1.3, .9)
    s.choir(.7, 1.6, (SA / 2, SA * .75, SA, SA * 1.25), .55, .8, 1.0); s.bell(2.0, SA * 2, .5, 3)
@fx(.45, wet=.12)
def wing_flap(s):
    s.whoosh(0, .22, 200, 900, 1.2, peak=.3, f2=250); s.whoosh(.16, .24, 160, 500, .7); s.burst(0, .1, 120, 500, .8, .03); s.crackle(.02, .14, 8, .25)
@fx(3.2, wet=.4, rt=2.4, drive=1.7)
def thunder(s):
    s.burst(0, .3, 300, 5000, 1.8, .035); s.burst(.05, .25, 200, 3500, 1.3, .05); s.boom(0, 42, 1.8, 1.2)
    x = tt(3.0); s.add(edges(white(s.rng, len(x), bp(35, 260)) * (.55 + .45 * np.abs(white(s.rng, len(x), lp(5)))) * np.exp(-x / .9), .01, .5), .04, .6)

# --- one for each power kind
@fx(1.6, wet=.45, rt=1.6)
def pow_nova(s):
    s.boom(0, 58, 1.0, 1); s.whoosh(0, 1.0, 350, 2600, 1.1, peak=.12, f2=500); s.bell(0, SA * 2, .6, 3); s.choir(0, .6, (SA, SA * 1.5, SA * 2), .5, .05, .6); s.crackle(.05, .7, 30, .5)
@fx(1.5, wet=.25)
def pow_roots(s):
    s.boom(0, 66, .7, .8); s.tone(0, 1.1, 70, 165, .45, None, (1, .8, .6, .5, .3), vib=.05, vr=13); s.crackle(0, 1.2, 110, 1.2); s.whoosh(.05, 1.1, 180, 800, .8, peak=.6)
@fx(.8, wet=.3)
def pow_dash(s):
    s.whoosh(0, .55, 400, 3000, 1.2, peak=.2, f2=700)
    for i in range(3): s.boom(i * .09, 120 + 15 * i, .22, .5)
    s.spark(.05, .4, 8, "S G P S'", SA * 4, .5, 1, True)
@fx(2.0, wet=.3)
def pow_wave(s):
    x = tt(1.9); e = env(x, [(0, .25), (.55, 1), (1.0, .7), (1.9, 0)])
    s.add(edges(white(s.rng, len(x), bp(250, 2600, 1)) * e * (1 + .25 * white(s.rng, len(x), lp(16))), .004, .3), 0, .35); s.whoosh(0, 1.7, 220, 1500, 1.3, peak=.4, f2=300); s.boom(.5, 50, 1.0, .8); s.bubbles(.2, 1.5, 60, g=.5); s.burst(0, .5, 250, 2600, 1.1, .12); s.boom(0, 64, .6, .6)
@fx(1.3, wet=.3)
def pow_dive(s):
    s.tone(0, .55, 1900, 520, .35, None, (1, .3), curve=1.4, vib=.01, vr=22); s.whoosh(0, .6, 2800, 600, 1, peak=.75); s.boom(.55, 55, .8, 1.3); s.burst(.55, .3, 200, 3200, 1.2, .06)
@fx(2.4, wet=.4, rt=1.8)
def pow_rain(s):
    x = tt(2.3); s.add(edges(white(s.rng, len(x), bp(1200, 5000, 1)) * env(x, [(0, .3), (.5, 1), (1.5, .8), (2.3, 0)]), .004, .3), 0, .12)
    s.bubbles(0, 2.0, 150, 700, 2600, .7); s.spark(0, 1.8, 14, "S G P D S'", SA * 2, .8); s.burst(0, 1.2, 45, 200, .4, .5)
@fx(1.7, wet=.3, drive=1.5)
def pow_furrow(s):
    s.boom(0, 48, 1.1, 1.1); s.whoosh(0, 1.4, 160, 1100, 1.2, peak=.35, f2=400); s.crackle(0, 1.5, 150, 1.4); s.burst(0, 1.4, 70, 450, 1.1, .5)
@fx(1.1, wet=.3)
def pow_turret(s):
    for i, n in enumerate("S G P".split()): s.tone(i * .13, .28, pitch(n) * SA * .8, pitch(n) * SA * 1.6, .6, .12, (1, .4, .15)); s.burst(i * .13, .07, 300, 2200, .7, .015)
    s.spark(.35, .5, 8, "S' G' P'", SA * 2, .6); s.crackle(0, .5, 25, .5)
@fx(2.2, wet=.5, rt=2.0)
def pow_heal(s):
    s.choir(0, 1.3, (SA, SA * 1.25, SA * 1.5, SA * 2), .7, .12, .7, OOH); s.bell(0, SA * 2, .5, 3)
    for i, n in enumerate("S G P S' G' P'".split()): s.add(s.v.harp(pitch(n) * SA * 2), i * .11, .5)
@fx(1.9, wet=.35, rt=1.6, drive=1.7)
def pow_slam(s):
    s.boom(0, 44, 1.7, 1.4); s.burst(0, .4, 100, 2200, 1.4, .08); s.burst(.03, 1.4, 50, 380, 1.1, .4); s.crackle(.1, 1.2, 60, 1)
@fx(1.2, wet=.2, drive=1.3)
def pow_charge(s):
    for i in range(6): s.boom(.13 * i * (1 - .04 * i), 72 + 5 * i, .3, .6 + .08 * i)
    s.whoosh(0, .95, 250, 1300, 1, peak=.8); s.boom(.75, 52, .45, 1.2); s.burst(.75, .2, 250, 2600, 1, .04)
@fx(.95, wet=.15)
def pow_flurry(s):
    for i in range(7): s.whoosh(i * .1, .14, 700, 2800 + 250 * (i % 3), 1, peak=.3, f2=1100); s.burst(i * .1 + .02, .05, 700, 4500, .8, .01)
    s.tone(0, .8, 95, 75, .35, .4, (1, .7, .6, .4), vib=.12, vr=27)
@fx(1.5, wet=.45, rt=1.6)
def pow_fan(s):
    for i in range(9): s.whoosh(i * .055, .16, 900 + 120 * i, 2400, .6, peak=.3)
    s.spark(0, .8, 22, "S R G P D S' R' G' P'", SA * 2, 1, 1, True); s.bell(.45, SA * 3, .4, 2)
@fx(1.6, wet=.5, rt=1.8)
def pow_orbs(s):
    for i, n in enumerate("S P S' G'".split()): s.tone(i * .14, .8, pitch(n) * SA * 2, None, .5, .28, (1, .05, .25), vib=.012, vr=7); s.whoosh(i * .14, .3, 600, 1600, .4)
    s.choir(0, .9, (SA, SA * 1.5), .35, .2, .5, OOH)
@fx(2.2, wet=.4, rt=2.0)
def pow_cone(s):
    x = tt(2.0); f = SA / 4
    y = sum(osc_saw(f * c * (1 + .004 * np.sin(TAU * 4.5 * x)), len(x), 0) for c in (1, 1.003, 2.001, 1.5))
    sweep = env(x, [(0, 0), (.6, 1), (2.0, .2)])
    s.add(edges((filt(y, OOH) * (1 - sweep) + filt(y, AAH) * sweep * 1.3) * env(x, [(0, .7), (.08, 1), (1.0, .8), (2.0, 0)]), .006, .2), 0, 1.2); s.add(s.v.tanpura(f * 2), 0, .4); s.boom(0, 55, 1.2, .7)
@fx(1.3, wet=.4)
def pow_shield(s):
    for f, g in ((SA * 4, .6), (SA * 5, .4), (SA * 6, .4), (SA * 2, .7)): s.bell(0, f, g, 2.2)
    s.tone(0, .9, 220, 330, .3, .4, (1, .5, .3)); s.burst(0, .06, 1200, 5500, .7, .012); s.boom(0, 85, .5, .7)
@fx(1.4, wet=.4)
def pow_beam(s):
    s.add(s.v.sitar(SA, .8), 0, .4); s.burst(0, .05, 500, 3500, .8, .01)
    for i, n in enumerate("S R G m P D N".split()): s.tone(.03 + i * .02, .95, pitch(n) * SA * 1.0, pitch(n) * SA * 2, .16, .5, (1, .4, .2), curve=.4)
    s.whoosh(0, .9, 900, 3600, .8, peak=.15, f2=1400)
@fx(1.3, wet=.4)
def pow_clones(s):
    for i in range(4): s.tone(i * .12, .45, SA * 2 * (1 + .01 * i), SA * 3, .4, .14, (1, .3, .2)); s.whoosh(i * .12, .25, 500, 2000, .6); s.bell(i * .12, SA * 4 * (1 + .006 * i), .3 - .04 * i, 1.4)
@fx(2.2, wet=.25)
def pow_tornado(s):
    x = tt(2.1); fc = 600 * 2 ** (.9 * np.sin(TAU * np.cumsum(1.4 + 1.6 * x) / SR)) * (1 + .3 * x)
    e = env(x, [(0, .35), (.5, 1), (1.4, .9), (2.1, 0)])
    s.add(edges(noise_band(s.rng, len(x), fc, 420) * e, .004, .2), 0, 1); s.add(edges(noise_band(s.rng, len(x), fc * .35, 200) * e, .004, .2), 0, .9); s.burst(0, 1.8, 50, 220, .6, .8)
@fx(1.8, wet=.45, rt=1.8)
def pow_freeze(s):
    s.whoosh(0, .9, 3800, 1200, .55, peak=.12); s.spark(0, 1.0, 45, "S G P N S' G'", SA * 4, 1, 1.4); s.crackle(0, .8, 60, .9); s.bell(0, SA * 6, .4, 1.5); s.bell(.25, SA * 5, .3, 1.6)
@fx(1.8, wet=.25, drive=1.3)
def pow_aura(s):
    s.whoosh(0, .8, 250, 1500, 1.3, peak=.18, f2=450); x = tt(1.7)
    s.add(edges(white(s.rng, len(x), bp(110, 1100, 1)) * (.6 + .4 * white(s.rng, len(x), lp(11))) * env(x, [(0, .5), (.2, 1), (1.7, 0)]), .003, .3), 0, .3); s.crackle(.05, 1.4, 90, 1.1); s.boom(0, 60, .8, .8)
@fx(2.3, wet=.45, rt=1.8)
def pow_meteor(s):
    s.bell(0, SA * 4, .6, 1.4); s.whoosh(0, .3, 900, 3000, .7, peak=.1)
    for i in range(4):
        t = i * .3; s.tone(t, .42, 2100 - 150 * i, 420, .22, None, (1, .3)); s.whoosh(t, .42, 2600, 500, .5, peak=.8); s.boom(t + .42, 58 - 3 * i, .8, 1); s.burst(t + .42, .2, 200, 3000, .8, .04); s.bell(t + .42, SA * (4, 5, 6, 8)[i], .3, 1.6)
@fx(2.4, wet=.5, rt=2.0)
def pow_slowtime(s):
    s.tone(0, 2.0, SA * 2, SA / 2, .45, .9, (1, .4, .25, .1), curve=.6); t, gap = 0, .1
    while t < 2.0: s.add(s.v.rim(), t, .8); s.bell(t, SA * 3, .16, .8); t += gap; gap *= 1.33
    s.whoosh(0, 2.0, 2200, 200, .7, peak=.1); s.boom(0, 46, 1.6, .7)
@fx(3.2, wet=.55, rt=2.4)
def pow_dawn(s):
    s.choir(0, 2.0, (SA / 2, SA, SA * 1.25, SA * 1.5, SA * 2, SA * 2.5, SA * 3), .9, .25, 1.0); s.boom(0, 46, 1.8, 1.2); s.bell(0, SA * 2, .8, 5); s.bell(.3, SA * 3, .5, 4)
    s.spark(.1, 1.8, 40, "S R G P D S' R' G' P' S''", SA * 2, .7, 1, True); s.whoosh(0, 2.0, 300, 3000, .8, peak=.3, f2=900)

# --- the Great Horn of Shikharapura
def horn_notes(s, notes):
    """One breath: [(seconds, Hz, loudness), ...] slurred into each other."""
    f, a = [], []
    for d, hz, g in notes:
        f.append(np.full(int(d * SR), np.log2(hz))); a.append(np.full(int(d * SR), g))
    f, a = (uniform_filter1d(np.concatenate(v), int(w * SR), mode="nearest") for v, w in ((f, .05), (a, .09)))
    t = np.arange(len(f)) / SR
    return s.v.horn(2 ** f, a * smooth(t / .13) * smooth((t[-1] - t) / .45))
def afar(fn, wait, soft, tail):
    """The far side of the valley: `wait` seconds of nothing in front, softer than the other effects, and a long fading end."""
    make = SFX[fn.__name__]
    def go():
        y = make() * soft
        n = int(tail * SR)
        y[-n:] *= smooth(np.linspace(1, 0, n))
        return np.concatenate([np.zeros(int(wait * SR)), y])
    SFX[fn.__name__] = go
@fx(3.1, wet=.25, rt=1.6)
def horn_call(s):
    s.add(horn_notes(s, [(.65, 123.47, .8), (1.0, 185.2, 1.0), (.95, 185.2, .85)]))
@fx(3.9, wet=1.8, rt=3.4, tone=850)
def horn_answer(s):
    s.add(horn_notes(s, [(.65, 123.47, .62), (1.35, 185.2, .75), (.55, 246.94, .5)]), 0, .8)
afar(horn_answer, .35, .5, 1.1)

# ------------------------------------------------------------------ ambience (stereo, circular)
AMB = {}
def amb(level):
    def deco(fn):
        name = fn.__name__
        def go():
            m = Mix(sf.next_fast_len(20 * SR) / SR, True, np.random.default_rng(seed_of(name)), 3.0)
            fn(m, V(m))
            return master(m.render({}, name), level, True, .6)
        AMB[name] = go
        return fn
    return deco

def loop_noise(m, curve, shape, bus="drum", gain=.1, wide=True):
    """Endless filtered noise with an amplitude curve that also loops."""
    b = m.b.setdefault(bus, np.zeros((2, m.N), F))
    for c in (0, 1):
        y = filt(m.rng.standard_normal(m.N).astype(F), curve)
        b[c] += gain * y / y.std() * (shape[c] if isinstance(shape, tuple) else shape)

def swells(m, k, sharp, ph=0.0):
    """k wave swells round the loop, quick rise and slow fall."""
    u = (np.arange(m.N) / m.N * k + ph + .12 * np.sin(TAU * np.arange(m.N) / m.N)) % 1
    return (.12 + np.where(u < .3, smooth(u / .3), smooth((1 - u) / .7) ** sharp)).astype(F)

@amb(-26)
def amb_vaikuntha(m, v):
    loop_noise(m, bp(90, 500, 1), (swells(m, 3, 1), swells(m, 3, 1, .12)), gain=.10)
    loop_noise(m, bp(500, 2200, 1), (swells(m, 3, 1.6, .9), swells(m, 3, 1.6, .02)), gain=.035)
    for n in ("S,", "P,", "S", "G"):
        for k in range(4):
            m.pads("ooh", pitch(n) * 261.6, k * 5, 5, .012, att=2, rel=2)
    for t, n, p in ((1.3, "S", -.6), (4.8, "P", .5), (8.6, "G", -.2), (12.1, "S'", .7), (16.7, "P", -.5)):
        m.add("bell", v.bell(pitch(n) * 523.25, 6), t, .045, p)

@amb(-28)
def amb_forest(m, v):
    r = m.rng
    x = np.arange(m.N) / m.N * TAU
    loop_noise(m, bp(700, 3800, 1), (.5 + .3 * np.sin(2 * x) + .15 * np.sin(5 * x + 1), .5 + .3 * np.sin(2 * x + .8) + .15 * np.sin(7 * x)), gain=.022)
    loop_noise(m, bp(80, 400, 1), 1.0, gain=.02)
    for b in range(7):                                  # birds: each has a call it repeats
        base, pan, n = r.uniform(1700, 3400), r.uniform(-.9, .9), r.integers(2, 6)
        shape = [(r.uniform(.85, 1.2), r.uniform(.8, 1.3), r.uniform(.06, .16)) for _ in range(n)]
        for t in np.sort(r.uniform(0, 20, r.integers(2, 4))):
            for a, z, d in shape:
                y = tt(d)
                f = base * (a + (z - a) * y / d) * (1 + .02 * np.sin(TAU * 32 * y))
                m.add("flute", (np.sin(TAU * np.cumsum(f) / SR) * np.sin(np.pi * y / d) ** 1.5).astype(F), t, .05 * r.uniform(.5, 1), pan)
                t += d + r.uniform(.02, .06)
    for t in (3.0, 9.4, 15.8):                          # a far dove
        for i, (f, d) in enumerate(((470, .25), (540, .5), (480, .45))):
            y = tt(d); m.add("flute", (np.sin(TAU * f * y) * np.sin(np.pi * y / d)).astype(F), t + i * .5, .04, -.4)

@amb(-24)
def amb_shore(m, v):
    a, b = swells(m, 3, 1.3), swells(m, 3, 1.3, .1)
    loop_noise(m, bp(60, 420, 1), (a, b), gain=.10)
    loop_noise(m, bp(400, 2600, 1), (a ** 1.6, b ** 1.6), gain=.07)
    loop_noise(m, bp(1800, 5500, 1), (swells(m, 3, 2, .82) ** 2, swells(m, 3, 2, .9) ** 2), gain=.028)

@amb(-26)
def amb_wind(m, v):
    x = np.arange(m.N) / m.N * TAU
    loop_noise(m, bp(60, 350, 1), .7 + .3 * np.sin(2 * x), gain=.08)
    for k, (fc, p) in enumerate(((420, 0), (640, 2), (980, 4))):
        g = np.clip(.5 + .35 * np.sin((2 + k) * x + p) + .2 * np.sin((5 + k) * x + 2 * p), 0, None) ** 1.5
        lfo = fc * 2 ** (.35 * np.sin((3 + k) * x + p))
        ph = TAU * np.cumsum(lfo) / SR
        ph = ph * (round(ph[-1] / TAU) * TAU / ph[-1])  # whole number of turns, so it closes
        for c in (0, 1):
            n1, n2 = (filt(m.rng.standard_normal(m.N).astype(F), lp(90, 2)) for _ in range(2))
            m.b["drum"][c] += (.9 / (1 + k * .5) * g * (n1 * np.cos(ph) - n2 * np.sin(ph))).astype(F)

@amb(-27)
def amb_fields(m, v):   # wind going over ripe wheat, larks high up, crickets far off
    r, x = m.rng, np.arange(m.N) / m.N * TAU
    gust = lambda p: .55 + .22 * np.sin(2 * x + p) + .11 * np.sin(5 * x + 2 * p + 1) + .06 * np.sin(11 * x + p)
    loop_noise(m, bp(70, 380, 1), (gust(0), gust(.5)), gain=.035)
    loop_noise(m, bp(1100, 4200, 1), (gust(.2) ** 1.6, gust(.9) ** 1.6), gain=.055)
    flick = (np.maximum(0, filt(r.standard_normal(m.N).astype(F), lp(14, 2)) * 40) ** 2).astype(F)
    loop_noise(m, bp(2800, 7000, 1), (flick / flick.max() * gust(.3), np.roll(flick, 9000) / flick.max() * gust(1)), gain=.09)   # ears ticking
    for t0, pan, g, base in ((1.2, -.7, 1, 2900), (6.9, .6, .6, 3400), (12.3, .2, .45, 3100), (16.1, -.5, .8, 2800)):
        t, motif = t0, None                             # a lark: quick notes, each figure said several times
        for _ in range(int(r.integers(5, 9))):
            if motif is None or r.uniform() < .45:
                motif = [(r.uniform(.8, 1.35), r.uniform(.8, 1.25), r.uniform(.035, .09)) for _ in range(int(r.integers(2, 5)))]
            for a, z, d in motif:
                y = tt(d)
                f = base * (a + (z - a) * y / d)
                m.add("flute", (np.sin(TAU * np.cumsum(f) / SR) * np.sin(np.pi * y / d) ** 1.5).astype(F), t, .035 * g * r.uniform(.6, 1), pan)
                t += d + r.uniform(.01, .035)
            t += r.uniform(.03, .12)
    for f, pan, every, g in ((4150, -.8, .62, 1), (4480, .85, .74, .8), (3900, .3, .97, .5)):
        n = int(m.N / SR / every)
        for i in range(n):                              # three chirps, rest
            if np.sin(3 * TAU * i / n + pan) < -.75: continue
            for j in range(3):
                y = tt(.032)
                m.add("flute", (np.sin(TAU * f * y) * np.sin(np.pi * y / .032) ** 2).astype(F), i * m.N / SR / n + j * .048 + r.uniform(0, .02), .016 * g, pan)

@amb(-27)
def amb_animisha(m, v):  # thin wind very high up, a bell far off, once or twice a swan goes by
    x = np.arange(m.N) / m.N * TAU
    loop_noise(m, bp(120, 420, 1), (.6 + .3 * np.sin(2 * x), .6 + .3 * np.sin(2 * x + .9)), gain=.022)
    loop_noise(m, bp(2200, 6500, 1), (.5 + .3 * np.sin(3 * x + 1), .5 + .3 * np.sin(3 * x + 2)), gain=.010)
    for k, (fc, p) in enumerate(((760, .5), (1180, 2.4), (1750, 4.3))):
        g = np.clip(.45 + .35 * np.sin((2 + k) * x + p) + .2 * np.sin((5 + k) * x + 2 * p), 0, None) ** 1.6
        ph = TAU * np.cumsum(fc * 2 ** (.22 * np.sin((3 + k) * x + p))) / SR
        ph = ph * (round(ph[-1] / TAU) * TAU / ph[-1])
        for c in (0, 1):
            n1, n2 = (filt(m.rng.standard_normal(m.N).astype(F), lp(110, 2)) for _ in range(2))
            m.b["drum"][c] += (.42 / (1 + k * .6) * g * (n1 * np.cos(ph) - n2 * np.sin(ph))).astype(F)
    far = lambda n, d: filt(np.pad(v.bell(pitch(n) * 415.3, d), (0, SR)), lp(1500, 1)).astype(F)
    for t, n, p, g in ((2.4, "P", -.6, .020), (3.9, "N", -.5, .014), (11.7, "G", .6, .018), (17.2, "P", .1, .012)):
        m.add("bell", far(n, 7), t, g, p)
    for t0, a, b, g in ((6.6, -.8, .1, .085), (14.3, .8, .2, .055)):
        for i in range(4):
            m.add("drum", wing(v, 1.0).astype(F), t0 + i * 1.05, g * (.6, 1, .85, .5)[i], a + (b - a) * i / 3)

@amb(-27)
def amb_dhvani(m, v):    # wind that comes over the ridge in gusts, yaks grazing far below, a raven, and once somebody blows a horn
    r, x = m.rng, np.arange(m.N) / m.N * TAU
    gust = lambda p: np.clip(.42 + .34 * np.sin(2 * x + p) + .20 * np.sin(5 * x + 2 * p + 1) + .10 * np.sin(11 * x + p), .06, None) ** 1.5
    loop_noise(m, bp(70, 380, 1), (gust(0), gust(.5)), gain=.055)
    loop_noise(m, bp(900, 3600, 1), (gust(.2) ** 1.3, gust(.8) ** 1.3), gain=.014)
    for k, (fc, p) in enumerate(((360, .3), (560, 2.2), (870, 4.4))):
        g = gust(.3 * k + .1)
        ph = TAU * np.cumsum(fc * 2 ** (.30 * np.sin((2 + k) * x + p) + .10 * np.sin(7 * x + p))) / SR
        ph = ph * (round(ph[-1] / TAU) * TAU / ph[-1])
        for c in (0, 1):
            n1, n2 = (filt(r.standard_normal(m.N).astype(F), lp(85, 2)) for _ in range(2))
            m.b["drum"][c] += (.62 / (1 + k * .5) * g * (n1 * np.cos(ph) - n2 * np.sin(ph))).astype(F)
    for f, pan, g, t in ((410, -.7, 1, .8), (505, .6, .7, 2.1), (352, .15, .55, 4.0)):      # three yaks, each with a bell of beaten bronze
        while t < 19:
            for j in range(int(r.integers(2, 5))):      # a few steps, then it stands and eats
                y = v.partials(f * (1 if j % 2 else 1.012), .8, [.7, .45, .5, .25, .12], [.22, .16, .10, .07, .04], [1, 1.48, 2.32, 3.4, 4.7])
                m.add("far", y.astype(F), t + r.normal(0, .02), .22 * g * r.uniform(.5, 1), pan)
                t += r.uniform(.42, .75)
            t += r.uniform(1.6, 3.6)
    for t0, pan, g, n in ((6.3, .5, 1, 3), (17.6, -.65, .6, 2)):        # the raven
        for i in range(n):
            t = tt(.30)
            f = 330 * (1 + .16 * np.sin(np.pi * t / .30)) * (1 - .10 * i / n)
            y = osc_saw(f, len(t), 0) * (.55 + .45 * np.sin(TAU * 58 * t)) + .5 * white(r, len(t), bp(700, 2600))
            y = filt(np.pad(y * np.sin(np.pi * t / .30) ** .6, (0, 2000)), peaks([(1150, 380, 1), (1750, 420, .7), (2900, 700, .2)], .02))
            m.add("bell", y.astype(F), t0 + i * .47, .055 * g, pan)
    t = tt(4.2)                                         # the horn: up a fourth, up a fifth, and the answer
    f = 123.47 * 2 ** (np.log2(1.5) + np.log2(4 / 3) * smooth((t - .45) / .06) + np.log2(1.5) * smooth((t - 1.5) / .06))
    a = .85 * smooth(t / .16) * smooth((4.2 - t) / 1.6)
    y = v.horn(f, a)
    m.add("far", y, 9.6, .085, -.35)
    m.add("far", y, 14.4, .034, .6)

# ------------------------------------------------------------------ the City Between and the Fourteen Ages
RATIO.update({"w": 16/9, "e": 27/16, "q": 10/9})        # a lower ni, a higher Dha, a lower Re: for pure fifths under slow chords
CH.update({"wVII": "w, R m", "vw": "P w R'", "iie": "R m e", "IIe": "R M e", "VIb": "d, S g", "IVq": "m D S'", "Is": "S R P", "i9": "S g P R'"})
Mix.BUS.update(rain=(hp(200, 1), 1, .12), glass=(FLAT, 1, .85), breath=(FLAT, 1, .25), vina=(FLAT, 1, .38), vox=(mul(lp(3000, 1), lp(5200, 2), hp(100, 1)), 1, .6))

def turns(v, notes, base, beat, scale, attack=.06, vib=15, dip=.30, rel=.24, arch=.22):
    """A tune with ornaments -> [(start s, f0[], amp[], [(onset s, slurred), ...]), ...]. Marks before a note:
    ^ touch of the note above, _ touch of the note below, / long slide into it, ~ slow rocking, * quick turn round it."""
    phrases, cur, pos = [], [], 0.0
    for w in notes.replace("|", " ").split():
        n, b = w.split(":")
        k = len(n) - len(n.lstrip("^_/~*"))
        if n[k:] == "-":
            if cur: phrases.append(cur)
            cur = []
        else:
            cur.append((pos * beat, float(b) * beat, np.log2(pitch(n[k:]) * base), n[:k]))
        pos += float(b)
    if cur: phrases.append(cur)
    lb = [x + np.log2(base) for x in scale]
    out = []
    for ph in phrases:
        t0 = ph[0][0]
        L = ph[-1][0] + ph[-1][1] - t0
        t = tt(L + rel * .75)
        lf, amp, dep = np.full(len(t), ph[0][2]), np.ones(len(t)), np.zeros(len(t))
        for i, (s, d, x, mk) in enumerate(ph):
            s -= t0
            if i:
                w = min(.42, ph[i - 1][1] * .6, d * .7) if "/" in mk else min(.055 * v.rng.uniform(.8, 1.3), d * .5)
                lf += (x - ph[i - 1][2]) * smooth((t - s + w * .62) / w)
                amp *= 1 - dip * (.25 if "/" in mk else 1) * np.exp(-((t - s) / .020) ** 2)
            up, dn = min(q for q in lb if q > x + .01), max(q for q in lb if q < x - .01)
            hump = lambda a, l: smooth((t - s - a + .012) / .024) * (1 - smooth((t - s - a - l + .012) / .024))
            if "^" in mk: lf += (up - x) * hump(-.015, .065)
            if "_" in mk: lf += (dn - x) * hump(-.015, .065)
            if "*" in mk: lf += (up - x) * hump(-.01, .07) + (dn - x) * hump(.13, .065)
            if "~" in mk:                               # leans up toward the next note and comes back, three times in two seconds
                lf += 45 / 1200 * np.sin(np.pi * 1.7 * np.maximum(t - s - .12, 0)) ** 2 * smooth((s + d - t) / .15) * (t > s)
            else:
                dep += smooth((t - s - .24) / .5) * smooth((s + d - t) / .10) * vib * min(1, d / 1.3)
            if d > .5:                                  # a long note opens and closes
                u = np.clip((t - s) / d, 0, 1)
                amp *= 1 + .20 * np.sin(np.pi * u ** .8) - .12 * u * smooth((s + d - t) / .08)
        lf += dep / 1200 * np.sin(TAU * np.cumsum(5.0 + .3 * np.sin(TAU * .17 * t + v.rng.uniform(0, 6))) / SR)
        amp *= (1 - arch + arch * np.sin(np.pi * np.clip(t / L, 0, 1) ** .85)) * smooth(t / attack) * smooth((L + rel * .75 - t) / rel)
        out.append((t0, 2 ** lf, amp, [(s - t0, "/" in mk) for s, _, _, mk in ph]))
    return out

def bansuri(v, f0, amp):
    """Bamboo flute, close to the ear: more breath than `flute`, and the tone opens with the loudness."""
    n = len(f0)
    t = np.arange(n) / SR
    f = f0 * 2 ** (-.030 * np.exp(-t / .035) + .0014 * white(v.rng, n, lp(6, 1)))
    ph = TAU * np.cumsum(f) / SR
    hi = 1 / (1 + (f0 / 900) ** 3)
    y = np.sin(ph) + (.12 + .34 * amp * hi) * np.sin(2 * ph + .4) + .20 * amp ** 2 * hi * np.sin(3 * ph + 1) + .08 * amp ** 3 * hi * np.sin(4 * ph) + .035 * amp ** 3 * hi * np.sin(5 * ph + 2)
    chiff = 1 + 3.5 * np.exp(-t / .045)
    a, b = white(v.rng, n, lp(230, 1)), white(v.rng, n, lp(480, 1))
    air = white(v.rng, n, bp(1300, 4300, 1))
    return ((y + (.060 * a * np.sin(ph) + .055 * b * np.sin(2 * ph + .7) + .020 * air) * chiff) * amp).astype(F)

def vina(v, f0, ons, ring=1.6, bright=3000):
    """One long plucked string: the left hand slides, the right hand plucks at the onsets that are not slurred."""
    n = len(f0) + int(ring * SR)
    t = np.arange(n) / SR
    f = np.concatenate([f0, np.full(n - len(f0), f0[-1])])
    ph = TAU * np.cumsum(f) / SR
    hits = [max(0, s) for s, sl in ons if not sl or s <= 0]
    last = t - np.array(hits)[np.searchsorted(hits, t, side="right") - 1]
    nxt = np.append(hits[1:], 1e9)[np.searchsorted(hits, t, side="right") - 1] - t
    gate = smooth(last / .002) * smooth(nxt / .004)
    y = 0
    for k in range(1, 26):
        if k * f.min() > 9000: break
        a = k ** -.85 * abs(np.sin(k * np.pi * .095)) * 2.1 / (1 + (k * f / bright) ** 2)
        y = y + a * np.exp(-last * (1 + .10 * k) / 1.35) * (.45 + .55 * smooth(last / (.010 * k))) * np.sin(k * np.sqrt(1 + 2e-5 * k * k) * ph + 1.3 * k)
    pick = white(v.rng, n, bp(700, 3800)) * np.exp(-last / .006) * .12
    return (edges((y + pick) * gate, .001, .5)).astype(F)

def hand(v, stroke, f):
    """The pair of hand drums, richer than `tabla`. Right: na (rim, sings), tin (soft, sings), tun (open), te (closed). Left: ge (bends up), gu (bends far), go (low, still), ke (closed)."""
    def make():
        r = v.rng
        if stroke in ("ge", "gu", "go"):
            t = tt(1.0)
            a, w, d = dict(ge=(30, .20, .28), gu=(62, .30, .34), go=(4, .2, .30))[stroke]
            fr = 74 + a * smooth((t - .03) / w) + 55 * np.exp(-t / .011)
            ph = TAU * np.cumsum(fr) / SR
            y = np.sin(ph) * np.exp(-t / d) + .34 * np.sin(2 * ph + .6) * np.exp(-t / .13) + .12 * np.sin(3.02 * ph) * np.exp(-t / .07)
            return edges(1.05 * y + .10 * white(r, len(t), bp(150, 900)) * np.exp(-t / .010), .0012, .2)
        if stroke in ("ke", "te"):
            t = tt(.16)
            lo, hi, b, tau = (240, 1700, 150, .016) if stroke == "ke" else (500, 3400, f * 1.02, .010)
            return edges(.42 * white(r, len(t), bp(lo, hi)) * np.exp(-t / tau) + .35 * np.sin(TAU * b * t) * np.exp(-t / .022), .0008, .04)
        a, d = dict(na=([.10, .50, .80, .34, .20, .10], [.05, .26, .24, .15, .10, .07]), tin=([.80, .50, .22, .12, .05, .02], [.40, .30, .18, .12, .08, .05]),
                    tun=([1.0, .16, .09, .04, .02, .01], [.55, .20, .12, .1, .08, .05]))[stroke]
        y = v.partials(f * 2 ** (r.normal(0, 3) / 1200), 1.4, a, d, [1, 2.0, 3.005, 4.01, 5.02, 6.03], attack=.0008)
        n = int(.012 * SR)
        y[:n] += (.34 if stroke == "na" else .16) * white(r, n, bp(900, 5200)) * np.linspace(1, 0, n) ** 2
        return .8 * y
    return v._c(("hand", stroke, round(f, 1)), make)

BOLS = {"dha": "na ge", "dhin": "tin ge", "dhun": "tun gu", "dhu": "tun go", "na": "na", "tin": "tin", "tun": "tun", "te": "te", "ke": "ke", "ge": "ge", "gu": "gu", "go": "go", "kte": "ke te", "nak": "na ke"}
def theka(s, bar, pat, step=.25, gain=.2, f=None, swing=0.0, grow=None):
    """Hand drums. '!' louder, '`' softer; the words run on from bar to bar. grow: (first, last) loudness."""
    f = f or s.sa * (2 if s.sa < 180 else 1)
    w = pat.replace("|", " ").split()
    for j, q in enumerate(w):
        g = gain * (1.35 if "!" in q else .55 if "`" in q else 1) * s.rng.uniform(.86, 1.06)
        if grow: g *= grow[0] + (grow[1] - grow[0]) * j / len(w)
        q = q.strip("!`")
        if q == ".": continue
        for st in BOLS[q].split():
            left = st in ("ge", "gu", "go", "ke")
            s.m.add("tabla", hand(s.v, st, f), s.at(bar, j * step + (swing * step if j % 2 else 0)) + s.hum(.003), g * (.95 if left else .8), -.22 if left else .2)

def tune(s, bar, notes, inst="bansuri", oct=1, gain=.25, pan=0.0, bus=None, late=0.0, **k):
    """A tune with the ornaments of `turns`, on bansuri, vina or any blown or bowed voice."""
    for t0, f0, a, ons in turns(s.v, notes, s.sa * 2.0 ** oct, s.beat, s.scale, **k):
        y = vina(s.v, f0, ons) if inst == "vina" else bansuri(s.v, f0, a) if inst == "bansuri" else getattr(s.v, inst)(f0, a)
        s.m.add(bus or ("vina" if inst == "vina" else "flute"), np.asarray(y, F), s.at(bar) + t0 + late, gain, pan)

def pads(s, bar, names, bus="strings", gain=.03, oct=0, bass=None, **k):
    """Chords, one word a bar; 'IV/IVm' changes in the middle of the bar."""
    for i, c in enumerate(names.split()):
        c = c.split("/")
        s.chords(bar + i, " ".join(c), bus, gain, oct, 1 / len(c), bass, **k)

def broken(s, bar, names, pat, step=.5, inst="harp", gain=.08, oct=1, wide=.6, grow=None):
    names = names.split()
    for i, c in enumerate(names):
        c, n = c.split("/"), int(round(s.per / step))
        for j in range(n):
            p = pat[(i * n + j) % len(pat)]
            if p is None: continue
            tones = [pitch(x) for x in CH[c[j * len(c) // n]].split()]
            g = gain * (1.12 if j % 2 == 0 else .82) * s.rng.uniform(.8, 1.08)
            if grow: g *= grow[0] + (grow[1] - grow[0]) * (i + j / n) / len(names)
            s.m.add("pluck", getattr(s.v, inst)(tones[p % len(tones)] * 2.0 ** (p // len(tones)) * s.sa * 2.0 ** oct), s.at(bar + i, j * step) + s.hum(), g, wide * np.sin(j * 1.7 + i))

def curve(m, pts):
    """A slow loudness curve over the whole loop: [(share of the length, value), ...]; the ends must agree."""
    return env(np.arange(m.N) / m.N, pts).astype(F)

def rainfall(m, shape, gain=.03, per_s=260):
    """Rain: a soft hiss far off, and thousands of single drops near by, on leaves and on a pool."""
    loop_noise(m, bp(900, 6500, 1), (shape, shape), "rain", gain * .55)
    loop_noise(m, bp(260, 900, 1), (shape, shape), "rain", gain * .30)
    b = m.b["rain"]
    for lo, hi, n, g in ((1400, 3400, per_s, 1.0), (3000, 8000, per_s * 2, .7), (600, 1500, per_s // 4, 1.2)):
        for c in (0, 1):
            imp = np.zeros(m.N, F)
            k = int(n * m.N / SR)
            at = m.rng.integers(0, m.N, k)
            imp[at] = (m.rng.standard_normal(k) * m.rng.exponential(1, k)).astype(F)
            y = filt(imp * shape, bp(lo, hi, 2))
            b[c] += (gain * g * y / (y.std() + 1e-9)).astype(F)

def drip(v, f):
    """One drop into still water; it speaks a note."""
    def make():
        t = tt(.42)
        y = np.sin(TAU * np.cumsum(f * (1 - .10 * np.exp(-t / .006))) / SR) * np.exp(-t / .075) + .22 * np.sin(TAU * 2.42 * f * t) * np.exp(-t / .018)
        return edges(y, .0015, .1)
    return v._c(("drip", round(f, 1)), make)

def drops(s, a, b, notes, n, gain=.03, oct=2):
    """n drops between bars a and b, on the notes given."""
    ns = [pitch(q) * s.sa * 2.0 ** oct for q in notes.split()]
    for t in np.sort(s.rng.uniform(s.at(a), s.at(b), n)):
        s.m.add("glass", drip(s.v, ns[int(s.rng.integers(len(ns)))]), t, gain * s.rng.uniform(.25, 1), s.rng.uniform(-.9, .9))

def far_thunder(s, bar, beat, gain=.1, dur=5.0):
    t = tt(dur)
    y = white(s.rng, len(t), bp(30, 170)) * (.5 + .5 * np.abs(white(s.rng, len(t), lp(3)))) * smooth(t / .5) * np.exp(-t / (dur * .28))
    s.m.add("big", edges(y, .05, .8).astype(F), s.at(bar, beat), gain, s.rng.uniform(-.5, .5))

def peacock():          # the dance in the rain: the peacock cries Sa, the note that is his; dark Malhar, then the fan opens and everything is major
    s = Song("peacock", 164.81, 88, 28, 4, scale="SRgmPDN", rt=3.6)
    A = """R:.5 m:.5 ^P:2.5 m:.5 | w:.5 D:.5 N:.5 /S':2.25 -:.25 | *R':.5 S':.5 w:.5 P:1.5 m:.5 P:.5 | m:.5 ~g:1.75 m:.25 R:1.25 -:.25 |
           R:.5 m:.5 ^w:2 P:1 | S':.5 R':.5 ^g':1 R':.5 S':1.25 -:.25 | *w:.5 D:.5 /P:1.5 m:.5 R:1 | g:.5 m:.25 R:.25 _S:2 -:1"""
    B = """P:1 /S':1 R':.5 ^G':1.5 | R':.5 G':.5 R':.5 /N:1.5 P:.75 -:.25 | D:1 N:.5 ^S':1.5 D:1 | P:.5 D:.5 P:.5 /G:2 -:.5 |
           S':1 R':.5 ^G':1.5 /P':1 | m':1 *G':.5 R':1.5 e:.75 -:.25 | ^S':1.5 D:.5 S':1 /d:1 | ^S':1 R':1 /N:1.5 -:.5"""
    lowB = "G:4 | G:2 N,:2 | m:3 D,:1 | S:3.5 -:.5 | S:2 G:2 | R:3 m:1 | m:2 m:1 g:1 | R:2 R:1.5 -:.5"
    C = "|".join(A.split("|")[:6])
    run = "P:.25 D:.25 N:.25 S':.25 g':.25 R':.25 S':.25 N:.25"
    T = f"{run} /S':.75 -:.25 {run} /S':.75 -:.25 {run}"        # said three times; the third time it lands on the first beat of the loop
    ca, cb = "i IV i bIII wVII IV vw i", "I iii IV I vi iie IV/IVm Vs/V"
    cc = "i IV i bIII wVII IV"
    s.drone("P, S S S,", 1, .060)
    # rain: heavy at first, it draws back when the tune begins, and thins to light when the fan opens
    rainfall(s.m, curve(s.m, [(0, 1.0), (.08, .80), (.17, .42), (.40, .36), (.46, .16), (.68, .16), (.74, .34), (.93, .55), (1, 1.0)]), .017)
    drops(s, 0, 4, "S P R' S' g' P'", 46, .050)
    drops(s, 4, 12, "S P S' g' P'", 34, .026)
    drops(s, 12, 20, "S' G' P' S'' G''", 52, .026)
    drops(s, 26, 28, "S P S' P'", 14, .040)
    # 0 to 3: he calls; somewhere another answers
    call = "m:.12 /S':.95 /P:.63 -:.3"
    tune(s, 0, "/S':2.5 /w:.5 P:.75 -:.25", gain=.23)
    tune(s, 1, "-:1 " + call, gain=.24, pan=.1)
    tune(s, 1.95, "-:1 " + call, gain=.42, pan=.85, bus="far")
    tune(s, 2.8, "R':.4 _S':.4 w:.4 /P:1.2 -:.2 m:.4 ~g:1.4 -:.4", gain=.22)
    s.gliss(3, 2.5, "S R m P w S' R'", 1.0, "santoor", .06)
    pads(s, 0, "S5 S5 bVI bIII", "ooh", .020, att=1.4, rel=1.6, bass=.030)
    # 4 to 11: the steps
    pads(s, 4, ca, "strings", .015, att=.7, rel=1.0, bass=.042)
    pads(s, 8, "wVII IV vw i/wVII", "ooh", .020, att=.8, rel=1.2)
    broken(s, 4, ca, (0, 2, 3, 4, 3, 5, 4, 2), gain=.075, oct=0)
    tune(s, 4, A, gain=.27)
    tune(s, 8, "|".join(A.split("|")[4:]), "vina", 0, .10, -.3)
    k1 = "dhin` . . na` ge` . na . ke . tin` . na . te` te`"
    k2 = "dhin . . na` ge . na . ke . tin na` . dhin` na` te`"
    theka(s, 2, ". " * 24 + "te` te` ge` . na` . ge ge", gain=.17)
    theka(s, 4, " ".join([k1, k1, k1, "dhin . . na` ge . na . ke tin . na ge` ge na te", k2, k2, k2, "dha . . . dhu . . te` ke te` ge ge na na dhin! ."]), gain=.17)
    s.gliss(11, 2.0, "S G P S' R' G' P' S'' G''", 1.6, "harp", .085)
    s.swell(12, 2.6, .055)
    # 12 to 19: the fan opens
    pads(s, 12, cb, "strings", .027, att=.35, rel=1.0, bass=.060)
    pads(s, 12, cb, "strings", .011, oct=1, att=.6, rel=1.2)
    pads(s, 12, cb, "ooh", .036, att=.5, rel=1.2)
    broken(s, 12, cb, (0, 2, 3, 5, 4, 6, 5, 3), gain=.080, oct=0)
    broken(s, 12, cb, (6, 5, 3, 4, 5, 3, 2, 3, 4, 5, 6, 8, 7, 5, 4, 3), .25, "santoor", .026, 1, .9)
    tune(s, 12, B, gain=.28)
    tune(s, 12, B, "vina", 0, .13, -.25)
    s.sing(12, lowB, "aah", 5, 1, .070, .03)
    f1 = "dha . . na ge . na te ke . tin na . dhin na te"
    f2 = "dha . te na ge na dhin . ke te tin na ge ge na te"
    theka(s, 12, " ".join([f1, f1, f2, "dha . . na ge . tun . ke . te te ge na dhin! .", f1, f2, f2, "dhun . . . dhu . . . na ge na ge dha! te dha! te"]), gain=.18)
    s.m.add("big", s.v.dhol(52, 1.9, .2), s.at(12), .30, 0)
    s.m.add("big", s.v.dhol(52, 1.9, .2), s.at(16), .20, 0)
    # 20 to 27: the dance
    pads(s, 20, cc + " wVII/iv vw/V", "strings", .038, att=.20, rel=.7, bass=.082)
    pads(s, 20, cc + " wVII/iv vw/V", "aah", .036, att=.35, rel=.9)
    broken(s, 20, cc, (0, 2, 3, 4, 3, 5, 4, 2, 3, 5, 6, 5, 4, 3, 2, 3), .25, "santoor", .040, 0, .8)
    tune(s, 20, C, gain=.30)
    tune(s, 20, C, oct=2, gain=.10, pan=.3)
    tune(s, 20, C, "vina", 1, .15, -.25)
    s.melody(20, C.replace("*", "").replace("/", "").replace("~", "^"), "lead", 1, .13)
    tune(s, 26, T, gain=.27, pan=.05, dip=.4)
    tune(s, 26, T.replace("/", ""), "vina", 1, .19, -.25)
    s.pick(26, T.replace("/", ""), "santoor", 1, .10, .35)
    d1 = "dha! te ge na dhin na ge te na te ke na tin na dhin na"
    d2 = "dha! te te dha te te dha na ge na dhin na ke te tin na"
    d3 = "dha! ge na te ke na dha ge na te dha . tun! te ge ge"
    tih = "dha te ge na te te ke te dha! . . ."
    theka(s, 20, " ".join([d1, d1, d2, d1, d2, d3, tih, tih, "dha te ge na te te ke te"]), gain=.235)
    theka(s, 0, "dhun! . . . . . . . . . . . . . . .", gain=.24)
    s.m.add("big", s.v.dhol(50, 2.0, .25), s.at(0), .42, 0)
    s.m.add("big", s.v.swell(3.0, False).astype(F), s.at(0), .06, .2)
    for b in range(12, 28):                             # the bells on his feet
        for q, g in ((0, 1), (1.5, .5), (2, .8), (3, .7), (3.5, .45)):
            if b == 19 and q > 1 or b >= 26 and q in (1.5, 3.5): continue
            s.m.add("tabla", s.v.jingle(), s.at(b, q) + s.hum(.006), (.040 if b < 20 else .062) * g, .45 * (-1) ** int(q))
    far_thunder(s, 0, .3, .10)
    far_thunder(s, 9, 2, .045)
    for b, n, g in ((4, "S", .05), (8, "P", .04), (12, "S'", .085), (12.03, "G'", .05), (16, "G'", .055), (19.5, "N", .035), (20, "S'", .055), (24, "P", .045), (0, "S'", .06)):
        s.bell(b, 0, n, g, 1, (-.4, .4)[int(b) // 4 % 2], 6)
    return s.done(big=.9)

MUSIC.update(peacock=peacock)

def windpipe(s, bar, note, beats, gain=.05, pan=0.0, oct=1):
    """A pipe in the parapet that only the wind blows: it wakes, wavers, and is gone."""
    L = beats * s.beat
    t = tt(L)
    e = np.sin(np.pi * t / L) ** 1.6 * (1 + .30 * white(s.rng, len(t), lp(3.5, 1)) * .5)
    f = pitch(note) * s.sa * 2.0 ** oct * 2 ** (.006 * np.sin(TAU * .6 * t + s.rng.uniform(0, 6)) - .012 * (1 - e.clip(0, 1)))
    s.m.add("glass", s.v.clay(f, e.clip(0, 1.4)), s.at(bar), gain, pan)

def gusts(s, k, lo=.12, gain=.03):
    """Wind through the whole piece, k gusts to the loop, moving from ear to ear."""
    x = np.arange(s.m.N) / s.m.N * TAU
    g = lambda p: np.clip(.45 + .32 * np.sin(k * x + p) + .2 * np.sin((2 * k + 1) * x + 2 * p) + .08 * np.sin((5 * k + 2) * x), lo, None) ** 1.4
    loop_noise(s.m, bp(300, 1500, 1), (g(0), g(.9)), gain=gain)
    loop_noise(s.m, bp(1900, 6000, 1), (g(1.3), g(2.2)), gain=gain * .55)

def setu():             # Setupura by day: a street above the clouds. Ten quick steps, three, two, three and two: there is always one step too few, so everybody hurries
    s = Song("setu", 174.61, 300, 36, 10, scale="SRGmPDN", rt=2.6)
    A = """G:2 P:1 ^N:2 S':2 N:1 P:2 | R':2 S':1 ^N:5 P:2 | S':2 N:1 S':2 P:2 G:1 P:2 | ^N:5 P:3 G:2 |
           S':2 N:1 S':2 R':2 S':1 D:2 | P:3 S':2 ^G':4 -:1 | R':2 S':1 R':2 D:2 P:1 m:2 | ^R:5 P:3 -:2"""
    Z = "|".join(A.split("|")[:7]) + "| N:2 R':1 ^S':5 -:2"
    lowA = "S:5 G:5 | R:5 N,:5 | S:5 G:5 | N,:5 G:5 | m:5 m:5 | G:5 S:4 -:1 | R:5 m:5 | R:5 R:3 -:2"
    B = """^S':5 D:5 | ^R':5 P:3 R':2 | /G':5 N:4 -:1 | S':3 G':2 ^S':5 | D:3 S':2 ^m':5 | *m':3 g':2 S':3 d:2 | ^P:5 S':3 G':2 | R':5 S':3 -:2"""
    lowB = "m:5 m:5 | P:5 R:5 | N,:5 G:4 -:1 | G:5 G:5 | m:5 D:5 | d:5 S:5 | S:5 G:5 | P:5 m:3 -:2"
    ca, cz, cb = "I V vi iii IV I iie Vs/V", "I V vi iii IV I iie V/I", "IV V iii vi IV IVm I Vs"
    al = "I I " + ca + " " + cz + " " + cb + " " + cz + " I I"
    s.drone("P, S S S,", 2.5, .034)
    gusts(s, 5, gain=.016)
    pads(s, 0, al, "strings", .030, att=.25, rel=.6, bass=.052)
    pads(s, 18, cb, "ooh", .050, att=.6, rel=1.1)
    pads(s, 26, cz, "aah", .020, att=.3, rel=.7)
    # the running strings under everything: the wind-wheels
    broken(s, 0, al, (0, 2, 3, 4, 2, 3, 5, 4, 3, 2), 1, "lute", .062, 0, .6)
    broken(s, 2, ca + " " + cz, (None, None, 5, None, 4, None, None, 6, None, 5), 1, "santoor", .040, 0, .8)
    broken(s, 18, cb, (0, 1, 2, 3, 4, 5, 4, 3, 2, 1, 2, 3, 4, 5, 6, 7, 6, 5, 4, 3), .5, "harp", .055, 0, .8)
    broken(s, 26, cz, (5, 4, 3, 5, 4, 6, 5, 4, 3, 4), 1, "santoor", .050, 0, .8)
    s.bass(2, " ".join(c.split("/")[0] for c in al.split()[2:34]), "lute", (0, 5), .090)
    # the tune: a plucked string has it first, then a flute, then the street
    tune(s, 2, A, "vina", 1, .19, -.15, dip=.4)
    s.pick(2, A.replace("*", ""), "santoor", 1, .05, .3)
    tune(s, 10, Z, gain=.27, pan=.1, attack=.035, dip=.4, vib=11)
    tune(s, 10, Z, "vina", 0, .13, -.3)
    tune(s, 18, B, gain=.27, pan=.1, attack=.05)
    s.sing(18, lowB, "aah", 5, 1, .085, .03)
    tune(s, 26, Z, "vina", 1, .17, -.25, dip=.4)
    tune(s, 26, Z, gain=.24, pan=.15, attack=.035, dip=.4, vib=11)
    tune(s, 26, Z, oct=2, gain=.07, pan=-.3, attack=.035, dip=.4, vib=9)
    s.sing(26, Z, "aah", 6, 1, .15, .015)
    s.sing(26, lowA, "ooh", 4, 1, .11, .02)
    # light hands
    r1 = "dhin . te` ke` na . tin . te` te` dha . te` ke` na . tin . na te`"
    r2 = "dhin . te` ke` na . ge . te` te` dha . na te` ke` na tin . ge ge"
    r3 = "dhin . . . na . tin . . . ge . . . na . tin . te` te`"
    fill = "dha . te` ke` na te` ge . na te` dha na te` ge na te` dhin! . dhin ."
    theka(s, 1, ". . . . . . . . . . ge` . te` te` na` . ge . ge na`", .5, .15)
    for b in (2, 10, 26):
        theka(s, b, " ".join([r1, r1, r1, r2, r1, r1, r2, fill]), .5, .150 if b == 2 else .175 if b == 10 else .20)
    theka(s, 18, " ".join([r3] * 7 + ["dhin . . . ge . na . ge . dha te` ge na te` ge dha! . dha! ."]), .5, .15)
    theka(s, 34, " ".join([r1, r3]), .5, .13)
    lib = {"s": (s.v.shaker, .5, -.5), "k": (lambda: s.v.wood(s.sa * 3), .30, .6), "K": (lambda: s.v.wood(s.sa * 4), .30, -.6), "D": (lambda: s.v.frame("dum"), 1.2, 0), "j": (s.v.jingle, .4, .5)}
    s.knock(0, 36, "k . . K . . k . K .", lib, 1, .15)        # one wind-wheel that knocks
    s.knock(2, 16, "s s` s s s` s s s` s s".replace("`", ""), lib, 1, .15)
    s.knock(26, 8, "s s s s s s s s s s", lib, 1, .19)
    s.knock(10, 24, "D . . . . D . . . .", lib, 1, .20)
    s.knock(26, 8, "j . . j . j . . j .", lib, 1, .20)
    for i, (b, n, q, p, o) in enumerate(((0, "P", 14, -.6, 1), (.7, "S'", 14, .6, 1), (8.4, "R'", 13, .7, 1), (17, "G'", 14, -.7, 1), (19, "P'", 16, .5, 1), (21.5, "N", 14, -.6, 1), (24.4, "R'", 14, .7, 1),
                                         (33.6, "S'", 16, -.7, 1), (34.6, "G'", 18, .6, 1), (35.2, "P", 12, 0, 1))):
        windpipe(s, b, n, q, .070, p, o)
    s.gliss(1, 5, "P, S R G P N S' R'", .9, "santoor", .07)
    s.gliss(17, 7, "S G P D S' G' P' S''", .6, "harp", .10)
    s.gliss(25, 7, "R G P N R' G' P' N'", .6, "santoor", .06)
    for b, n in ((0, "S'"), (2, "G"), (10, "S'"), (18, "D"), (22, "S'"), (26, "S'"), (30, "D"), (34, "S'")):
        s.bell(b, 0, n, .045, 1, .4, 4)
    return s.done()

def kiteflight():       # on the wind roads: long notes over a gallop of threes; then down under the bridge, where the drums drop away, and the updraft that throws one out into the light
    s = Song("kiteflight", 146.83, 400, 40, 12, scale="SRGMPDN", rt=3.6)
    A = """S:3 ^P:9 | P:3 M:3 ^e:6 | ^S':9 D:3 | P:6 G:5 -:1 | D:3 /G':9 | ^R':9 e:3 | S':3 D:3 ^m':6 | G':3 R':7 -:2"""
    Z = "|".join(A.split("|")[:6]) + "| S':3 ^m':6 G':3 | R':3 N:3 ^S':5 -:1"
    lowA = "G:12 | R:12 | m:9 m:3 | G:6 S:5 -:1 | S:12 | M:9 M:3 | m:6 D:6 | P:3 P:7 -:2"
    D = """g':3 R':3 S':3 w:3 | ^P:10 -:2 | S':3 w:3 d:3 P:3 | ^g:10 -:2 | d:3 P:3 m:3 g:3 | ^m:10 -:2 | m:3 w:3 R':3 m':3 | /R':10 -:2"""
    lowD = "g:12 | g:10 -:2 | d,:12 | S:10 -:2 | d,:12 | S:10 -:2 | R:12 | P:10 -:2"
    ca, cz, cd = "I IIe IV I vi IIe IV Vs/V", "I IIe IV I vi IIe IV V/I", "i i bVI bVI IVm IVm wVII Vs"
    up = "Vs Vs V V"
    al = " ".join(["I I IV I", ca, cz, cd, up, cz])
    gusts(s, 4, gain=.030)
    x = np.arange(s.m.N) / s.m.N * 40
    rush = curve(s.m, [(0, .5), (.12, .15), (.49, .15), (.56, .9), (.68, .5), (.79, 1.3), (.83, .5), (1, .5)])
    loop_noise(s.m, bp(500, 2600, 1), (rush * (.6 + .4 * np.sin(TAU * x / 5)), rush * (.6 - .4 * np.sin(TAU * x / 5))), gain=.030)
    pads(s, 0, al, "strings", .030, att=.25, rel=.7, bass=.085)
    pads(s, 12, cz, "aah", .040, att=.4, rel=.8)
    pads(s, 20, cd + " " + up, "ooh", .040, att=.5, rel=.9)
    pads(s, 32, cz, "aah", .044, att=.3, rel=.8)
    pads(s, 32, cz, "strings", .014, oct=1, att=.3, rel=.8)
    # the gallop of threes: strings of the kite
    broken(s, 0, "I I IV I " + ca + " " + cz, (0, 2, 3, 4, 3, 2, 3, 4, 5, 4, 3, 2), 1, "lute", .060, 0, .5)
    broken(s, 0, "I I IV I " + ca + " " + cz, (3, None, 5, 6, None, 5), 1, "harp", .070, 0, .8)
    broken(s, 20, cd, (5, 4, 3, 4, 3, 2, 3, 2, 1, 2, 1, 0), 1, "harp", .080, 0, .8)
    broken(s, 28, up, (0, 1, 2, 3, 2, 3, 4, 5, 4, 5, 6, 7), 1, "santoor", .075, 0, .8, (.5, 1.4))
    broken(s, 28, up, (0, 2, 1, 3, 2, 4), .5, "lute", .050, 0, .6, (.3, 1.4))
    broken(s, 32, cz, (0, 2, 3, 4, 3, 2, 3, 4, 5, 4, 3, 2), 1, "lute", .066, 0, .5)
    broken(s, 32, cz, (3, 4, 5, 6, 7, 8, 7, 6, 5, 6, 5, 4), 1, "santoor", .050, 0, .8)
    # the tune
    lips = {**LIPS, "attack": .09}
    s.play(0, "S:3 ^P:12 -:9 | S:3 P:3 ^S':14 -:4", "horn", "horn", 1, .105, -.3, **lips)
    s.play(1, "-:3 S:3 ^P:9 -:9", "horn", "far", 1, .16, .8, **lips)
    s.melody(4, A.replace("/", "^"), "lead", 1, .20)
    tune(s, 4, A, "hair", 1, .16, -.1, "hair", attack=.09)
    tune(s, 8, "|".join(A.split("|")[4:]), gain=.20, pan=.2)
    s.melody(12, Z.replace("/", "^"), "lead", 1, .18)
    tune(s, 12, Z, gain=.26, pan=.15)
    s.play(12, lowA, "horn", "horn", 1, .060, -.3, **lips)
    s.sing(12, Z.replace("/", ""), "aah", 5, 1, .16, .02)
    tune(s, 20, D, gain=.27, pan=.1, attack=.08)
    s.play(20, lowD, "hair", "hair", 0, .12, -.2, attack=.12)
    s.sing(20, lowD, "ooh", 4, 1, .12, .03)
    for i in range(4):                                  # rising calls out of the deep
        s.play(28 + i, ("P,:3 S:3 ^R:6", "S:3 R:3 ^P:6", "R:3 P:3 ^N:6", "P:3 N:3 ^R':6")[i], "horn", "horn", 1, .060 + .018 * i, (-.4, .4)[i % 2], **lips)
    s.sing(28, "R:12 | R:12 | P:12 | N:12", "aah", 5, 1, .15, .02, attack=.6)
    s.sing(32, Z.replace("/", ""), "aah", 8, 1, .27, .02)
    s.sing(32, lowA, "ooh", 5, 1, .16, .02)
    s.melody(32, Z.replace("/", "^"), "lead", 1, .23)
    s.play(32, Z.replace("/", ""), "horn", "horn", 1, .070, -.3, **lips)
    tune(s, 32, Z, oct=2, gain=.15, pan=-.2)
    tune(s, 32, Z, gain=.17, pan=.2)
    lib = {"D": (lambda: s.v.dhol(54, 1.6, .5), 1.5, 0), "d": (lambda: s.v.dhol(82, .8, .6), .8, -.3), "t": (lambda: s.v.frame("tek"), .7, .35), "F": (lambda: s.v.frame("dum"), 1.2, 0),
           "j": (s.v.jingle, .5, .5), "s": (s.v.shaker, .6, -.5)}
    s.knock(2, 2, "F . . F . t F . t F t t", lib, 1, .20)
    s.knock(4, 8, "F . t t . t F . t t . t", lib, 1, .24)
    s.knock(4, 16, "D . . . . . . . . d . d | D . . . . . d . . d . .", lib, 1, .17)
    s.knock(12, 8, "F . t t . t F . t t t t", lib, 1, .27)
    s.knock(12, 8, "s . s s . s", lib, 1, .16)
    s.knock(20, 8, "D . . . . . . . . . . . | . . . . . . . . . . . .", lib, 1, .18)
    for i in range(48):                                 # the roll in the updraft
        s.m.add("big", s.v.dhol(82, .8, .6), s.at(28, i) + s.hum(.003), .025 + .16 * (i / 48) ** 1.6, .3 * np.sin(i))
    s.knock(32, 8, "D . t d . t D . t d t t", lib, 1, .24)
    s.knock(32, 8, "F . t t . t F . t t . t", lib, 1, .24)
    s.knock(32, 8, "j . . j . j", lib, 1, .24)
    s.swell(4, 2.4, .05); s.swell(12, 2.4, .07); s.swell(32, 3.4, .13)
    s.gliss(11, 6, "S R G P D S' R' G' P'", .9, "harp", .10)
    s.gliss(19, 6, "g' R' S' w P g S w,", .9, "harp", .10)
    s.gliss(31, 0, "P, R P N R' P' N' R'' P''", 1.8, "harp", .12)
    s.gliss(39, 6, "S'' P' G' S' P G S", .9, "harp", .07)
    for b, n in ((0, "S'"), (4, "S'"), (12, "S'"), (16, "D"), (20, "g'"), (32, "S'"), (36, "D")):
        s.bell(b, 0, n, .05, 1, .4, 4)
    return s.done()

MUSIC.update(setu=setu, kiteflight=kiteflight)

def glassy(v, f, dur=5.0, att=.012):
    """The rim of a glass, touched."""
    def make():
        return v.partials(f, dur, [1, .30, .20, .07, .03], np.array([1.5, 1.2, .5, .22, .1]) * (600 / f) ** .3, [1, 1.0025, 2.32, 4.25, 6.6], attack=att)
    return v._c(("gla", round(f, 1), dur, att), make)

def rubbed(s, bar, note, beats, gain=.03, oct=2, pan=0.0):
    """A wet finger going round the rim: one long note that swells."""
    L = beats * s.beat
    t = tt(L)
    f = pitch(note) * s.sa * 2.0 ** oct
    e = np.sin(np.pi * t / L) ** 1.3 * (1 + .10 * np.sin(TAU * s.rng.uniform(2.5, 4) * t))
    s.m.add("glass", ((np.sin(TAU * f * t) + .5 * np.sin(TAU * f * 1.0018 * t + 1) + .10 * np.sin(TAU * 2 * f * t) * e) * e).astype(F), s.at(bar), gain, pan)

def letters():          # the Night of Letters: one string that is almost a voice; for each letter a glass is lit; then all of them rise, and the wind takes them at once
    s = Song("letters", 146.83, 56, 18, 4, scale="SRgmPdw", rt=5.0)
    A = """S:1 R:.5 ^g:2.5 | R:1 S:.5 /P,:2.25 -:.25 | S:1 R:.5 g:1 /P:1.5 | m:.5 g:.5 ^R:2.75 -:.25 | g:1 m:.5 ^P:1.5 /S':1 | w:1 d:.5 /P:2 -:.5"""
    B = """S':1.5 /R':2.5 | G':1 R':.5 /S':2.25 -:.25 | D:1 S':.5 ^R':1 /m':1.5 | G':1 /P':2.75 -:.25 | D':1 P':.5 G':1 R':1.5 | S':1 R':.5 /S':2.25 -:.25"""
    C = "/S':3.5 -:.5 | /R':3.5 -:.5 | S':.5 /G':3 -:.5"
    lowB = "P,:2 R:2 | S:2 G:2 | m:4 | G:3 -:1 | S:2 D,:2 | m:3 -:1"
    ca, cb = "i vw i wVII bIII vw", "Vs I IV I vi IV"
    k = dict(attack=.16, vib=20, dip=.22, rel=.34)
    s.drone("P, S S S,", 1, .040)
    # every glass is a letter: few at first, then more and more
    for i, (b, n, p) in enumerate(((0, "S'", -.5), (.55, "g'", .6), (1.05, "P", -.1), (1.6, "R'", .4), (2.9, "P'", -.7), (4.4, "g'", .7), (5.9, "R'", -.4), (6.75, "P'", .3), (7.6, "R'", -.6), (17.0, "P", .2), (17.5, "S'", -.3))):
        s.m.add("glass", glassy(s.v, pitch(n) * s.sa * 2), s.at(b), .070, p)
    broken(s, 8, cb, (None, 5, None, 7, 6, None, 8, None), gain=.030, inst="bell", oct=0, grow=(.4, 1.2))
    for i, c in enumerate(cb.split()):
        for j in range(3 + i):
            q = CH[c].split()[j % 3]
            s.m.add("glass", glassy(s.v, pitch(q) * s.sa * (4 if j % 2 else 2)), s.at(8 + i, 4 * j / (3 + i)) + s.hum(.02), .030 + .004 * i, .8 * np.sin(2.1 * j + i))
    for b, n, p in ((0, "S", -.4), (1, "P", .5), (6, "g", -.5), (7, "R", .5), (8, "R", -.5), (10, "S'", .5), (12, "G", -.4), (14, "S'", .5), (15, "R'", -.5), (16, "G'", 0), (16.6, "S'", .4)):
        rubbed(s, b, n, 8, .024, 2, p)
    broken(s, 8, cb + " VIb wVII I", (0, 1, 2, 4, 5, 4, 3, 2), gain=.080, oct=0, grow=(.7, 1.4))
    pads(s, 2, ca, "strings", .009, att=1.2, rel=1.6, bass=.030)
    pads(s, 5, "wVII bIII vw", "ooh", .020, att=1.4, rel=1.8)
    pads(s, 8, cb, "ooh", .040, att=1.2, rel=1.7, bass=.045)
    pads(s, 11, "I vi IV", "aah", .024, att=1.3, rel=1.7)
    pads(s, 14, "VIb wVII I", "aah", .050, att=.9, rel=2.0, bass=.075)
    pads(s, 14, "VIb wVII I", "ooh", .050, att=.9, rel=2.6)
    pads(s, 8, cb + " VIb wVII I", "strings", .016, att=1.0, rel=1.8)
    pads(s, 14, "VIb wVII I", "strings", .022, oct=1, att=1.1, rel=2.2)
    s.sing(8, lowB, "ooh", 5, 1, .10, .04, attack=.3)
    s.sing(14, "d:4 | w:4 | G:3.5 -:.5", "aah", 6, 1, .13, .04, attack=.5)
    # the string that sings
    tune(s, 2, A, "hair", 1, .165, -.05, "vox", **k)
    tune(s, 8, B, "hair", 1, .205, -.05, "vox", **k)
    tune(s, 14, C, "hair", 1, .26, -.05, "vox", **k)
    tune(s, 11, "-:2 G:2 | D:2 /G:2 | m:3 -:1 | g:4 | /m:4 | /P:3 -:1", "hair", 1, .085, .45, "vox", **k)
    # up
    for b, ns, d in ((14, "d, S g d S' g' d' S''", 3.2), (15, "w, R m w R' m' w' R''", 3.0), (16, "S G P S' G' P' S'' G'' P'' S'''", 3.6)):
        s.gliss(b, 0, ns, d, "harp", .075 if b < 16 else .10, 1)
        for i, n in enumerate(ns.split()[:8]):
            s.m.add("glass", glassy(s.v, pitch(n) * s.sa * 2), s.at(b) + .2 + d * i / 8, .035, .7 * np.sin(1.9 * i))
    s.m.add("big", s.v.dhol(48, 2.0, .1), s.at(14), .22, 0)
    s.m.add("big", s.v.dhol(48, 2.0, .1), s.at(16), .36, 0)
    s.swell(16, 3.6, .050)
    w = curve(s.m, [(0, .25), (.12, .10), (.42, .10), (.75, .35), (.90, 1.0), (.95, .8), (1, .25)])
    loop_noise(s.m, bp(300, 1400, 1), (w, np.roll(w, 12000)), gain=.026)
    loop_noise(s.m, bp(1800, 5500, 1), (np.roll(w, 8000), w), gain=.014)
    for b, n in ((8, "S'"), (14, "S'"), (16, "G'")):
        s.bell(b, 0, n, .045, 1, .3, 7)
    return s.done()

def huff(v, dur, out=True):
    """The breath of something large: in, narrow and high; out, wide and warm."""
    t = tt(dur)
    u = t / dur
    e = (smooth(u / .16) * smooth((1 - u) / .75) if out else smooth(u / .7) * smooth((1 - u) / .14)) ** 1.3
    lo, hi = (620 - 260 * u, 1500 - 500 * u) if out else (520 + 420 * u, 1500 + 900 * u)
    y = noise_band(v.rng, len(t), lo, 340) + .5 * noise_band(v.rng, len(t), hi, 620) + (.7 if out else .1) * noise_band(v.rng, len(t), 190, 160) * (1 + .5 * np.sin(TAU * 27 * t))
    return edges(y * e * .6, .01, .05).astype(F)

def beast():            # the battle as an animal: it stands and breathes; it runs; it leaps; it stands again; then nothing holds it
    s = Song("beast", 103.83, 112, 36, 4, scale="SrgmPdn", rt=2.2)
    T = """S:1.5 r:.5 g:1 S:1 | ^P:3 d:.5 P:.5 | m:1.5 g:.5 ^r:2 | S:3 -:1 | S:1.5 r:.5 g:1 P:1 | ^d:3 n:1 | S':1 n:.5 d:.5 P:1 m:1 | ^P:3 -:1"""
    B = """^S':2 ^r':2 | n:2 d:1 P:1 | m:1 P:1 d:1 n:1 | ^S':3 -:1"""
    ct, cb = "S5 S5 bII S5 i VIb IVm S5", "S5/bII bIII/VIb IVm S5"
    al = "S5 S5 bII S5 " + ct + " " + ct + " S5 S5 bII S5 " + cb + " " + ct
    s.drone("S, S, P, S,", 1, .055)
    # low strings that gallop: long, short, short
    for b, c in enumerate(al.split()):
        if b < 4 or 20 <= b < 24: continue
        full = b >= 12
        for j, x in enumerate((1, None, 1, 1, 2, None, 1, 1, 1, None, 1, 1.5, 2, None, 1.5, 1)):
            if x is None: continue
            h = c.split("/")[j // 8 if "/" in c else 0]
            r = pitch(CH[h].split()[0])
            while r >= 1.3: r /= 2
            t = tt(.15)
            y = s.v.bowed(np.full(len(t), x * r * s.sa), edges(np.exp(-t / .085), .004, .05), 4)
            s.m.add("hair", y, s.at(b, j * .25) + s.hum(.003), (.21 if j % 4 == 0 else .14) * (1.15 if full else 1), .45 * (-1) ** j)
    pads(s, 0, al, "low", .055, oct=0, att=.10, rel=.3, voices=4)
    pads(s, 0, "S5 S5 bII S5", "ooh", .040, att=.8, rel=1.0)
    pads(s, 20, "S5 S5 bII S5", "ooh", .055, att=.8, rel=1.0)
    pads(s, 12, ct, "strings", .036, att=.10, rel=.35)
    pads(s, 24, cb + " " + ct, "strings", .042, att=.10, rel=.35)
    pads(s, 24, cb + " " + ct, "aah", .050, oct=1, att=.12, rel=.4)
    lips = {**LIPS, "attack": .06}
    # the tune: from the belly, then from the horns, then from everyone
    k = dict(attack=.05, vib=14, dip=.4)
    tune(s, 4, T, "hair", 1, .27, 0, "hair", **k)
    tune(s, 4, T, "hair", 0, .19, 0, "hair", **k)
    s.play(12, T, "horn", "horn", 1, .150, -.25, **lips)
    s.melody(12, T, "lead", 2, .13)
    tune(s, 12, T, "hair", 1, .16, .2, "hair", **k)
    s.sing(16, "S':4 | d:4 | S':2 m:2 | P:3 -:1", "aah", 6, 1, .17, .02)
    s.play(20, "-:1 S:1 ^P:5 -:1", "horn", "far", 1, .30, .6, **lips)
    s.play(22, "-:1 S:1 ^d:4 P:1 -:1", "horn", "far", 1, .30, -.6, **lips)
    s.play(24, B, "horn", "horn", 1, .130, -.25, **lips)
    s.sing(24, B, "aah", 8, 1, .30, .02)
    s.melody(24, B, "lead", 2, .14)
    s.play(28, T, "horn", "horn", 1, .150, -.25, **lips)
    s.sing(28, T, "aah", 8, 1, .28, .02)
    s.melody(28, T, "lead", 2, .17)
    tune(s, 28, T, "hair", 1, .20, .2, "hair", **k)
    # breath
    for b in (0, 1, 2, 3, 20, 21, 22, 23):
        s.m.add("breath", huff(s.v, 1.0, False), s.at(b, .1), .17, -.2)
        s.m.add("breath", huff(s.v, 1.15), s.at(b, 2), .30, .15)
    for b in list(range(4, 20)) + list(range(24, 36)):
        s.m.add("breath", huff(s.v, .40), s.at(b, (.5, 2.5)[b % 2]), .20, .35 * (-1) ** b)
    # drums: a heart, then feet
    v = s.v
    lib = {"H": (lambda: v.dhol(48, 1.6, .25), 1.5, 0), "h": (lambda: v.dhol(52, 1.0, .15), .9, 0), "D": (lambda: v.dhol(54, 1.6, .9), 1.7, 0), "d": (lambda: v.dhol(80, .9, .9), 1.1, -.35),
           "t": (lambda: v.dhol(118, .5, .8), .9, .4), "k": (v.rim, .7, .5), "F": (lambda: v.frame("dum"), 1.0, .1), "s": (v.shells, .5, -.5)}
    for b in (0, 20):
        s.knock(b, 3, "H . h . . . . . H . h . . . . .", lib, .25, .24)
        s.knock(b + 3, 1, "H . h . . . . . D . d t D d t t" if b else "H . h . . . . . d . . d . d t t", lib, .25, .26)
    s.knock(4, 8, "D . . t d . . t D . D t d . t . | D . . t d . t . D . D . d t d t", lib, .25, .22)
    s.knock(12, 8, "D . t t d . t t D . D t d . t t | D . t t d . D . D . D t d d t t", lib, .25, .26)
    s.knock(24, 12, "D . t t d . t D . D D t d t t t | D . t t d . D t D . D t d+D t d+D t", lib, .25, .28)
    s.knock(4, 16, "s . s s", lib, .25, .17)
    s.knock(24, 12, "s . s s", lib, .25, .20)
    s.knock(12, 8, ". . k . . . k . . . k . . k k .", lib, .25, .16)
    s.knock(24, 12, ". . k . . k . . . . k . . k k .", lib, .25, .18)
    for b in (4, 12, 24, 28):
        s.swell(b, 1.7, .10)
        s.m.add("big", v.dhol(44, 2.0, .6), s.at(b), .55, 0)
    for b, n in ((0, "S"), (2, "r"), (12, "S"), (20, "S"), (22, "r"), (24, "S"), (28, "S")):
        s.bell(b, 0, n, .06, 0, .3, 6)
    return s.done(big=.8)

def ages():             # the pool of the ages: fourteen strokes on a great bell, one for each; water, stone, a clay flute that remembers
    s = Song("ages", 98.0, 56, 14, 4, scale="SRgmPdw", rt=6.0)
    al = "S5 S5 wVII S5 bIII wVII i S5 VIb wVII i IVm wVII S5"
    s.drone("S, P, S S,", 2, .075)
    pads(s, 0, al, "low", .050, att=1.2, rel=1.8, voices=4)
    pads(s, 0, al, "ooh", .050, att=1.5, rel=2.0)
    pads(s, 4, "bIII wVII i S5 VIb wVII i IVm", "strings", .010, oct=1, att=1.6, rel=2.0)
    v = s.v
    for b, n in enumerate("S S w, S g w, S P d, w, S m w, S".split()):      # the fourteen
        s.m.add("bell", v.bell(pitch(n) * s.sa, 9), s.at(b), .15, (-.25, .25)[b % 2])
        s.m.add("bell", v.bell(pitch(n) * s.sa * 2, 7), s.at(b), .040, (.25, -.25)[b % 2])
        s.m.add("big", v.dhol(46, 2.0, .12), s.at(b), .30, 0)
        s.m.add("drum", v.frame("dum"), s.at(b, 2.5) + s.hum(.01), .16, .2)
        if b % 2: s.m.add("drum", v.frame("dum"), s.at(b, 3.5) + s.hum(.01), .10, -.2)
    T = """m:1 /R:2.5 -:.5 | -:4 | g:1 /P:2.5 -:.5 | m:.5 ^g:.5 /R:2.5 -:.5 | -:4 | S:.5 g:.5 /P:3 | /S':3 -:1 |
           w:1 P:.5 /m:2 -:.5 | g:1 P:1 /g:1.5 -:.5 | S':1 d:1 /m:1.5 -:.5 | R:1 m:1 /R:1.5 -:.5 | ~S:3 -:1"""
    k = dict(attack=.18, vib=12, dip=.2, rel=.4)
    tune(s, 2, T, "clay", 2, .20, -.15, **k)
    tune(s, 2.5, T, "clay", 2, .13, .8, "far", **k)
    s.sing(0, "S:4 | S:3 w,:1 | w,:4 | S:4 | g:4 | R:4 | S:4 | P,:4 | S:4 | R:4 | g:3 R:1 | S:4 | w,:4 | S:3.5 -:.5", "ooh", 5, 1, .16, .06, attack=.5, glide=.3)
    s.sing(4, "S:4 | w,:4 | S:4 | P,:4 | d,:4 | w,:4 | S:4 | m,:4 | w,:4 | S:3.5 -:.5", "ooh", 4, 0, .13, .06, attack=.5, glide=.3)
    broken(s, 0, al, (0, None, None, 1, None, 2, None, None), inst="lute", gain=.050, oct=0)
    drops(s, 0, 14, "S g P S' g' P'", 40, .055, 2)
    drops(s, 0, 14, "S' P' S''", 22, .035, 2)
    x = np.arange(s.m.N) / s.m.N * TAU
    loop_noise(s.m, bp(60, 260, 1), (.6 + .3 * np.sin(3 * x), .6 + .3 * np.sin(3 * x + 1)), gain=.030)
    for b, n, p in ((3, "P", .6), (6, "g", -.6), (10, "S'", .6), (13, "P", -.6)):
        rubbed(s, b, n, 6, .018, 2, p)
    return s.done()

MUSIC.update(letters=letters, ages=ages, beast=beast)

@amb(-27)
def amb_setu(m, v):      # wind along the bridge, ribbons that snap in it, wind-wheels, bells far down under the arches
    r, x = m.rng, np.arange(m.N) / m.N * TAU
    gust = lambda p: np.clip(.46 + .30 * np.sin(2 * x + p) + .18 * np.sin(5 * x + 2 * p + 1) + .09 * np.sin(11 * x + p), .08, None) ** 1.4
    loop_noise(m, bp(90, 420, 1), (gust(0), gust(.5)), gain=.040)
    loop_noise(m, bp(1000, 4200, 1), (gust(.2), gust(.9)), gain=.013)
    for k, (fc, p) in enumerate(((523, .3), (784, 2.2), (1175, 4.4))):      # the parapet sings its fifth and its ninth
        ph = TAU * np.cumsum(fc * 2 ** (.05 * np.sin((2 + k) * x + p) + .02 * np.sin(9 * x + p))) / SR
        ph = ph * (round(ph[-1] / TAU) * TAU / ph[-1])
        for c in (0, 1):
            n1, n2 = (filt(r.standard_normal(m.N).astype(F), lp(30, 2)) for _ in range(2))
            m.b["drum"][c] += (.55 / (1 + k * .5) * gust(.4 * k + .1) * (n1 * np.cos(ph) - n2 * np.sin(ph))).astype(F)
    for pan, hz, p, g in ((-.8, 9.5, .2, 1), (.7, 12.2, 1.1, .8), (.1, 7.3, 2.0, .6)):       # ribbons: each snap a little puff of cloth
        t = r.uniform(0, .1)
        while t < 19.9:
            w = gust(p)[int(t * SR) % m.N]
            if w > .22:
                y = tt(.055)
                m.add("drum", edges(white(r, len(y), bp(350, 2100, 2)) * np.exp(-y / .012), .003, .02).astype(F), t, .020 * g * w * r.uniform(.3, 1), pan)
            t += r.uniform(.7, 1.3) / (hz * (.6 + .6 * w))
    for i in range(34):                                 # a wheel that ticks round, faster in the gusts
        t = 20 * (i / 34 + .012 * np.sin(TAU * 2 * i / 34))
        m.add("pluck", v.wood((523, 587)[i % 2]), t, .012 + .010 * gust(.3)[int(t * SR) % m.N], .5)
    far = lambda n, d: filt(np.pad(v.bell(pitch(n) * 261.6, d), (0, SR)), lp(1700, 1)).astype(F)
    for t, n, p, g in ((1.6, "S'", -.6, .030), (2.5, "P", -.5, .024), (3.1, "R'", -.6, .018), (9.8, "G'", .6, .026), (10.6, "S'", .6, .022), (15.9, "P", .1, .024), (17.0, "R'", .2, .016)):
        m.add("bell", far(n, 6), t, g, p)

# --- voices of the animals and things of the bridge
def throat(s, f0, amp, forms, tilt=.8, rough=0.0, rate=60, breath=.15, sub=0.0):
    """A voice from a source and a mouth. f0, amp: arrays; forms: [(Hz, or an array for a mouth that moves, width, loudness), ...]; rough: how much the folds rattle; sub: every second beat weaker."""
    n = len(f0)
    f = f0 * (1 + .012 * white(s.rng, n, lp(25, 1)))
    ph = TAU * np.cumsum(f) / SR
    mouth = lambda hz: sum(g / (1 + ((hz - c) / (w / 2)) ** 2) for c, w, g in forms) + .015
    y = 0
    for k in range(1, int(min(110, 9000 / f0.max() + 1)) + 1):
        y = y + k ** -tilt * mouth(k * f) * np.sin(k * ph + 2.4 * k * k)
        if sub: y = y + sub * k ** -tilt * mouth((k - .5) * f) * np.sin((k - .5) * ph + k)
    air = sum(g * noise_band(s.rng, n, c, w * 1.3) for c, w, g in forms)
    y = y / (np.std(y) + 1e-9) + breath * air / (np.std(air) + 1e-9)
    if rough: y = y * np.clip(1 + rough * white(s.rng, n, lp(rate, 1)), .05, 3)
    return edges(y * amp * .3, .004, .03)

@fx(2.0, wet=.4, rt=1.8)
def transform(s):        # he becomes the animal: everything is drawn in, two beats of a heart, and it stands there
    x = tt(.62)
    s.add(edges(white(s.rng, len(x), bp(300, 3200, 1)) * (x / .62) ** 3, .01, .02), 0, .30); s.whoosh(0, .62, 260, 2600, .9, peak=.92)
    s.tone(0, .62, 73.4, 146.8, .30, None, (1, .6, .4, .2), att=.3)
    s.boom(.60, 50, 1.4, 1.5); s.boom(.86, 58, 1.0, .8); s.burst(.60, .2, 200, 2600, .8, .04)
    x = tt(1.0); f = env(x, [(0, 92), (.15, 118), (1.0, 70)])
    s.add(throat(s, f, env(x, [(0, 0), (.08, 1), (.5, .5), (1.0, 0)]), [(330, 200, 1), (760, 300, .5), (1500, 600, .15)], .9, .35, 40, .5), .62, .9)
    s.choir(.60, .55, (SA / 2, SA * .75, SA, SA * 1.5, SA * 2), .65, .05, .8); s.bell(.60, SA * 2, .40, 3); s.bell(.86, SA * 3, .28, 3)
    s.spark(.62, .9, 26, "S P S' R' P' S''", SA * 2, .55, .8, True); s.whoosh(.62, .8, 2400, 400, .5, peak=.08)

def hoot(s, t, d, f, g):
    x = tt(d)
    hz = f * (1 + .05 * np.sin(np.pi * np.clip(x / d, 0, 1)) - .03 * x / d) * (1 + .006 * np.sin(TAU * 6 * x))
    ph = TAU * np.cumsum(hz) / SR
    e = smooth(x / .06) * smooth((d - x) / (.45 * d))
    s.add(((np.sin(ph) + .16 * e * np.sin(2 * ph) + .05 * np.sin(3 * ph)) * e + noise_band(s.rng, len(x), hz * 1.02, 90) * e * .10), t, g)
@fx(2.6, wet=.6, rt=2.4, tone=3200)
def owl(s):
    hoot(s, 0, .42, 292, .85); hoot(s, .72, .14, 280, .55); hoot(s, .92, .14, 284, .6); hoot(s, 1.12, .75, 300, 1)

@fx(2.1, wet=.35, rt=1.6, drive=1.5)
def trumpet(s):          # an elephant
    d = 1.75; x = tt(d)
    f = env(x, [(0, 250), (.10, 380), (.35, 560), (.80, 610), (1.25, 520), (d, 300)]) * (1 + .035 * np.sin(TAU * 11 * x) * smooth((x - .3) / .3))
    a = env(x, [(0, 0), (.05, .7), (.30, 1), (1.1, .9), (d, 0)])
    s.add(throat(s, f, a, [(env(x, [(0, 700), (.4, 1250), (d, 900)]), 500, 1), (2300, 800, .7), (3600, 1000, .3)], .35, .45, 90, .35, .25))
    s.add(throat(s, f * .5, a * .5, [(420, 260, 1), (900, 400, .4)], .8, .5, 45, .3), .02); s.burst(0, .15, 200, 1200, .8, .05)
    s.add(throat(s, np.full(int(.35 * SR), 62.), env(tt(.35), [(0, 0), (.05, .8), (.35, 0)]), [(300, 200, 1), (700, 300, .4)], .8, .8, 30, .5), 1.65, .5)

@fx(1.9, wet=.14, rt=.8)
def gallop(s):           # three and a half strides: three feet, a fourth, and for a moment none
    for k, t0 in enumerate((0, .50, 1.0, 1.5)):
        for j, dt in enumerate((0, .095, .185, .265)):
            if k == 3 and j > 1: break
            g = (.65, .8, .9, 1)[j] * (.7, 1, .95, .7)[k] * s.rng.uniform(.85, 1.1); t = max(0, t0 + dt + s.rng.normal(0, .004))
            s.boom(t, (84, 96, 78, 90)[j], .22, .75 * g); s.burst(t, .07, 260, 1500, 1.2 * g, .014); s.burst(t + .012, .12, 700, 3800, .30 * g, .03)
            s.tone(t, .06, (620, 540, 700, 580)[j], 300, .22 * g, .012)

@fx(2.2, wet=.28, rt=1.4)
def neigh(s):            # a horse: high, shaking, coming down in steps, and the nostrils at the end
    d = 1.55; x = tt(d)
    shake = np.sin(TAU * np.cumsum(env(x, [(0, 9), (.6, 11.5), (d, 9)])) / SR)
    f = env(x, [(0, 560), (.12, 980), (.45, 900), (1.0, 640), (d, 380)]) * (1 + .11 * shake * smooth((x - .12) / .3))
    a = env(x, [(0, 0), (.05, .8), (.3, 1), (1.0, .75), (d, 0)]) * (1 + .45 * shake * smooth((x - .15) / .3))
    s.add(throat(s, f, a, [(env(x, [(0, 1100), (.3, 1700), (d, 900)]), 700, 1), (2900, 900, .55), (700, 400, .5)], .5, .22, 70, .22, .18))
    for t, g in ((1.55, 1), (1.72, .7), (1.86, .5)): s.whoosh(t, .16, 420, 900, .55 * g, peak=.3, f2=380)

@fx(1.9, wet=.3, rt=1.4, drive=1.8)
def bear(s):
    d = 1.6; x = tt(d)
    f = env(x, [(0, 78), (.25, 128), (.8, 112), (d, 62)])
    s.add(throat(s, f, env(x, [(0, 0), (.10, .8), (.35, 1), (1.0, .75), (d, 0)]), [(env(x, [(0, 320), (.3, 620), (d, 340)]), 260, 1), (env(x, [(0, 800), (.3, 1250), (d, 800)]), 420, .6), (2500, 900, .2)], .45, .75, 48, .7, .5))
    s.whoosh(1.35, .5, 700, 350, .35, peak=.3); s.boom(.05, 50, .9, .35)

@fx(2.9, wet=.55, rt=2.4)
def peacock_call(s):     # may-AW: up, open, and down; once near, once from the other side of the garden
    for t, g, m in ((0, 1, 1.0), (1.15, .5, 1.04)):
        d = .92; x = tt(d)
        f = m * env(x, [(0, 560), (.11, 900), (.22, 1040), (.48, 960), (d, 610)])
        a = env(x, [(0, 0), (.04, .55), (.20, 1), (.50, .9), (d, 0)])
        s.add(throat(s, f, a, [(env(x, [(0, 1300), (.14, 2300), (.30, 1500), (d, 1050)]), 620, 1), (env(x, [(0, 2600), (.2, 3300), (d, 2500)]), 800, .45), (900, 400, .5)], .55, .12, 80, .10), t, g)

def bee_hum():           # a loop of six seconds: seventeen bees and the heart they fly round
    rng = np.random.default_rng(seed_of("bee_hum"))
    n = sf.next_fast_len(6 * SR)
    x = np.arange(n) / n * TAU
    y = np.zeros(n)
    for i in range(17):
        a, b, c = rng.integers(1, 4), rng.integers(4, 9), rng.integers(10, 17)
        p = rng.uniform(0, TAU, 5)
        f = rng.choice([146.8, 174.6, 196, 220, 233]) * (1 + .030 * np.sin(a * x + p[0]) + .014 * np.sin(b * x + p[1]) + .006 * np.sin(c * x + p[2]))
        ph = TAU * np.cumsum(f) / SR
        ph = ph * (round(ph[-1] / TAU) * TAU / ph[-1]) + p[4]
        near = (.35 + .65 * (.5 + .5 * np.sin(rng.integers(1, 4) * x + p[3])) ** 2) * (1 + .15 * np.sin(c * 6 * x + p[1]))
        y += near * sum(k ** -.9 * (.25 + 1 / (1 + ((k * 200 - 480) / 200) ** 2) + .35 / (1 + ((k * 200 - 1500) / 500) ** 2)) * np.sin(k * ph + k * k) for k in range(1, 16))
    for f, g in ((SA / 2, 1.6), (SA * .75, .9), (SA, .7)):       # the heart: a warm fifth under the wings
        k = round(f * n / SR)
        y += g * np.sin(k * x) * (1 + .25 * np.sin(2 * x + f))
    y = filt(y, mul(lp(3800, 1), hp(70, 1)))
    return master(np.atleast_2d(y / np.abs(y).max()), -24, True, .6)
SFX["bee_hum"] = bee_hum

@fx(1.5, wet=.5, rt=1.8)
def thread(s):           # a line of light drawn out of nothing, and made fast
    x = tt(.8)
    f = SA * 4 * 2 ** (env(x, [(0, -.6), (.6, .58), (.8, .585)]))
    ph = TAU * np.cumsum(f) / SR
    e = smooth(x / .12) * smooth((.8 - x) / .3) * (.7 + .3 * np.sin(TAU * 23 * x))
    s.add((np.sin(ph) + .35 * np.sin(2.004 * ph) + .15 * np.sin(3.01 * ph)) * e, 0, .32); s.whoosh(0, .7, 1500, 5200, .28, peak=.75)
    s.add(s.v.harp(SA * 6), .62, .8); s.add(s.v.santoor(SA * 4), .62, .5); s.bell(.64, SA * 6, .18, 2); s.spark(.1, .9, 12, "P S' G' P'", SA * 2, .28, 1, True)

@fx(2.2, wet=.35, rt=1.6)
def bull(s):             # not angry: it only says that it is here
    d = 1.8; x = tt(d)
    f = env(x, [(0, 96), (.30, 112), (.75, 158), (1.25, 140), (d, 88)])
    s.add(throat(s, f, env(x, [(0, 0), (.12, .55), (.6, 1), (1.2, .9), (d, 0)]), [(env(x, [(0, 240), (.5, 560), (1.3, 480), (d, 260)]), 180, 1), (env(x, [(0, 800), (.5, 1050), (d, 800)]), 300, .45), (2300, 700, .10)], .75, .16, 40, .14))

@fx(.95, wet=.2, rt=.9)
def dog(s):              # two short barks, friendly
    for t, g, m in ((0, 1, 1), (.36, .85, 1.08)):
        x = tt(.21)
        f = m * env(x, [(0, 240), (.045, 430), (.10, 380), (.21, 205)])
        s.add(throat(s, f, env(x, [(0, 0), (.018, 1), (.09, .8), (.21, 0)]), [(env(x, [(0, 520), (.05, 900), (.21, 560)]), 330, 1), (1700, 500, .55), (2900, 900, .22)], .5, .40, 95, .32), t, g); s.boom(t, 105, .25, .25 * g)

@fx(1.1, wet=.22, rt=1.0)
def kite_catch(s):       # cloth takes the wind, the line goes tight
    s.burst(0, .16, 260, 3200, 1.3, .030); s.boom(0, 88, .3, .7); s.burst(.07, .10, 300, 2600, .7, .02); s.whoosh(.02, .9, 320, 1900, .9, peak=.35, f2=800)
    for i in range(7): s.burst(.16 + .075 * i, .05, 350, 2200, .45 * .8 ** i, .012)
    s.tone(.04, .5, 196, 293.7, .22, .20, (1, .5, .35, .2)); s.add(s.v.lute(SA), .05, .45); s.add(s.v.santoor(SA * 1.5), .14, .35); s.add(s.v.santoor(SA * 2), .22, .35)

@fx(1.9, wet=.5, rt=2.0)
def ice_grow(s):         # a breath, then crystals run ahead; deep down the ice sings as it takes the weight
    s.whoosh(0, .8, 900, 2600, .55, peak=.25, f2=1500)
    def tick(r, u):
        x = tt(r.uniform(.006, .02)); f = r.uniform(1800, 5200)
        return edges((np.sin(TAU * f * x) + .6 * white(r, len(x), bp(1500, 6500))) * np.exp(-x / .004), .0004, .002) * .5
    s.grains(.05, 1.3, 120, tick, .9, 1.4); s.spark(.10, 1.2, 22, "S R P S' R' G' P' S''", SA * 2, .55, 1, True)
    for t, f in ((.30, 900), (.85, 1150)): s.tone(t, .35, f * 2.2, f * .45, .16, .09, (1, .3), curve=.45)
    s.boom(.30, 74, .8, .45); s.bell(1.15, SA * 3, .35, 3); s.bell(1.15, SA * 4.5, .18, 2)

@fx(.95, wet=.28, rt=1.2)
def letter(s):           # paper, unfolded twice; two small notes
    for t, d, g in ((0, .13, 1), (.17, .16, .8)):
        def fold(r, u):
            x = tt(r.uniform(.003, .012))
            return edges(white(r, len(x), bp(1100, 6500)) * np.exp(-x / .003), .0004, .002) * .5
        s.grains(t, d, 34, fold, g); s.whoosh(t, d, 1500, 3600, .5 * g, peak=.4)
    s.add(s.v.harp(SA * 3), .22, .34); s.add(s.v.harp(SA * 4), .34, .38); s.bell(.34, SA * 4, .06, 2)

@fx(4.2, wet=.3, rt=1.8)
def rain_begin(s):       # one drop, three, and then all of them; far off the sky turns over
    ns = [pitch(q) * SA * 2 for q in "S P R' S' P' S''".split()]
    for i, t in enumerate((0, .42, .70, .98, 1.16, 1.33, 1.46, 1.58, 1.70, 1.80, 1.92, 2.05, 2.2, 2.4, 2.6)):
        s.add(drip(s.v, ns[int(s.rng.integers(6))]), t, (.42, .32)[i > 0] * s.rng.uniform(.6, 1)); s.burst(t, .03, 1200, 5000, .25, .004)
    x = tt(4.2); e = env(x, [(0, 0), (.9, .02), (2.3, 1), (3.0, .85), (4.2, 0)])
    imp = np.zeros(len(x)); k = 9000; at = s.rng.integers(0, len(x), k); imp[at] = s.rng.standard_normal(k) * s.rng.exponential(1, k)
    y = filt(imp, bp(1200, 5200, 1)); s.add(np.tanh(.5 * y / y.std()) * e + .35 * white(s.rng, len(x), bp(600, 4000, 1)) * e, 0, .24)
    x = tt(2.6); y = white(s.rng, len(x), bp(35, 180)) * (.5 + .5 * np.abs(white(s.rng, len(x), lp(3)))) * smooth(x / .35) * np.exp(-x / .8); s.add(edges(y, .02, .5), 1.25, .26)

# ------------------------------------------------------------------ the last battle
def host():             # the host of the Rakshasas: a march of iron out of the dark; against it one form after another raises its voice, they answer each other, and at last they are one song
    s = Song("host", 146.83, 118, 44, 4, scale="SrRgGmMPdDnN", rt=2.4)
    H = """S:1.5 S:.5 S:1 r:1 | S:3 -:1 | S:1.5 S:.5 g:1 r:1 | S:3 -:1 | S:1.5 S:.5 S:1 m:1 | ^g:2 r:2 | d,:1.5 n,:.5 r:1 n,:1 | S:3 -:1"""
    ch = "S5 S5 S5 S5 IVm bIII/bII bII S5"
    al = "S5 S5 bII S5 " + ch + " I V I iii i IV i bIII S5 S5 bII S5 S5 S5 I S5 IV V II V " + THEME_B_CH + " vi II V S5/bII"
    names, v = al.split(), s.v
    s.drone("S, S, P, S,", 1, .055)
    # the low pulse of the march: even steps, the last one stumbles forward
    for b, c in enumerate(names):
        g = .62 if 24 <= b < 28 else .85 if b < 4 or 16 <= b < 20 else 1.0
        pat = (1, None, 1, None, 1, None, 1, 1, 1, None, 1, None, 1, None, 1.5, None) if b % 2 == 0 else (1, None, 1, None, 1, None, 1, 1, 1, None, 1, None, 1.5, None, 2, 2)
        for j, x in enumerate(pat):
            if x is None: continue
            h = c.split("/")[j // 8 if "/" in c else 0]
            r = pitch(CH[h].split()[0])
            while r >= .99: r /= 2
            t = tt(.19)
            y = v.bowed(np.full(len(t), x * r * s.sa), edges(np.exp(-t / .10), .004, .05), 4)
            s.m.add("hair", y, s.at(b, j * .25) + s.hum(.003), (.36 if j % 4 == 0 else .23) * g, .4 * (-1) ** (j // 2))
    pads(s, 0, al, "low", .085, att=.10, rel=.35, voices=4)
    pads(s, 0, " ".join(names[:12]), "ooh", .036, oct=-1, att=.4, rel=.6)
    pads(s, 12, " ".join(names[12:24]), "strings", .022, att=.15, rel=.5)
    pads(s, 24, " ".join(names[24:32]), "strings", .030, att=.12, rel=.5)
    pads(s, 24, " ".join(names[24:32]), "ooh", .040, att=.5, rel=.8)
    pads(s, 32, " ".join(names[32:43]), "strings", .070, att=.12, rel=.5, bass=.09)
    pads(s, 32, " ".join(names[32:43]), "aah", .080, att=.15, rel=.6)
    lips = {**LIPS, "attack": .05}
    k = dict(attack=.05, vib=14, dip=.35)
    # the host: horns so low that one feels them more than one hears them
    s.play(0, "S:3 r:1 | S:3.5 -:.5 | r:3 g:1 | ^r:2 S:1.5 -:.5", "horn", "horn", -1, .115, 0, **lips)
    s.play(0, "S:3 r:1 | S:3.5 -:.5 | r:3 g:1 | ^r:2 S:1.5 -:.5", "horn", "horn", 0, .045, -.3, **lips)
    s.play(4, H, "horn", "horn", 0, .085, -.2, **lips)
    s.play(4, H, "horn", "horn", -1, .085, .2, **lips)
    s.play(8, "|".join(H.split("|")[4:]), "horn", "horn", 1, .040, .5, **lips)
    s.sing(8, "|".join(H.split("|")[4:]), "aah", 6, 0, .16, .02)
    # one after another: he who was first, the peacock, the beast
    a = THEME_A.split("|")
    tune(s, 12, "|".join(a[:4]), gain=.33, **k)
    s.melody(12, "|".join(a[:4]), "lead", 1, .15)
    s.play(13, "-:4 | -:4 | -:1 S:1 ^r:1 S:1", "horn", "far", 0, .34, .6, **lips)
    pk = "R:.5 m:.5 ^P:2.5 m:.5 | w:.5 D:.5 N:.5 /S':2.25 -:.25 | *R':.5 S':.5 w:.5 P:1.5 m:.5 P:.5 | m:.5 ~g:1.75 m:.25 R:1.25 -:.25"
    tune(s, 16, pk, gain=.34, pan=.15)
    tune(s, 16, pk, "vina", 1, .15, -.3)
    bt = "S:1.5 r:.5 g:1 S:1 | ^P:3 d:.5 P:.5 | m:1.5 g:.5 ^r:2 | S:3 -:1"
    s.play(20, bt, "horn", "horn", 1, .140, -.25, **lips)
    tune(s, 20, bt, "hair", 1, .22, .2, "hair", **k)
    tune(s, 20, bt, "hair", 0, .18, .1, "hair", **k)
    # they hear each other
    s.play(24, "S:1.5 r:.5 g:1 S:1", "horn", "horn", 1, .125, -.5, **lips)
    tune(s, 25, "R:.5 m:.5 ^P:2.5 m:.5", gain=.31, pan=.5)
    tune(s, 26, "N,:1 R:1 ^G:2", gain=.33, **k); s.melody(26, "N,:1 R:1 ^G:2", "lead", 1, .16)
    s.play(27, "^P:3 D:.5 P:.5", "horn", "horn", 1, .135, -.5, **lips)
    tune(s, 28, "P:.5 D:.5 N:.5 /S':2.25 -:.25", gain=.33, pan=.5)
    tune(s, 29, "G:1 M:.5 G:.5 R:2", gain=.33, **k); s.melody(29, "G:1 M:.5 G:.5 R:2", "lead", 1, .19)
    s.play(30, "R:1.5 R:.5 M:1 D:1 | ^P:3 -:1", "horn", "horn", 1, .150, -.4, **lips)
    tune(s, 30, "-:1 D:.5 N:.5 ^R':2 | M':.5 R':.5 N:.5 D:.5 N:1 R':.5 M':.5", gain=.31, pan=.4)
    s.melody(30, "D:1 N:1 R':2 | N:2 R':1 M':1", "lead", 1, .20)
    # and are one: the tune of the first, over it the peacock, under it the beast
    over = """S':.5 R':.5 ^G':2.5 R':.5 | D:.5 S':.5 ^G':2.5 R':.5 | P:.5 N:.5 ^G':2.5 R':.5 | G:.5 P:.5 ^S':2.5 N:.5 |
              N:.5 R':.5 ^P':2.5 M':.5 | D:.5 S':.5 ^D':2.5 P':.5 | *P':.5 M':.5 G':1 /R':2 | ^S':3 -:1"""
    under = """S:1.5 R:.5 G:1 S:1 | ^D,:3 S:.5 D,:.5 | G:1.5 P:.5 G:1 N,:1 | ^P:3 M:.5 G:.5 | P,:1.5 N,:.5 R:1 P,:1 | ^D:3 P:.5 G:.5 | R:1.5 M:.5 P:1 R:1 | S:3 -:1"""
    s.melody(32, THEME_B, "lead", 1, .34)
    s.melody(32, THEME_B, "lead", 2, .10)
    s.sing(32, THEME_B, "aah", 8, 1, .42, .02)
    s.melody(32, THEME_B, "flute", 1, .22, .1, glide=.05, attack=.04)
    tune(s, 32, over, gain=.24, pan=.45)
    tune(s, 32, over, "vina", 1, .13, .5)
    s.play(32, under, "horn", "horn", 1, .125, -.45, **lips)
    s.play(32, under, "horn", "horn", 0, .100, -.2, **lips)
    broken(s, 32, THEME_B_CH, (0, 2, 3, 4, 3, 5, 4, 2, 3, 5, 6, 5, 4, 3, 2, 3), .25, "santoor", .040, 0, .8)
    end = "|".join(a[4:7]) + "| S:2 -:2"
    s.melody(40, end, "lead", 2, .13); s.melody(40, end, "lead", 1, .36)
    s.sing(40, end, "aah", 8, 1, .44, .02)
    s.play(40, end, "horn", "horn", 1, .150, -.3, **lips)
    s.play(43, "-:2 S:1 r:1", "horn", "horn", 0, .10, 0, **lips)
    # war drums
    lib = {"G": (lambda: v.dhol(44, 2.2, .7), 1.9, 0), "D": (lambda: v.dhol(52, 1.6, .9), 1.6, 0), "d": (lambda: v.dhol(76, 1.0, .9), 1.15, -.35), "e": (lambda: v.dhol(88, .9, .8), 1.0, .3),
           "t": (lambda: v.dhol(120, .5, .8), .85, .5), "k": (v.rim, .7, .5), "K": (v.rim, .7, -.5), "F": (lambda: v.frame("dum"), 1.0, .1), "s": (v.shells, .5, -.5), "j": (v.jingle, .35, .5)}
    march = "G . . . d . e . D . . d e . d ."
    march2 = "G . . . d . e . D . D . d e d+t e"
    fill = "G . d d e . d d D t d e D+t d D+t d"
    big = "G . . d D . e . D . d e D . d t"
    s.knock(0, 4, "G . . . . . . . D . . . . . . . | G . . . . . . . D . . . d . e .", lib, .25, .26)
    s.knock(4, 7, march + " | " + march2, lib, .25, .24); s.knock(11, 1, fill, lib, .25, .27)
    s.knock(12, 3, "G . . . d . . e . . d . D . e .", lib, .25, .22); s.knock(15, 1, march2, lib, .25, .24)
    s.knock(16, 3, "G . F . . F . . D . F . . F F .", lib, .25, .23); s.knock(19, 1, "G . F . d . e . D . d e d e t t", lib, .25, .25)
    s.knock(20, 3, "G . d d D . d d D . d d D d d d", lib, .25, .23); s.knock(23, 1, fill, lib, .25, .26)
    s.knock(24, 4, "G . . . F . F . . . F . F . . .", lib, .25, .24)
    s.knock(28, 2, "G . . . d . e . D . . . d . e .", lib, .25, .22); s.knock(30, 1, march2, lib, .25, .23)
    s.knock(31, 1, "D . d . D . d . D d e d D+t d+e D+t d+e", lib, .25, .27)
    s.knock(32, 7, big + " | G . . d D . e . D . d D . d D t", lib, .25, .25); s.knock(39, 1, fill, lib, .25, .28)
    s.knock(40, 3, big, lib, .25, .26); s.knock(43, 1, "G . . . . . . . D . D . D d D+d D+d", lib, .25, .29)
    s.knock(4, 8, ". . k . . . K . . . k . . k K .", lib, .25, .14)
    s.knock(20, 4, ". . k . . . K . . . k . . k K .", lib, .25, .15)
    s.knock(28, 15, "s . k s s . K s s . k s s k K s", lib, .25, .16)
    s.knock(12, 12, "s . . s . . s .", lib, .25, .14)
    s.knock(32, 11, "j . . . j . j .", lib, .25, .16)
    for b, g in ((4, .10), (12, .07), (20, .10), (32, .16), (40, .12), (0, .12)):
        s.swell(b, 1.9, g)
    for b, n in ((0, "S,"), (4, "S,"), (8, "S,"), (12, "S"), (20, "S,"), (32, "S"), (32.02, "P"), (36, "P"), (40, "D")):
        s.bell(b, 0, n, .085, 0 if "," in n else 1, .3, 6)
    s.gliss(31, 2, "P N R' M' P' N' R'' P''", .95, "santoor", .09, 0)
    return s.done(-17.0, .66, .8)

CH.update({"rM": "r M d"})                             # the chord on the lowered second of Todi

def worldeater():       # Jagadantaka: two steps to the bar, each as wide as a valley; a motif in Todi. The title theme needs only three of its notes made whole again, and takes sixteen bars to do it
    s = Song("worldeater", 130.81, 62, 24, 4, scale="SrRgGMPdDN", rt=5.0)
    v = s.v
    W = """S:3 r:1 | g:2 r:1.5 -:.5 | S:2 d,:1 N,:1 | S:3.5 -:.5 | S:2 M:2 | ^g:2.5 r:1.5 | d:1 M:1 g:1 r:1 | S:3.5 -:.5"""
    slow = " ".join("|" if w == "|" else w.split(":")[0].replace("^", "") + ":" + str(2 * float(w.split(":")[1])) for w in THEME_A.split())
    dark = "S5 S5 rM S5 S5 i/rM rM S5"
    war = "V I V V V I S5 S5"
    light = "vi vi II II V V I I"
    al = dark + " " + war + " " + light
    s.drone("S, S, P, S,", 2, .10)
    pads(s, 0, al, "low", .060, oct=-1, att=.5, rel=1.0, voices=4)
    pads(s, 0, dark, "ooh", .060, oct=-1, att=1.0, rel=1.5)
    pads(s, 0, dark, "ooh", .026, oct=0, att=1.4, rel=1.6)
    pads(s, 4, " ".join(dark.split()[4:]), "aah", .040, oct=-1, att=.8, rel=1.2)
    pads(s, 8, war, "ooh", .055, att=.9, rel=1.5, bass=.05)
    pads(s, 16, light, "aah", .095, att=.5, rel=1.4, bass=.15)
    pads(s, 16, light, "ooh", .040, att=.9, rel=1.5)
    pads(s, 16, light, "strings", .070, att=.6, rel=1.4)
    pads(s, 18, "II II V V I", "aah", .024, oct=1, att=.9, rel=1.6)
    lips = {**LIPS, "attack": .12, "glide": .12}
    # the eater of worlds
    s.play(0, W, "horn", "horn", -1, .105, -.1, **lips)
    s.play(4, "|".join(W.split("|")[4:]), "horn", "horn", 0, .055, .3, **lips)
    s.sing(0, W, "ooh", 6, 0, .20, .05, attack=.3, glide=.25)
    s.melody(0, W, "low", 0, .16)
    # the theme in long notes: first a few voices, almost lost under him
    lw = slow.split("|")
    s.sing(8, "|".join(lw[:4]), "ooh", 5, 1, .24, .04, attack=.35, glide=.18)
    s.melody(8, "|".join(lw[:4]), "flute", 1, .22, attack=.2, glide=.16)
    for b, m in ((9, "-:2 S:1 r:1"), (11, "-:1 N,:1 d,:1 N,:1"), (13, "-:2 d,:1 N,:1"), (14, "S:2 g:2"), (15, "g:1.5 r:1.5 S:.5 -:.5")):
        s.play(b, m, "horn", "horn", -1, .115 if b > 13 else .085, -.2, **lips)
        s.play(b, m, "horn", "horn", 0, .05 if b > 13 else .035, .3, **lips)
    rest = "|".join(lw[4:])
    s.sing(16, rest, "aah", 9, 1, .52, .04, attack=.18, glide=.15)
    s.sing(16, rest, "aah", 5, 0, .20, .04, attack=.18, glide=.15)
    s.melody(16, rest, "lead", 1, .27, attack=.2)
    s.melody(16, rest, "lead", 2, .08, attack=.25)
    s.melody(16, rest, "flute", 1, .24, .1, attack=.15)
    s.play(16, rest, "horn", "horn", 1, .110, -.3, **lips)
    broken(s, 16, light, (0, 2, 3, 4, 5, 4, 3, 2), .5, "harp", .15, 0, grow=(.7, 1.3))
    s.play(23, "-:2 S:1 r:1", "horn", "horn", -1, .11, 0, **lips)
    # the steps
    def foot(b, q, g):
        s.m.add("big", v.dhol(38, 2.4, .35), s.at(b, q), g, 0)
        s.m.add("big", v.dhol(56, 1.8, .7), s.at(b, q) + .012, g * .80, .15 if q else -.15)
        t = tt(1.4)
        s.m.add("big", edges(white(s.rng, len(t), bp(45, 260)) * np.exp(-t / .38), .004, .3).astype(F), s.at(b, q) + .03, g * .40, 0)
    for b in range(24):
        k = 1.0 if b < 8 else .8 if b < 16 else 1.05
        foot(b, 0, .74 * k); foot(b, 2, .54 * k)
        if b % 4 == 3:
            for j, q in enumerate((2.75, 3, 3.25, 3.5, 3.75)): s.m.add("big", v.dhol(66, 1.2, .8), s.at(b, q) + s.hum(.006), (.16 + .05 * j) * k, .4 * (-1) ** j)
        elif b >= 4:
            s.m.add("big", v.dhol(66, 1.2, .8), s.at(b, 3.5) + s.hum(.006), .22 * k, .35)
    for b in range(16, 23):
        for q in (1, 1.5, 3): s.m.add("drum", v.dhol(96, .8, .7), s.at(b, q) + s.hum(.006), .16, (-.4, .4)[q == 1.5])
    for b, n, g in ((0, "S", .17), (2, "r", .13), (4, "S", .17), (6, "r", .13), (8, "S", .14), (10, "P", .11), (12, "S", .13), (14, "S", .16), (16, "D,", .16), (18, "R", .15), (20, "P,", .16), (22, "S", .19)):
        s.m.add("bell", v.bell(pitch(n) * s.sa, 9), s.at(b), g, (-.25, .25)[b // 2 % 2])
        s.m.add("bell", v.bell(pitch(n) * s.sa / 2, 9), s.at(b), g * .6, 0)
        if b >= 16: s.m.add("bell", v.bell(pitch(n) * s.sa * 4, 6), s.at(b, 0), g * .30, .4)
    s.swell(4, 3.4, .07); s.swell(16, 3.8, .15); s.swell(22, 3.6, .11)
    x = np.arange(s.m.N) / s.m.N * TAU
    loop_noise(s.m, bp(50, 240, 1), (.6 + .4 * np.cos(x), .6 + .4 * np.cos(x + .4)), gain=.028)
    return s.done(-17.0, .75, .8)

def allforms():         # all his forms become one: a single voice, then another, then all; at 34 seconds they are one chord, and after it there is only width
    s = Song("allforms", 146.83, 60, 30, 2, scale="SRGmMPDN", rt=5.0)
    v = s.v
    s.drone("P, S S S,", 2, .045)
    k = dict(attack=.14, vib=14, dip=.25, rel=.4)
    # one thin voice after another, each with the first notes of its own tune
    tune(s, 0, "N,:1 R:1 ^G:2", gain=.26, pan=-.1, **k)
    tune(s, 2, "S:1.5 R:.5 G:1 S:1 | ^P:3 D:.5 P:.5", "hair", 1, .15, .5, "vox", **k)
    tune(s, 4, "R:.5 M:.5 ^P:2.5 M:.5 | M:1 ^D:3", gain=.24, pan=-.5, **k)
    s.play(6, "R:1 M:3 | D:1 N:1 R':2", "clay", "flute", 1, .24, .35, **{**LIPS, "attack": .2})
    s.play(8, "P:1 N:1 ^G':2", "reed", "flute", 1, .085, -.6, attack=.12)
    s.play(9, "G:2 | D:2 S':2", "horn", "far", 1, .28, .7, **LIPS)
    s.sing(10, "G:2 D:2 | S':4 | N:2 R':4", "ooh", 6, 1, .20, .05, attack=.4)
    tune(s, 10, "D:1 S':1 ^G':2 | m':2 D:1 S':1", "hair", 1, .14, -.35, "vox", **k)
    tune(s, 12, "D:.5 S':.5 ^m':3 | R':.5 M':.5 ^P':2.5 M':.5 | D':1 P':1", gain=.22, pan=.45, **k)
    last = "P:1 D:1 N:1 R':1"
    s.melody(15, last, "lead", 1, .16); s.melody(15, last, "flute", 1, .24); s.sing(15, last, "aah", 8, 1, .26, .03)
    s.play(15, last, "horn", "horn", 1, .085, -.3, **LIPS)
    # the ground under them rises
    for b, c, n, g in ((4, "I", 2, .012), (6, "II", 2, .018), (8, "iii", 2, .024), (10, "vi", 2, .032), (12, "IVq", 2, .040), (14, "V", 3, .052)):
        s.chords(b, c, "ooh", g * 1.1, 0, n, g * .9, att=1.2, rel=1.5)
        if b >= 8: s.chords(b, c, "strings", g * .55, 0, n, att=1.0, rel=1.4)
        if b >= 12: s.chords(b, c, "aah", g * .8, 0, n, att=1.0, rel=1.2)
    for b, inst, g, o, pat in ((6, "lute", .050, 0, (0, None, 2, None)), (8, "kora", .045, 0, (3, 1, None, 2)), (10, "santoor", .035, 1, (0, 2, 1, 3)), (11, "lyre", .040, 0, (None, 4, 3, 5)),
                              (12, "balafon", .035, 1, (0, None, 1, 2)), (13, "harp", .070, 1, (0, 2, 3, 4, 5, 4, 3, 2)), (14, "bell", .012, 1, (3, None, 4, None))):
        names = "II II iii iii vi vi IVq IVq V V V".split()[b - 6:]
        broken(s, b, " ".join(names), pat, .25 if inst in ("santoor", "harp") else .5, inst, g, o, .9, grow=(.5, 1.5))
    for i in range(30):                                 # a roll out of the depth
        s.m.add("big", v.dhol(54, 1.5, .5), s.at(17) - 5.5 * (1 - (i / 30) ** 1.12), .03 + .0115 * i, .3 * (-1) ** i)
    s.m.add("big", v.swell(5.5).astype(F), s.at(17) - 5.5, .20, .2)
    s.gliss(16, 0, "P N R' P' N' R'' P''", 1.9, "harp", .10, 0)
    # one
    s.m.add("big", v.dhol(44, 2.4, .5), s.at(17), .95, 0); s.m.add("big", v.dhol(60, 1.8, .6), s.at(17), .5, 0)
    s.m.add("big", v.swell(4.0, False).astype(F), s.at(17), .17, 0)
    for b, c, n, g in ((17, "I", 2, 1.25), (19, "I", 2, 1.15), (21, "vi", 2, 1.1), (23, "iii", 2, 1.0), (25, "I", 5, .72)):
        a = .06 if b == 17 else .7
        s.chords(b, c, "aah", .080 * g, 0, n, att=a, rel=1.8); s.chords(b, c, "aah", .060 * g, 1, n, att=a, rel=1.8)
        s.chords(b, c, "strings", .050 * g, 0, n, .17 * g, att=a, rel=1.8); s.chords(b, c, "strings", .040 * g, 1, n, att=a, rel=1.8)
        s.chords(b, c, "ooh", .050 * g, 0, n, att=a, rel=2.4)
        if b == 17: s.chords(b, c, "low", .055, -1, n, att=.05, rel=1.5)
    s.sing(17, "^S':3.5 -:.5", "aah", 8, 1, .34, .02); s.sing(17, "^G':3.5 -:.5", "aah", 6, 1, .24, .02)
    s.melody(17, "^S':3.5 -:.5", "lead", 1, .20); s.play(17, "^S':3.5 -:.5", "horn", "horn", 1, .12, -.3, **LIPS)
    B = "|".join(THEME_B.split("|")[:3]) + "| M:.5 P:.5 M:.5 G:.5 ^G:4"
    s.sing(19, B, "aah", 8, 1, .26, .04, attack=.16); s.melody(19, B, "lead", 1, .16)
    tune(s, 19, B, gain=.26, **k); s.melody(19, B, "lead", 2, .07)
    broken(s, 17, "I I I I vi vi iii iii I I I", (0, 2, 3, 4, 5, 6, 5, 4), .25, "harp", .085, 1, .9, grow=(1.3, .3))
    s.gliss(17, 0, "S G P S' G' P' S'' G'' P''", 1.5, "santoor", .09, 1)
    for b, q, n, g in ((0, 0, "S'", .035), (4, 0, "P", .035), (8, 0, "N", .04), (12, 0, "D", .05), (14, 0, "P", .06), (17, 0, "S", .20), (17, 0, "S'", .14), (17, .5, "G'", .10), (18, 0, "P'", .08), (19, 0, "S''", .06), (21, 0, "D", .08), (23, 0, "N", .06), (25, 0, "S'", .07), (27, 0, "P'", .035)):
        s.bell(b, q, n, g, 1, .5 * np.sin(b * 2.3 + q), 8)
    for i, (b, n) in enumerate(((1, "P"), (3, "S'"), (5, "R'"), (25, "G'"), (26, "S'"), (27, "R'"), (28, "P"), (29, "S'"))):
        s.m.add("glass", glassy(v, pitch(n) * s.sa * 2), s.at(b, .5), .045, .8 * np.sin(2.1 * i))
    rubbed(s, 25, "S'", 8, .025, 1, -.4); rubbed(s, 27, "P", 7, .025, 2, .4)
    return s.done(-17.5, .7, .8)

def bird(v, kind, f):
    """A small bird: thrush (a few round whistles), wren (a rattle that falls), tit (two notes, over and over), lark (runs on and on)."""
    r, out = v.rng, []
    def note(d, a, b, g=1.0, bow=0.0):
        t = tt(d); u = t / d
        hz = f * (a + (b - a) * smooth(u) + bow * np.sin(np.pi * u))
        ph = TAU * np.cumsum(hz) / SR
        return (np.sin(ph) + .06 * np.sin(2 * ph)) * smooth(t / .012) * smooth((d - t) / (d * .5)) * g
    gap = lambda d: np.zeros(int(d * SR))
    if kind == "thrush":
        for i in range(int(r.integers(3, 6))):
            a = r.choice([.75, .84, 1, 1.12, 1.26]); out += [note(r.uniform(.10, .24), a, a * r.uniform(.88, 1.16), r.uniform(.6, 1), r.uniform(-.06, .10)), gap(r.uniform(.05, .16))]
    elif kind == "wren":
        for i in range(14): out += [note(.045, 1.3 - .03 * i, 1.05 - .03 * i, .4 + .6 * np.sin(np.pi * (i + 1) / 15)), gap(.022)]
    elif kind == "tit":
        for i in range(3): out += [note(.13, 1.2, 1.17, 1), gap(.04), note(.17, .93, .91, .85), gap(.12)]
    else:
        for i in range(26):
            a = r.uniform(.85, 1.35); out += [note(r.uniform(.03, .08), a, a * r.uniform(.8, 1.25), .3 + .7 * np.sin(np.pi * (i + 1) / 27)), gap(r.uniform(.005, .03))]
    return np.concatenate(out).astype(F)

def worldsaved():       # the morning after: the birds begin, one flute, the title theme at rest
    s = Song("worldsaved", 146.83, 62, 20, 4, rt=4.4)
    v = s.v
    ca, cc = THEME_A_CH, "V vi II V V I IVq I"
    s.drone("P, S S S,", 1.5, .060)
    k = dict(attack=.12, vib=14, dip=.25, rel=.4)
    pads(s, 0, "I IVq I V", "ooh", .040, att=1.5, rel=2.0, bass=.030)
    pads(s, 4, ca, "ooh", .040, att=.9, rel=1.5, bass=.045)
    pads(s, 4, ca, "strings", .012, att=1.0, rel=1.5)
    pads(s, 12, cc, "ooh", .040, att=.9, rel=1.6, bass=.045)
    pads(s, 12, cc, "strings", .018, att=.9, rel=1.6)
    pads(s, 12, "V vi II V", "aah", .024, att=1.0, rel=1.6)
    tune(s, 1, "-:2 P:1 ^D:1 | /P:3 -:1 | -:1 G:1 M:.5 /R:1.5", gain=.21, pan=-.1, **k)
    tune(s, 4, THEME_A, gain=.28, **k)
    C = "P:1 D:1 N:1 R':1 | ^S':3 -:1 | D:1 P:1 M:1 G:1 | ^R:3 -:1"
    tune(s, 12, C, gain=.26, **k)
    tune(s, 12, C, "hair", 0, .130, .3, "vox", **k)
    tune(s, 16, "G:1.5 M:.5 R:1 N,:1 | S:3.5 -:.5 | D:1.5 S':.5 /D:2 | ~P:3 -:1", gain=.24, **k)
    s.play(17, "-:1 P:1 D:1 N:1 | S':3 -:1", "clay", "far", 1, .30, .6, attack=.2)
    broken(s, 4, ca, (0, 2, 3, 4, 5, 4, 3, 2), .5, "harp", .085, 0)
    broken(s, 12, cc, (0, 2, 3, 5, 6, 5, 3, 2), .5, "harp", .090, 0, grow=(1.1, .7))
    broken(s, 0, "I IVq I V", (0, None, 2, None, 4, None, 3, None), .5, "harp", .060, 0)
    s.knock(8, 8, "F . . . . f . .", {"F": (lambda: v.frame("dum"), 1, 0), "f": (lambda: v.frame("dum"), .55, .2)}, .5, .10)
    # first one bird, then its neighbours; under the tune they sit further off
    for b, kind, f, g, p in ((.1, "thrush", 2300, 1.0, -.5), (.9, "thrush", 2450, .9, -.5), (1.35, "tit", 3500, .5, .7), (2.1, "thrush", 2300, .9, -.5), (2.6, "wren", 4100, .45, .3), (3.1, "tit", 3500, .6, .7), (3.5, "lark", 3300, .5, .0),
                             (5.8, "thrush", 2450, .5, -.6), (7.75, "tit", 3500, .4, .7), (9.8, "wren", 4100, .3, .4), (11.7, "thrush", 2300, .6, -.6), (13.7, "lark", 3300, .4, .1), (15.7, "tit", 3500, .45, .7), (16.9, "thrush", 2450, .6, -.6),
                             (17.8, "wren", 4100, .4, .4), (18.6, "thrush", 2300, .8, -.5), (19.2, "lark", 3300, .5, .1), (19.6, "tit", 3500, .5, .7)):
        s.m.add("glass", bird(v, kind, f), s.at(b), .036 * g, p)
    x = np.arange(s.m.N) / s.m.N * TAU
    loop_noise(s.m, bp(400, 2200, 1), (.6 + .4 * np.sin(5 * x), .6 + .4 * np.sin(5 * x + 1)), gain=.0045)
    for b, n in ((0, "S'"), (4, "P"), (8, "D"), (12, "R'"), (16, "P"), (17, "S'"), (19, "G'")):
        s.bell(b, 0, n, .045, 1, .35 * (-1) ** b, 7)
    return s.done(-18.5, .85)

MUSIC.update(host=host, worldeater=worldeater, allforms=allforms, worldsaved=worldsaved)

@fx(3.3, wet=.45, rt=2.2, drive=1.6)
def rk_horn(s):          # three horns that do not agree, bent up out of a groan and let fall again
    d = 2.9; x = tt(d)
    f = env(x, [(0, .74), (.35, 1), (2.1, 1.0), (d, .80)]); a = env(x, [(0, 0), (.22, .8), (.8, 1.08), (2.0, 1.1), (d, 0)])
    rattle = 1 + .28 * np.sin(TAU * 31 * x) * smooth((x - .5) / .8)
    for hz, g in ((73.4, 1), (77.8, .75), (110, .55), (146.8, .35)): s.add(s.v.horn(hz * f * (1 + s.rng.normal(0, .003)), a) * rattle, 0, g)
    s.boom(.02, 46, 1.4, 1.2); s.whoosh(0, 2.6, 180, 700, .5, peak=.6)
@fx(3.3, wet=.5, rt=2.2)
def rk_roar(s):          # near ones that can be told apart, and behind them thousands
    for i in range(26):
        t0 = abs(s.rng.normal(0, .16)); d = s.rng.uniform(1.5, 2.9 - t0); x = tt(d); m = s.rng.uniform(.75, 1.9)
        f = m * env(x, [(0, 88), (.25 * d, 150), (.65 * d, 132), (d, 78)]); o = s.rng.uniform(.85, 1.2)
        s.add(throat(s, f, env(x, [(0, 0), (.14, .8), (.35 * d, 1), (.7 * d, .7), (d, 0)]), [(o * 560, 300, 1), (o * 1050, 380, .7), (2500, 900, .22)], .7, .55, 45, .6, .3), t0, .30 * s.rng.uniform(.5, 1))
    x = tt(3.2); e = env(x, [(0, .1), (.5, 1), (1.7, .9), (3.2, 0)])
    for lo, hi, g in ((160, 420, .8), (450, 1100, 1), (1100, 2600, .35)): s.add(edges(white(s.rng, len(x), bp(lo, hi)) * (1 + .25 * white(s.rng, len(x), lp(9))) * e, .02, .2), 0, .20 * g)
    s.boom(.05, 48, 1.6, .7)
@fx(2.6, wet=.4, rt=2.2, drive=1.4)
def rk_drum(s):
    s.boom(0, 44, 2.2, 1.2); s.boom(.004, 72, 1.6, 1.3); s.boom(.004, 113, .9, .6); s.burst(0, .12, 160, 2200, 1.8, .02); s.burst(.02, 1.4, 80, 420, 1.0, .30)
@fx(1.0, wet=.4, rt=1.3)
def rk_down(s):          # iron lets go, and what was held in it goes up
    s.burst(0, .12, 350, 3000, .9, .02); s.tone(0, .4, 150, 62, .55, .12, (1, .6, .4)); s.tone(0, .3, 610, 590, .16, .06, (1, 0, .5, 0, .4))
    s.whoosh(.03, .75, 420, 3400, .75, peak=.25); s.spark(.06, .65, 22, "S G P S' R' G' P' S''", SA * 2, .8, .9, True); s.choir(.06, .35, (SA, SA * 1.5, SA * 2), .30, .12, .4)
@fx(.75, wet=.18, rt=.9)
def rk_arrow(s):         # string of horn, then something black that hums as it goes by
    s.tone(0, .18, 118, 92, .7, .05, (1, .7, .5, .3)); s.burst(0, .06, 300, 2200, .8, .012)
    s.whoosh(.02, .62, 1500, 500, 1.1, peak=.28, f2=320); s.tone(.02, .6, 196, 147, .28, None, (1, .8, .3, .4), att=.05, vib=.05, vr=33)
@fx(3.0, wet=.35, rt=1.8, drive=1.3)
def standard_fall(s):    # it breaks low down, leans, and is a long time falling
    iron = (1, 1.52, 2.31, 2.98, 4.17, 5.43)
    def clang(t, f, g, d): s.add(s.v.partials(f, 1.6, np.array([.7, .6, .5, .35, .25, .15]), np.array([.55, .4, .32, .2, .14, .08]) * d, np.array(iron)), t, g)
    s.burst(0, .16, 250, 4500, 1.5, .025); clang(0, 233, .75, 1); s.boom(0, 74, .6, .9)
    x = tt(1.15); s.add(throat(s, env(x, [(0, 62), (.5, 95), (1.15, 148)]), env(x, [(0, .2), (.4, .7), (1.05, 1), (1.15, 0)]), [(420, 200, 1), (1150, 300, .7), (2300, 500, .4)], .5, 1.0, 35, .3), .18, .55)
    s.whoosh(.55, .85, 220, 1100, .9, peak=.85)
    s.boom(1.38, 44, 1.5, 1.6); s.burst(1.38, .5, 90, 2400, 1.4, .08); clang(1.38, 175, .9, 1.2); clang(1.56, 262, .45, .8); clang(1.80, 311, .30, .7); clang(1.95, 294, .16, .5)
    s.crackle(1.42, 1.0, 70, .8); s.whoosh(1.45, 1.1, 300, 900, .4, peak=.2, f2=250)
def maw():               # a loop of three seconds: everything goes in and nothing comes out; bands of wind that climb without end, one fading in below as another is lost above
    rng = np.random.default_rng(seed_of("maw"))
    n = sf.next_fast_len(3 * SR)
    u = np.arange(6 * n) / (6 * n)                      # each band climbs for six rounds and is laid over itself, so there is no seam
    w = np.sin(np.pi * u) ** 1.5
    fc = 75 * 2 ** (5.2 * u)
    y = .9 * w * (noise_band(rng, 6 * n, fc, 45) * (1 - u) + noise_band(rng, 6 * n, fc, 420) * u)
    ph = TAU * np.cumsum(fc * .75) / SR
    y += .55 * w * (1 - u) ** 1.5 * sum(k ** -1.1 * np.sin(k * ph + k * k) for k in range(1, 6))
    for _ in range(90):                                 # splinters flying in: each one shrinks and rises
        i, m = int(rng.integers(0, 5 * n)), int(rng.uniform(.05, .16) * SR)
        v = np.arange(m) / m
        y[i:i + m] += rng.uniform(.1, .5) * np.sin(TAU * np.cumsum(rng.uniform(300, 900) * 2 ** (1.6 * v)) / SR) * v ** 2 * smooth((1 - v) / .15)
    y = y.reshape(6, n).sum(0)
    x = np.arange(n) / n * TAU
    y = y * (1 + .22 * np.sin(2 * x) + .16 * np.sin(23 * x)) + .55 * np.sin(round(41 * n / SR) * x) * (1 + .4 * np.sin(2 * x))
    y = filt(y, mul(lp(4200, 1), hp(38, 2)))
    return master(np.atleast_2d(y / np.abs(y).max()), -17, True, .6)
SFX["maw"] = maw
@fx(2.0, wet=.3, rt=1.6, drive=1.3)
def world_throw(s):      # something the size of a hill leaves a hand
    s.boom(0, 52, 1.0, .9); s.burst(0, .3, 70, 700, .8, .08); s.whoosh(0, 1.7, 130, 520, 1.6, peak=.38, f2=95); s.whoosh(.1, 1.5, 420, 1300, .7, peak=.35, f2=300)
    x = tt(1.7); s.add(edges(white(s.rng, len(x), bp(40, 190)) * (.55 + .45 * np.sin(TAU * np.cumsum(env(x, [(0, 5), (.7, 8), (1.7, 4)])) / SR)) * env(x, [(0, .3), (.6, 1), (1.7, 0)]), .01, .2), 0, .55)
    s.tone(0, 1.6, 78, 47, .35, None, (1, .5, .3), att=.1)
@fx(2.5, wet=.4, rt=2.0, drive=1.5)
def world_break(s):      # a dead world: crust, stones, dust; and in the dust a little of the light that was in it
    s.boom(0, 40, 1.9, 1.5); s.boom(.01, 70, .9, .9); s.burst(0, .5, 120, 4200, 1.9, .06); s.burst(.09, .35, 200, 2800, 1.2, .05); s.burst(.05, 1.6, 50, 420, 1.0, .4)
    def stone(r, u):
        x = tt(r.uniform(.04, .14)); f = r.uniform(170, 900) * (1 - .4 * u)
        return edges((np.sin(TAU * f * x) + .5 * np.sin(TAU * 1.73 * f * x) + .5 * white(r, len(x), bp(300, 2600))) * np.exp(-x / .022), .001, .02) * .6
    s.grains(.08, 1.5, 60, stone, .75, 1.7); s.crackle(.03, 1.5, 120, .9); s.spark(.35, 1.2, 14, "S P S' G' P'", SA * 2, .30)
@fx(.72, wet=.5, rt=1.2)
def step_into(s):        # one breath: he goes out of one form as he comes into the other
    s.whoosh(0, .34, 700, 2600, .75, peak=.85); s.whoosh(.26, .42, 2800, 600, .75, peak=.12)
    s.spark(0, .32, 13, "S G P S' G' P' S''", SA * 2, .7, 1, True); s.bell(.28, SA * 3, .50, 1.4); s.bell(.28, SA * 2, .35, 1.2); s.choir(.06, .25, (SA, SA * 1.5, SA * 2), .38, .18, .28); s.boom(.28, 88, .3, .35)
@fx(3.6, wet=.55, rt=2.6)
def all_forms(s):        # thirty-nine lights: a wave of them runs across the field, and the chord stands
    ns = "S, P, S G P D S' G' P' S'' G'' P'' S'''".split()
    for i in range(39):
        t = .75 * (i / 38) ** .8; f = pitch(ns[i // 3]) * SA * (1, 1.002, 1.5 if i // 3 in (0, 2, 6) else .998)[i % 3]
        s.bell(t, f, .32 * (1 - .012 * i), 3.2)
    s.whoosh(0, .95, 350, 3600, .8, peak=.8); s.boom(0, 58, 1.0, .6)
    s.boom(.78, 46, 1.8, 1.3); s.boom(.78, 69, 1.0, .6)
    s.choir(.35, 2.0, (SA / 2, SA * .75, SA, SA * 1.25, SA * 1.5, SA * 2, SA * 2.5, SA * 3), .85, .45, 1.1)
    x = tt(2.2)
    for hz in (SA / 2, SA * .75, SA): s.add(s.v.horn(np.full(len(x), hz), env(x, [(0, 0), (.10, .95), (1.0, .8), (2.2, 0)])), .76, .22)
    s.spark(.7, 2.0, 40, "S' G' P' S'' G'' P''", SA * 2, .40)
@fx(4.8, wet=.4, rt=2.4)
def merge(s):            # they run together: thirty-nine sparks, closer and closer, up and up; the hit is at 3.4 s
    T = 3.4
    ns = "S, G, P, S G P D S' R' G' P' S'' G'' P''".split()
    for i in range(39):
        t = T * (1 - (1 - i / 39) ** 1.7) - .02 * (i > 0) ; f = pitch(ns[int(i / 39 * len(ns))]) * SA
        s.bell(t, f, .26 + .14 * i / 39, 1.2); s.whoosh(max(0, t - .12), .16, 500 + 40 * i, 1800 + 60 * i, .28, peak=.8)
    x = tt(T); e = .85 * (x / T) ** 1.5 + .15
    for r, g in ((.25, .9), (.375, .7), (.5, .7), (.75, .45), (1, .4)):
        f = SA * r * 2 ** env(x, [(0, 0), (T, 1)])
        s.add(edges(filt(sum(osc_saw(f * c, len(x), s.rng.uniform()) for c in (.996, 1, 1.004)), AAH) * e, .05, .03), 0, .9 * g)
    s.add(edges(noise_band(s.rng, len(x), 250 * 14 ** (x / T), 500) * e, .02, .03), 0, .35)
    for i in range(20): s.boom(T * (1 - (1 - i / 20) ** 1.5), 62 + i, .4, .10 + .03 * i)
    s.boom(T, 42, 1.4, 2.2); s.boom(T, 66, .9, 1.1); s.burst(T, .35, 150, 4000, 1.6, .05)
    s.choir(T, .7, (SA / 2, SA, SA * 1.25, SA * 1.5, SA * 2, SA * 3), 1.3, .015, .65); s.bell(T, SA * 2, .8, 2.5); s.bell(T, SA * 3, .5, 2.5)
@fx(6.2, wet=.40, rt=4.2, drive=2.6)
def last_blow(s):        # for a second the world breathes in, then nothing; at 1.1 s every hand there has ever been
    x = tt(1.0); e = .30 + .70 * (x / 1.0) ** 2.6
    s.add(edges(noise_band(s.rng, len(x), 300 * 9 ** x, 420) * e, .001, .008), 0, .50); s.add(edges(white(s.rng, len(x), bp(60, 400)) * e, .001, .008), 0, .28)
    T = 1.1
    for f, d, g in ((38, 2.4, 4.6), (55, 2.0, 3.4), (82, 1.4, 2.6), (124, .8, 1.6)): s.boom(T, f, d, g)
    s.burst(T, .5, 90, 6500, 7.5, .07); s.burst(T + .05, .6, 250, 3500, 1.6, .12); s.burst(T, 3.2, 38, 240, 2.6, .8)
    for dt, g in ((.14, .55), (.33, .36), (.61, .25), (1.05, .16)): s.boom(T + dt, 48, 1.8, g * 1.6); s.burst(T + dt, .3, 90, 1200, g, .06)
    s.choir(T + .03, 2.3, (SA / 4, SA / 2, SA * .75, SA, SA * 1.25, SA * 1.5, SA * 2, SA * 2.5), .62, .5, 2.4)
    s.add(s.v.bell(SA / 2, 9), T, 1.2); s.add(s.v.bell(SA, 8), T, .7); s.add(s.v.bell(SA * 1.5, 7), T, .4); s.add(s.v.bell(SA / 4, 9), T, .8)
    s.crackle(T + .1, 1.6, 90, .8); s.spark(T + .7, 3.4, 46, "S P S' G' P' S'' G''", SA * 2, .40, 1.3)
@fx(1.9, wet=.3, rt=1.7, drive=1.4)
def giant_step(s):
    s.boom(0, 44, 1.6, 1.2); s.boom(.02, 78, .8, 1.2); s.burst(0, .3, 90, 900, 2.0, .06); s.burst(.04, 1.2, 80, 420, 1.4, .30); s.crackle(.10, .9, 34, .55); s.whoosh(.05, .9, 160, 500, .35, peak=.2, f2=140)


# ------------------------------------------------------------------ files
def encode(x, path, q=4.0, limit_bytes=1_200_000):
    x = np.atleast_2d(x)
    assert np.isfinite(x).all(), path
    assert np.abs(x).max() < 1, path
    os.makedirs(os.path.dirname(path), exist_ok=True)
    while True:
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(len(x)), "-i", "-",
                        "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", "-c:a", "libvorbis", "-q:a", str(q), path],
                       input=x.T.astype("<f4").tobytes(), check=True)
        if os.path.getsize(path) <= limit_bytes or q <= 1:
            return q
        q -= .5

def job(a):
    global STEMS
    name, STEMS = a
    t = time.time()
    kind = "music" if name in MUSIC else "sfx"
    x = (MUSIC.get(name) or AMB.get(name) or SFX[name])()
    path = os.path.join(OUT, kind, name + ".ogg")
    encode(x, path)
    x = np.atleast_2d(x)
    return f"{name:14s} {x.shape[1] / SR:6.2f} s  {os.path.getsize(path) / 1024:7.1f} KB  peak {20 * np.log10(np.abs(x).max()):6.2f} dB  {lufs(x):6.1f} LUFS  ({time.time() - t:.1f} s)"

def main():
    args, stems = sys.argv[1:], None
    names = list(MUSIC) + list(AMB) + list(SFX)
    with open(os.path.join(ROOT, "data", "avatars.json")) as f:
        for a in json.load(f):
            if "pow_" + a["kind"] not in SFX:
                print("WARNING: no sound for power kind", a["kind"])
    if "--list" in args:
        return print("\n".join(names))
    if "--stems" in args:
        i = args.index("--stems"); stems = args[i + 1]; del args[i:i + 2]; os.makedirs(stems, exist_ok=True)
    bad = [a for a in args if a not in names]
    if bad:
        sys.exit("unknown: " + " ".join(bad) + " (see --list)")
    t = time.time()
    with ProcessPoolExecutor(3) as ex:
        for r in ex.map(job, [(n, stems) for n in (args or names)]):
            print(r, flush=True)
    print(f"done in {time.time() - t:.0f} s")

if __name__ == "__main__":
    main()
