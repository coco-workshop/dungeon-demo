"""Start the game in the test emulator: from the ROM pack image if the
file given is one (.ccc), else from the DECB binary (DUNGEON.BIN, what
LOADM loads), the way LOADM leaves it."""
import os

def start(c, path):
    r = open(path, 'rb').read()
    if path.lower().endswith('.ccc'):
        c.pc = 0xC000
        for i, b in enumerate(r[:0x3E00]): c.wr(0xC000 + i, b)
        c.rom_fe = r[0x3E00:0x3F00]; c.m[0xFF90] = 0xCC   # the pack's last page: ROM only with MC3 off
        return
    i = 0                                   # DECB blocks: 0, length, address, bytes
    while r[i] == 0:
        n = r[i + 1] << 8 | r[i + 2]; a = r[i + 3] << 8 | r[i + 4]
        for k in range(n): c.wr(a + k, r[i + 5 + k])
        i += 5 + n
    c.pc = r[i + 3] << 8 | r[i + 4]         # $FF, 0, 0, exec
    c.m[0xFF90] = 0xCC

def game(out):
    """the game image to test: the ROM pack if there is one, else the binary"""
    p = os.path.join(out, 'DUNGEON.ccc')
    return p if os.path.exists(p) else os.path.join(out, 'DUNGEON.BIN')
