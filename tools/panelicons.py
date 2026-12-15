"""The panel's icons (top right, beside the bars): heart, torch (lit,
burnt out, and three flame frames for the flicker), the three weapons,
a key, a potion and a spare torch. Each is pixel art, 12 pixels (6 bytes) wide,
stored as its place (x in bytes, y in lines), its height and its
bytes, for Blit (one journal entry each, so both screens get it).
Written into src/dungeon.asm between the panelicons markers;
--preview also writes build/panel_icons.png.

Usage: python3 tools/panelicons.py [--preview]

Copyright (C) 2026 Daniel Spears; GPL-3.0-or-later.
"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ASM = os.path.join(HERE, '..', 'src', 'dungeon.asm')

# letters -> palette entries (see the palette in dungeon.asm); '.' is
# the panel's black (8), left as it is where a whole byte is black
P = {'.': 8, 'D': 5, 'L': 4, 'W': 10, 'y': 11, 'g': 12, 'r': 13, 't': 14,
     'c': 15, 'p': 7, 'o': 3}

HEART = ['..rrr..rrr..',
         '.rrrrrrrrrr.',
         'rrWprrrrrrrr',
         'rrpprrrrrrrr',
         'rrrrrrrrrrrr',
         '.rrrrrrrrrr.',
         '..rrrrrrrr..',
         '...rrrrrr...',
         '....rrrr....',
         '.....rr.....']
FLAMES = [['.....y......',
           '....yyy.....',
           '....yry.....',
           '...yrrry....',
           '...yrrry....',
           '....yyy.....'],
          ['......y.....',
           '.....yy.....',
           '....yyry....',
           '...yrrry....',
           '...yrrry....',
           '....yyy.....'],
          ['....y.......',
           '....yy......',
           '...yryy.....',
           '...yrrry....',
           '...yrrry....',
           '....yyy.....']]
HANDLE = ['...DDDDDD...',
          '....tttt....',
          '....tttt....',
          '.....tt.....',
          '.....tt.....',
          '.....tt.....',
          '.....tt.....',
          '.....tt.....']
# the item row's pictures: 12 rows, drawn in rows 1-10 (the dagger
# shorter), centred, so they line up with each other and their counts
HEART2 = ['............',
          '..rr....rr..',
          '.rrrr..rrrr.',
          '.rWprrrrrrr.',
          '.rpprrrrrrr.',
          '..rrrrrrrr..',
          '...rrrrrr...',
          '....rrrr....',
          '.....rr.....',
          '............']
DAGGER = ['............',
          '............',
          '............',
          '.....W......',
          '.....WL.....',
          '.....WL.....',
          '.....WL.....',
          '...yyyyyy...',
          '.....tt.....',
          '.....tt.....',
          '....yyyy....',
          '............']
SWORD = ['............',
         '.....W......',
         '.....WL.....',
         '.....WL.....',
         '.....WL.....',
         '.....WL.....',
         '.....WL.....',
         '..yyyyyyyy..',
         '.....tt.....',
         '.....tt.....',
         '....yyyy....',
         '............']
AXE = ['............',
       '.....tWW....',
       '....LtLLW...',
       '...LLtLLLW..',
       '...LLtLLLW..',
       '....LtLLW...',
       '.....tWW....',
       '.....t......',
       '.....t......',
       '.....t......',
       '.....D......',
       '............']
KEY = ['............',
       '....yyyy....',
       '...yy..yy...',
       '...yy..yy...',
       '....yyyy....',
       '.....yy.....',
       '.....yy.....',
       '.....yyyy...',
       '.....yy.....',
       '.....yyy....',
       '.....yy.....',
       '............']
SPARE = ['............',
         '.....DD.....',
         '....DDDD....',
         '....DDDD....',
         '...DDDDDD...',
         '....tttt....',
         '....tttt....',
         '.....tt.....',
         '.....tt.....',
         '.....tt.....',
         '.....tt.....',
         '............']
POTION = ['............',
          '....tttt....',
          '.....LL.....',
          '.....LL.....',
          '....LLLL....',
          '...rrrrrr...',
          '..rrrrrrrr..',
          '..rWrrrrrr..',
          '..rWrrrrrr..',
          '...rrrrrr...',
          '....rrrr....',
          '............']

# name, picture, x (bytes), y (line), (unused)
# the item row: an icon (6 bytes), 1 byte, its count (3), 3 bytes on
HX, TX, WX, KX, PX, SX = 98, 98, 98, 107, 120, 133
ICONS = [('pi_hrt', HEART, HX, 22, False),
         ('pi_trc', FLAMES[0] + HANDLE, TX, 34, False),
         ('pi_tr0', SPARE, TX, 35, False),   # burnt out: the spare's picture
         ('pi_dag', DAGGER, WX, 50, False),
         ('pi_swd', SWORD, WX, 50, False),
         ('pi_axe', AXE, WX, 50, False),
         ('pi_key', KEY, KX, 50, False),
         ('pi_pot', POTION, PX, 50, False),
         ('pi_spt', SPARE, SX, 50, False)]


def rects(pic, x0, y0, clear=False):
    """runs of equal bytes in each row (black ones left out), then runs
    of equal runs down"""
    runs = []
    for y, row in enumerate(pic):
        assert len(row) == 12, row
        bs = [(P[row[2 * i]] << 4) | P[row[2 * i + 1]] for i in range(6)]
        i = 0
        while i < 6:
            j = i
            while j + 1 < 6 and bs[j + 1] == bs[i]: j += 1
            if bs[i] != 0x88: runs.append([x0 + i, y0 + y, j - i + 1, 1, bs[i]])
            i = j + 1
    out = []
    for r in runs:
        for o in out:
            if o[0] == r[0] and o[2] == r[2] and o[4] == r[4] and o[1] + o[3] == r[1]:
                o[3] += 1; break
        else: out.append(r)
    return out


def main():
    lines = ['* --- panelicons begin (generated by tools/panelicons.py) ---',
             '* each: x (bytes), y (line), rows, the address of its bytes (6 a',
             '* row, shared by icons with the same picture), for Blit']
    total = 0
    done = {}
    for name, pic, x, y, clear in ICONS:
        key = tuple(pic)
        data = done.get(key)
        lines.append('%-8sfcb     %d,%d,%d' % (name, x, y, len(pic)))
        lines.append('        fdb     %s' % (data or name + 'd'))
        total += 5
        if data: continue
        done[key] = name + 'd'
        bs = []
        for row in pic:
            assert len(row) == 12, row
            bs += [(P[row[2 * i]] << 4) | P[row[2 * i + 1]] for i in range(6)]
        lines.append('%sd' % name)
        for r in range(len(pic)):
            lines.append('        fcb     %s' % ','.join('$%02X' % v for v in bs[6 * r:6 * r + 6]))
        total += len(bs)
    lines.append('* --- panelicons end ---')
    s = open(ASM).read()
    a = s.index('* --- panelicons begin'); b = s.index('* --- panelicons end ---\n') + len('* --- panelicons end ---\n')
    s = s[:a] + '\n'.join(lines) + '\n' + s[b:]
    # the heart's beat (the small heart) and the flicker's flame frames, raw
    # bytes, by HBeat in the main program
    fl = []
    # the flame frames for the flicker: raw bytes, 3 a row (the columns
    # any frame uses), copied straight onto the screen shown
    used = [i for f in FLAMES for row in f for i in range(6) if row[2 * i:2 * i + 2] != '..']
    lo, hi = min(used), max(used)
    assert hi - lo == 2, (lo, hi)
    fl.append('PFLX    equ     %d               the flames: first byte, line' % (TX + lo))
    fl.append('PFLY    equ     34')
    fl.append('PFLH    equ     %d' % len(FLAMES[0]))
    for n, f in enumerate(FLAMES):
        bs = []
        for row in f:
            bs += [(P[row[2 * i]] << 4) | P[row[2 * i + 1]] for i in range(lo, hi + 1)]
        fl.append('%-8sfcb     %s' % ('pf_fl%d' % n, ','.join('$%02X' % b for b in bs)))
    hb = ['* --- heartbeat begin (generated by tools/panelicons.py) ---'] + fl + ['flames  fdb     pf_fl0,pf_fl1,pf_fl2', 'hrtB']
    assert len(HEART2) == len(HEART)
    for row in HEART2:
        hb.append('        fcb     %s' % ','.join('$%02X' % ((P[row[2 * i]] << 4) | P[row[2 * i + 1]]) for i in range(6)))
    hb.append('* --- heartbeat end ---')
    a = s.index('* --- heartbeat begin'); b = s.index('* --- heartbeat end ---\n') + len('* --- heartbeat end ---\n')
    open(ASM, 'w').write(s[:a] + '\n'.join(hb) + '\n' + s[b:])
    print('panel icons: %d bytes' % total)
    if '--preview' in sys.argv:
        from PIL import Image
        pal = [0x00, 0x01, 0x10, 0x06, 0x38, 0x07, 0x15, 0x2D, 0x00, 0x1D, 0x3F, 0x36, 0x12, 0x27, 0x31, 0x1B]
        def rgb(v): return tuple(85 * (((v >> s1) & 1) * 2 + ((v >> s0) & 1)) for s1, s0 in ((5, 2), (4, 1), (3, 0)))
        im = Image.new('RGB', (320, 70))
        px = im.load()
        for name, pic, x, y, clear in ICONS:
            if name.startswith('pi_fl') or name in ('pi_swd', 'pi_axe', 'pi_tr0'): continue
            for r in rects(pic, x, y, clear):
                for yy in range(r[1], r[1] + r[3]):
                    for xx in range(r[0], r[0] + r[2]):
                        px[2 * xx - 180, yy] = rgb(pal[r[4] >> 4]); px[2 * xx + 1 - 180, yy] = rgb(pal[r[4] & 15])
        # the other weapons and the burnt-out torch beside them
        for name, dx in (('pi_swd', 60), ('pi_axe', 76), ('pi_tr0', 92)):
            n, pic, x, y, c = next(i for i in ICONS if i[0] == name)
            for r in rects(pic, x, y, c):
                for yy in range(r[1], r[1] + r[3]):
                    for xx in range(r[0], r[0] + r[2]):
                        px[2 * xx - 180 + dx, yy] = rgb(pal[r[4] >> 4]); px[2 * xx + 1 - 180 + dx, yy] = rgb(pal[r[4] & 15])
        os.makedirs(os.path.join(HERE, '..', 'build'), exist_ok=True)
        im.resize((320 * 4, 70 * 4), Image.NEAREST).save(os.path.join(HERE, '..', 'build', 'panel_icons.png'))


if __name__ == '__main__':
    main()
