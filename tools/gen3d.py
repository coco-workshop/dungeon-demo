"""Precomputed geometry for DUNGEON's 3D view (writes view3d.inc).

The player stands in the middle of a square. A view is drawn from a
camera one cell behind the eye, with the near plane at the eye:
  X = 48 + 96*x/zc  (byte column),  h = 64/zc  (half wall height, rows)
where zc = z + 1 and z is the distance in front of the eye in cells.

Three views, in camera-relative cell coordinates (u forward, v right):
  STAND  eye at (0,0) looking along u      (standing in a square)
  HALF   eye at (0.5,0) looking along u    (half way through a step)
  DIAG   eye at (0,0) looking along u+v    (half way through a turn)

Each table lists the cells far to near (decreasing Manhattan distance
from the eye: a valid painter's order on a grid), with the faces of
the cell that the eye can see and their screen columns precomputed.
"""
import math

F, G, Z0 = 96.0, 64.0, 1.0
VW, VH, CY = 96, 128, 64
ZMAX = {'STAND': 4.5, 'HALF': 5.0, 'DIAG': 4.5}
# band edges (distance z from the eye where the shade steps darker)
EDGES = {'STAND': [0.5, 1.5, 2.5, 3.5, 4.5], 'HALF': [1, 2, 3, 4, 5]}
DIRS = [(1, 0), (0, 1), (-1, 0), (0, -1)]          # far, right, near, left


def thresholds(mode):
    """integer half heights T_k: a column of half height H is band
    #{k : H <= T_k}; floor row y (1..64 below the horizon) likewise"""
    return [int(round(G / (e + Z0))) for e in EDGES[mode]]


def band_of_H(H, T):
    return sum(1 for t in T if H <= t)


