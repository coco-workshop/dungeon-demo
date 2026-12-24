#!/bin/sh
# build.sh - SPLITSND.BIN, SPLITG.BIN and SPLITSND.DSK holding both
# (lwasm; mkdsk.py from split-demo). Licence: GPL-3.0-or-later
set -e
cd "$(dirname "$0")"
LWASM=${LWASM:-lwasm}
"$LWASM" -9 --format=decb -o SPLITSND.BIN splitsnd.asm
"$LWASM" -9 --format=decb -o SPLITG.BIN splitg.asm
python3 mkdsk.py SPLITSND.DSK SPLITSND.BIN SPLITG.BIN
ls -l SPLITSND.BIN SPLITG.BIN SPLITSND.DSK
