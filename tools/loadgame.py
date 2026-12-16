"""Start the game in the test emulator from the DECB binary
(GAME.BIN), the way the loader (DUNGEON.BIN) leaves it: the game's
blocks in memory, SOUNDS.DAT in the samples' pages, its note at $0400."""
import os

def start(c, path, dsk=None):
    """load a DECB binary; with dsk (a disk image's bytes), Disk BASIC's
    signature and a DSKCON that reads it are there too"""
    if dsk is not None:
        c.dsk = bytearray(dsk)
        for a, v in ((0xC000, 0x44), (0xC001, 0x4B), (0xC004, 0xC1), (0xC005, 0x00)): c.wr(a, v)
        # and what DSKCON uses of the rest of BASIC: ZERO, the delay at
        # $A7D1, and interrupt vectors that work (BASIC's own, here RTIs)
        for i, v in enumerate((0x9E, 0x8A, 0x30, 0x1F, 0x26, 0xFC, 0x39)): c.wr(0xA7D1 + i, v)
        c.wr(0x8A, 0); c.wr(0x8B, 0); c.wr(0xFEF4, 0x3B); c.wr(0xFEF7, 0x3B)
        for i, v in enumerate((0x7E, 0xD7, 0xAE)): c.wr(0x0109 + i, v)   # its NMI handler
        for i, v in enumerate((0x16, 0x02, 0x09)): c.wr(0xFEFD + i, v)   # LBRA $0109
    r = open(path, 'rb').read()
    i = 0                                   # DECB blocks: 0, length, address, bytes
    while r[i] == 0:
        n = r[i + 1] << 8 | r[i + 2]; a = r[i + 3] << 8 | r[i + 4]
        # BASIC's stack and strings are at the top of its RAM while
        # LOADM runs: a block there crashes a real machine
        assert a + n <= 0x7E00 or a >= 0x8000, 'block $%04X-$%04X over BASIC\'s stack' % (a, a + n - 1)
        for k in range(n): c.wr(a + k, r[i + 5 + k])
        i += 5 + n
    c.pc = r[i + 3] << 8 | r[i + 4]         # $FF, 0, 0, exec
    if dsk is not None:                     # the sounds, as the loader reads them
        snd = disk_file(dsk, b'SOUNDS  DAT')
        c.phys[0:len(snd)] = snd            # (from page $00: PCMPG)
    c.phys[0x60000:0x68000] = bytes(0x8000)  # screen A, cleared by the loader
    c.wr(0x0400, 0xA5); c.wr(0x0401, 0x5A)  # the loader's note (BTMAG)
    c.m[0xFF90] = 0xCC
    c.started = 1                          # (from here the MMU isn't read: see emu)

def game(out):
    """the game image to test"""
    return os.path.join(out, 'GAME.BIN')    # the game itself (DUNGEON.BIN is the boot)


def disk_file(dsk, name):
    """a file's bytes from an RS-DOS disk image (whole sectors)"""
    sec = lambda t, n: (t * 18 + n - 1) * 256
    fat = dsk[sec(17, 2):sec(17, 2) + 256]
    for e in range(72):
        o = sec(17, 3 + e // 8) + (e % 8) * 32
        if dsk[o:o + 11] == name:
            g = dsk[o + 13]; out = bytearray()
            while True:
                t = g // 2; t = t + 1 if t >= 17 else t; so = sec(t, 1 + (g % 2) * 9)
                if fat[g] >= 0xC0:
                    return bytes(out + dsk[so:so + 256 * (fat[g] & 0x1F)])
                out += dsk[so:so + 2304]; g = fat[g]
    raise KeyError(name)
