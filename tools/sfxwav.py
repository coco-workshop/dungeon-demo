"""Render DUNGEON's sound effects and tunes to WAV files, sample for
sample as the FIRQ player (Firq in src/dungeon.asm) makes them, so
they can be heard and compared without a CoCo.

The player makes 3,000 samples a second for the 6-bit DAC. The WAVs
hold each sample 8 times (24,000 a second), as the DAC holds its
level, so any player can open them.

Usage: python3 tools/sfxwav.py [OUTDIR]       (default build/sfx)
       python3 tools/sfxwav.py OUTDIR name ...  only those

Copyright (C) 2026 Daniel Spears; GPL-3.0-or-later.
"""
import os, sys, struct, wave
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sfx

UP = 8                                   # 3,000 x 8 = 24,000 a second


class Player:
    """the FIRQ player's state and arithmetic"""
    def __init__(self):
        self.ph = self.ph2 = 0
        self.lfsr = 1
        self.out = []

    def sample(self, step, vol, noise, step2=0, vol2=0):
        self.ph += step
        if self.ph > 0xFFFF:
            self.ph &= 0xFFFF
            b = (self.lfsr << 1) & 0x1FF
            if b & 0x100:
                b ^= 0x1D
            self.lfsr = b & 0xFF
        a = self.lfsr if noise else self.ph >> 8
        a = (0x80 - vol if a & 0x80 else 0x80 + vol) & 0xFF
        if vol2:
            self.ph2 = (self.ph2 + step2) & 0xFFFF
            a = (a - vol2 if self.ph2 & 0x8000 else a + vol2) & 0xFF
        self.out.append(a & 0xFC)


def render_sfx(parts):
    """a sound's parts (as sfx.part makes them) to DAC samples"""
    p = Player()
    for n, sh, sl, dh, dl, v, dv, kind in parts:
        step = (sh << 8) | sl
        ds = (dh << 8) | dl
        for _ in range(n):
            for _ in range(sfx.TICK):
                p.sample(step, v, kind)
            step = (step + ds) & 0xFFFF
            v = max(0, v - dv)
    return p.out


def render_tune(parts, steps, semis=0, loops=1):
    p = Player()
    v1 = v2 = 0; s1 = s2 = 0
    for _ in range(loops):
        for ticks, n1, n2 in parts:
            if n1 != 255:
                v1 = 0
                if n1:
                    s1 = steps[n1 - semis]; v1 = 40      # MVOL1
            if n2 != 255:
                v2 = 0
                if n2:
                    s2 = steps[n2 - semis]; v2 = 28      # MVOL2
            for _ in range(ticks):
                for _ in range(sfx.TICK):
                    p.sample(s1, v1, 0, s2, v2)
                v1 = max(0, v1 - 1); v2 = max(0, v2 - 3)  # MDV1, MDV2
    return p.out


def write(path, samples, gap=0.25):
    tail = [0x80] * int(gap * sfx.RATE)
    data = bytes(s for s in samples + tail for _ in range(UP))
    with wave.open(path, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(1); w.setframerate(sfx.RATE * UP)
        w.writeframes(data)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(sfx.HERE, '..', 'build', 'sfx')
    only = set(sys.argv[2:])
    os.makedirs(out, exist_ok=True)
    for name, parts in sfx.SFX.items():
        if only and name not in only:
            continue
        write(os.path.join(out, name + '.wav'), render_sfx([sfx.part(*q) for q in parts]))
    tn, steps = sfx.tunes()
    for name, (parts, loop, where) in tn.items():
        if only and name not in only:
            continue
        write(os.path.join(out, name + '.wav'), render_tune(parts, steps), 0.5)
    print('wrote', out)


if __name__ == '__main__':
    main()