def make(mode):
    if mode == 'DIAG':
        eye = (0.0, 0.0); d = (1 / math.sqrt(2), 1 / math.sqrt(2))
    elif mode == 'HALF':
        eye = (0.5, 0.0); d = (1.0, 0.0)
    else:
        eye = (0.0, 0.0); d = (1.0, 0.0)
    r = (-d[1], d[0])
    T = thresholds('HALF' if mode == 'HALF' else 'STAND')
    zmax = ZMAX[mode]

    def cam(p):
        q = (p[0] - eye[0], p[1] - eye[1])
        return q[0] * d[0] + q[1] * d[1], q[0] * r[0] + q[1] * r[1]

    def proj(z, x):
        zc = z + Z0
        return CY * 0 + 48 + F * x / zc, G / zc

    cells = []
    R = 7
    for u in range(-R, R + 1):
        for v in range(-R, R + 1):
            md = abs(u - eye[0]) + abs(v - eye[1])
            faces = []
            for k, (du, dv) in enumerate(DIRS):
                # face between (u,v) and (u+du,v+dv): a segment on the line
                if du:
                    a = (u + du / 2, v - 0.5); b = (u + du / 2, v + 0.5)
                    eye_side = (eye[0] - (u + du / 2)) * du < 0
                else:
                    a = (u - 0.5, v + dv / 2); b = (u + 0.5, v + dv / 2)
                    eye_side = (eye[1] - (v + dv / 2)) * dv < 0
                if not eye_side:
                    continue
                za, xa = cam(a); zb, xb = cam(b)
                if max(za, zb) <= 0 or min(za, zb) >= zmax:
                    continue
                # clip at the near plane (z = 0)
                ca, cb = False, False
                pa, pb = a, b
                if za < 0:
                    t = za / (za - zb); xa = xa + (xb - xa) * t; za = 0; ca = True
                if zb < 0:
                    t = zb / (zb - za); xb = xb + (xa - xb) * t; zb = 0; cb = True
                Xa, ha = proj(za, xa); Xb, hb = proj(zb, xb)
                # world point param s along a->b for the door range
                ends = [(Xa, ha, ca, a), (Xb, hb, cb, b)]
                if Xa > Xb:
                    ends.reverse()
                (Xl, hl, cl, pl), (Xr, hr, cr, pr) = ends
                c0 = max(0, math.ceil(Xl - 0.5)); c1 = min(VW, math.ceil(Xr - 0.5))
                if c0 >= c1:
                    continue
                slope = (hr - hl) / (Xr - Xl)
                h0 = hl + slope * (c0 + 0.5 - Xl)
                lreal = (not cl) and Xl >= 0
                rreal = (not cr) and Xr <= VW
                # direction from the cell towards each end, along the face
                def tdir(p):
                    if du:
                        return 1 if p[1] > v else 3
                    return 0 if p[0] > u else 2
                tl, tr = tdir(pl), tdir(pr)

                # points along the face (from its left screen end)
                def colat(s):
                    p = (pl[0] + (pr[0] - pl[0]) * s, pl[1] + (pr[1] - pl[1]) * s)
                    z, x = cam(p)
                    if z <= 0:
                        return None
                    return proj(z, x)[0]

                def col(X, lo):
                    if X is None:
                        return None
                    return math.ceil(X - 0.5)
                Dl = colat(0.25); Dr = colat(0.75)
                da = col(Dl, 1); db = col(Dr, 0)
                dle = dre = True
                if da is None:
                    da = c0; dle = False
                if db is None:
                    db = c0; dre = False
                if da < c0:
                    da = c0; dle = False
                if db > c1:
                    db = c1; dre = False
                if da >= db:
                    da = db = c1; dle = dre = False
                km = colat(0.5); kn = colat(0.70 if tl in (0, 1) else 0.30)
                km = col(km, 0); kn = col(kn, 0)
                if km is None or not (da < km < db - 1 or (da <= km < db and db - da < 3)):
                    km = 255
                if kn is None or not (da <= kn < db):
                    kn = 255
                if dle and da == db:
                    dle = False
                # shade: one band for the whole face, from the distance of
                # its middle, so the shade steps where squares meet
                zn = cam((u + du / 2, v + dv / 2))[0] + (0.0 if mode == 'HALF' else 0.5)
                # (a wall right on the edge of a band belongs to the nearer
                # one: the light reaching n squares lights the wall that
                # ends the n-th square)
                fb = min(5, max(0, math.ceil(zn - 1e-6) - 1))
                faces.append(dict(fb=fb, k=k, c0=c0, c1=c1, h0=h0, dh=slope, lreal=lreal,
                                  rreal=rreal, tl=tl, tr=tr, da=da, db=db, dle=dle,
                                  dre=dre, km=km, kn=kn))
            # the thing standing in the middle of the cell
            spr = None
            zc_, xc_ = cam((u, v))
            if 0.3 <= zc_ <= zmax:
                X, H = proj(zc_, xc_)
                wid = F * 1.0 / (zc_ + Z0)          # one cell across
                if -wid < X < VW + wid:
                    zf = zc_ + 0.5; zn = max(0.0, zc_ - 0.5)
                    hf = G / (zf + Z0); hn = G / (zn + Z0)
                    cft = int(round(CY + hf)); cfn = int(round(CY + hn))
                    band = band_of_H(int(round(H)), T)
                    spr = dict(x=int(round(X)), bot=min(127, int(round(CY + H)) - 1),
                               wid=max(1, int(round(wid))), ft=cft, fh=max(1, cfn - cft),
                               band=band)
            if faces or spr:
                cells.append((md, u, v, faces, spr))
    cells.sort(key=lambda c: -c[0])
    return cells, T


