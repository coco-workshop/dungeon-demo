#!/bin/sh
# build.sh - GZDIAG.BIN and GZDIAG.DSK (lwasm; mkdsk.py from split-demo)
# Licence: GPL-3.0-or-later
set -e
cd "$(dirname "$0")"
LWASM=${LWASM:-lwasm}
"$LWASM" -9 --format=decb -o GZDIAG.BIN --list=gzdiag.lst gzdiag.asm
python3 mkdsk.py GZDIAG.DSK GZDIAG.BIN
ls -l GZDIAG.BIN GZDIAG.DSK
