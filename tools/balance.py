"""Balance check: a bot plays whole games in the test emulator, like a
steady player: it heads for the stairs (fetching a key when a locked
door is in the way, and a spare torch when its own runs low), faces and
fights whatever steps into its square, and waits a moment between key
presses as a person would. It knows only what the map shows a player
(hidden traps stay hidden). Prints, for each level, the hit points on
arrival and at the lowest, kills, damage taken and key presses.

Usage: python3 tools/balance.py SEED [WAIT_VBLS] [MAXKEYS]

Copyright (C) 2026 Daniel Spears; GPL-3.0-or-later."""
import sys, os, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from emu import CPU
from asm6809 import assemble, assemble_file
from paths import SRC, OUT
import loadgame

_, S, _ = assemble_file(SRC + 'dungeon.asm')
MW = S['MAPW']
KEYCOL = {1: (3, 8), 2: (4, 8), 3: (5, 8), 4: (6, 8), 7: (7, 8)}
DIRS = [(0, -1), (1, 0), (0, 1), (-1, 0)]
NAMES = ['rat', 'snake', 'slime', 'goblin', 'skeleton', 'orc', 'troll', 'spider', 'imp', 'wraith', 'vampire']


def bfs(W, O, start, haskey, goal):
    prev = {start: None}; q = [start]
    while q:
        p = q.pop(0)
        if goal(p):
            path = [p]
            while prev[path[-1]] is not None:
                path.append(prev[path[-1]])
            return path[::-1]
        for dx, dy in DIRS:
            n = (p[0] + dx, p[1] + dy); i = n[1] * MW + n[0]
            if not (0 <= n[0] < MW and 0 <= n[1] < MW) or W[i] or n in prev:
                continue
            o = O[i] & 0x7F if O[i] >= 0x80 else O[i]
            if o == 5 and not haskey:
                continue
            if o == 3 and not goal(n):       # step around known traps
                continue
            prev[n] = p; q.append(n)
    return None


def play(seed, wait=12, maxkeys=6000):
    random.seed(seed)
    st = {'k': None, 'cd': 0}

    def keyfn(col):
        k = st['k']
        if k and not (col >> KEYCOL[k][0]) & 1:
            return 0x7F & ~KEYCOL[k][1]
        return 0x7F
    c = CPU(bytearray(65536), keyfn, mmu=True)
    loadgame.start(c, os.path.join(OUT, 'GAME.BIN'))
    rd = lambda n: c.rd(S[n])
    stats = {}; lv = 0; keys = 0; vbl = 0; seedwait = random.randint(5, 200)
    lasthp = 30; dead = False; won = False
    steps = 0; until = 0
    while keys < maxkeys:
        c.step(); steps += 1
        pc = c.pc
        if pc == S['ak_lp'] and st['k'] is None:         # title, level, end screens
            if seedwait > 0:
                seedwait -= 1
            else:
                st['k'] = 1; st['hold'] = 3000
        if st.get('hold'):
            st['hold'] -= 1
            if st['hold'] == 0:
                st['k'] = None
        if pc == S['EndScreen']:
            if c.a == 1: won = True
            else: dead = True
            break
        if pc != S['gk_scan'] or st['k'] is not None:
            if pc == S['gk_hit']:
                st['k'] = None; until = steps + wait * 6600
            continue
        if steps < until:          # a human pause: the world moves on
            continue
        L = rd('level'); hp = rd('hp')
        if L != lv:
            if lv: print('  level %2d done: hp %2d  lowest %2d  taken %3d  keys %4d' % (lv, hp, stats[lv]['min'], stats[lv]['taken'], stats[lv]['keys']), flush=True)
            lv = L; stats[lv] = {'arrive': hp, 'min': hp, 'kills0': rd('kills'), 'taken': 0, 'keys': 0, 'by': {}}
        s = stats[lv]
        if hp < lasthp:
            s['taken'] += lasthp - hp
        lasthp = hp
        s['min'] = min(s['min'], hp); s['keys'] += 1
        W = c.peek(S['MAP'], MW * MW); O = c.peek(S['OBJ'], MW * MW); SEEN = c.peek(S['SEEN'], MW * MW)
        x, y, f = rd('posx'), rd('posy'), rd('facing')
        haskey = rd('keys') > 0; fuel = rd('fuel')
        foes = [c.rd(S['foeo'] + d) for d in range(4)]
        k = None
        if any(foes):
            d = f if foes[f] else foes.index(next(v for v in foes if v))
            k = 7 if d == f else (4 if d == (f + 1) & 3 else 3)
        else:
            Ov = bytes(0 if O[i] == 2 else O[i] for i in range(MW * MW))   # hidden traps: unknown
            path = None
            if fuel < 35:
                path = bfs(W, Ov, (x, y), haskey, lambda p: Ov[p[1] * MW + p[0]] == 8)
            if not path:
                path = bfs(W, Ov, (x, y), haskey, lambda p: Ov[p[1] * MW + p[0]] == 1)
            if not path and not haskey:
                path = bfs(W, Ov, (x, y), False, lambda p: Ov[p[1] * MW + p[0]] == 6)
            if path and len(path) > 1:
                nx, ny = path[1]; want = DIRS.index((nx - x, ny - y))
                k = 1 if want == f else (4 if want == (f + 1) & 3 else 3)
            else:
                k = random.choice([1, 3, 4])
        st['k'] = k; keys += 1
    for L, s in stats.items():
        s['kills'] = (stats[L + 1]['kills0'] if L + 1 in stats else rd('kills')) - s['kills0']
    return stats, dead, won, keys


if __name__ == '__main__':
    seed = int(sys.argv[1]) if len(sys.argv) > 1 else 1
    wait = int(sys.argv[2]) if len(sys.argv) > 2 else 12
    mk = int(sys.argv[3]) if len(sys.argv) > 3 else 6000
    stats, dead, won, keys = play(seed, wait, mk)
    print('seed', seed, 'wait', wait, 'DIED' if dead else ('WON' if won else 'unfinished'), 'keys', keys)
    for L, s in sorted(stats.items()):
        print('  level %2d: arrive %2d  lowest %2d  taken %3d  kills %2d  keys %4d' % (L, s['arrive'], s['min'], s['taken'], s['kills'], s['keys']))
