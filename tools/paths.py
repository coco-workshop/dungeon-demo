"""Where things live in the repository."""
import os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'src') + os.sep        # dungeon.asm
OUT = os.path.join(ROOT, 'release') + os.sep    # DUNGEON.BIN, .DSK

# The source is src/dungeon.asm and the files it includes. Tools that
# write generated blocks between markers read it as one text, the
# files marked off inside it, and write each file back.
import re as _re
_INC = _re.compile(r'^(\s+include\s+"([^"]+)"\s*)$', _re.M)
_B, _E = '*@@ begin %s', '*@@ end %s'


def read_src():
    """src/dungeon.asm with each included file in place, marked off"""
    def put(m):
        body = open(SRC + m.group(2)).read()
        return '%s\n%s%s' % (_B % m.group(2), body, _E % m.group(2))
    return _INC.sub(put, open(SRC + 'dungeon.asm').read())


def write_src(text):
    """the files back from a text read_src gave (changed between markers)"""
    def take(m):
        open(SRC + m.group(1), 'w').write(m.group(2))
        return '        include "%s"' % m.group(1)
    master = _re.sub(r'^\*@@ begin (\S+)\n(.*?)^\*@@ end \1$', take, text, flags=_re.M | _re.S)
    open(SRC + 'dungeon.asm', 'w').write(master)
