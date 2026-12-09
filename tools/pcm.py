"""Sampled sound effects for DUNGEON: made here from noise and
decaying partials (no recordings needed), then cut down to what the
CoCo plays: RATE samples a second, 4 bits each, two to a byte.

Usage: python3 tools/pcm.py [OUTDIR]   previews as WAV (default build/pcm)

Copyright (C) 2026 Daniel Spears; GPL-3.0-or-later.
"""
import os, sys, wave
import numpy as np
from scipy import signal

HI = 48000                     # made at this rate, then cut down
RATE = 8000                    # what the CoCo plays
BITS = 4
rng = np.random.default_rng(1)


def t_(sec):
    return np.arange(int(sec * HI)) / HI


def env(t, attack, tau):
    a = np.clip(t / max(attack, 1e-6), 0, 1)
    return a * np.exp(-np.maximum(t - attack, 0) / tau)


def band(x, lo, hi, order=2):
    sos = signal.butter(order, [lo, hi], 'bandpass', fs=HI, output='sos')
    return signal.sosfilt(sos, x)


def low(x, f, order=2):
    return signal.sosfilt(signal.butter(order, f, 'lowpass', fs=HI, output='sos'), x)


def noise(n):
    return rng.standard_normal(n)


def sine(t, f0, f1=None):
    f = f0 if f1 is None else f0 * (f1 / f0) ** (t / t[-1])
    return np.sin(2 * np.pi * np.cumsum(np.broadcast_to(f, t.shape)) / HI)


def sweep_band(x, t, centres, q=2.5):
    """noise through a band whose centre moves through centres"""
    out = np.zeros_like(x)
    seg = len(x) // 64
    c = np.interp(np.linspace(0, 1, 64), np.linspace(0, 1, len(centres)), centres)
    zi = None
    for k in range(64):
        f = c[k]; bw = f / q
        sos = signal.butter(2, [max(40, f - bw / 2), min(HI / 2 - 1, f + bw / 2)], 'bandpass', fs=HI, output='sos')
        if zi is None:
            zi = np.zeros((sos.shape[0], 2))
        a, b = k * seg, (k + 1) * seg if k < 63 else len(x)
        out[a:b], zi = signal.sosfilt(sos, x[a:b], zi=zi)
    return out


# --- the sounds ------------------------------------------------------
def chop():
    """a blade biting: a sharp edge, a wet smack and a dull body"""
    t = t_(0.20)
    edge = band(noise(len(t)), 1800, 3800) * env(t, 0.0005, 0.006)
    smack = band(noise(len(t)), 250, 1100) * env(t, 0.001, 0.028) * 1.6
    body = sine(t, 140, 70) * env(t, 0.002, 0.045) * 0.9
    return edge + smack + body


def clang():
    """steel on steel: a sharp clash and a short, unpitched ring of
    many close partials, damped fast so it reads as a blade, not a bell"""
    t = t_(0.22)
    r = np.random.default_rng(7)
    ring = np.zeros_like(t)
    for f in r.uniform(1500, 3900, 14):
        ring += sine(t, f) * env(t, 0.0005, r.uniform(0.018, 0.06)) * r.uniform(0.4, 1)
    clash = band(noise(len(t)), 1200, 3900) * env(t, 0.0003, 0.012) * 4
    scrape = band(noise(len(t)), 2500, 3900) * env(t, 0.003, 0.05) * 0.8
    knock = band(noise(len(t)), 200, 700) * env(t, 0.001, 0.015) * 2
    return ring + clash + scrape + knock


def clank():
    """a blade on armour or bone: a dull, short metallic knock"""
    t = t_(0.18)
    r = np.random.default_rng(3)
    ring = np.zeros_like(t)
    for f in r.uniform(700, 2200, 10):
        ring += sine(t, f) * env(t, 0.0005, r.uniform(0.01, 0.035)) * r.uniform(0.4, 1)
    hit = band(noise(len(t)), 300, 1600) * env(t, 0.0005, 0.014) * 4
    body = sine(t, 160, 110) * env(t, 0.001, 0.03) * 1.2
    return ring + hit + body


def whoosh():
    """a blade through air: noise whose pitch rises and falls, swelling"""
    t = t_(0.30)
    x = sweep_band(noise(len(t)), t, [350, 900, 1900, 1400, 600], q=2.0)
    e = np.sin(np.pi * np.clip(t / t[-1], 0, 1) ** 0.8) ** 2
    return x * e


def thud():
    """walking into stone: a soft, low knock with no ring"""
    t = t_(0.18)
    body = sine(t, 75, 48) * env(t, 0.004, 0.04)
    dull = low(noise(len(t)), 260, 4) * env(t, 0.003, 0.02) * 3
    return (body + dull) * 0.55          # quieter than a blow


def tinkle():
    """picking something up: a few small, light bell notes"""
    t = t_(0.42)
    out = np.zeros_like(t)
    for k, f in enumerate([2093, 2637, 3136, 2794]):
        st = int(k * 0.055 * HI)
        tt = t[: len(t) - st]
        n = (sine(tt, f) * env(tt, 0.001, 0.07) + 0.25 * sine(tt, f * 1.5) * env(tt, 0.001, 0.03))
        out[st:] += n * (0.9 - 0.12 * k)
    return out * 0.6


SOUNDS = {'chop': chop, 'clang': clang, 'clank': clank, 'whoosh': whoosh, 'thud': thud, 'tinkle': tinkle}
PEAK = {'thud': 0.6, 'tinkle': 0.55}      # how loud each sits (1 = the most)


# 4 bits a sample, companded: each code is one of these DAC levels
# (6 bits, 32 the middle), close together near the middle so quiet
# tails keep their shape
LEVELS = [0, 2, 4, 7, 11, 16, 23, 31, -2, -4, -7, -11, -16, -23, -31, 0]


def coco(x, peak=1.0):
    """down to RATE and companded 4-bit codes"""
    y = signal.resample_poly(x, RATE, HI)
    y = y / np.max(np.abs(y)) * peak * 31
    lv = np.array(LEVELS[:15])
    return np.argmin(np.abs(y[:, None] - lv[None, :]), axis=1)


def wav(path, codes, rate=RATE, up=3):
    d = bytes(((32 + LEVELS[c]) & 63) << 2 for c in codes for _ in range(up))
    d += bytes([128]) * (rate * up // 4)
    with wave.open(path, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(1); w.setframerate(rate * up); w.writeframes(d)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'build', 'pcm')
    os.makedirs(out, exist_ok=True)
    total = 0
    for name, fn in SOUNDS.items():
        q = coco(fn(), PEAK.get(name, 1.0))
        wav(os.path.join(out, name + '.wav'), q)
        total += (len(q) + 1) // 2
        print('%-7s %4d samples, %4d bytes' % (name, len(q), (len(q) + 1) // 2))
    print('total', total, 'bytes')


if __name__ == '__main__':
    main()
