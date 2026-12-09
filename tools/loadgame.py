"""Start the game in the test emulator from the DECB binary
(DUNGEON.BIN), the way LOADM leaves it."""
import os

def start(c, path):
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
