"""Make the pictures in docs/images from the current build, in the test
emulator. Usage: python3 tools/docshots.py   (after tools/build.py)

Copyright (C) 2026 Daniel Spears; GPL-3.0-or-later."""
import os, sys, random
from collections import deque
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image, ImageDraw, ImageFont
import cap3d as C, capturn as T, loadgame
from emu import CPU
S = C.S; W = S['MAPW']
IMG = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'docs', 'images') + os.sep
T.KEYCOL.update({5: (5, 2), 6: (3, 4)})


def full(c, scale=2):
    """the whole screen being shown: graphics lines 0 to SPLIT-1, then the
    text rows (80 columns, character + attribute) below, as the GIME
    shows them; 640 x 200, each line drawn scale/2 x scale tall"""
    import gimefont
    P = C.pal(c); a = ((c.m[0xFF9D] << 8) | c.m[0xFF9E]) * 8
    SP, TR = S['SPLIT'], S['TROWS']
    im = Image.new('RGB', (640, 200)); px = im.load()
    for y in range(SP):
        for x in range(160):
            b = c.phys[a + y * 160 + x]
            for k in range(2): px[4 * x + k, y] = P[b >> 4]; px[4 * x + 2 + k, y] = P[b & 15]
    t = a + SP * 160
    for r in range(TR):
        for col in range(80):
            ch, at = c.phys[t + r * 160 + 2 * col] & 0x7F, c.phys[t + r * 160 + 2 * col + 1]
            fg, bg = P[8 | (at >> 3) & 7], P[at & 7]
            for ln in range(8):
                y = SP + r * 8 + ln
                if y >= 200: break
                bits = gimefont.FONT[ch * 12 + ln + 1]
                for bx in range(8): px[col * 8 + bx, y] = fg if bits & (0x80 >> bx) else bg
    return im.resize((320 * scale, int(200 * scale * 1.2)), Image.NEAREST)


def row(ims, gap=10):
    out = Image.new('RGB', (sum(i.width for i in ims) + gap * (len(ims) - 1), max(i.height for i in ims)), (40, 40, 40))
    x = 0
    for i in ims:
        out.paste(i, (x, 0)); x += i.width + gap
    return out


def frame(c):
    for r in ('Redraw', 'DrawInfo', 'DrawStatus', 'Present'):
        C.call(c, S[r], 30_000_000)


def log(c, msg, col=10):
    a = 0x5F80                              # spare RAM above the call stack
    for i, ch in enumerate(msg.encode()): c.wr(a + i, ch)
    c.wr(a + len(msg), 0)
    c.a = col; c.x = a; C.call(c, S['LogLine'])


def corridor():
    M = [list('################') for _ in range(16)]
    for y in range(1, 12): M[y][8] = '.'
    return M


def setup(c, M, objs, pos=(8, 10), f=0, fuel=99):
    C.setmap(c, M, objs)
    for i in range(W * W): c.wr(S['SEEN'] + i, 0)
    for k, v in (('posx', pos[0]), ('posy', pos[1]), ('facing', f), ('fuel', fuel)): c.wr(S[k], v)
    for i in range(4): c.wr(S['foeo'] + i, 0); c.wr(S['hitt'] + i, 0)


def start_screens():
    """title, level 1 and the first view, from a cold start with RAM full of noise"""
    random.seed(3)
    st = {'k': False}
    c = CPU(bytearray(65536), lambda col: (0x7F & ~8) if st['k'] and not col & 0x80 else 0x7F, mmu=True)
    for i in range(len(c.phys)): c.phys[i] = random.getrandbits(8)
    loadgame.start(c, loadgame.game(C.OUT), open(C.OUT + 'DUNGEON.DSK', 'rb').read())   # with the samples, as on a 512K machine
    shots = []
    for n in range(3):
        while c.pc not in (S['ak_lp'], S['gk_scan']): c.step()
        shots.append(full(c))
        if n == 2: break
        st['k'] = True
        for _ in range(3000): c.step()
        st['k'] = False
    row(shots).save(IMG + 'title_screen.png')


