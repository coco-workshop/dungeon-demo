#!/bin/sh
# build.sh - SPLIT40.BIN and SPLIT40.DSK (lwasm; mkdsk.py from split-demo)
# Licence: GPL-3.0-or-later
set -e
cd "$(dirname "$0")"
LWASM=${LWASM:-$(command -v lwasm || echo /home/claude/tools/src/lwtools-4.25/lwasm/lwasm)}
"$LWASM" -9 --format=decb -o SPLIT40.BIN --list=split40.lst split40.asm
python3 mkdsk.py SPLIT40.DSK SPLIT40.BIN
ls -l SPLIT40.BIN SPLIT40.DSK
