"""DUNGEON's sound effects: each a list of parts, written into
src/dungeon.asm between the sfx markers as the tables the FIRQ sound
player (Firq, in low RAM) steps through, with the messages that play
them.

A part: how long (ms), a pitch sliding from f0 to f1 (Hz; for noise,
how often it changes), a volume going from v0 to v1 (0-124), and
whether it is a square wave or noise. The player makes 3,000 samples
a second and moves each part on every 24 (8 ms).

Usage: python3 tools/sfx.py

Copyright (C) 2026 Daniel Spears; GPL-3.0-or-later.
"""
import os
HERE = os.path.dirname(os.path.abspath(__file__))
ASM = os.path.join(HERE, '..', 'src', 'dungeon.asm')
RATE, TICK = 3000, 24
TMS = 1000 * TICK / RATE                 # ms per tick

SQ, NZ = 0, 1
# name: [(ms, f0, f1, v0, v1, kind), ...]
SFX = {
    'creak':  [(48, 300, 230, 84, 76, SQ), (40, 230, 280, 76, 68, SQ), (96, 280, 150, 68, 0, SQ)],
    'rattle': [(24, 2400, 2400, 108, 40, NZ), (24, 1, 1, 0, 0, SQ), (24, 2400, 2400, 108, 40, NZ),
               (24, 1, 1, 0, 0, SQ), (40, 2000, 2000, 96, 0, NZ)],
    'thud':   [(96, 90, 45, 120, 0, SQ)],
    'knock':  [(32, 160, 120, 108, 0, SQ), (48, 1, 1, 0, 0, SQ), (32, 160, 120, 108, 0, SQ)],
    'hit':    [(40, 1600, 600, 120, 24, NZ), (64, 130, 60, 96, 0, SQ)],
    'swish':  [(120, 900, 3000, 48, 0, NZ)],
    'hurt':   [(144, 240, 90, 120, 0, SQ)],
    'dies':   [(256, 420, 60, 112, 0, SQ)],
    'pickup': [(56, 880, 880, 88, 64, SQ), (96, 1320, 1320, 88, 0, SQ)],
    'found':  [(56, 660, 660, 88, 72, SQ), (56, 880, 880, 88, 72, SQ), (104, 1100, 1100, 88, 0, SQ)],
    'stairs': [(64, 523, 523, 88, 40, SQ), (64, 440, 440, 88, 40, SQ), (64, 349, 349, 88, 40, SQ),
               (64, 294, 294, 88, 40, SQ), (128, 220, 220, 88, 0, SQ)],
    'dead':   [(600, 300, 40, 120, 0, SQ)],
    'win':    [(120, 523, 523, 88, 64, SQ), (120, 659, 659, 88, 64, SQ), (120, 784, 784, 88, 64, SQ),
               (320, 1047, 1047, 96, 0, SQ)],
    'fizzle': [(320, 3000, 400, 80, 0, NZ)],
}
# the message that plays each (see LogPut)
MSG = [('m_open', 'creak'), ('m_unlock', 'creak'), ('m_locked', 'rattle'), ('m_bump', 'thud'),
       ('m_hollow', 'knock'), ('m_youhit', 'hit'), ('m_swing', 'swish'), ('m_miss', 'swish'),
       ('m_hits', 'hurt'), ('m_trap', 'hurt'), ('m_dies', 'dies'), ('m_key', 'pickup'),
       ('m_take', 'pickup'), ('m_torch', 'pickup'), ('m_secret', 'found'), ('m_found', 'found'),
       ('m_spot', 'found'), ('m_desc', 'stairs'), ('m_dead', 'dead'), ('m_win', 'win'),
       ('m_out', 'fizzle')]


# Tunes, written as in The Long Dusk's genmusic.py: "NOTE:eighths",
# R a rest. Two voices: a tune and a bass, the same length. In the bass
# a rest just lets the last note die away.
EIGHTH = 20                              # ticks per eighth (160 ms)
TUNES = {
    # something dreadful, for the title: a slow tune in D minor over a
    # heartbeat
    'tdread': ("R:6  D4:4 F4:2  E4:6  R:6  D4:4 C#4:2  D4:6  R:6  "
               "A#3:4 A3:2  G3:3 F3:3  E3:4 C#3:2  D3:6  R:6",
               ' '.join('%s:1 R:1 %s:1 R:3' % (n, n) for n in
                        'D2 D2 D2 A1 D2 A1 D2 D2 A#1 A1 D2 D2'.split())),
}