def level_screens():
    shots = []
    for arg, lv, kills, hp in ((0, 1, 0, 30), (1, 3, 7, 22)):
        c = C.boot(True)
        for k, v in (('level', lv), ('kills', kills), ('hp', hp)): c.wr(S[k], v)
        c.s = 0x0D00; c.push(0); c.push(0); c.a = arg; c.pc = S['LevelScreen']
        while c.pc != S['ak_lp']: c.step()
        shots.append(full(c))
    row(shots).save(IMG + 'level_screen.png')


def game_screen():
    """the numbered game screen of the user guide"""
    c = C.boot(True)
    M = corridor(); M[9][7] = '.'
    setup(c, M, {(8, 8): 0x13, (7, 9): 4})
    c.wr(S['MHP'] + 8 * W + 8, 7)
    c.wr(S['keys'], 1)                      # the key just picked up
    for m, col in (('You pick up a key.', 11), ('You pick up a spare torch.', 11),
                   ('You open the door.', 10), ('You drink a healing potion.', 12),
                   ('You light a fresh torch.', 11)):
        log(c, m, col)
    frame(c)
    full(c, 3).save(IMG + 'game_screen.png')        # plain, for the README
    im = full(c, 3); d = ImageDraw.Draw(im)
    try: fnt = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 28)
    except Exception: fnt = ImageFont.load_default()
    for n, (x, y) in enumerate([(36, 36), (612, 50), (930, 145), (900, 200), (680, 290), (830, 370), (600, 540), (560, 668), (760, 704)], 1):
        d.ellipse((x - 22, y - 22, x + 22, y + 22), fill=(255, 220, 0), outline=(0, 0, 0), width=3)
        d.text((x, y), str(n), fill=(0, 0, 0), font=fnt, anchor='mm')
    im.save(IMG + 'guide_screen.png')


def map_screen():
    """the map part-way through a level: what a walk from the start has seen"""
    c = C.boot(True); c.wr(S['level'], 1); C.call(c, S['NewLevel'], 20_000_000)
    px, py = c.rd(S['posx']), c.rd(S['posy'])
    Mp = c.peek(S['MAP'], W * W)
    # walk depth-first from the start, looking about as you go, and let the
    # game's own line of sight lift the fog
    DIRS = ((0, -1), (1, 0), (0, 1), (-1, 0))
    seen = {(px, py)}; path = [(px, py)]; steps = 0
    def look(x, y, f):
        for k, v in (('posx', x), ('posy', y), ('facing', f)): c.wr(S[k], v)
        C.call(c, S['VisMark'], 5_000_000)
    def dfs(x, y, f, depth):
        nonlocal steps
        for t in range(4): look(x, y, (f + t) & 3)
        if steps > 70: return
        for d in (f, (f + 1) & 3, (f + 3) & 3):
            nx, ny = x + DIRS[d][0], y + DIRS[d][1]
            if (nx, ny) not in seen and Mp[ny * W + nx] == 0 and steps <= 70:
                seen.add((nx, ny)); steps += 1
                look(nx, ny, d); dfs(nx, ny, d, depth + 1)
                if steps <= 70: look(x, y, (d + 2) & 3)
    dfs(px, py, c.rd(S['facing']), 0)
    for k, v in (('posx', px), ('posy', py)): c.wr(S[k], v)
    look(px, py, 1)
    c.wr(S['mapmode'], 1)
    for r in ('DrawMap', 'DrawInfo', 'DrawStatus'): C.call(c, S[r], 30_000_000)
    c.u = S['mapedge']; C.call(c, S['DrawRects']); C.call(c, S['Present'], 30_000_000)
    im = full(c, 2)
    im.save(IMG + 'guide_map.png'); im.save(IMG + 'fog_preview.png')


