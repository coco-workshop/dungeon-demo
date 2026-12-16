"""DUNGEON's sound effects: each a list of parts, written into
the source (src/) between the sfx markers as the tables the FIRQ sound
player (Firq, in low RAM) steps through, with the messages that play
them.

A part: how long (ms), a pitch sliding from f0 to f1 (Hz; for noise,
how often it changes), a volume going from v0 to v1 (0-124), and
whether it is a square wave or noise. The player makes 3,000 samples
a second and moves each part on every 24 (8 ms).

Usage: python3 tools/sfx.py

Copyright (C) 2026 Daniel Spears; GPL-3.0-or-later.
"""
from paths import read_src, write_src
import os
HERE = os.path.dirname(os.path.abspath(__file__))
LINE = 14318180 / 912                  # GIME line rate (912 dots of 14.318 MHz a line)
RATE, TICK = LINE / 5, 25                # a sample every 5 lines (PSYN), STICK
TMS = 1000 * TICK / RATE                 # ms per tick

SQ, NZ = 0, 1
# name: [(ms, f0, f1, v0, v1, kind), ...]
SFX = {
    'creak':  [(48, 300, 230, 84, 76, SQ), (40, 230, 280, 76, 68, SQ), (96, 280, 150, 68, 0, SQ)],
    'unlock': 'creak',                   # the same parts (a sample of its own)
    'trap':   'hurt',
    'light':  'pickup',
    'gutter': 'step',                    # (on 128K just a faint tick)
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
    'fizzle': [(320, 3000, 400, 80, 0, NZ)],
    'step':   [(24, 900, 400, 24, 0, NZ)],
    'scream': [(24, 1, 1, 0, 0, SQ)],    # (your death: a sample only)
    'psntrap': [(24, 1, 1, 0, 0, SQ)],   # (a poison trap: a sample only)
    'teltrap': [(24, 1, 1, 0, 0, SQ)],   # (a teleporter: a sample only)
}
# sounds that have a sample in place of their synthesized one, when
# SOUNDS.BIN is loaded (tools/pcm.py; its numbers, from 1: chop, clang,
# clank, whoosh, thud, tinkle, step1, step2, reveal, death, the
# monsters' noises (11-21), creak, unlock, hurt, trap, rattle, knock,
# fizzle, light, gutter, scream). A hit is a chop, clank or
# clang by the monster, and a step is either footstep in turn (PcmTry).
PCM = {'light': 29, 'gutter': 30, 'creak': 22, 'unlock': 23, 'hurt': 24, 'trap': 25, 'rattle': 26, 'knock': 27, 'fizzle': 28, 'hit': 1, 'swish': 4, 'thud': 5, 'pickup': 6, 'step': 7, 'found': 9, 'dies': 10, 'scream': 31, 'psntrap': 32, 'teltrap': 33}
# the message that plays each (see LogPut)
MSG = [('m_open', 'creak'), ('m_close', 'creak'), ('m_unlock', 'unlock'), ('m_locked', 'rattle'), ('m_lockdu', 'rattle'), ('m_shut', 'thud'), ('m_bump', 'thud'),
       ('m_hollow', 'knock'), ('m_youhit', 'hit'), ('m_swing', 'swish'), ('m_ymiss', 'swish'), ('m_miss', 'swish'),
       ('m_hits', 'hurt'), ('m_trap', 'trap'), ('m_dies', 'dies'), ('m_key', 'pickup'),
       ('m_take', 'pickup'), ('m_pot', 'pickup'), ('m_cure', 'pickup'), ('m_psn', 'psntrap'), ('m_tel', 'teltrap'), ('m_ptake', 'pickup'), ('m_ttake', 'pickup'), ('m_torch', 'light'), ('m_secret', 'found'), ('m_found', 'found'),
       ('m_spot', 'found'), ('m_out', 'fizzle'), ('m_lower', 'gutter'), ('m_flick', 'gutter'),
       ('m_dead', 'scream'), ('m_fwd', 'step'), ('m_back', 'step'), ('m_avoid', 'step')]


