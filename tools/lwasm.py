"""The build's assembler: lwasm, from lwtools (http://www.lwtools.ca/),
run on src/dungeon.asm (which includes the rest), with its DECB output
and its symbol dump read back for the tools that need the addresses.

lwasm is found as $LWASM, or on the PATH."""
import os
import shutil
import subprocess
import tempfile


def lwasm():
    p = os.environ.get('LWASM') or shutil.which('lwasm')
    if not p:
        raise SystemExit('lwasm (lwtools) not found: put it on the PATH, or set LWASM')
    return p


def assemble_file(path):
    """(memory {address: byte}, symbols {name: value}, start address)"""
    with tempfile.TemporaryDirectory() as t:
        out, sym = os.path.join(t, 'out.bin'), os.path.join(t, 'out.sym')
        r = subprocess.run([lwasm(), '--6809', '-f', 'decb', '-o', out, '--symbol-dump=' + sym,
                            os.path.basename(path)], cwd=os.path.dirname(os.path.abspath(path)),
                           capture_output=True, text=True)
        if r.returncode:
            raise SystemExit((r.stdout + r.stderr).strip())
        d = open(out, 'rb').read()
        S = {}
        for line in open(sym):
            p = line.split()
            if len(p) == 3 and p[1].upper() == 'EQU':
                S[p[0]] = int(p[2].lstrip('$'), 16)
    mem = {}; i = 0
    while d[i] == 0:                        # DECB: 0, length, address, bytes
        n = d[i + 1] << 8 | d[i + 2]; a = d[i + 3] << 8 | d[i + 4]
        for k in range(n):
            mem[a + k] = d[i + 5 + k]
        i += 5 + n
    assert d[i] == 0xFF                     # $FF, 0, 0, start
    return mem, S, d[i + 3] << 8 | d[i + 4]


def assemble(text, where=None):
    """the same for source text (its includes found in where, or src/)"""
    where = where or os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'src')
    fd, p = tempfile.mkstemp(suffix='.asm', dir=where)
    try:
        os.write(fd, text.encode()); os.close(fd)
        return assemble_file(p)
    finally:
        os.remove(p)
