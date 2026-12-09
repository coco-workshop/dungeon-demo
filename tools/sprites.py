"""Monster sprites for DUNGEON, drawn as pixel art below and turned
into the game's shape lists (rectangles x0,y0,x1,y1 in 256ths of the
monster's box, and a colour). Each art pixel is square on screen: a
monster's box is w wide and w*q/4 high (montab), so its art has
rows = cols*q/4.

The rectangles are found greedily, colour by colour (the biggest
first): a rectangle may cover pixels of colours drawn after it (they
are painted over), never transparent ones or ones already drawn.

Usage: python3 tools/sprites.py [preview.png]  -- writes the shapes into
src/dungeon.asm between the sprite markers, and optionally a preview.

Copyright (C) 2026 Daniel Spears; GPL-3.0-or-later.
"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ASM = os.path.join(HERE, '..', 'src', 'dungeon.asm')

# art letter -> shape colour byte ($01: the monster's own colour)
COL = {'M': 0x01, 'K': 0x00, 'Y': 0xBB, 'W': 0xAA, 'R': 0xDD, 'T': 0xEE,
       'D': 0x55, 'O': 0x33, 'P': 0x77, 'G': 0x22, 'B': 0xCC, 'S': 0x66,
       'L': 0x44}

ART = {}

ART['shrat'] = """
............................
............................
............................
............................
............................
............................
............................
............................
............................
............................
............................
.....................PP.....
....................PPPP....
...........MMMMMMMMMPPMM....
........MMMMMMMMMMMMMMMMM...
......MMMMMMMMMMMMMMMMMYKM..
.....MMMMMMMMMMMMMMMMMMKKMM.
....MMMMMMMMMMMMMMMMMMMMMMMP
....MMMMMMMMMMMMMMMMMMMMMMM.
...MMMMMMMMMMMMMMMMMMMMMMW.W
...MMMMMMMMMMMMMMMMMMMMMW...
.PPMMDMMMMMMMMMMMMMMMMMM....
P...MDDDDDDDDDDDDDDDDDMM....
P....DDD.........DDD........
.P..PPP.........PPP..PP.....
..PP........................
............................
............................
"""

ART['shsnk'] = """
............................
............................
............................
............................
............MMMMMM..........
...........MMMMMMMM.........
..........MYYMMMMYYM........
..........MKYMMMMYKM........
..........MMMMMMMMMM........
...........MMMKKMMM.........
............MMMMMM..........
..............RR............
.............RMOR...........
..............MO............
..............OM............
..............MO............
.............MMOM...........
............MMOMMM..........
.......MMMMMMOMMMMMMMM......
.....MMOMMOMMMMOMMOMMMMM....
....MKKKKKKKKKKKKKKKKKKKKM..
...MMMMOMMMMOMMMMOMMMMOMMMM.
..MMMOMMMOMMMOMMMOMMMOMMMOMM
..MKKKKKKKKKKKKKKKKKKKKKKKKM
..MMOMMMMOMMMMOMMMMOMMMMOMMM
.MMMMMOMMMMMOMMMMMOMMMMMOMMM
.MKKKKKKKKKKKKKKKKKKKKKKKKKK
..MMMMMMMMMMMMMMMMMMMMMMMMM.
"""

ART['shslm'] = """
................................
...........WW...................
.........MMWMMMMMM..............
......MMMMMMMMMMMMMMMMM.........
....MMMMMMMMMMMMMMMMMMMMMM......
...MMMMWYYYMMMMMMMYYYMMMMMM.....
..MMMMMMYKYMMMMMMMYKYMMMMMMMM...
.MMMMMMMYYYMMMMMMMYYYMMMMMMMMM..
.MMMMMMMMMMMMMMMMMMMMMMMMMMMMMM.
.MMMMMMMMMMMKKKKKKKMMMMMMMMMMMM.
MMMMMMMMMMMMMKKKKKMMMMMMMMMMMMMM
MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM
GMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMG
GGMMMMMGMMMMMMMMMMMMMMGMMMMMMMGG
.GGGGGG.GGGGGMMMMGGGGG.GGGGGGGG.
.....G.......GGGG.......G.......
"""

ART['shgob'] = """
..............
.....MMMM.....
....MMMMMM....
K..MMMMMMMM..K
MM.MMMMMMMM.MM
.MMMMMMMMMMMM.
..MYYMMMMYYM..
..MYKMMMMKYM..
...MMMMMMMM...
...MMMMKMMM...
...MKWKKWKM...
....MKKKKM....
.....MMMM.....
...TTTTTTTT...
..TTTTTTTTTT..
.MTTTTTTTTTTM.
.MTTKTTTTKTTMW
.MTTTTTTTTTTMW
.MTTTTTTTTTTMW
.MTTTTTTTTTTMW
.MMTTTTTTTTMMW
.MMTTTTTTTTMMT
..DDDDYDDDDMMT
...TTTTTTTT...
...TTTTTTTT...
...TTTTTTTT...
...MMMM.MMMM..
...MMMM.MMMM..
...MMM...MMM..
...MMM...MMM..
...MMM...MMM..
...MMM...MMM..
...MMM...MMM..
..KKKK...KKKK.
..KKKKK..KKKKK
..............
"""

ART['shskl'] = """
....MMMMMM....
...MMMMMMMM...
..MMMMMMMMMM..
..MKKMMMMKKM..
..MKYMMMMYKM..
..MMMMKKMMMM..
...MMMMMMMM...
...MKMKMKMM..D
....MMMMMM...D
......MM.....D
...MMMMMMMM..D
..MM..MM..MM.D
.MM.MMMMMM.MMD
.M.........MMD
.M..MMMMMM..MD
.M..........MD
.M..MMMMMM..MD
.M.....M....MT
.MM..MMMMM..MT
..M....M....MM
.......M......
.......M......
....MMMMMM....
...MM.MM.MM...
...M......M...
...M......M...
...M......M...
...MM....MM...
...M......M...
...M......M...
...M......M...
...M......M...
..MMM....MMM..
..MMMM...MMMM.
..............
"""

ART['shorc'] = """
.....DDDDDD.....
....DDDDDDDD....
...DDDDDDDDDD...
...DDDDDDDDDD...
...KKKKKKKKKK...
...MYYMMMMYYM...
...MYKMMMMKYM...
...MMMMMMMMMM...
...MMMMKKMMMM...
...MWKKKKKKWM...
...MWMMMMMMWM...
....MMMMMMMM.WWW
.....MMMMMM.WWWW
..DDDDDDDDDDD.WD
.DDDDDDDDDDDDD.D
MMDDDDDDDDDDDMMD
MMDDDKDDDDKDDMMD
MMDDDDDDDDDDDMMD
MMDDDDDDDDDDDMMD
MMDDDDDDDDDDDMMD
MMDDDDDDDDDDDMMD
MM.TTTTYTTTT.MMD
...DDDDDDDDDD..D
...DDDDDDDDDD..D
...DDDDDDDDDD...
...MMMM..MMMM...
...MMMM..MMMM...
...MMMM..MMMM...
...MMMM..MMMM...
...MMMM..MMMM...
...MMMM..MMMM...
...MMMM..MMMM...
...MMMM..MMMM...
...MMMM..MMMM...
...MMMM..MMMM...
...KKKKK.KKKKK..
..KKKKKK.KKKKKK.
................
"""

ART['shtrl'] = """
.......MMMMMM.......
......MMMMMMMM......
.....MMMMMMMMMM.....
.....MKKMMMMKKM.....
.....MYKMMMMKYM.....
.....MMMMMMMMMM.....
.....MMMMKKMMMM.....
.....MWKKKKKKWM.....
......MMMMMMMM......
...MMMMMMMMMMMMMM...
..MMMMMMMMMMMMMMMM..
.MMMMMMMMMMMMMMMMMM.
.MMMMMKMMMMMMKMMMMM.
MMMMMMMMMMMMMMMMMMMM
MMM.MMMMMMMMMMMM.MMM
MMM.MMMMMMMMMMMM.MMM
MMM.MMMMMMMMMMMM.MMM
MMM.MMMMMMMMMMMM.MMM
MMM.MMMMMMMMMMMM.MMT
MMM..MMMMMMMMMM..MTT
MMM..TTTTTTTTTT..TTT
MMM..TTTTTTTTTT..TTT
.MM..TTTTTKTTTT..TTT
.....TTTTTTTTTT..TTO
.....MMMMMMMMMM..TTO
.....MMMMM.MMMM..TOO
.....MMMMM.MMMM...OO
.....MMMMM.MMMM.....
.....MMMMM.MMMM.....
.....MMMMM.MMMM.....
.....MMMMM.MMMM.....
....KKKKKK.KKKKK....
...KKKKKKK.KKKKKK...
....................
"""

# Things on the floor (FloorItem): drawn in a box as wide as their
# share of the square, standing on the floor; its height (fihgt) is
# set for each, in 16ths of the floor strip.
ART['obtrap'] = """
..W.....W.....W.....W...
..W.....W.....W.....W...
.WLW...WLW...WLW...WLW..
.WLW...WLW...WLW...WLW..
RRLRRRRRLRRRRRLRRRRRLRRR
RKLKKKKKLKKKKKLKKKKKLKKR
RKKKKKKKKKKKKKKKKKKKKKKR
RRRRRRRRRRRRRRRRRRRRRRRR
"""

ART['obstair'] = """
KKKKKKKKKKKKKKKKKKKKKKKK
KLLLLLLLLLLLLLLLLLLLLLLK
KKKKKKKKKKKKKKKKKKKKKKKK
KKKLLLLLLLLLLLLLLLLLLKKK
KKKKKKKKKKKKKKKKKKKKKKKK
KKKKKKDDDDDDDDDDDDKKKKKK
"""

ART['obkey'] = """
.YYY........
Y.K.YYYYYYYY
Y.K.Y....Y.Y
.YYY........
"""

ART['obtorch'] = """
...........R..
..........RYR.
..........RYYR
..........RYR.
TTTTTTTTTTRYR.
TTTTTTTTTT.R..
"""

ART['obdagr'] = """
................
....Y...........
TTTYYWWWWWW.....
....Y...........
"""

ART['obswrd'] = """
................
...Y............
TTTYWWWWWWWWWWWW
...Y............
"""

ART['obaxe'] = """
...........WW...
TTTTTTTTTTTWWW..
...........WWWW.
...........WW...
"""

# a locked door's padlock (DoorBits)
ART['obpadlk'] = """
...WWWWWWWW...
..WWWWWWWWWW..
..WW......WW..
..WW......WW..
..WW......WW..
..WW......WW..
YYYYYYYYYYYYYY
YYYYYYYYYYYYYY
YYYYYYYYYYYYYY
YYYYYKKKKYYYYY
YYYYYKKKKYYYYY
YYYYYYKKYYYYYY
YYYYYYKKYYYYYY
YYYYYYKKYYYYYY
YYYYYYYYYYYYYY
YYYYYYYYYYYYYY
"""

def parse(art):
    rows = [r for r in art.strip('\n').split('\n')]
    w = max(len(r) for r in rows)
    return [r.ljust(w, '.') for r in rows]

def rects(rows):
    """greedy cover, colour by colour, biggest area first"""
    h, w = len(rows), len(rows[0])
    done = [[False] * w for _ in range(h)]
    order = sorted({c for r in rows for c in r if c != '.'},
                   key=lambda c: (-sum(r.count(c) for r in rows), c))
    out = []
    for k, col in enumerate(order):
        later = set(order[k + 1:])
        ok = lambda y, x: rows[y][x] == col or (rows[y][x] in later)
        need = lambda y, x: rows[y][x] == col and not done[y][x]
        while True:
            best = None
            for y in range(h):
                for x in range(w):
                    if not need(y, x):
                        continue
                    # widest-then-tallest rectangle from (x,y) over allowed
                    # pixels, scored by the pixels of this colour it covers
                    x1 = x
                    while x1 + 1 < w and ok(y, x1 + 1):
                        x1 += 1
                    for xe in range(x, x1 + 1):
                        ye = y
                        while ye + 1 < h and all(ok(ye + 1, xx) for xx in range(x, xe + 1)):
                            ye += 1
                        gain = sum(need(yy, xx) for yy in range(y, ye + 1) for xx in range(x, xe + 1))
                        if best is None or gain > best[0]:
                            best = (gain, x, y, xe, ye)
            if best is None:
                break
            _, x0, y0, xe, ye = best
            for yy in range(y0, ye + 1):
                for xx in range(x0, xe + 1):
                    if rows[yy][xx] == col:
                        done[yy][xx] = True
            out.append((x0, y0, xe + 1, ye + 1, col))
    return out

def emit(name, rows):
    h, w = len(rows), len(rows[0])
    sc = lambda v, n: min(255, round(v * 256 / n))
    lines = []
    rs = rects(rows)
    for i, (x0, y0, x1, y1, col) in enumerate(rs):
        lab = name if i == 0 else ''
        lines.append('%-8sfcb     %d,%d,%d,%d,$%02X' % (lab, sc(x0, w), sc(y0, h), sc(x1, w), sc(y1, h), COL[col]))
    lines.append('        fcb     $FF')
    return lines, len(rs)

def main():
    out = ['* --- sprites begin (generated by tools/sprites.py) ---',
           '* Monster and floor-thing shapes: rectangles x0,y0,x1,y1 (256ths of the box) and',
           '* a colour; $01 = the monster\'s colour; $BB parts show in the dark']
    total = 0
    for name, art in ART.items():
        rows = parse(art)
        lines, n = emit(name, rows)
        out += lines
        total += n
        print('%-6s %2dx%-2d %3d rects' % (name, len(rows[0]), len(rows), n))
    print('total', total, 'rects,', total * 5 + len(ART), 'bytes')
    out.append('* --- sprites end ---')
    s = open(ASM).read()
    a = s.index('* --- sprites begin'); b = s.index('* --- sprites end ---\n') + len('* --- sprites end ---\n')
    open(ASM, 'w').write(s[:a] + '\n'.join(out) + '\n' + s[b:])
    if len(sys.argv) > 1:
        preview(sys.argv[1])

PAL = {0x01: None, 0x00: (0, 0, 0), 0x44: (170, 170, 170), 0xBB: (255, 255, 85), 0xAA: (255, 255, 255), 0xDD: (255, 85, 85),
       0xEE: (170, 170, 85), 0x55: (85, 85, 85), 0x33: (85, 85, 0), 0x77: (255, 85, 255),
       0x22: (0, 170, 0), 0xCC: (0, 255, 0), 0x66: (85, 170, 85)}
MCOL = {'shrat': (85, 85, 0), 'shsnk': (170, 170, 85), 'shslm': (0, 255, 0), 'shgob': (0, 170, 0),
        'shskl': (255, 255, 255), 'shorc': (255, 85, 85), 'shtrl': (85, 170, 85)}

def preview(path):
    from PIL import Image
    S = 6
    tiles = []
    for name, art in ART.items():
        rows = parse(art)
        h, w = len(rows), len(rows[0])
        im = Image.new('RGB', (w * S, h * S), (60, 60, 60))
        px = im.load()
        for x0, y0, x1, y1, col in rects(rows):
            c = PAL[COL[col]] or MCOL[name]
            for y in range(y0 * S, y1 * S):
                for x in range(x0 * S, x1 * S):
                    px[x, y] = c
        tiles.append(im)
    W = sum(t.width for t in tiles) + 10 * len(tiles)
    H = max(t.height for t in tiles)
    sheet = Image.new('RGB', (W, H), (30, 30, 30))
    x = 0
    for t in tiles:
        sheet.paste(t, (x, 0)); x += t.width + 10
    sheet.save(path)

if __name__ == '__main__':
    main()