def grid(mode):
    """dotted floor grid: the square edges on the floor, cut where the
    light bands change; (x0,y0,x1,y1,band, u,v and u,v of the two
    squares it lies between) in pixels (192x128), floor rows only (the
    ceiling is drawn mirrored)"""
    if mode == 'DIAG':
        eye = (0.0, 0.0); d = (1 / math.sqrt(2), 1 / math.sqrt(2))
    elif mode == 'HALF':
        eye = (0.5, 0.0); d = (1.0, 0.0)
    else:
        eye = (0.0, 0.0); d = (1.0, 0.0)
    r = (-d[1], d[0])
    edges = EDGES['HALF' if mode == 'HALF' else 'STAND']
    off = 0.0 if mode == 'HALF' else 0.5
    zlit = edges[2]                         # the torch lights 3 bands at most
    def cam(p):
        q = (p[0] - eye[0], p[1] - eye[1])
        return q[0] * d[0] + q[1] * d[1], q[0] * r[0] + q[1] * r[1]
    def pix(z, x):
        zc = z + Z0
        return 96 + 192 * x / zc, 63 + G / zc
    segs = []
    R = 6
    lines = []
    for k in range(-R, R):
        for j in range(-R, R):
            lines.append(((k + 0.5, j - 0.5 + 1), (k + 0.5, j + 0.5 + 1)))   # u = const
            lines.append(((j - 0.5 + 1, k + 0.5), (j + 0.5 + 1, k + 0.5)))   # v = const
    seen = set()
    for a, b in lines:
        key = tuple(sorted((a, b)))
        if key in seen:
            continue
        seen.add(key)
        # the two squares this edge lies between
        if a[0] == b[0]:                      # u = const: squares ahead/behind
            vc = round((a[1] + b[1]) / 2); sq = ((round(a[0] - 0.5), vc), (round(a[0] + 0.5), vc))
        else:
            uc = round((a[0] + b[0]) / 2); sq = ((uc, round(a[1] - 0.5)), (uc, round(a[1] + 0.5)))
        za, xa = cam(a); zb, xb = cam(b)
        # cut at z = 0 and at each band edge up to the light's reach
        cuts = [0.0] + [e for e in edges if e <= zlit]
        ts = [0.0, 1.0]
        if abs(zb - za) > 1e-9:
            for c in cuts:
                t = (c - za) / (zb - za)
                if 0 < t < 1:
                    ts.append(t)
        ts.sort()
        for t0, t1 in zip(ts, ts[1:]):
            tm = (t0 + t1) / 2
            zm = za + (zb - za) * tm
            if zm <= 0 or zm >= zlit:
                continue
            band = max(0, math.ceil(zm + off - 1e-6) - 1)
            p0 = pix(za + (zb - za) * t0, xa + (xb - xa) * t0)
            p1 = pix(za + (zb - za) * t1, xa + (xb - xa) * t1)
            # clip to the screen (x 0..191)
            (x0, y0), (x1, y1) = sorted((p0, p1))
            if x1 < 0 or x0 > 191:
                continue
            if x0 < 0:
                y0 = y0 + (y1 - y0) * (0 - x0) / (x1 - x0); x0 = 0
            if x1 > 191:
                y1 = y0 + (y1 - y0) * (191 - x0) / (x1 - x0); x1 = 191
            q = [int(round(x0)), int(round(y0)), int(round(x1)), int(round(y1))]
            q[1] = max(64, min(127, q[1])); q[3] = max(64, min(127, q[3]))
            if q[0] == q[2] and q[1] == q[3]:
                continue
            segs.append(tuple(q) + (band, sq[0][0] & 255, sq[0][1] & 255, sq[1][0] & 255, sq[1][1] & 255))
    return segs


def fx(v):
    """8.8 fixed point, two's complement"""
    i = int(round(v * 256)) & 0xFFFF
    return [i >> 8, i & 255]


def colh(f):
    """a face's column half heights, exactly as HtGen works them out"""
    h0 = (fx(f['h0'])[0] << 8) | fx(f['h0'])[1]
    dh = (fx(f['dh'])[0] << 8) | fx(f['dh'])[1]
    out = {}
    cur = h0
    for c in range(f['c0'], f['c1']):
        a = ((cur + 0x80) & 0xFFFF) >> 8
        if a > 64:
            a = 64
        if a == 0:
            a = 1
        out[c] = a
        cur = (cur + dh) & 0xFFFF
    return out


