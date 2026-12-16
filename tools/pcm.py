"""Sampled sound effects for DUNGEON: made here from noise and
decaying partials (no recordings needed), then cut down to what the
CoCo plays: each at its own rate (8,000 samples a second), a
byte a sample, ready for the 6-bit DAC.

They go in src/sounds.snd, which the build puts on the disk as
SOUNDS.DAT. On a 512K CoCo 3 the game reads it at start into the free
pages from $00 (PcmLoad), each 8K page holding whole sounds. The first
starts "SND1", then for each sound its page, its start and end (as
the page is seen at $2000) and the GIME timer's period for its rate.
Without it (or on 128K) the game plays its synthesized sounds.

Run it only when a sound changes (it needs numpy and scipy):
  python3 tools/pcm.py [PREVIEWDIR]     also writes WAV previews

Copyright (C) 2026 Daniel Spears; GPL-3.0-or-later.
"""
import os, sys, wave
import numpy as np
from scipy import signal

HI = 48000                     # made at this rate, then cut down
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
    t = t_(0.18)
    x = sweep_band(noise(len(t)), t, [350, 900, 1900, 1400, 600], q=2.0)
    e = np.sin(np.pi * np.clip(t / t[-1], 0, 1) ** 0.8) ** 2
    return x * e


def thud():
    """walking into stone: a soft, low knock with no ring"""
    t = t_(0.18)
    body = sine(t, 75, 48) * env(t, 0.004, 0.04)
    dull = low(noise(len(t)), 260, 4) * env(t, 0.003, 0.02) * 3
    return (body + dull) * 0.55          # quieter than a blow


def thud_soft():
    """a muffled bump: a slow-starting low knock, nothing sharp"""
    t = t_(0.20)
    body = sine(t, 62, 45) * env(t, 0.012, 0.05)
    dull = low(noise(len(t)), 160, 4) * env(t, 0.01, 0.04) * 4
    return body + dull


def thud_shoulder():
    """a shoulder against stone: a soft brush of cloth, then a dull bump"""
    t = t_(0.22)
    brush = band(noise(len(t)), 300, 1200) * env(t, 0.006, 0.03) * 0.25
    st = int(0.02 * HI); tt = t[:len(t) - st]
    out = brush.copy()
    out[st:] += sine(tt, 70, 50) * env(tt, 0.008, 0.05) + low(noise(len(tt)), 200, 4) * env(tt, 0.008, 0.035) * 3
    return out


def thud_faint():
    """the softest: barely more than felt"""
    t = t_(0.18)
    return sine(t, 55, 42) * env(t, 0.015, 0.045) + low(noise(len(t)), 120, 4) * env(t, 0.015, 0.03) * 3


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


def footstep(seed, f, gap):
    """a boot on stone: a heel's dull knock with a little grit, then
    the toe"""
    r = np.random.default_rng(seed)
    t = t_(0.13)
    def hit(tt, amt):
        return (low(r.standard_normal(len(tt)), 700, 4) * env(tt, 0.002, 0.012) * 2
                + sine(tt, f, f * 0.75) * env(tt, 0.002, 0.02) * 0.6) * amt
    out = hit(t, 1.0)
    out += band(r.standard_normal(len(t)), 1500, 3800) * env(t, 0.004, 0.025) * 0.25
    st = int(gap * HI)
    out[st:] += hit(t[:len(t) - st], 0.5)
    return out


def step1():
    return footstep(11, 95, 0.035)


def step2():
    return footstep(23, 85, 0.042)


def reveal():
    """finding a trap or a secret: a soft hiss, as of sand running, with
    a dry rattle of grit through it (broad clicks, nothing with a
    pitch, so no trill of beeps)"""
    r = np.random.default_rng(5)
    t = t_(0.35)
    hiss = (band(r.standard_normal(len(t)), 1200, 3900, 2) * 0.8 + band(r.standard_normal(len(t)), 400, 1200) * 0.3)
    e = np.clip(t / 0.03, 0, 1) * np.exp(-np.maximum(t - 0.03, 0) / 0.11)
    out = hiss * e
    at = 0.01
    while at < 0.25:
        st = int(at * HI); n = int(0.0015 * HI)
        out[st:st + n] += r.standard_normal(n) * r.uniform(0.6, 1.4) * (1 - at * 3)
        at += r.uniform(0.008, 0.03)
    return low(out, 3800, 2)


# --- doors -------------------------------------------------------------
def creak():
    """a door opening: a short cut of a real old door's creak (see
    tools/samples/README.md), its deep boom and harsh top filtered off,
    faded in and out"""
    w = wave.open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'samples', 'door-creak-cut.wav'))
    y = np.frombuffer(w.readframes(w.getnframes()), np.int16) / 32768
    y = signal.sosfilt(signal.butter(2, 150, 'highpass', fs=HI, output='sos'), y)
    y = signal.sosfilt(signal.butter(4, 3000, 'lowpass', fs=HI, output='sos'), y)
    fi, fo = int(0.02 * HI), int(0.08 * HI)
    y[:fi] *= np.linspace(0, 1, fi); y[-fo:] *= np.linspace(1, 0, fo)
    return y


def unlock():
    """a key in the lock: it slides in, turns, and the bolt clacks back
    (the door stays shut: walking into it again opens it)"""
    r = np.random.default_rng(19)
    t = t_(0.40); out = np.zeros_like(t)
    def at(sec, x):
        st = int(sec * HI); out[st:st + len(x)] += x[:len(out) - st]
    tt = t_(0.08)
    at(0.0, band(r.standard_normal(len(tt)), 1500, 3800) * np.sin(np.pi * tt / tt[-1]) * 0.35)
    tt = t_(0.06)
    at(0.13, band(r.standard_normal(len(tt)), 1000, 3200) * env(tt, 0.0003, 0.003) * 1.5
       + (sine(tt, 2600) + sine(tt, 3350)) * env(tt, 0.0005, 0.015) * 0.3)
    tt = t_(0.10)
    at(0.24, band(r.standard_normal(len(tt)), 400, 1600) * env(tt, 0.0005, 0.008) * 2
       + sine(tt, 180, 120) * env(tt, 0.001, 0.02) * 0.8)
    return out


