"""Build everything: regenerate the 3D view tables and the monster sprites
into src/dungeon.asm,
then assemble and write release/DUNGEON.BIN and .dsk.
Usage: python3 tools/build.py"""
import os, subprocess, sys
here = os.path.dirname(os.path.abspath(__file__))
for step in ('gen3d.py', 'sprites.py', 'genfont.py', 'mapicons.py', 'panelicons.py', 'sfx.py', 'mkimages.py'):
    subprocess.run([sys.executable, os.path.join(here, step)], check=True)