MAXOCC = 10          # occluders checked per view
BANDOCC = 10          # of those, the ones that cut the ceiling and floor


def occluders(cells):
    """Faces that, when drawn as a lit wall or door, cover other faces
    drawn before them completely. A face drawn by FastFace covers rows
    64-h to 63+h of each of its columns; a face draws in its columns
    and, for its right-hand corner line, the column after its last
    (at that column's height). Returns, for the best MAXOCC, the cell,
    the neighbour, the shade band, and the faces they hide."""
    faces = []
    for md, u, v, fs, spr in cells:
        for f in fs:
            du, dv = DIRS[f['k']]
            faces.append((u, v, u + du, v + dv, f, colh(f)))
    occ = []
    for j, (u, v, u2, v2, f, hf) in enumerate(faces):
        hid = []
        for i in range(j):
            hi = dict(faces[i][5])
            g = faces[i][4]
            if g['c1'] < VW:
                hi[g['c1']] = hi[g['c1'] - 1]
            if all(c in hf and hi[c] <= hf[c] for c in hi):
                hid.append(i)
        if hid and f['fb'] < 5:
            area = sum(sum(2 * h for h in faces[i][5].values()) for i in hid)
            occ.append((area, u, v, u2, v2, f['fb'], hid, hf))
    occ.sort(key=lambda o: -o[0])
    return occ[:MAXOCC], len(faces)


def emit(name, mode):
    cells, T = make(mode)
    occ, nf = occluders(cells)
    assert nf <= 48
    pre = ['oc%s' % name[1:]]
    DX, DY = [0, 1, 0, -1], [-1, 0, 1, 0]           # N E S W, as dirx/diry
    for area, u, v, u2, v2, fb, hid, hf in occ:
        m = [0] * 6
        for i in hid:
            m[i >> 3] |= 1 << (i & 7)
        rot = []
        for f in range(4):              # the two squares' offsets from
            for a_, b_ in ((u, v), (u2, v2)):   # you, for each facing
                rot += [(a_ * DX[f] + b_ * DX[(f + 1) & 3]) & 255, (a_ * DY[f] + b_ * DY[(f + 1) & 3]) & 255]
        pre.append('        fcb     %d,%s' % (fb, ','.join('$%02X' % x for x in m)))
        pre.append('        fcb     %s' % ','.join(str(x) for x in rot))
    pre.append('        fcb     $7F')
    pre.append('        fdb     oc%s           (its occluders: see Occlude)' % name[1:])
    out = []
    for md, u, v, faces, spr in cells:
        b = [u & 255, v & 255, len(faces)]
        if spr:
            b += [max(-127, min(127, spr['x'])) & 255, spr['bot'], min(255, spr['wid']),
                  spr['ft'], spr['fh'], spr['band']]
        else:
            b += [0x80, 0, 0, 0, 0, 0]
        for f in faces:
            fl = f['k'] | (4 if f['lreal'] else 0) | (8 if f['rreal'] else 0) | \
                (16 if f['dle'] else 0) | (32 if f['dre'] else 0)
            b += [fl, f['tl'] | f['tr'] << 2 | f['fb'] << 4, f['c0'], f['c1']] + fx(f['h0']) + fx(f['dh']) + \
                [f['da'], f['db'], f['km'], f['kn']]
        out.append(b)
    lines = pre + ['%s' % name]
    for b in out:
        lines.append('        fcb     ' + ','.join(str(x) for x in b))
    lines.append('        fcb     $7F')
    return '\n'.join(lines), sum(len(b) for b in out) + 1 + 2 + 23 * len(occ) + 1, cells, T