# --- the rest (trials) -------------------------------------------------
def hurt_grunt():
    """you're hit: a short grunt of pain"""
    t = t_(0.30)
    v = voice(saw(t, glide(t, 150, 175, 110), 0.05, 41), [(650, 1), (1100, 0.6), (2400, 0.15)])
    v += band(noise(len(t)), 600, 2500) * 0.25
    return v * env(t, 0.008, 0.08)


def hurt_blow():
    """you're hit: a blow lands on you, and you gasp"""
    t = t_(0.40)
    blow = low(noise(len(t)), 900, 2) * env(t, 0.001, 0.02) * 2.5 + sine(t, 110, 70) * env(t, 0.002, 0.04)
    st = int(0.06 * HI); tt = t[:len(t) - st]
    gasp = (voice(saw(tt, glide(tt, 170, 130), 0.05, 42), [(700, 1), (1200, 0.5)]) * 0.6
            + band(noise(len(tt)), 800, 3000) * 0.3) * env(tt, 0.01, 0.07)
    out = blow.copy(); out[st:] += gasp
    return out


def trap_spikes():
    """a spike trap: a metal clank, iron jaws striking iron, a short
    hard ring of inharmonic partials"""
    r = np.random.default_rng(43)
    t = t_(0.40); out = np.zeros_like(t)
    def at(sec, x):
        st = int(sec * HI); n = min(len(x), len(out) - st); out[st:st + n] += x[:n]
    for sec, amt in ((0.0, 1.0), (0.045, 0.55)):
        tt = t_(0.35)
        hit = band(r.standard_normal(len(tt)), 1200, 3800) * env(tt, 0.0002, 0.006) * 1.4
        ring = sum(sine(tt, f) * a * env(tt, 0.0005, d) for f, a, d in
                   ((523, 0.9, 0.10), (1307, 0.7, 0.07), (2141, 0.5, 0.05), (2987, 0.35, 0.035), (3620, 0.2, 0.02)))
        at(sec, (hit + ring) * amt)
    return out


def trap_poison():
    """a poison trap: a bubbling hiss, a fizzing sizzle of thick liquid
    with bubbles blipping up through it"""
    r = np.random.default_rng(49)
    t = t_(0.62); out = np.zeros_like(t)
    sec = 0.0
    while sec < 0.5:
        d = r.uniform(0.025, 0.055)
        tt = t_(d)
        f0 = r.uniform(300, 650)
        f = f0 * (1 + 1.6 * tt / d)                 # a bubble's note rises as it bursts
        b = np.sin(2 * np.pi * np.cumsum(f) / HI) * np.sin(np.pi * tt / d) ** 1.5
        st = int(sec * HI); n = min(len(b), len(out) - st)
        out[st:st + n] += b[:n] * r.uniform(0.5, 0.9) * (1 - sec / 0.8)
        sec += r.uniform(0.03, 0.08)
    fizz = (r.random(len(t)) < 0.06) * r.uniform(0.4, 1.2, len(t))
    am = low(fizz, 250, 1) * 6 + 0.4
    hiss = band(r.standard_normal(len(t)), 1800, 3700, 2) * am
    e = np.clip(t / 0.03, 0, 1) * np.clip((t[-1] - t) / 0.25, 0, 1)
    return out * 0.9 + hiss * e * 0.8
def trap_teleport():
    """a teleporter: a whirring machine spinning up, a buzzing hum that
    climbs in pitch with its flutter quickening, then dies away"""
    r = np.random.default_rng(50)
    t = t_(0.85)
    f = glide(t, 90, 160, 260, 380, 430)
    hum = saw(t, f, 0.01, 51) * 0.6 + sine(t, f * 2) * 0.3
    rate = glide(t, 14, 24, 38, 52, 60)
    flutter = 0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(rate) / HI)
    air = band(r.standard_normal(len(t)), 700, 2200) * 0.35
    e = np.clip(t / 0.15, 0, 1) * np.clip((t[-1] - t) / 0.25, 0, 1)
    return low((hum + air) * flutter * e, 2400, 2)


def rattle():
    """a locked door: the handle shaken, three quick jiggles of loose
    metal, nothing more"""
    r = np.random.default_rng(44)
    t = t_(0.42); out = np.zeros_like(t)
    for at in (0.0, 0.11, 0.22):
        for k in range(4):
            st = int((at + k * 0.014 + r.uniform(0, 0.005)) * HI); tt = t[:len(t) - st]
            f = r.uniform(1400, 3000)
            out[st:] += band(r.standard_normal(len(tt)), f * 0.7, min(3900, f * 1.3)) * env(tt, 0.0005, 0.005) * r.uniform(0.4, 1)
            out[st:] += sine(tt, r.uniform(2200, 3600)) * env(tt, 0.0005, 0.01) * 0.15
    return out


def knock():
    """a hollow wall: a soft knock like the bump, with a low boom of
    empty space behind the stone"""
    t = t_(0.30); out = np.zeros_like(t)
    for at, amt in ((0.0, 1.0),):
        st = int(at * HI); tt = t[:len(t) - st]
        knk = low(noise(len(tt)), 400, 4) * env(tt, 0.006, 0.02) * 2.5 + sine(tt, 85, 60) * env(tt, 0.006, 0.035)
        hollow = (sine(tt, 190) * 0.6 + sine(tt, 290) * 0.3) * env(tt, 0.008, 0.07)
        out[st:] += (knk + hollow) * amt
    return out


