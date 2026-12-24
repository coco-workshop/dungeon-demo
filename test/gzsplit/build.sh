#!/bin/sh
# build.sh - GZSPLIT.BIN and GZSPLIT.DSK (lwasm; mkdsk.py from split-demo)
# Licence: GPL-3.0-or-later
set -e
cd "$(dirname "$0")"
LWASM=${LWASM:-lwasm}
"$LWASM" -9 --format=decb -o GZSPLIT.BIN --list=gzsplit.lst gzsplit.asm
python3 mkdsk.py GZSPLIT.DSK GZSPLIT.BIN
ls -l GZSPLIT.BIN GZSPLIT.DSK