def bgrects(T, cols):
    """ceiling and floor bands for thresholds T, colours per band"""
    rows = []
    for y in range(1, 65):
        rows.append(band_of_H(y, T))
    # runs from the horizon outwards: y = 1..64, band decreases outward
    runs = []
    y = 1
    while y <= 64:
        b = rows[y - 1]; y2 = y
        while y2 + 1 <= 64 and rows[y2] == b:
            y2 += 1
        runs.append((y, y2, b)); y = y2 + 1
    out = []
    for y1, y2, b in runs:          # ceiling: rows 64-y2 .. 64-y1
        c = cols[b] if b < len(cols) else 0
        out.append((0, 64 - y2, VW, y2 - y1 + 1, c))
    for y1, y2, b in runs:          # floor: rows 63+y1 .. 63+y2
        c = cols[b] if b < len(cols) else 0
        out.append((0, 63 + y1, VW, y2 - y1 + 1, c))
    return out


WALL, FLOOR = 0x44, 0x55        # light grey walls, dark grey ceiling and floor


def lit_bg(T, r):
    """ceiling and floor lit out to the edge of light range r (bands
    0..r-1), black beyond"""
    if r == 0:
        return [(0, 0, VW, VH, 0)]
    y0 = T[r - 1]                      # rows from the middle where the light ends
    return [(0, 0, VW, 64 - y0, FLOOR), (0, 64 - y0, VW, 2 * y0, 0), (0, 64 + y0, VW, 64 - y0, FLOOR)]