def ignite():
    """a fresh torch catching: one soft "woof" of flame"""
    r = np.random.default_rng(47)
    t = t_(0.32)
    woof = sweep_band(r.standard_normal(len(t)), t, [250, 650, 1000, 700], q=1.0)
    e = np.clip(t / 0.05, 0, 1) * np.exp(-np.maximum(t - 0.05, 0) / 0.08)
    return low(woof * e + sine(t, 70, 55) * env(t, 0.03, 0.07) * 0.5, 2500, 2)


def gutter():
    """the torch burning low: the flame gutters, a soft sputter that
    dips and catches, with no clicks"""
    r = np.random.default_rng(48)
    t = t_(0.55)
    flame = band(r.standard_normal(len(t)), 300, 1400)
    flick = 0.25 + 0.75 * np.abs(np.sin(2 * np.pi * 7 * t)) ** 3
    flick = low(flick, 60, 2)
    e = np.clip(t / 0.05, 0, 1) * np.clip((t[-1] - t) / 0.15, 0, 1)
    return low(flame * flick * e, 2000, 2)


def fizzle():
    """the torch dies, as if plunged in water: a soft, steamy sizzle
    that sinks away"""
    r = np.random.default_rng(45)
    t = t_(0.70)
    crackle = (r.random(len(t)) < 0.05) * r.uniform(0.5, 1.2, len(t))
    am = low(crackle, 200, 1) * 8 + 0.5
    hiss = sweep_band(r.standard_normal(len(t)), t, [2200, 1700, 1200, 800], q=1.2) * am
    e = np.clip(t / 0.03, 0, 1) * np.exp(-t / 0.25)
    return low(hiss * e, 2600, 2)


REST = {'ignite': ignite, 'gutter': gutter, 'hurt_grunt': hurt_grunt, 'hurt_blow': hurt_blow, 'trap_spikes': trap_spikes,
        'rattle': rattle, 'knock': knock, 'fizzle': fizzle}


# --- monsters --------------------------------------------------------
def saw(t, f, jitter=0.0, seed=0):
    """a buzzy voice: a sawtooth whose pitch f (Hz, or an array) wavers"""
    r = np.random.default_rng(seed)
    f = np.broadcast_to(np.asarray(f, float), t.shape).copy()
    if jitter:
        f *= 1 + jitter * low(r.standard_normal(len(t)), 30, 2) * 8
    ph = np.cumsum(f) / HI
    return 2 * (ph % 1) - 1


def voice(x, formants):
    """through a throat: parallel bands at the vowel's formants"""
    return sum(band(x, f * 0.85, f * 1.15) * g for f, g in formants)


def glide(t, *pts):
    """a pitch through pts, evenly over the sound"""
    return np.interp(t / t[-1], np.linspace(0, 1, len(pts)), pts)


def rat():
    t = t_(0.30); out = np.zeros_like(t)
    for at in (0.0, 0.13):
        st = int(at * HI); tt = t[:int(0.09 * HI)]
        f = glide(tt, 2600, 3500, 3000) * (1 + 0.03 * np.sin(2 * np.pi * 45 * tt))
        out[st:st + len(tt)] += sine(tt, f) * env(tt, 0.004, 0.05)
    return out


def snake():
    t = t_(0.55)
    e = np.clip(t / 0.04, 0, 1) * np.clip((t[-1] - t) / 0.2, 0, 1)
    return band(noise(len(t)), 2400, 3900, 4) * e * (1 + 0.15 * np.sin(2 * np.pi * 9 * t))


def slime():
    t = t_(0.45)
    x = sweep_band(noise(len(t)), t, [250, 700, 400, 900, 200], q=4) * env(t, 0.02, 0.2) * 1.5
    for at, f in ((0.08, 380), (0.2, 520), (0.31, 330)):
        st = int(at * HI); tt = t[:int(0.06 * HI)]
        x[st:st + len(tt)] += sine(tt, glide(tt, f, f * 2)) * env(tt, 0.003, 0.02) * 0.8
    return x


def spider():
    t = t_(0.40); out = np.zeros_like(t); r = np.random.default_rng(9)
    at = 0.0
    while at < 0.34:
        st = int(at * HI); tt = t[:len(t) - st]
        out[st:] += band(r.standard_normal(len(tt)), 2200, 3800) * env(tt, 0.0003, 0.003) * r.uniform(0.5, 1)
        at += r.uniform(0.018, 0.04)
    return out * (1 - t / t[-1] * 0.5)


def goblin():
    """a nasty little cackle: heh-heh-heh"""
    t = t_(0.50); out = np.zeros_like(t)
    for k, at in enumerate((0.0, 0.15, 0.30)):
        st = int(at * HI); tt = t[:int(0.12 * HI)]
        v = voice(saw(tt, 330 - 20 * k, 0.02, k), [(550, 1), (1800, 0.7), (2600, 0.3)])
        v += band(noise(len(tt)), 1500, 3500) * 0.15
        out[st:st + len(tt)] += v * env(tt, 0.01, 0.05)
    return out


def imp():
    """a shriek"""
    t = t_(0.40)
    f = glide(t, 900, 1400, 1100)
    v = voice(saw(t, f, 0.04, 2), [(1200, 1), (2500, 0.6)]) + band(noise(len(t)), 2000, 3800) * 0.3
    return v * env(t, 0.02, 0.15)


