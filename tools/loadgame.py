"""Start the game in the test emulator from the DECB binary
(DUNGEON.BIN), the way LOADM leaves it."""
import os

def start(c, path, dsk=None):
    """load a DECB binary; with dsk (a disk image's bytes), Disk BASIC's
    signature and a DSKCON that reads it are there too"""
    if dsk is not None:
        c.dsk = bytearray(dsk)
        for a, v in ((0xC000, 0x44), (0xC001, 0x4B), (0xC004, 0xC1), (0xC005, 0x00)): c.wr(a, v)
    r = open(path, 'rb').read()
    i = 0                                   # DECB blocks: 0, length, address, bytes
    while r[i] == 0:
        n = r[i + 1] << 8 | r[i + 2]; a = r[i + 3] << 8 | r[i + 4]
        for k in range(n): c.wr(a + k, r[i + 5 + k])
        i += 5 + n
    c.pc = r[i + 3] << 8 | r[i + 4]         # $FF, 0, 0, exec
    c.m[0xFF90] = 0xCC

def game(out):
    """the game image to test"""
    return os.path.join(out, 'DUNGEON.BIN')