def map_icons():
    """the map's icons, labelled, in the game's colours"""
    import mapicons as MI
    c = C.boot(); P = C.pal(c)
    # one monster stands for them all: the guide doesn't show them
    names = ['you', '', '', '', 'stairs', 'spikes', 'poison', 'teleporter', 'door', 'locked', 'open', 'key',
             'torch', 'weapon', 'potion', 'a monster'] + [''] * 12
    icons = [ic for i, ic in enumerate(MI.ICONS) if names[i]]
    labels = [n for n in names if n]
    SX, SY, CW = 8, 12, 96
    per = 10
    rows = -(-len(icons) // per)
    im = Image.new('RGB', (CW * per, rows * (5 * SY + 34)), (40, 40, 40)); d = ImageDraw.Draw(im)
    try: fnt = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 13)
    except Exception: fnt = ImageFont.load_default()
    for i, ((_, rws), lab) in enumerate(zip(icons, labels)):
        x0 = (i % per) * CW + (CW - 8 * SX) // 2; y0 = (i // per) * (5 * SY + 34)
        for y, r in enumerate(rws):
            for x, ch in enumerate(r):
                d.rectangle((x0 + x * SX, y0 + 6 + y * SY, x0 + x * SX + SX - 1, y0 + 6 + y * SY + SY - 1), fill=P[MI.P[ch]])
        d.text(((i % per) * CW + CW // 2, y0 + 5 * SY + 20), lab, fill=(230, 230, 230), font=fnt, anchor='mm')
    im.save(IMG + 'guide_map_icons.png')


def things():
    c = C.boot(); shots = []
    for o, nm in ((1, 'stairs down'), (6, 'key'), (8, 'torch'), (9, 'weapon'), (11, 'healing potion'),
                  (4, 'door'), (5, 'locked door'), (7, 'open doorway'), (3, 'spike trap (found)'),
                  (13, 'poison trap (found)'), (15, 'teleporter (found)')):
        setup(c, corridor(), {(8, 8): o})
        if o == 9: c.wr(S['MHP'] + 8 * W + 8, 1)
        C.view(c, 8, 9, 0, 'STAND'); shots.append((nm, C.grab(c).crop((64, 40, 320, 256))))
    crops(shots, IMG + 'guide_things.png', cols=3)


def crops(shots, path, cols=4):
    """a sheet of close crops, each labelled"""
    w, h = shots[0][1].size
    rows = -(-len(shots) // cols)
    im = Image.new('RGB', (cols * (w + 8), rows * (h + 22)), (50, 50, 50)); d = ImageDraw.Draw(im)
    for j, (lab, sh) in enumerate(shots):
        x0 = (j % cols) * (w + 8); y0 = (j // cols) * (h + 22)
        im.paste(sh, (x0, y0 + 20)); d.text((x0 + 4, y0 + 4), lab, fill=(255, 255, 255))
    im.save(path)


def monsters():
    names = ['rat', 'snake', 'slime', 'goblin', 'skeleton', 'orc', 'troll', 'spider', 'imp', 'wraith', 'vampire']
    order = [0, 1, 2, 7, 3, 8, 4, 5, 6, 9, 10]          # weakest first
    c = C.boot(); shots = []; close = []
    for t in order:
        nm = names[t]
        setup(c, corridor(), {(8, 7): 0x10 + t})
        C.view(c, 8, 9, 0, 'STAND')
        shots.append((nm + ' 2 ahead' + (' (unseen)' if nm == 'wraith' else ''), C.grab(c)))
        setup(c, corridor(), {})
        c.wr(S['foeo'], 0x10 + t); c.wr(S['foeh'], 5)
        C.view(c, 8, 9, 0, 'STAND'); im = C.grab(c)
        shots.append((nm + ' in your square', im))
        if nm in ('rat', 'slime', 'goblin', 'skeleton', 'troll'): close.append((nm + ' in your square', im))
    os.makedirs(IMG + '../../build', exist_ok=True)
    C.sheet(shots, IMG + '../../build/monsters_preview.png', cols=4)
    C.sheet(close, IMG + '../../build/in_your_square.png', cols=5)


def attacks():
    """attack arrows: a goblin in front, attacks from the side and behind"""
    c = C.boot(); shots = []
    M = corridor(); M[9][7] = '.'; M[9][9] = '.'
    for lab, hits in (('hit from in front', {0: 0xDD}),
                      ('hit from the left, missed from behind', {3: 0xDD, 2: 0xBB})):
        setup(c, M, {}, pos=(8, 9))
        c.wr(S['foeo'], 0x13); c.wr(S['foeh'], 5)
        for d, col in hits.items():   # an attacker on each side shown (an arrow
            c.wr(S['hitt'] + d, 30); c.wr(S['hitc'] + d, col)   # needs one)
            if d: c.wr(S['foeo'] + d, 0x10)
        C.view(c, 8, 9, 0, 'STAND'); shots.append((lab, C.grab(c)))
    C.sheet(shots, IMG + 'attack_indicator.png', cols=2)


def light():
    c = C.boot(); shots = []
    M = corridor(); M[6][7] = '.'
    for fuel, lab in ((99, 'fresh torch: 4 squares'), (60, 'burning lower: 3'), (40, 'lower again: 2'), (20, 'flickering: 1'), (0, 'burnt out')):
        setup(c, M, {(9, 8): 4}, pos=(8, 9), fuel=fuel)
        C.view(c, 8, 9, 0, 'STAND'); shots.append((lab, C.grab(c)))
    C.sheet(shots, IMG + 'light_preview.png', cols=5)


def secret():
    M = [list('################') for _ in range(16)]
    for y in range(3, 12): M[y][8] = '.'
    M[1][8] = '.'
    def st(c):
        C.setmap(c, M, {(8, 2): 10})
        for k, v in (('posx', 8), ('posy', 4), ('facing', 0), ('fuel', 99)): c.wr(S[k], v)
    fr = T.run([1, 6, 6, 7], st)
    pick = [(2, '1. a dead end that sounds hollow'), (4, '2. search (S): a secret door!'), (5, '3. SPACE: it opens')]
    C.sheet([(lab, fr[i][1]) for i, lab in pick], IMG + 'guide_secret.png', cols=3)


def help_pages():
    c = C.boot(True)
    KC = {'?': (7, 0x20), ' ': (7, 0x08), 'x': (2, 0x01)}
    st = {'k': None}
    def kf(col):
        k = st['k']
        if k and not (col >> KC[k][0]) & 1: return 0x7F & ~KC[k][1]
        return 0x7F
    c.keyfn = kf
    shots = []
    for k, until in (('?', S['ak_lp']), (' ', S['ak_lp'])):
        st['k'] = k
        for _ in range(4000): c.step()
        st['k'] = None
        while c.pc != until: c.step()
        shots.append(full(c))
    row(shots).save(IMG + 'guide_help.png')


def menu():
    c = C.boot(True)
    st = {'k': 0}
    c.keyfn = lambda col: 0x7F & ~0x40 if st['k'] and not col & 1 else 0x7F   # ENTER
    st['k'] = 1
    for _ in range(4000): c.step()
    st['k'] = 0
    while c.pc != S['ak_lp']: c.step()
    full(c).save(IMG + 'guide_menu.png')


if __name__ == '__main__':
    if sys.argv[1:]:
        for f in sys.argv[1:]: globals()[f]()
        raise SystemExit
    # (monsters() and capturn.py make sheets of every monster and of
    # walking: kept for checking, but not in the docs, which show no
    # monster but the goblin and no more corridors than they need)
    for f in (start_screens, level_screens, game_screen, map_screen, map_icons, things, attacks, light, secret, help_pages, menu):
        f(); print(f.__name__, 'done', flush=True)