def skeleton():
    """bones rattling"""
    t = t_(0.45); out = np.zeros_like(t); r = np.random.default_rng(4)
    at = 0.0
    while at < 0.38:
        st = int(at * HI); tt = t[:len(t) - st]
        f = r.uniform(700, 2200)
        out[st:] += band(r.standard_normal(len(tt)), f * 0.7, min(3900, f * 1.4)) * env(tt, 0.0005, 0.007) * r.uniform(0.4, 1)
        at += r.uniform(0.012, 0.035)
    return out * env(t, 0.01, 0.25)


def orc():
    """a deep, angry grunt"""
    t = t_(0.40)
    am = 1 + 0.5 * np.sin(2 * np.pi * 28 * t)
    v = voice(saw(t, glide(t, 120, 105, 90), 0.03, 5), [(600, 1), (1000, 0.6), (2400, 0.15)])
    v += low(noise(len(t)), 500) * 0.3
    return v * am * env(t, 0.02, 0.18)


def troll():
    """a roar from deep in the chest"""
    t = t_(0.70)
    am = 1 + 0.6 * np.sin(2 * np.pi * 19 * t)
    v = voice(saw(t, glide(t, 70, 85, 60), 0.04, 6), [(700, 1), (1150, 0.7), (2500, 0.2)])
    v += band(noise(len(t)), 200, 1200) * 0.5
    e = np.sin(np.pi * np.clip(t / t[-1], 0, 1) ** 0.6) ** 1.5
    return v * am * e


def wraith():
    """a long, hollow moan"""
    t = t_(0.80)
    f = glide(t, 330, 300, 240) * (1 + 0.025 * np.sin(2 * np.pi * 5 * t))
    v = voice(sine(t, f) * 0.6 + saw(t, f) * 0.4, [(350, 1), (800, 0.4)])
    v += band(noise(len(t)), 300, 1500) * 0.25
    e = np.sin(np.pi * np.clip(t / t[-1], 0, 1)) ** 1.2
    return v * e


def vampire():
    """a hiss through the teeth, over a low snarl"""
    t = t_(0.50)
    hiss = band(noise(len(t)), 1800, 3900, 3) * 0.9
    snarl = voice(saw(t, glide(t, 150, 120), 0.03, 8), [(500, 1), (1500, 0.5)]) * 0.5
    e = np.clip(t / 0.05, 0, 1) * np.clip((t[-1] - t) / 0.2, 0, 1)
    return (hiss + snarl) * e


# --- deaths (trials) ---------------------------------------------------
def fall():
    """a body hitting the floor: a heavy thump and a short slump"""
    t = t_(0.45)
    thump = sine(t, 70, 40) * env(t, 0.003, 0.07) + low(noise(len(t)), 400, 4) * env(t, 0.002, 0.03) * 3
    st = int(0.09 * HI); tt = t[:len(t) - st]
    slump = low(noise(len(tt)), 900, 2) * env(tt, 0.01, 0.06) * 0.8
    out = thump.copy(); out[st:] += slump
    st2 = int(0.2 * HI); tt2 = t[:len(t) - st2]
    out[st2:] += low(noise(len(tt2)), 600, 2) * env(tt2, 0.004, 0.025) * 0.5
    return out


def gasp():
    """a last breath: a falling, breathy groan"""
    t = t_(0.60)
    v = voice(saw(t, glide(t, 160, 120, 70), 0.04, 12), [(600, 1), (1000, 0.5)]) * 0.8
    v += band(noise(len(t)), 500, 2500) * 0.35
    return v * env(t, 0.02, 0.18)


def crumple():
    """a gasp cut off by the fall"""
    t = t_(0.60)
    g = gasp()[:len(t)] * np.clip((0.3 - t) / 0.05, 0, 1)
    f = fall(); out = g.copy()
    st = int(0.24 * HI); out[st:] += f[:len(t) - st] * 1.2
    return out


def splat():
    """a slime bursting: a wet slap and drips"""
    t = t_(0.45)
    out = band(noise(len(t)), 200, 1400) * env(t, 0.001, 0.04) * 2 + sine(t, 120, 60) * env(t, 0.002, 0.05)
    for at, f in ((0.15, 700), (0.24, 900), (0.33, 600)):
        st = int(at * HI); tt = t[:int(0.04 * HI)]
        out[st:st + len(tt)] += sine(tt, glide(tt, f, f * 1.8)) * env(tt, 0.002, 0.012) * 0.5
    return out


def collapse():
    """a skeleton falling apart: bones clattering down"""
    t = t_(0.60); out = np.zeros_like(t); r = np.random.default_rng(14)
    at = 0.0
    while at < 0.5:
        st = int(at * HI); tt = t[:len(t) - st]
        f = r.uniform(600, 2400)
        out[st:] += band(r.standard_normal(len(tt)), f * 0.7, min(3900, f * 1.4)) * env(tt, 0.0005, 0.01) * r.uniform(0.4, 1) * (1 - at)
        at += r.uniform(0.01, 0.05) * (1 + at * 3)
    return out + sine(t, 90, 60) * env(t, 0.003, 0.05) * 0.6


def fade():
    """a wraith going: its moan rising away into a hiss"""
    t = t_(0.70)
    f = glide(t, 260, 420, 700)
    v = voice(sine(t, f), [(400, 1), (900, 0.5)]) * np.clip(1 - t / 0.5, 0, 1)
    v += band(noise(len(t)), 1500, 3900) * np.sin(np.pi * np.clip(t / t[-1], 0, 1)) * 0.5
    return v * np.clip(t / 0.03, 0, 1)


def clatter():
    """down it goes, and its weapon after it: a thump, then metal
    bouncing on stone"""
    t = t_(0.60); r = np.random.default_rng(21)
    out = fall()[:len(t)] if len(fall()) >= len(t) else np.pad(fall(), (0, len(t) - len(fall())))
    for at, amt in ((0.12, 1.0), (0.22, 0.6), (0.29, 0.35), (0.34, 0.2)):
        st = int(at * HI); tt = t[:len(t) - st]
        ring = sum(sine(tt, f) * env(tt, 0.0005, r.uniform(0.015, 0.04)) for f in r.uniform(1800, 3800, 6))
        out[st:] += (ring * 0.35 + band(r.standard_normal(len(tt)), 1500, 3800) * env(tt, 0.0003, 0.004)) * amt
    return out