def midi(n):
    return 'C C# D D# E F F# G G# A A# B'.split().index(n[:-1]) + 12 * (int(n[-1]) + 1)


def notes_of(t):
    return [(x.split(':')[0], int(float(x.split(':')[1]))) for x in t.split()]


def tunes():
    """the tunes as parts (ticks, note 1, note 2: an index into notes,
    0 a rest, $FF carry on), and the notes' phase steps"""
    used = sorted({midi(n) for a, b in TUNES.values() for v in (a, b) for n, _ in notes_of(v) if n != 'R'})
    ix = {m: i + 1 for i, m in enumerate(used)}
    out = {}
    for name, (a, b) in TUNES.items():
        ev = []
        for v, rest in ((a, 0), (b, 255)):
            t = 0; e = {}
            for n, l in notes_of(v):
                e[t] = rest if n == 'R' else ix[midi(n)]
                t += l
            ev.append((e, t))
        assert ev[0][1] == ev[1][1], (name, ev[0][1], ev[1][1])
        total = ev[0][1]
        times = sorted(set(ev[0][0]) | set(ev[1][0]))
        parts = []
        for k, t in enumerate(times):
            t2 = times[k + 1] if k + 1 < len(times) else total
            n1 = ev[0][0].get(t, 255); n2 = ev[1][0].get(t, 255)
            ticks = (t2 - t) * EIGHTH
            while ticks > 255:
                parts.append((255, n1, n2)); n1 = n2 = 255; ticks -= 255
            parts.append((ticks, n1, n2))
        out[name] = parts
    steps = [0] + [step(440 * 2 ** ((m - 69) / 12)) for m in used]
    return out, steps


def step(f):
    return int(round(f * 65536 / RATE)) & 0xFFFF


def part(ms, f0, f1, v0, v1, kind):
    n = max(1, int(round(ms / TMS)))
    s0 = step(f0)
    ds = int(round((step(f1) - s0) / n)) & 0xFFFF
    v0 = v0 // 4 * 4
    dv = max(0, int(round((v0 - v1) / n / 4)) * 4)
    if v1 < v0 and dv == 0:
        dv = 4
    return [n, s0 >> 8, s0 & 255, ds >> 8, ds & 255, v0, dv, kind]


def main():
    names = list(SFX)
    out = ['* --- sfx begin (generated by tools/sfx.py) ---',
           '* each sound: parts of ticks, step, step change, volume, volume',
           '* drop, noise; 0 ends it']
    out.append('sfxtab  fdb     ' + ','.join('sx_' + n for n in names))
    total = 2 * len(names)
    for n in names:
        out.append('sx_%s' % n)
        for p in SFX[n]:
            out.append('        fcb     ' + ','.join(str(v) for v in part(*p)))
            total += 8
        out.append('        fcb     0')
        total += 1
    out.append('* messages and the sound each plays (SndMsg); 0 ends')
    out.append('msgsfx')
    for m, n in MSG:
        out.append('        fdb     %s' % m)
        out.append('        fcb     %d' % (names.index(n) + 1))
        total += 3
    out.append('        fdb     0')
    out.append('        fcb     0')
    total += 3
    out.append('* --- sfx end ---')
    s = open(ASM).read()
    a = s.index('* --- sfx begin'); b = s.index('* --- sfx end ---') + len('* --- sfx end ---')
    s = s[:a] + '\n'.join(out) + s[b:]
    tn, steps = tunes()
    o2 = ['* --- tunes begin (generated by tools/sfx.py) ---', '* the notes\' phase steps (0: a rest)']
    o2.append('notes   fdb     ' + ','.join(str(v) for v in steps))
    tb = 2 * len(steps)
    for name, parts in tn.items():
        o2.append('* %s: parts of ticks, tune note, bass note; $FF: again' % name)
        o2.append(name)
        for p in parts:
            o2.append('        fcb     %d,%d,%d' % p)
        o2.append('        fcb     $FF')
        tb += 3 * len(parts) + 1
    o2.append('* --- tunes end ---')
    a = s.index('* --- tunes begin'); b = s.index('* --- tunes end ---') + len('* --- tunes end ---')
    s = s[:a] + '\n'.join(o2) + s[b:]
    open(ASM, 'w').write(s)
    print('sfx:', len(names), 'sounds,', total, 'bytes; tunes', tb, 'bytes')


if __name__ == '__main__':
    main()