if __name__ == '__main__':
    # two parts: the main program's (used outside the view drawing) and
    # the view data, kept in its own memory page (mapped at $E000 while
    # the view is drawn)
    src = ['* generated by tools/gen3d.py -- do not edit']
    dat = ['* generated by tools/gen3d.py -- do not edit']
    total = 0
    ncol = 0                                # faces' columns, all views
    for name, mode in (('vstand', 'STAND'), ('vhalf', 'HALF'), ('vdiag', 'DIAG')):
        s_, n, cells, T = emit(name, mode)
        dat.append(s_); total += n
        print(name, n, 'bytes', len(cells), 'cells', sum(len(c[3]) for c in cells), 'faces', 'T', T)
        ncol += sum(f['c1'] - f['c0'] for c in cells for f in c[3])
    for name, mode in (('thstand', 'STAND'), ('thhalf', 'HALF')):
        src.append('%s fcb     %s' % (name.ljust(7), ','.join(str(t) for t in thresholds(mode))))
    src.append('* Light: the torch lights r squares (bands 0..r-1) in one flat')
    src.append('* shade; beyond that only dotted outlines. Wall colour per band,')
    src.append('* and ceiling/floor rects, for r = 0-4 (standing and mid-step).')
    for r in range(5):
        src.append('wl%d     fcb     %s' % (r, ','.join('$%02X' % (WALL if b < r else 0) for b in range(5))))
    for pre, mode in (('bgs', 'STAND'), ('bgh', 'HALF')):
        for r in range(5):
            src.append('%s%d' % (pre, r))
            for rr in lit_bg(thresholds(mode), r):
                src.append('        fcb     %d,%d,%d,%d,$%02X' % rr)
            src.append('        fcb     $FF')
    gsz = []
    # the grids are kept as their segments' end points; GridGen (at
    # start-up) expands each into its dots, every 4 pixels along the
    # longer axis, into gstand/ghalf/gdiag (RAM in the view work page).
    # Only GridGen reads them, once, so they go in the one-shot area
    # (grd), not the view data page
    grd = ['* generated by tools/gen3d.py -- do not edit']
    for name, mode in (('gsstand', 'STAND'), ('gshalf', 'HALF'), ('gsdiag', 'DIAG')):
        g = grid(mode); nd = 0
        grd.append('* band, the two squares, x0,y0,x1,y1')
        grd.append(name)
        for q in g:
            x0, y0, x1, y1 = q[:4]
            n = max(abs(x1 - x0), abs(y1 - y0))
            nd += n // 4 + 1
            grd.append('        fcb     %d,%d,%d,%d,%d,%d,%d,%d,%d' % (q[4:] + (x0, y0, x1, y1)))
            total += 9
        grd.append('        fcb     $FF')
        gsz.append((name[0] + name[2:], 6 * len(g) + 4 * nd + 1))
        print(name, len(g), 'grid segments', nd, 'dots ->', gsz[-1][1], 'bytes expanded')
    # a monster sharing your square stands in the middle of the part of
    # your square you can see: a quarter square ahead (on the side it came in from)
    zc = 0.25; H = G / (zc + Z0); wid = F / (zc + Z0)
    ft = int(round(CY + G / (zc + 0.5 + Z0))); fn = int(round(CY + G / (max(0.0, zc - 0.5) + Z0)))
    dat.append('sclose  fcb     %d,%d,%d,%d,%d   centre, bottom, width, floor top, height' %
               (48, min(127, int(round(CY + H)) - 1), int(round(wid)), ft, fn - ft))
    for nm, sz in gsz:                      # sizes of the expanded grids
        dat.append('%-7s equ     %d' % (nm.upper() + 'SZ', sz))
    dat.append('HTSZ    equ     %d               the faces\' column heights (HtGen)' % ncol)
    # map fog: the squares that can be in view from a square, facing
    # ahead (u ahead, v right), with the lines of sight to them: each
    # line the squares it crosses, all of which must be open
    dat.append('* vistab: u, v, number of lines, then each line: its length and')
    dat.append('* the (u,v) squares it crosses; $80 ends')
    dat.append('vistab')
    for u in range(0, 5):                   # (out to the light's reach, 4)
        for v in range(-2, 3):
            if u == 0 and abs(v) != 1:
                continue
            if u == 0:                       # beside you: in view if lit
                dat.append('        fcb     0,%d,1,0' % (v & 255))
                continue
            pts = []
            for du in (-0.45, 0.0, 0.45):
                for dv in (-0.45, 0.0, 0.45):
                    z, x = u + du, v + dv
                    if z > 0 and abs(x) <= (z + 1) / 2:
                        pts.append((z, x))
            if not pts:
                continue
            paths = set()
            for z, x in pts:
                # the view's camera is a square behind you, its near
                # plane at you: lines start there (z = 0) and aim from
                # the camera
                cells = []
                for k in range(0, 400):
                    t = k / 400
                    zz = z * t
                    xx = x * (zz + 1) / (z + 1)
                    c = (int(math.floor(zz + 0.5)), int(math.floor(xx + 0.5)))
                    if c != (0, 0) and c != (u, v) and c not in cells:
                        cells.append(c)
                paths.add(tuple(cells))
            paths = sorted(paths, key=len)
            # a line that contains another adds nothing
            keep = [p for p in paths if not any(set(q) < set(p) for q in paths if q != p)]
            dat.append('        fcb     %d,%d,%d' % (u, v & 255, len(keep)))
            for p in keep:
                dat.append('        fcb     %d%s' % (len(p), ''.join(',%d,%d' % (a, b & 255) for a, b in p)))
    dat.append('        fcb     $80')
    src.append('wltab   fdb     wl0,wl1,wl2,wl3,wl4')
    src.append('bgstab  fdb     bgs0,bgs1,bgs2,bgs3,bgs4')
    src.append('bghtab  fdb     bgh0,bgh1,bgh2,bgh3,bgh4')
    # splice the tables into the program between the view3d markers
    import os
    asm = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'src', 'dungeon.asm')
    t = open(asm).read()
    for begin, end, part in (('* --- view3d begin (generated by tools/gen3d.py) ---\n', '* --- view3d end ---\n', src),
                             ('* --- view3d data begin (generated by tools/gen3d.py) ---\n', '* --- view3d data end ---\n', dat),
                             ('* --- view3d grids begin (generated by tools/gen3d.py) ---\n', '* --- view3d grids end ---\n', grd)):
        a = t.index(begin); b = t.index(end)
        t = t[:a] + begin + '\n'.join(part) + '\n' + t[b:]
    open(asm, 'w').write(t)
    print('total', total)