def groan():
    """a deep groan sinking into a thud"""
    t = t_(0.70)
    v = voice(saw(t, glide(t, 110, 95, 55), 0.05, 31), [(500, 1), (850, 0.6), (2300, 0.1)])
    v = v * np.clip(t / 0.04, 0, 1) * np.clip((0.42 - t) / 0.12, 0, 1)
    f = fall(); out = v.copy()
    st = int(0.36 * HI); out[st:] += f[:len(t) - st] * 1.3
    return out


def sigh():
    """a quiet last breath out, then a soft settling"""
    t = t_(0.70)
    breath = sweep_band(noise(len(t)), t, [1400, 900, 600, 450], q=1.5)
    e = np.clip(t / 0.08, 0, 1) * np.exp(-np.maximum(t - 0.08, 0) / 0.16)
    st = int(0.38 * HI); out = breath * e
    tt = t[:len(t) - st]
    out[st:] += (sine(tt, 65, 45) * env(tt, 0.005, 0.06) + low(noise(len(tt)), 350, 4) * env(tt, 0.004, 0.03) * 2) * 0.6
    return out


def groanclatter():
    """the groan, the body going down, and the weapon after it"""
    t = t_(0.85); r = np.random.default_rng(21)
    out = np.zeros_like(t)
    g = groan(); out[:len(g)] += g
    for at, amt in ((0.48, 1.0), (0.58, 0.6), (0.65, 0.35), (0.70, 0.2)):
        st = int(at * HI); tt = t[:len(t) - st]
        ring = sum(sine(tt, f) * env(tt, 0.0005, r.uniform(0.015, 0.04)) for f in r.uniform(1800, 3800, 6))
        out[st:] += (ring * 0.35 + band(r.standard_normal(len(tt)), 1500, 3800) * env(tt, 0.0003, 0.004)) * amt
    return out


# --- your death (trials): a scream from the gut --------------------------
def throat(t, f, seed, rasp=0.4, sub=0.35):
    """a strained voice: a wavering sawtooth with a growl an octave
    down (the voice breaking) and a rasp of breath"""
    v = saw(t, f, 0.05, seed) + saw(t, f / 2, 0.05, seed + 1) * sub
    return v, band(np.random.default_rng(seed).standard_normal(len(t)), 900, 3600, 2) * rasp


def scream_agh():
    """AAAGH: up, strained, and down, about a second"""
    t = t_(0.95)
    f = glide(t, 190, 300, 320, 280, 150)
    v, br = throat(t, f, 51)
    am = 1 + 0.35 * np.sin(2 * np.pi * 34 * t)
    out = voice(v * am, [(800, 1), (1250, 0.7), (2600, 0.25)]) + br
    return out * np.clip(t / 0.03, 0, 1) * np.clip((t[-1] - t) / 0.35, 0, 1) ** 1.5


def scream_fall():
    """a shorter yell, cut off as you hit the floor"""
    t = t_(1.0)
    tt = t[:int(0.6 * HI)]
    v, br = throat(tt, glide(tt, 210, 330, 300, 240), 52)
    y = (voice(v, [(780, 1), (1200, 0.7), (2500, 0.25)]) + br) * np.clip(tt / 0.03, 0, 1) * np.clip((0.6 - tt) / 0.06, 0, 1)
    out = np.zeros_like(t); out[:len(y)] += y * 0.8
    f = fall(); st = int(0.52 * HI); n = min(len(f), len(t) - st)
    out[st:st + n] += f[:n] * 1.6
    return out


def scream_choke():
    """a scream that sinks into a choking gurgle"""
    t = t_(1.0)
    f = glide(t, 230, 320, 250, 130, 90)
    v, br = throat(t, f, 53, 0.3, 0.5)
    am = 1 + 0.8 * np.clip((t - 0.45) / 0.3, 0, 1) * np.sin(2 * np.pi * 11 * t)
    # the vowel closes from AH to UH as it goes
    ah = voice(v, [(800, 1), (1250, 0.7), (2600, 0.2)]); uh = voice(v, [(550, 1), (950, 0.6), (2400, 0.1)])
    m = np.clip((t - 0.35) / 0.35, 0, 1)
    out = (ah * (1 - m) + uh * m) * am + br * (1 - 0.6 * m)
    return out * np.clip(t / 0.03, 0, 1) * np.clip((t[-1] - t) / 0.25, 0, 1)


def scream_roar():
    """a deep cry of agony from the chest, lower and rougher"""
    t = t_(0.95)
    f = glide(t, 130, 210, 190, 110)
    v, br = throat(t, f, 54, 0.5, 0.6)
    am = 1 + 0.5 * np.sin(2 * np.pi * 26 * t)
    out = voice(v * am, [(700, 1), (1150, 0.8), (2450, 0.2)]) + br + low(noise(len(t)), 500) * 0.25
    return out * np.clip(t / 0.04, 0, 1) * np.clip((t[-1] - t) / 0.4, 0, 1) ** 1.3


def scream_long():
    """the long one: a high scream falling away (played slower: 1.4 s)"""
    t = t_(1.4)
    f = glide(t, 240, 360, 380, 330, 200, 110)
    v, br = throat(t, f, 55, 0.35, 0.3)
    am = 1 + 0.3 * np.sin(2 * np.pi * 30 * t)
    out = voice(v * am, [(820, 1), (1300, 0.6), (2400, 0.15)]) + br * 0.7
    return out * np.clip(t / 0.03, 0, 1) * np.clip((t[-1] - t) / 0.6, 0, 1) ** 1.5