# Tunes, written as in The Long Dusk's genmusic.py: "NOTE:eighths",
# R a rest. Two voices: a tune and a bass, the same length. In the bass
# a rest just lets the last note die away.
# name: (tune, bass, ticks per eighth, loops?, where: 'low' (always
# there) or 'image' (where it loads: only before the first level))
TUNES = {
    # something dreadful, for the title: a slow tune in D minor over a
    # heartbeat
    'tdread': ("R:6  D4:4 F4:2  E4:6  R:6  D4:4 C#4:2  D4:6  R:6  "
               "A#3:4 A3:2  G3:3 F3:3  E3:4 C#3:2  D3:6  R:6",
               ' '.join('%s:1 R:1 %s:1 R:3' % (n, n) for n in
                        'D2 D2 D2 A1 D2 A1 D2 D2 A#1 A1 D2 D2'.split()),
               20, True, 'image'),
    # going down: a falling phrase for each level's screen, played a
    # semitone lower each level deeper
    'tdown': ("A3:2 A#3:1 A3:3  F3:2 E3:1 D3:3  R:6",
              "D2:1 R:2 D2:1 R:2  A1:1 R:2 A1:1 R:2  D2:3 R:3",
              16, False, 'low'),
    # the end: a dirge when you die, and daylight when you get out
    'tdeath': ("D4:3 C4:3 A#3:6  A3:3 F3:3 D3:6",
               "D2:6 A#1:6 F1:6 D2:6",
               24, False, 'low'),
    'twin':   ("D4:2 F#4:1 A4:3  B4:2 A4:1 D5:3  C#5:2 B4:1 A4:3  D5:6",
               "D2:3 A2:3 G2:3 D2:3 A2:3 E2:3 D2:6",
               14, False, 'low'),
}
NLO = 24                                 # the notes: C1 (MIDI 24) up,
NHI = 84                                 # to C6, a semitone apart


def midi(n):
    return 'C C# D D# E F F# G G# A A# B'.split().index(n[:-1]) + 12 * (int(n[-1]) + 1)


def notes_of(t):
    return [(x.split(':')[0], int(float(x.split(':')[1]))) for x in t.split()]


def tunes():
    """the tunes as parts (ticks, note 1, note 2: an index into notes,
    0 a rest, $FF carry on), and the notes' phase steps: a semitone
    apart, so moving the table pointer transposes a tune"""
    ix = {m: m - NLO + 1 for m in range(NLO, NHI + 1)}
    out = {}
    for name, (a, b, EIGHTH, loop, where) in TUNES.items():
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
        out[name] = (parts, loop, where)
    steps = [0] + [step(440 * 2 ** ((m - 69) / 12)) for m in range(NLO, NHI + 1)]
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
    # (the sounds themselves are all samples now, SOUNDS.DAT: the parts
    # below only number them; the synthesizer plays the tunes alone)
    out = ['* --- sfx begin (generated by tools/sfx.py) ---']
    total = 0
    tn, steps = tunes()
    out.append('* the notes\' phase steps, C1 to C6 (0: a rest)')
    out.append('notes   fdb     0')
    for i in range(1, len(steps), 12):
        out.append('        fdb     ' + ','.join(str(v) for v in steps[i:i + 12]))
    total += 2 * len(steps)

    def tune(name, parts, loop):
        o = ['* %s: parts of ticks, tune note, bass note; %s' % (name, '$FF: again' if loop else '0: the end'), name]
        for p in parts:
            o.append('        fcb     %d,%d,%d' % p)
        o.append('        fcb     %s' % ('$FF' if loop else '0'))
        return o, 3 * len(parts) + 1
    for name, (parts, loop, where) in tn.items():
        if where == 'low':
            o, n = tune(name, parts, loop); out += o; total += n
    out.append('* --- sfx end ---')
    o3 = ['* --- sfxmsg begin (generated by tools/sfx.py) ---',
          '* each sound\'s sample (0: none), from sound 0',
          'pcmof   fcb     0,' + ','.join(str(PCM.get(n, 0)) for n in names),
          '* messages and the sound each plays (SndMsg); 0 ends', 'msgsfx']
    out, o3 = o3, out
    for m, n in MSG:
        out.append('        fdb     %s' % m)
        out.append('        fcb     %d' % (names.index(n) + 1))
        total += 3
    out.append('        fdb     0')
    out.append('        fcb     0')
    out.append('* --- sfxmsg end ---')
    out, o3 = o3, out
    s = read_src()
    a = s.index('* --- sfx begin'); b = s.index('* --- sfx end ---') + len('* --- sfx end ---')
    s = s[:a] + '\n'.join(out) + s[b:]
    a = s.index('* --- sfxmsg begin'); b = s.index('* --- sfxmsg end ---') + len('* --- sfxmsg end ---')
    s = s[:a] + '\n'.join(o3) + s[b:]
    o2 = ['* --- tunes begin (generated by tools/sfx.py) ---']
    tb = 0
    for name, (parts, loop, where) in tn.items():
        if where == 'image':
            o, n = tune(name, parts, loop); o2 += o; tb += n
    o2.append('* --- tunes end ---')
    a = s.index('* --- tunes begin'); b = s.index('* --- tunes end ---') + len('* --- tunes end ---')
    s = s[:a] + '\n'.join(o2) + s[b:]
    write_src(s)
    print('sfx:', len(names), 'sounds,', total, 'bytes; tunes', tb, 'bytes')


if __name__ == '__main__':
    main()
