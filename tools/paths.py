"""Where things live in the repository."""
import os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'src') + os.sep        # dungeon.asm, cart.asm
OUT = os.path.join(ROOT, 'release') + os.sep    # DUNGEON.BIN, .ccc, .dsk