def _fade(t, a, r, k=1.5):
    return np.clip(t / a, 0, 1) * np.clip((t[-1] - t) / r, 0, 1) ** k


def scream_gut():
    """UUAARGH: low, from the belly, opening from UH to AH, lots of fry"""
    t = t_(0.95)
    f = glide(t, 95, 160, 200, 180, 100)
    v, br = throat(t, f, 61, 0.55, 0.7)
    fry = 1 + 0.7 * np.sin(2 * np.pi * 42 * t) * np.clip(1 - t / 0.25, 0.3, 1)
    m = np.clip(t / 0.3, 0, 1)
    uh = voice(v, [(550, 1), (950, 0.6), (2400, 0.1)]); ah = voice(v, [(780, 1), (1220, 0.75), (2500, 0.25)])
    return ((uh * (1 - m) + ah * m) * fry + br) * _fade(t, 0.04, 0.35)


def scream_shriek():
    """a short, high shriek of terror"""
    t = t_(0.75)
    f = glide(t, 380, 520, 540, 470) * (1 + 0.03 * np.sin(2 * np.pi * 6 * t))
    v, br = throat(t, f, 62, 0.3, 0.15)
    return (voice(v, [(900, 1), (1500, 0.8), (2900, 0.4)]) + br) * _fade(t, 0.02, 0.25)


def scream_gasp():
    """a sharp breath in, then the scream: HHH-AAAGH"""
    t = t_(1.0)
    gi = int(0.16 * HI); tg = t[:gi]
    g = sweep_band(noise(gi), tg, [1200, 2200, 2800], q=2) * np.sin(np.pi * tg / tg[-1]) * 0.9
    ts = t[:len(t) - gi - int(0.04 * HI)]
    v, br = throat(ts, glide(ts, 240, 330, 310, 170), 63)
    sc = (voice(v * (1 + 0.35 * np.sin(2 * np.pi * 33 * ts)), [(800, 1), (1250, 0.7), (2600, 0.25)]) + br) * _fade(ts, 0.02, 0.3)
    out = np.zeros_like(t); out[:gi] += g; st = gi + int(0.04 * HI); out[st:st + len(sc)] += sc
    return out


def scream_dying():
    """AGH! and then a long, sinking groan"""
    t = t_(1.0)
    a = t[:int(0.32 * HI)]
    v, br = throat(a, glide(a, 260, 320, 240), 64)
    y = (voice(v, [(800, 1), (1250, 0.7), (2600, 0.25)]) + br) * _fade(a, 0.015, 0.06, 1)
    b = t[:int(0.6 * HI)]
    v2, br2 = throat(b, glide(b, 140, 120, 75), 65, 0.4, 0.6)
    g = (voice(v2 * (1 + 0.5 * np.sin(2 * np.pi * 24 * b)), [(550, 1), (900, 0.6)]) + br2 * 0.6) * _fade(b, 0.05, 0.35) * 0.7
    out = np.zeros_like(t); out[:len(y)] += y; st = int(0.4 * HI); out[st:st + len(g)] += g
    return out


def scream_raw():
    """the AAAGH driven hard: torn and ragged"""
    t = t_(0.95)
    f = glide(t, 200, 290, 310, 260, 140)
    v, br = throat(t, f, 66, 0.6, 0.5)
    v = np.tanh(v * 4) * (1 + 0.5 * np.sin(2 * np.pi * 37 * t))
    out = voice(v, [(820, 1), (1300, 0.8), (2700, 0.35)]) + br
    return np.tanh(out / np.max(np.abs(out)) * 2.5) * _fade(t, 0.02, 0.35)


def scream_crack(k=1.0, fk=1.0):
    """a yell that cracks up into a falsetto shriek, then breaks off
    (k: its pitch, fk: the throat's formants, both x1 as first made)"""
    t = t_(0.95)
    f = np.where(t < 0.35, glide(t, 180, 230, 230, 230, 230, 230), glide(t, 400, 430, 470, 460, 400, 330)) * k
    v, br = throat(t, f, 67, 0.35, np.where(t < 0.35, 0.5, 0.1))
    out = voice(v, [(800 * fk, 1), (1300 * fk, 0.7), (2700 * fk, 0.3)]) + br
    return out * _fade(t, 0.02, 0.2)


def scream_thump():
    """a scream choked off into a gurgle, and the body hits the floor"""
    t = t_(1.0)
    s = t[:int(0.75 * HI)]
    v, br = throat(s, glide(s, 220, 310, 220, 110), 68, 0.35, 0.5)
    m = np.clip((s - 0.3) / 0.3, 0, 1)
    am = 1 + 0.8 * m * np.sin(2 * np.pi * 12 * s)
    y = (voice(v, [(800, 1), (1250, 0.7), (2600, 0.2)]) * (1 - m) + voice(v, [(500, 1), (900, 0.6)]) * m) * am + br * (1 - 0.6 * m)
    y = y * _fade(s, 0.02, 0.08, 1) * 0.8
    out = np.zeros_like(t); out[:len(y)] += y
    f = fall(); st = int(0.66 * HI); n = min(len(f), len(t) - st); out[st:st + n] += f[:n] * 1.8
    return out


def scream_crack_fall(at=0.55, cut=True):
    """the chosen scream (scream_crack x0.6), and you hit the floor at
    "at" seconds: cut off there (cut) or fading over it; 1 s in all"""
    t = t_(1.0)
    sc = scream_crack(0.6, 0.85)
    n = min(len(sc), len(t)); sc = sc[:n].copy()
    tt = t[:n]
    if cut:
        sc *= np.clip((at + 0.04 - tt) / 0.06, 0, 1)
    else:
        sc *= np.clip((at + 0.3 - tt) / 0.3, 0, 1)
    out = np.zeros_like(t); out[:n] += sc / np.max(np.abs(sc))
    global rng                            # (its own noise: the same sound
    keep, rng = rng, np.random.default_rng(70)   # in the game as previewed)
    f = fall(); rng = keep
    f = f / np.max(np.abs(f)); st = int(at * HI); k = min(len(f), len(t) - st)
    out[st:st + k] += f[:k] * 1.1
    return out * np.clip((t[-1] - t) / 0.03, 0, 1)


SCREAMS = {'scream_agh': (scream_agh, 'fast'), 'scream_fall': (scream_fall, 'fast'), 'scream_choke': (scream_choke, 'fast'),
           'scream_roar': (scream_roar, 'fast'), 'scream_long': (scream_long, 'slow'),
           'scream_gut': (scream_gut, 'fast'), 'scream_shriek': (scream_shriek, 'fast'), 'scream_gasp': (scream_gasp, 'fast'),
           'scream_dying': (scream_dying, 'fast'), 'scream_raw': (scream_raw, 'fast'), 'scream_crack': (scream_crack, 'fast'),
           'scream_thump': (scream_thump, 'fast'),
           'scream_crack_80': (lambda: scream_crack(0.8, 0.95), 'fast'),
           'scream_crack_70': (lambda: scream_crack(0.7, 0.9), 'fast'),
           'scream_crack_60': (lambda: scream_crack(0.6, 0.85), 'fast'),
           'scream_crack_fall_cut': (lambda: scream_crack_fall(0.55, True), 'fast'),
           'scream_crack_fall_late': (lambda: scream_crack_fall(0.62, True), 'fast'),
           'scream_crack_fall_over': (lambda: scream_crack_fall(0.55, False), 'fast')}


def screams(out):
    """previews of your death scream (trials), at the rate each would
    play at, as the DAC gives them"""
    os.makedirs(out, exist_ok=True)
    for name, (fn, sp) in SCREAMS.items():
        rate = FAST if sp == 'fast' else SLOWR
        d = coco(fn(), rate, 0.9)
        wav(os.path.join(out, name + '.wav'), d, round(rate))
        print('%-12s %5d samples, %.2f s, fits a page: %s' % (name, len(d), len(d) / rate, len(d) + 1 <= USE))


DEATHS = {'fall': fall, 'gasp': gasp, 'crumple': crumple, 'splat': splat, 'collapse': collapse, 'fade': fade, 'clatter': clatter, 'groan': groan, 'sigh': sigh, 'groanclatter': groanclatter}


MONSTERS = {'rat': rat, 'snake': snake, 'slime': slime, 'spider': spider, 'goblin': goblin, 'imp': imp,
            'skeleton': skeleton, 'orc': orc, 'troll': troll, 'wraith': wraith, 'vampire': vampire}


SOUNDS = {'chop': chop, 'clang': clang, 'clank': clank, 'whoosh': whoosh, 'thud': thud, 'tinkle': tinkle, 'step1': step1, 'step2': step2, 'reveal': reveal}
PEAK = {'thud': 0.3, 'tinkle': 0.55, 'step1': 0.4, 'step2': 0.4, 'reveal': 0.5}      # how loud each sits (1 = the most)


# name: rate (samples a second); the order is the sounds' numbers
# the timer runs on the line clock: a sample every 2 lines (FAST) or 3
LINE = 14318180 / 912                    # GIME line rate (912 dots of 14.318 MHz a line)
FAST, SLOWR = LINE / 2, LINE / 3         # 7,850 and 5,233 samples a second
RATES = {'chop': FAST, 'clang': FAST, 'clank': FAST, 'whoosh': FAST, 'thud': FAST, 'tinkle': FAST, 'step1': FAST, 'step2': FAST, 'reveal': FAST}
PAGE = 8192
PCMPG = 0x00                             # the first page (as in dungeon.asm)


GAINS = [1.0, 0.7, 0.45, 0.25]          # the volume tables: near to far


def coco(x, rate, peak=1.0):
    """down to rate, then to the DAC's 6 bits: a level 0-63 a sample
    (the player looks each up in a volume table on its way out)"""
    from fractions import Fraction
    f = Fraction(rate / HI).limit_denominator(2000)   # (the line rates aren't whole)
    y = signal.resample_poly(x, f.numerator, f.denominator)
    y = y / np.max(np.abs(y)) * peak * 31
    lv = np.clip(np.round(y), -31, 31).astype(int)
    return bytes(32 + int(v) for v in lv)


def voltab():
    """four tables of 64: a level to the byte for $FF20, at each volume"""
    return bytes(((32 + int(round((v - 32) * g))) & 63) << 2 for g in GAINS for v in range(64))


def dac(levels, gain=0):
    t = voltab()
    return bytes(t[gain * 64 + v] for v in levels)


def wav(path, data, rate, up=None):
    up = up or max(1, 24000 // rate)
    data = dac(data)
    d = bytes(b for b in data for _ in range(up)) + bytes([128]) * (rate * up // 4)
    with wave.open(path, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(1); w.setframerate(rate * up); w.writeframes(d)


# the sounds in the order of their numbers (from 1): the game's, the
# death, then each monster's noise in the order of the monster types
GAME = ['chop', 'clang', 'clank', 'whoosh', 'thud', 'tinkle', 'step1', 'step2', 'reveal']
ORDER = GAME + ['death'] + ['rat', 'snake', 'slime', 'goblin', 'skeleton', 'orc', 'troll',
                            'spider', 'imp', 'wraith', 'vampire'] + ['creak', 'unlock',
         'hurt', 'trap', 'rattle', 'knock', 'fizzle', 'light', 'gutter', 'scream', 'psntrap', 'teltrap']
USE = PAGE - 256                          # each page ends in its volume tables
NPAGES = 16


# sounds with nothing much above 2-2.5 kHz play slower: less CPU,
# less memory, the same sound
SLOW = {'thud': SLOWR, 'whoosh': SLOWR, 'knock': SLOWR, 'gutter': SLOWR, 'creak': SLOWR,
        'light': SLOWR, 'fizzle': SLOWR, 'teltrap': SLOWR, 'slime': SLOWR, 'wraith': SLOWR, 'orc': SLOWR, 'troll': SLOWR}
RATES.update(SLOW)


def make(name):
    rate = RATES.get(name, FAST)
    if name == 'scream':                 # yours: scream_crack, pitch x0.6, and the
        return coco(scream_crack_fall(0.55, False), rate, 0.9)   # fall over its fading end (chosen)
    if name == 'death':
        return coco(groanclatter(), rate, 0.85)
    late = {'hurt': hurt_blow, 'trap': trap_spikes, 'psntrap': trap_poison, 'teltrap': trap_teleport, 'rattle': rattle, 'knock': knock, 'fizzle': fizzle, 'light': ignite, 'gutter': gutter}
    if name in late:
        key = {'hurt': 'hurt_blow', 'trap': 'trap_spikes'}.get(name, name)
        return coco(late[name](), rate, RESTPEAK.get(key, 0.8))
    if name in ('creak', 'unlock'):
        return coco({'creak': creak, 'unlock': unlock}[name](), rate, {'creak': 0.10, 'unlock': 0.65}[name])
    if name in SOUNDS:
        return coco(SOUNDS[name](), RATES.get(name, FAST), PEAK.get(name, 1.0))
    return coco(MONSTERS[name](), rate, 0.85)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    prev = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '..', 'build', 'pcm')
    os.makedirs(prev, exist_ok=True)
    head = 4 + 7 * len(ORDER)
    data = {n: make(n) for n in ORDER}
    # pack them into pages, biggest first, each where it first fits
    pages = [bytearray(head)]            # the table goes in later
    where = {}
    for name in sorted(ORDER, key=lambda n: -len(data[n])):
        d = data[name]
        assert len(d) + 1 <= USE, name
        k = next((k for k, p in enumerate(pages) if len(p) + len(d) + 1 <= USE), None)
        if k is None:
            pages.append(bytearray()); k = len(pages) - 1
        where[name] = (k, 0x2000 + len(pages[k])); pages[k] += d + b'\x80'   # $80 ends it
    table = b'SND1'
    for name in ORDER:
        d = data[name]; k, start = where[name]; rate = RATES.get(name, FAST)
        wav(os.path.join(prev, name + '.wav'), d, round(rate))
        per = round(LINE / rate)              # lines between samples
        table += bytes([PCMPG + k, start >> 8, start & 255, (start + len(d)) >> 8, (start + len(d)) & 255, per >> 8, per & 255])
        print('%-8s %5d samples, page $%02X' % (name, len(d), PCMPG + k))
    pages[0][:head] = table
    assert len(pages) <= NPAGES, '%d pages' % len(pages)
    vt = voltab()
    out = b''.join(bytes(p) + bytes(USE - len(p)) + vt for p in pages)
    open(os.path.join(here, '..', 'src', 'sounds.snd'), 'wb').write(out)
    print('sounds.snd: %d bytes, %d pages' % (len(out), len(pages)))


RESTPEAK = {'light': 0.55, 'ignite': 0.55, 'gutter': 0.4, 'trap_spikes': 0.7, 'psntrap': 0.6, 'teltrap': 0.6, 'knock': 0.45, 'fizzle': 0.35, 'rattle': 0.5}


def rest(out):
    """previews of the remaining sounds (trials)"""
    os.makedirs(out, exist_ok=True)
    for name, fn in REST.items():
        d = coco(fn(), 8000, RESTPEAK.get(name, 0.8))
        wav(os.path.join(out, name + '.wav'), d, 8000)
        print('%-12s %5d samples' % (name, len(d)))


def thuds(out):
    """previews of softer wall thuds"""
    os.makedirs(out, exist_ok=True)
    for name, fn in (('soft', thud_soft), ('shoulder', thud_shoulder), ('faint', thud_faint)):
        d = coco(fn(), 8000, 0.4)
        wav(os.path.join(out, name + '.wav'), d, 8000)


def deaths(out):
    """previews of death sounds (trials)"""
    os.makedirs(out, exist_ok=True)
    for name, fn in DEATHS.items():
        d = coco(fn(), 8000, 0.85)
        wav(os.path.join(out, name + '.wav'), d, 8000)
        print('%-8s %5d samples' % (name, len(d)))


def monsters(out):
    """previews of the monsters' noises (not in the game yet)"""
    os.makedirs(out, exist_ok=True)
    for name, fn in MONSTERS.items():
        d = coco(fn(), 8000, 0.85)
        wav(os.path.join(out, name + '.wav'), d, 8000)
        print('%-8s %5d samples' % (name, len(d)))


if __name__ == '__main__':
    if len(sys.argv) > 2 and sys.argv[1] == 'monsters':
        monsters(sys.argv[2])
    elif len(sys.argv) > 2 and sys.argv[1] == 'rest':
        rest(sys.argv[2])
    elif len(sys.argv) > 2 and sys.argv[1] == 'thuds':
        thuds(sys.argv[2])
    elif len(sys.argv) > 2 and sys.argv[1] == 'screams':
        screams(sys.argv[2])
    elif len(sys.argv) > 2 and sys.argv[1] == 'deaths':
        deaths(sys.argv[2])
    else:
        main()
